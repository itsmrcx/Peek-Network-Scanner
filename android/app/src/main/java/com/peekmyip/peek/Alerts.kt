package com.peekmyip.peek

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/** Local notifications for newcomers found by a finished Wi-Fi scan. No server or push service is involved. */
class AlertsManager(private val context: Context) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("peek_alerts", Context.MODE_PRIVATE)
    private var nextId = 1000

    var enabled by mutableStateOf(prefs.getBoolean("enabled", false))
        private set

    init {
        try {
            val channel = NotificationChannel(CHANNEL_ID, "New devices on your Wi-Fi", NotificationManager.IMPORTANCE_DEFAULT)
            channel.description = "A notification when a Wi-Fi scan finds a device Peek hasn't seen before."
            appContext.getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        } catch (_: Exception) {}
    }

    companion object {
        const val CHANNEL_ID = "peek_new_devices"
    }

    fun notificationsAllowed(): Boolean = NotificationManagerCompat.from(appContext).areNotificationsEnabled()

    fun permissionGranted(): Boolean =
        Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(appContext, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun setAlertsEnabled(value: Boolean) {
        enabled = value
        prefs.edit().putBoolean("enabled", value).apply()
    }

    /** Called after the UI has dealt with the Android 13+ notification permission prompt. */
    fun notifyNewDevices(names: List<String>) {
        if (!enabled || !permissionGranted() || !notificationsAllowed() || names.isEmpty()) return
        try {
            val open = PendingIntent.getActivity(appContext, 0, Intent(appContext, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val count = names.size
            val shown = names.take(4).joinToString(", ")
            val title = if (count == 1) "New device on your Wi-Fi" else "$count new devices on your Wi-Fi"
            val notification = NotificationCompat.Builder(appContext, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_peek)
                .setContentTitle(title)
                .setContentText(shown)
                .setStyle(NotificationCompat.BigTextStyle().bigText(shown + if (count > 4) " and ${count - 4} more" else ""))
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setAutoCancel(true)
                .setContentIntent(open)
                .build()
            NotificationManagerCompat.from(appContext).notify(nextId++, notification)
        } catch (_: SecurityException) {
            // Permission may have been revoked between the check and notify.
        } catch (_: Exception) {}
    }
}
