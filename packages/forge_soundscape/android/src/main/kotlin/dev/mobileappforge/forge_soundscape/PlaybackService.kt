package dev.mobileappforge.forge_soundscape

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * A foreground service of type `mediaPlayback` that keeps the app's
 * process, and so its sounds, going with the screen off. It plays
 * nothing itself; its notification, in a quiet channel the app names,
 * opens the app.
 */
class PlaybackService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = notification(
            channelName = intent?.getStringExtra(CHANNEL) ?: "Sounds",
            title = intent?.getStringExtra(TITLE) ?: "",
            text = intent?.getStringExtra(TEXT),
            icon = intent?.getIntExtra(ICON, 0) ?: 0,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        // Not restarted after the system kills it: the sounds died with it.
        return START_NOT_STICKY
    }

    private fun notification(channelName: String, title: String, text: String?, icon: Int): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                channelName,
                NotificationManager.IMPORTANCE_LOW,
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val open = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE)
        }
        return builder
            .setSmallIcon(icon)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    companion object {
        const val CHANNEL = "channel"
        const val TITLE = "title"
        const val TEXT = "text"
        const val ICON = "icon"
        private const val CHANNEL_ID = "forge_soundscape_playback"
        private const val NOTIFICATION_ID = 7301
    }
}
