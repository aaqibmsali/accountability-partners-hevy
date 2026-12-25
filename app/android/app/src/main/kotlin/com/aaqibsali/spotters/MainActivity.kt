package com.aaqibsali.spotters

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** From the browser or the widget, before Flutter was ready for it. */
    private var waitingLink: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        waitingLink = link(intent)
        val account = Account(applicationContext)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "spotters").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "read" -> result.success(account.read(call.argument<String>("key")!!))
                    "write" -> {
                        account.write(call.argument<String>("key")!!, call.argument<String>("value"))
                        result.success(null)
                    }
                    "takeLink" -> {
                        result.success(waitingLink)
                        waitingLink = null
                    }
                    "updateWidget" -> {
                        StreakWidget.redraw(applicationContext)
                        WidgetWorker.runNow(applicationContext)
                        result.success(null)
                    }
                    "canAddWidget" -> result.success(canAddWidget())
                    "addWidget" -> result.success(
                        AppWidgetManager.getInstance(this@MainActivity)
                            .requestPinAppWidget(widget(), null, null),
                    )
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val link = link(intent) ?: return
        channel?.invokeMethod("link", link)
    }

    /** Android repeats the last link when the app is opened from the recent apps. */
    private fun link(intent: Intent?): String? = intent
        ?.takeIf { it.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0 }
        ?.data?.takeIf { it.scheme == "spotters" }?.toString()

    private fun widget() = ComponentName(this, StreakWidget::class.java)

    private fun canAddWidget(): Boolean {
        val manager = AppWidgetManager.getInstance(this)
        return manager.isRequestPinAppWidgetSupported && manager.getAppWidgetIds(widget()).isEmpty()
    }
}
