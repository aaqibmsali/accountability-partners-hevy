package com.aaqibsali.spotters

import android.content.Context
import androidx.core.content.edit

/** What the app and the widget both need. Private to this app, and left out of backups. */
class Account(context: Context) {
    private val prefs = context.getSharedPreferences("account", Context.MODE_PRIVATE)

    val server: String? get() = read("server")
    val token: String? get() = read("token")

    /** The last answer from the server, so the widget has something to show offline. */
    var home: String?
        get() = read("home")
        set(value) = write("home", value)

    fun read(key: String): String? = prefs.getString(key, null)

    fun write(key: String, value: String?) = prefs.edit {
        if (value == null) remove(key) else putString(key, value)
    }
}
