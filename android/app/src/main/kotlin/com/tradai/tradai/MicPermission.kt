package com.tradai.tradai

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import android.provider.Settings

/**
 * Tells a microphone that was refused from one that was refused for good, and leads to the phone's
 * settings, the only place where that can be changed.
 *
 * Android does not say which it is. It stops asking after the second refusal, and from then on
 * `shouldShowRequestPermissionRationale` is false, as it is before the first question and after a
 * question that was dismissed without an answer. So this class remembers that there was a refusal,
 * and notices an answer that came faster than anybody can read.
 */
class MicPermission(private val activity: Activity) {
    private val memory = activity.getSharedPreferences("permissions", Context.MODE_PRIVATE)
    private var askedAt = 0L

    /** Whether Android no longer asks, as far as the last question tells. */
    var refusedForGood = false
        private set

    /** Android is about to ask. */
    fun onAsk() {
        askedAt = SystemClock.elapsedRealtime()
    }

    /** The question was answered. */
    fun onAnswer(granted: Boolean) {
        val asksAgain =
            activity.shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)
        val nobodyRead = SystemClock.elapsedRealtime() - askedAt < FASTEST_ANSWER_MS
        refusedForGood =
            !granted && !asksAgain && (memory.getBoolean(REFUSED_KEY, false) || nobodyRead)
        if (granted) {
            memory.edit().remove(REFUSED_KEY).apply()
        } else if (asksAgain) {
            memory.edit().putBoolean(REFUSED_KEY, true).apply()
        }
    }

    /** Opens this app's page in the phone's settings; false when there is none. */
    fun openSettings(): Boolean =
        try {
            activity.startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null),
                ),
            )
            true
        } catch (e: ActivityNotFoundException) {
            false
        }

    private companion object {
        const val REFUSED_KEY = "microphone_refused"
        const val FASTEST_ANSWER_MS = 400L
    }
}
