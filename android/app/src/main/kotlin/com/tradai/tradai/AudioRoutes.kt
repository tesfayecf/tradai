package com.tradai.tradai

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Tells the Dart side whether headphones are connected, now and whenever that changes: with
 * headphones the phone may listen while it speaks, because the microphone does not hear the
 * translation.
 *
 * When playback is about to move to the loudspeaker (headphones unplugged or disconnected,
 * `ACTION_AUDIO_BECOMING_NOISY`), the clip that plays in full-duplex mode is stopped at once, as
 * Android's audio guidelines ask, so a private translation is not suddenly played aloud.
 */
class AudioRoutes(private val context: Context) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var lastHeadphones: Boolean? = null
    private var lastName: String? = null

    private val callback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) = report()

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) = report()
    }

    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action != AudioManager.ACTION_AUDIO_BECOMING_NOISY) return
            // Dart hears first that the headphones are gone, so it drops the clips still queued
            // before it learns that the one playing was stopped.
            send(headphones = false, name = "")
            TradaiAudio.onBecomingNoisy()
        }
    }

    /** Starts reporting to [events]; the current state is reported at once. */
    fun start(events: EventChannel.EventSink) {
        stop()
        sink = events
        // The callback reports the devices already connected right away.
        audio.registerAudioDeviceCallback(callback, mainHandler)
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(noisy, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(noisy, filter)
        }
        report()
    }

    /** Stops reporting; safe when not started. */
    fun stop() {
        if (sink == null) return
        sink = null
        lastHeadphones = null
        lastName = null
        audio.unregisterAudioDeviceCallback(callback)
        try {
            context.unregisterReceiver(noisy)
        } catch (e: IllegalArgumentException) {
            // Not registered.
        }
    }

    private fun report() {
        val headphones = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            .filter { it.type in HEADPHONE_TYPES }
        send(
            headphones = headphones.isNotEmpty(),
            name = headphones.firstOrNull()?.productName?.toString() ?: "",
        )
    }

    private fun send(headphones: Boolean, name: String) {
        if (headphones == lastHeadphones && name == lastName) return
        lastHeadphones = headphones
        lastName = name
        sink?.success(mapOf("headphones" to headphones, "name" to name))
    }

    private companion object {
        /** Outputs that only the wearer hears. */
        val HEADPHONE_TYPES = setOf(
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_HEARING_AID,
            AudioDeviceInfo.TYPE_BLE_HEADSET,
        )
    }
}
