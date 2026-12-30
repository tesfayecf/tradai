package com.tradai.tradai

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Tells the Dart side when memory runs low, so that it frees the models it does not use before
 * Android ends the app.
 *
 * Android says so through `onTrimMemory`, but from 14 (API 34) to 17 (API 37) not while the app is
 * on screen: there this class looks for itself, every [LOOK_EVERY_MS] while the microphone is on.
 *
 * All functions must be called from the main thread.
 */
class MemoryWatch(context: Context) {
    private val activityManager = context.getSystemService(ActivityManager::class.java)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null

    private val look = object : Runnable {
        override fun run() {
            if (sink == null) return
            if (TradaiAudio.capturing) {
                val memory = ActivityManager.MemoryInfo()
                activityManager.getMemoryInfo(memory)
                if (memory.lowMemory) sink?.success(null)
            }
            mainHandler.postDelayed(this, LOOK_EVERY_MS)
        }
    }

    /** Starts telling [events]. */
    fun start(events: EventChannel.EventSink) {
        stop()
        sink = events
        if (Build.VERSION.SDK_INT in 34..37) mainHandler.postDelayed(look, LOOK_EVERY_MS)
    }

    /** Stops telling; safe when not started. */
    fun stop() {
        sink = null
        mainHandler.removeCallbacks(look)
    }

    /** Passes on what the activity heard from Android. */
    fun onTrimMemory(level: Int) {
        // UI_HIDDEN only says that the app left the screen, which is not a lack of memory: whoever
        // answers a message comes back to models that are still loaded.
        val low = level >= ComponentCallbacks2.TRIM_MEMORY_BACKGROUND ||
            level == ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL ||
            level == ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW
        if (low) sink?.success(null)
    }

    private companion object {
        const val LOOK_EVERY_MS = 15_000L
    }
}
