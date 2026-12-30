package com.tradai.tradai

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
 * Foreground service of type `microphone`. It owns no audio itself; running it keeps the process
 * alive and allowed to record while the app is in the background.
 *
 * Use [start] and [stop]. Android ends an app that stops such a service between asking for it and
 * its first notification, which two quick taps on the microphone can do, so a stop that comes that
 * early waits until the service has started.
 */
class CaptureService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = buildNotification()
        starting = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            // Before API 30 the type declared in the manifest applies.
            startForeground(NOTIFICATION_ID, notification)
        }
        running = wanted
        if (!wanted) stopSelf()
        return START_NOT_STICKY
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Capture", NotificationManager.IMPORTANCE_LOW),
            )
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        }
        val openApp = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        return builder
            .setContentTitle("Tradai is listening")
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentIntent(openApp)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val CHANNEL_ID = "capture"
        private const val NOTIFICATION_ID = 1

        // Main thread only.
        private var wanted = false
        private var starting = false
        private var running = false

        /**
         * Starts the service unless it runs: one that runs may keep the microphone in the
         * background, where Android would not let it start again.
         */
        fun start(context: Context) {
            wanted = true
            if (running || starting) return
            starting = true
            val service = Intent(context, CaptureService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(service)
                } else {
                    context.startService(service)
                }
            } catch (e: RuntimeException) {
                starting = false
                wanted = false
                throw e
            }
        }

        /** Stops the service, once it has started if it still does. */
        fun stop(context: Context) {
            wanted = false
            if (starting) return
            running = false
            context.stopService(Intent(context, CaptureService::class.java))
        }
    }
}
