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
        private const val WIDE_DP = 230

        /** The height of one streak in the wide layout. */
        private const val STREAK_DP = 132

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
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, STREAK_DP)

            val root = RemoteViews(context.packageName, R.layout.widget)
            root.removeAllViews(R.id.content)
            root.setOnClickPendingIntent(R.id.widget, openApp(context))
            val large = width >= LARGE_WIDTH_DP
            content(context, wide = width >= WIDE_DP, large, height)
                .forEach { root.addView(R.id.content, it) }
            manager.updateAppWidget(id, root)
        }

        private fun content(context: Context, wide: Boolean, large: Boolean, height: Int): List<RemoteViews> {
            val account = Account(context)
            if (account.token == null) return listOf(message(context, R.string.widget_connect))
            val home = account.home?.let(::JSONObject)
                ?: return listOf(message(context, R.string.widget_loading))
            if (home.optBoolean("needsReconnect")) {
                return listOf(message(context, R.string.widget_reconnect))
            }
            val pairs = home.getJSONArray("pairs").objects()
            if (pairs.isEmpty()) return listOf(message(context, R.string.widget_invite))

            // Whatever needs doing today comes first, then the longest streak.
            val sorted = pairs.sortedWith(
                compareByDescending<JSONObject> { it.getJSONObject("reminder").getBoolean("urgent") }
                    .thenByDescending { it.getInt("streak") },
            )
            return if (wide) {
                val shown = sorted.take((height / STREAK_DP).coerceIn(1, 3))
                val fits = large && height / shown.size >= LARGE_HEIGHT_DP
                shown.mapIndexed { index, pair ->
                    wideStreak(context, pair, refresh = index == 0, large = fits)
                }
            } else {
                listOf(smallStreak(context, sorted.first()))
            }
        }

        private fun wideStreak(
            context: Context,
            pair: JSONObject,
            refresh: Boolean,
            large: Boolean,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_streak)
            streak(context, views, pair)
            views.setViewVisibility(R.id.refresh, if (refresh) View.VISIBLE else View.GONE)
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
                val row = RemoteViews(context.packageName, R.layout.widget_person)
                row.setTextViewText(R.id.name, name)
                val done = isDone(week)
                row.setInt(R.id.person, "setBackgroundResource", if (done) R.drawable.done_row else 0)
                val trained = week.getJSONArray("days")
                days.forEachIndexed { index, day ->
                    val on = trained.getBoolean(index)
                    row.setInt(day, "setBackgroundResource", if (on) R.drawable.day_trained else 0)
                    row.setTextColor(day, context.getColor(if (on) R.color.white else R.color.muted))
                }
                row.setTextViewText(R.id.count, count(week))
                row.setTextColor(R.id.count, context.getColor(if (done) R.color.done else R.color.muted))
                row.setContentDescription(R.id.person, "$name, ${count(week)}")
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

        /** The parts that both layouts share. */
        private fun streak(context: Context, views: RemoteViews, pair: JSONObject) {
            val reminder = pair.getJSONObject("reminder")
            views.setTextViewText(R.id.streak, pair.getInt("streak").toString())
            views.setTextViewText(R.id.partner, pair.getString("partner"))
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
