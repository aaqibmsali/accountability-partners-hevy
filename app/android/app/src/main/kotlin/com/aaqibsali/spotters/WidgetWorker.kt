package com.aaqibsali.spotters

import android.content.Context
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

/** Fetches the latest streaks and redraws the widget, without opening the app. */
class WidgetWorker(context: Context, parameters: WorkerParameters) : Worker(context, parameters) {
    override fun doWork(): Result {
        val account = Account(applicationContext)
        val server = account.server
        val token = account.token
        if (server != null && token != null) {
            val connection = URL("$server/api/home").openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = 15_000
                connection.readTimeout = 30_000
                connection.setRequestProperty("Authorization", "Bearer $token")
                when (connection.responseCode) {
                    200 -> {
                        val home = connection.inputStream.bufferedReader().use { it.readText() }
                        // Someone may have signed out while this was running.
                        if (account.token == token) account.home = home
                    }
                    401 -> if (account.token == token) {
                        account.write("token", null)
                        account.home = null
                    }
                    else -> return Result.retry()
                }
            } catch (_: IOException) {
                return Result.retry()
            } finally {
                connection.disconnect()
            }
        }
        StreakWidget.redraw(applicationContext)
        return Result.success()
    }

    companion object {
        private val online = Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build()

        fun runNow(context: Context) {
            WorkManager.getInstance(context).enqueueUniqueWork(
                "widget-now",
                ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<WidgetWorker>().setConstraints(online).build(),
            )
        }

        /** Every 15 minutes, which is the most often Android allows. */
        fun start(context: Context) {
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                "widget",
                ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<WidgetWorker>(15, TimeUnit.MINUTES)
                    .setConstraints(online)
                    .build(),
            )
        }

        fun stop(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork("widget")
        }
    }
}
