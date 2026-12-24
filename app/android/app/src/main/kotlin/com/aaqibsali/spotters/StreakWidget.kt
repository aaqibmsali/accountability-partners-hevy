package com.aaqibsali.spotters

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * The home screen widget. The square one has several faces, and a tap rolls to
 * the next. The larger ones open the app.
 */
class StreakWidget : AppWidgetProvider() {
    override fun onEnabled(context: Context) = WidgetWorker.start(context)

    override fun onDisabled(context: Context) = WidgetWorker.stop(context)

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { draw(context, manager, it) }
        WidgetWorker.runNow(context)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val account = Account(context)
        ids.forEach { account.write(face(it), null) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = draw(context, manager, id)

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != NEXT_FACE) return super.onReceive(context, intent)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 0)
        nextFace(context, AppWidgetManager.getInstance(context), id)
    }

    companion object {
        private const val NEXT_FACE = "com.aaqibsali.spotters.NEXT_FACE"

        /** Narrower than this is the square widget. */
        private const val WIDE_DP = 230

        /** A wide widget from this height is the large one. */
        private const val TALL_DP = 285

        fun redraw(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, StreakWidget::class.java))
                .forEach { draw(context, manager, it) }
        }

        private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
            val views = RemoteViews(context.packageName, R.layout.widget)
            views.setOnClickPendingIntent(android.R.id.background, openApp(context))
            views.removeAllViews(R.id.faces)
            views.removeAllViews(R.id.links)
            views.setViewVisibility(R.id.pager, View.GONE)

            val account = Account(context)
            val home = account.home?.let(::JSONObject)
            val feed = home?.optJSONObject("widget")
            val message = when {
                account.token == null -> R.string.widget_connect
                feed == null -> R.string.widget_loading
                home.optBoolean("needsReconnect") -> R.string.widget_reconnect
                feed.getJSONArray("pairs").length() == 0 -> R.string.widget_invite
                else -> null
            }
            views.setViewVisibility(R.id.message, if (message == null) View.GONE else View.VISIBLE)
            if (message != null) {
                views.setTextViewText(R.id.message, context.getString(message))
            } else {
                val (width, height) = size(manager, id)
                val art = WidgetArt(context, feed!!, width.toFloat(), height.toFloat())
                when {
                    width < WIDE_DP -> small(context, views, art, id)
                    height < TALL_DP -> views.addView(R.id.faces, face(context, art.medium()))
                    else -> large(context, views, art)
                }
            }
            manager.updateAppWidget(id, views)
        }

        /** The size on a phone that is held upright. */
        private fun size(manager: AppWidgetManager, id: Int): Pair<Int, Int> {
            val options = manager.getAppWidgetOptions(id)
            fun option(name: String, other: Int) = options.getInt(name).takeIf { it > 0 } ?: other
            return option(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 340) to
                option(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 164)
        }

        private fun small(context: Context, views: RemoteViews, art: WidgetArt, id: Int) {
            val faces = art.faces()
            faces.forEach { views.addView(R.id.faces, face(context, it)) }
            show(views, art, faces.size, currentFace(context, id).mod(faces.size))
            views.setViewVisibility(R.id.pager, View.VISIBLE)
            views.setOnClickPendingIntent(android.R.id.background, nextFace(context, id))
        }

        private fun show(views: RemoteViews, art: WidgetArt, count: Int, face: Int) {
            views.setDisplayedChild(R.id.faces, face)
            views.setImageViewBitmap(R.id.pager, art.pager(count, face))
        }

        /** Only says which face to show, so that Android rolls to it. */
        private fun nextFace(context: Context, manager: AppWidgetManager, id: Int) {
            val feed = Account(context).home?.let(::JSONObject)?.optJSONObject("widget") ?: return
            val (width, height) = size(manager, id)
            val art = WidgetArt(context, feed, width.toFloat(), height.toFloat())
            val count = art.faceCount
            val next = (currentFace(context, id).mod(count) + 1) % count
            Account(context).write(face(id), "$next")
            val views = RemoteViews(context.packageName, R.layout.widget)
            show(views, art, count, next)
            manager.partiallyUpdateAppWidget(id, views)
        }

        private fun large(context: Context, views: RemoteViews, art: WidgetArt) {
            views.addView(R.id.faces, face(context, art.large()))
            val density = context.resources.displayMetrics.density
            fun link(height: Float, description: String, uri: String?) {
                val link = RemoteViews(context.packageName, R.layout.widget_link)
                val half = (height * density / 2).toInt()
                link.setViewPadding(R.id.link, 0, half, 0, half)
                link.setContentDescription(R.id.link, description)
                link.setOnClickPendingIntent(R.id.link, openApp(context, uri))
                views.addView(R.id.links, link)
            }
            link(48f, context.getString(R.string.invite_a_friend), "spotters://invite")
            link(art.rowsTop - 48f, context.getString(R.string.your_week), null)
            for (streak in art.shownInLarge) {
                link(art.rowHeight, streak.description, "spotters://pair/${streak.id}")
            }
        }

        private fun face(context: Context, picture: Picture) =
            RemoteViews(context.packageName, R.layout.widget_face).apply {
                setImageViewBitmap(R.id.face, picture.bitmap)
                setContentDescription(R.id.face, picture.description)
            }

        private fun face(id: Int) = "face-$id"

        private fun currentFace(context: Context, id: Int) =
            Account(context).read(face(id))?.toInt() ?: 0

        private fun openApp(context: Context, uri: String? = null): PendingIntent =
            PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java).apply {
                    action = Intent.ACTION_VIEW
                    data = uri?.let(Uri::parse)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                },
                PendingIntent.FLAG_IMMUTABLE,
            )

        private fun nextFace(context: Context, id: Int): PendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            Intent(context, StreakWidget::class.java)
                .setAction(NEXT_FACE)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id),
            PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
