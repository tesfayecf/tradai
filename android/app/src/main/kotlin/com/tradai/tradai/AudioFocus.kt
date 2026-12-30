package com.tradai.tradai

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Asks Android for the phone's sound while a conversation is on, and tells the Dart side when
 * something else takes it: a call, an alarm, the voice of a navigation app, music.
 *
 * The request is transient, so that music which was playing goes on afterwards, and exclusive, which
 * Android documents for speech recognition: no notification sounds in the middle of a sentence.
 *
 * All functions must be called from the main thread; events arrive on it.
 */
class AudioFocus(context: Context) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var focusRequest: AudioFocusRequest? = null

    /** Receives [HELD], [PAUSED] and [LOST] as they happen. */
    var sink: EventChannel.EventSink? = null

    private val listener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_GAIN -> sink?.success(HELD)
            // Speech is not made quieter, it waits: nobody follows two voices at once, and the
            // microphone would hear the other one.
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK,
            -> sink?.success(PAUSED)
            AudioManager.AUDIOFOCUS_LOSS -> sink?.success(LOST)
        }
    }

    /**
     * Asks for the sound. Returns [HELD], [PAUSED] when it is somebody else's for now (a call) and
     * [HELD] follows as an event, or [LOST] when it is refused.
     */
    @Suppress("DEPRECATION")
    fun request(): String {
        val answer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = focusRequest ?: buildRequest().also { focusRequest = it }
            audio.requestAudioFocus(request)
        } else {
            audio.requestAudioFocus(
                listener,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE,
            )
        }
        return when (answer) {
            AudioManager.AUDIOFOCUS_REQUEST_GRANTED -> HELD
            // The value of AUDIOFOCUS_REQUEST_DELAYED, which only a request of API 26 can give.
            REQUEST_DELAYED -> PAUSED
            // Android refuses apps that are neither on screen nor in a foreground service, and
            // before API 26 everybody during a call. Only the call is a reason not to go on.
            else -> if (audio.mode == AudioManager.MODE_NORMAL) HELD else LOST
        }
    }

    /** Gives the sound back, so that what was interrupted goes on; safe when not held. */
    @Suppress("DEPRECATION")
    fun abandon() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audio.abandonAudioFocusRequest(it) }
        } else {
            audio.abandonAudioFocus(listener)
        }
    }

    private fun buildRequest(): AudioFocusRequest =
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
            // Those of the clips TradaiAudio plays.
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            .setAcceptsDelayedFocusGain(true)
            .setWillPauseWhenDucked(true)
            .setOnAudioFocusChangeListener(listener, mainHandler)
            .build()

    private companion object {
        const val HELD = "held"
        const val PAUSED = "paused"
        const val LOST = "lost"
        const val REQUEST_DELAYED = 2
    }
}
