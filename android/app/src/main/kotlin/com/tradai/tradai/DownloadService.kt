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
import android.os.PowerManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Foreground service of type `dataSync`: while language packs download it keeps the process and its
 * connection alive when the app is in the background, and shows how far the download is (decision
 * 0049). The download itself runs in Dart; without this service it pauses in the background and goes
 * on when the app is opened again.
 *
 * It is started with [Context.startService] while the app is visible and puts itself in the
 * foreground. `startForegroundService` would crash the app when a download ends before the service
 * has got that far.
 */
class DownloadService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val current = state
        if (current == null) {
            // The download ended before the service came up.
            stopSelf()
            return START_NOT_STICKY
        }
        val notification = progressNotification(this, current)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: IllegalStateException) {
            // ForegroundServiceStartNotAllowedException (Android 12 and later): the app left the
            // screen meanwhile, or its six hours of Android 15 are used up.
            stopSelf()
            return START_NOT_STICKY
        }
        service = this
        keepAwake(current.active)
        return START_NOT_STICKY
    }

    /** Android 15 and later: after six hours in the background the service must stop at once. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelf()
    }

    override fun onDestroy() {
        if (service === this) service = null
        keepAwake(false)
        super.onDestroy()
    }

    /** The processor stays awake while bytes arrive, not while the download waits for a connection. */
    private fun keepAwake(on: Boolean) {
        val lock = wakeLock
        if (on && lock == null) {
            wakeLock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "tradai:download")
                .apply {
                    setReferenceCounted(false)
                    acquire(MAX_AWAKE_MS)
                }
        } else if (!on && lock != null) {
            if (lock.isHeld) lock.release()
            wakeLock = null
        }
    }

    private class State(val title: String, val text: String, val percent: Int, val active: Boolean)

    companion object {
        private const val CHANNEL_ID = "downloads"
        private const val NOTIFICATION_ID = 2
        private const val DONE_NOTIFICATION_ID = 3
        private const val MAX_AWAKE_MS = 6 * 60 * 60 * 1000L

        /** What the running download shows, or null when none runs. Main thread only, as all here. */
        private var state: State? = null
        private var service: DownloadService? = null

        /** Handles the methods of the channel that belong to downloads; false for any other. */
        fun onMethodCall(context: Context, call: MethodCall, result: MethodChannel.Result): Boolean {
            when (call.method) {
                "showDownload" -> result.success(
                    show(
                        context,
                        State(
                            title = call.argument<String>("title") ?: "",
                            text = call.argument<String>("text") ?: "",
                            percent = call.argument<Int>("percent") ?: 0,
                            active = call.argument<Boolean>("active") ?: true,
                        ),
                    ),
                )
                "endDownload" -> {
                    end(context, call.argument<String>("title"), call.argument<String>("text"))
                    result.success(null)
                }
                else -> return false
            }
            return true
        }

        /** Starts the service or updates what it shows; false when the system does not allow it. */
        private fun show(context: Context, next: State): Boolean {
            state = next
            manager(context).cancel(DONE_NOTIFICATION_ID)
            createChannel(context, next.title)
            val running = service
            if (running != null) {
                manager(context).notify(NOTIFICATION_ID, progressNotification(context, next))
                running.keepAwake(next.active)
                return true
            }
            return try {
                context.startService(Intent(context, DownloadService::class.java)) != null
            } catch (e: IllegalStateException) {
                // The app is in the background: the download goes on when it is opened again.
                false
            }
        }

        /**
         * Stops the service. With a [title] and a [text] a last notification stays, for a person who
         * left the app meanwhile.
         */
        fun end(context: Context, title: String? = null, text: String? = null) {
            val wasShown = service != null
            state = null
            context.stopService(Intent(context, DownloadService::class.java))
            if (!wasShown || title == null || text == null) return
            manager(context).notify(
                DONE_NOTIFICATION_ID,
                builder(context)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setStyle(Notification.BigTextStyle().bigText(text))
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
                    .setAutoCancel(true)
                    .build(),
            )
        }

        private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)

        private fun progressNotification(context: Context, state: State): Notification =
            builder(context)
                .setContentTitle(state.title)
                .setContentText(state.text)
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setProgress(100, state.percent, false)
                .setOnlyAlertOnce(true)
                .setOngoing(true)
                .build()

        /** The channel is named in the person's language, which may have changed. */
        private fun createChannel(context: Context, name: String) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            manager(context).createNotificationChannel(
                NotificationChannel(CHANNEL_ID, name, NotificationManager.IMPORTANCE_LOW),
            )
        }

        private fun builder(context: Context): Notification.Builder {
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
            }
            return builder.setContentIntent(
                PendingIntent.getActivity(
                    context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        }
    }
}
