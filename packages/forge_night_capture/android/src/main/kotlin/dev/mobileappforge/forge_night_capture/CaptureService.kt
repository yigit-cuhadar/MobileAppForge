package dev.mobileappforge.forge_night_capture

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * A foreground service of type `microphone` that keeps the process, and so
 * the night's session ([NightCapture]), recording with the screen off and
 * the app in the background. It records nothing itself; its notification,
 * in a quiet channel the app names, opens the app. Android starts it only
 * while the app is visible, and runs it without a time limit.
 */
class CaptureService : Service() {
    /** The notification's words and small icon (a drawable's id), from the app. */
    internal class Notice(val channelName: String, val title: String, val text: String?, val icon: Int)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = notification(
            Notice(
                intent?.getStringExtra(CHANNEL) ?: "",
                intent?.getStringExtra(TITLE) ?: "",
                intent?.getStringExtra(TEXT),
                intent?.getIntExtra(ICON, 0) ?: 0,
            ),
        )
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (error: RuntimeException) {
            // A SecurityException, or ForegroundServiceStartNotAllowedException.
            NightCapture.refused("Not started: ${error.message}")
            stopSelf()
            return START_NOT_STICKY
        }
        if (!NightCapture.serviceStarted()) stopSelf()
        // Not restarted after the system kills it: the night died with the
        // process, and recovery ends its log at the next launch.
        return START_NOT_STICKY
    }

    private fun notification(notice: Notice): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, notice.channelName, NotificationManager.IMPORTANCE_LOW)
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
            .setSmallIcon(notice.icon)
            .setContentTitle(notice.title)
            .setContentText(notice.text)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    internal companion object {
        private const val CHANNEL = "channel"
        private const val TITLE = "title"
        private const val TEXT = "text"
        private const val ICON = "icon"
        private const val CHANNEL_ID = "forge_night_capture_night"
        private const val NOTIFICATION_ID = 7302

        /** Throws when Android refuses a foreground service to the app. */
        fun start(context: Context, notice: Notice) {
            val intent = Intent(context, CaptureService::class.java)
                .putExtra(CHANNEL, notice.channelName)
                .putExtra(TITLE, notice.title)
                .putExtra(TEXT, notice.text)
                .putExtra(ICON, notice.icon)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, CaptureService::class.java))
        }
    }
}
