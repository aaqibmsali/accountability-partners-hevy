package com.aaqibsali.spotters

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import org.json.JSONArray
import org.json.JSONObject

/** The home screen widget: each streak, both people's week, and what to do next. */
class StreakWidget : AppWidgetProvider() {
    override fun onEnabled(context: Context) = WidgetWorker.start(context)

    override fun onDisabled(context: Context) = WidgetWorker.stop(context)

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { draw(context, manager, it) }
        WidgetWorker.runNow(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = draw(context, manager, id)

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == REFRESH) WidgetWorker.runNow(context) else super.onReceive(context, intent)
    }

    companion object {
        private const val REFRESH = "com.aaqibsali.spotters.REFRESH"

        /** Below this width there is no room for the days, only the counts. */
        private const val WIDE_DP = 270

        /** With several partners the days share the row with a streak. */
        private const val WIDE_LIST_DP = 310

        /** The height of a row in the list of partners, and of what is around it. */
        private const val ROW_DP = 30
        private const val LIST_FRAME_DP = 62

        /** From this size, one streak is drawn larger. Android 12 or later only. */
        private const val LARGE_WIDTH_DP = 340
        private const val LARGE_HEIGHT_DP = 172

        private val days = intArrayOf(
            R.id.day0, R.id.day1, R.id.day2, R.id.day3, R.id.day4, R.id.day5, R.id.day6,
        )

        fun redraw(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, StreakWidget::class.java))
                .forEach { draw(context, manager, it) }
        }

        private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
            val options = manager.getAppWidgetOptions(id)
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, WIDE_DP)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, LARGE_HEIGHT_DP)

            val root = RemoteViews(context.packageName, R.layout.widget)
            root.removeAllViews(R.id.content)
            root.setOnClickPendingIntent(R.id.widget, openApp(context))
            root.addView(R.id.content, content(context, width, height))
            manager.updateAppWidget(id, root)
        }

        private fun content(context: Context, width: Int, height: Int): RemoteViews {
            val account = Account(context)
            if (account.token == null) return message(context, R.string.widget_connect)
            val home = account.home?.let(::JSONObject)
                ?: return message(context, R.string.widget_loading)
            if (home.optBoolean("needsReconnect")) {
                return message(context, R.string.widget_reconnect)
            }
            // Whatever needs doing today comes first, then the longest streak.
            val pairs = home.getJSONArray("pairs").objects().sortedWith(
                compareByDescending<JSONObject> { it.getJSONObject("reminder").getBoolean("urgent") }
                    .thenByDescending { it.getInt("streak") },
            )
            return when {
                pairs.isEmpty() -> message(context, R.string.widget_invite)
                pairs.size > 1 -> partners(
                    context,
                    pairs,
                    days = width >= WIDE_LIST_DP,
                    rows = ((height - LIST_FRAME_DP) / ROW_DP).coerceIn(2, 10),
                )
                width >= WIDE_DP -> wideStreak(
                    context,
                    pairs.single(),
                    large = width >= LARGE_WIDTH_DP && height >= LARGE_HEIGHT_DP,
                )
                else -> smallStreak(context, pairs.single())
            }
        }

        /** You once, and then a row for each partner with the streak you share. */
        private fun partners(
            context: Context,
            pairs: List<JSONObject>,
            days: Boolean,
            rows: Int,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_partners)
            reminder(context, views, pairs.first())
            views.setOnClickPendingIntent(R.id.refresh, refresh(context))
            views.removeAllViews(R.id.people)
            val (me) = people(context, pairs.first())
            views.addView(R.id.people, person(context, me.first, me.second, days))
            val shown = pairs.take(rows - 1)
            for (pair in shown) {
                val (_, partner) = people(context, pair)
                views.addView(
                    R.id.people,
                    person(context, partner.first, partner.second, days, pair.getInt("streak")),
                )
            }
            val hidden = pairs.size - shown.size
            views.setViewVisibility(R.id.more, if (hidden > 0) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.more, context.getString(R.string.more, hidden))
            return views
        }

        private fun wideStreak(
            context: Context,
            pair: JSONObject,
            large: Boolean,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_streak)
            streak(context, views, pair)
            views.setTextViewText(R.id.partner, pair.getString("partner"))
            views.setOnClickPendingIntent(R.id.refresh, refresh(context))
            if (large && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.size(R.id.flame, 28f)
                views.textSize(R.id.streak, 32f)
                views.textSize(R.id.streak_label, 17f)
                views.textSize(R.id.partner, 16f)
                views.textSize(R.id.reminder, 17f)
            }
            views.removeAllViews(R.id.people)
            for ((name, week) in people(context, pair)) {
                val row = person(context, name, week, days = true)
                if (large && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    row.setViewLayoutHeight(R.id.person, 38f, TypedValue.COMPLEX_UNIT_DIP)
                    days.forEach { row.size(it, 27f) }
                    row.textSize(R.id.name, 16f)
                    row.textSize(R.id.count, 16f)
                }
                views.addView(R.id.people, row)
            }
            return views
        }

        /** One person's week, with the streak you share if it is given. */
        private fun person(
            context: Context,
            name: String,
            week: JSONObject,
            days: Boolean,
            streak: Int? = null,
        ): RemoteViews {
            val row = RemoteViews(context.packageName, R.layout.widget_person)
            row.setTextViewText(R.id.name, name)
            val done = isDone(week)
            row.setInt(R.id.person, "setBackgroundResource", if (done) R.drawable.done_row else 0)
            row.setViewVisibility(R.id.days, if (days) View.VISIBLE else View.GONE)
            val trained = week.getJSONArray("days")
            this.days.forEachIndexed { index, day ->
                val on = trained.getBoolean(index)
                row.setInt(day, "setBackgroundResource", if (on) R.drawable.day_trained else 0)
                row.setTextColor(day, context.getColor(if (on) R.color.white else R.color.muted))
            }
            row.setTextViewText(R.id.count, count(week))
            row.setTextColor(R.id.count, context.getColor(if (done) R.color.done else R.color.muted))
            row.setViewVisibility(R.id.shared_streak, if (streak == null) View.GONE else View.VISIBLE)
            row.setTextViewText(R.id.shared, "${streak ?: ""}")
            val shared = streak?.let { ", $it ${context.getString(R.string.week_streak)}" } ?: ""
            row.setContentDescription(R.id.person, "$name, ${count(week)}$shared")
            return row
        }

        private fun smallStreak(context: Context, pair: JSONObject): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_small)
            streak(context, views, pair)
            val (me, partner) = people(context, pair)
            for ((nameId, countId, person) in listOf(
                Triple(R.id.my_name, R.id.my_count, me),
                Triple(R.id.partner_name, R.id.partner_count, partner),
            )) {
                val (name, week) = person
                views.setTextViewText(nameId, name)
                views.setTextViewText(countId, count(week))
                views.setTextColor(
                    countId,
                    context.getColor(if (isDone(week)) R.color.done else R.color.white),
                )
            }
            return views
        }

        /** The parts that both layouts for one partner share. */
        private fun streak(context: Context, views: RemoteViews, pair: JSONObject) {
            views.setTextViewText(R.id.streak, pair.getInt("streak").toString())
            reminder(context, views, pair)
        }

        private fun reminder(context: Context, views: RemoteViews, pair: JSONObject) {
            val reminder = pair.getJSONObject("reminder")
            views.setTextViewText(R.id.reminder, reminder.getString("text"))
            views.setTextColor(
                R.id.reminder,
                context.getColor(if (reminder.getBoolean("urgent")) R.color.flame else R.color.white),
            )
        }

        private fun people(context: Context, pair: JSONObject): List<Pair<String, JSONObject>> {
            val week = pair.getJSONObject("thisWeek")
            return listOf(
                context.getString(R.string.you) to week.getJSONObject("me"),
                pair.getString("partner") to week.getJSONObject("partner"),
            )
        }

        private fun trainedDays(week: JSONObject): Int {
            val trained = week.getJSONArray("days")
            return (0 until trained.length()).count(trained::getBoolean)
        }

        private fun isDone(week: JSONObject) =
            !week.isNull("goal") && trainedDays(week) >= week.getInt("goal")

        private fun count(week: JSONObject) =
            if (week.isNull("goal")) "–" else "${trainedDays(week)}/${week.getInt("goal")}"

        private fun message(context: Context, text: Int) =
            RemoteViews(context.packageName, R.layout.widget_message).apply {
                setTextViewText(R.id.message, context.getString(text))
            }

        private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )

        private fun refresh(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, StreakWidget::class.java).setAction(REFRESH),
            PendingIntent.FLAG_IMMUTABLE,
        )

        private fun RemoteViews.textSize(id: Int, sp: Float) =
            setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_SP, sp)

        @RequiresApi(Build.VERSION_CODES.S)
        private fun RemoteViews.size(id: Int, dp: Float) {
            setViewLayoutWidth(id, dp, TypedValue.COMPLEX_UNIT_DIP)
            setViewLayoutHeight(id, dp, TypedValue.COMPLEX_UNIT_DIP)
        }

        private fun JSONArray.objects() = (0 until length()).map(::getJSONObject)
    }
}
