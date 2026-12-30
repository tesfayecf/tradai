package com.tradai.tradai

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AudioEffect
import android.media.audiofx.NoiseSuppressor
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.EventChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread
import kotlin.math.max
import kotlin.math.min

/**
 * Owns microphone capture and speaker playback for the whole process.
 *
 * Capture produces 100 ms frames of 16 kHz mono float PCM for the Dart side. Playback renders one
 * clip of float PCM at a time. The two are half-duplex: capture frames are dropped while a clip
 * plays and for [POST_PLAYBACK_MUTE_MS] afterwards, so the app never hears its own voice. With
 * headphones in a linked conversation the microphone cannot hear the translation, so
 * [fullDuplex] keeps the frames coming while a clip plays.
 *
 * All public functions must be called from the main thread, and [Playback] callbacks run on it.
 */
object TradaiAudio {
    private const val TAG = "TradaiAudio"
    private const val CAPTURE_SAMPLE_RATE = 16_000
    private const val FRAME_SAMPLES = 1_600
    private const val MIN_RECORD_BUFFER_BYTES = 3_200 * 4
    private const val POST_PLAYBACK_MUTE_MS = 300L
    private const val HEAD_POLL_MS = 20L
    private const val HEAD_TIMEOUT_SLACK_MS = 2_000L
    private const val BYTES_PER_FLOAT = 4
    private const val SILENT_RECORDER_MS = 3_000L
    private const val STOP_TIMEOUT_MS = 1_000L

    private val mainHandler = Handler(Looper.getMainLooper())

    /** Receives capture frames; frames are dropped while it is null. */
    @Volatile
    var sink: EventChannel.EventSink? = null

    private var capture: Capture? = null
    private var playback: Playback? = null

    /** True from the moment a clip is accepted until it has finished or been stopped. */
    @Volatile
    private var playing = false

    /** [SystemClock.elapsedRealtime] before which capture frames are still dropped. */
    @Volatile
    private var mutedUntil = 0L

    /** Whether the microphone is on. */
    val capturing: Boolean
        get() = capture != null

    /** Keep capturing while a clip plays: only set while the translation goes to headphones. */
    @Volatile
    var fullDuplex = false

    /**
     * Starts capturing from the microphone; does nothing when already capturing.
     *
     * @throws IllegalStateException when the recorder cannot be initialised or started.
     */
    fun startCapture() {
        if (capture != null) return
        capture = Capture().also { it.start() }
    }

    /** Stops capturing and releases the recorder and its audio effects; safe when not capturing. */
    fun stopCapture() {
        capture?.stop()
        capture = null
    }

    /**
     * Plays [pcm] (float32 little-endian, mono) at [sampleRate], stopping any clip already playing.
     *
     * [onFinished] receives true when the clip played to the end and false when it was stopped by
     * [stopPlayback], by another call to [play], or failed.
     */
    fun play(pcm: ByteArray, sampleRate: Int, onFinished: (Boolean) -> Unit) {
        stopPlayback()
        val samples = FloatArray(pcm.size / BYTES_PER_FLOAT)
        ByteBuffer.wrap(pcm).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().get(samples)
        playing = true
        playback = Playback(samples, sampleRate, onFinished).also { it.start() }
    }

    /** Stops the clip that is playing, if any; its callback receives false. */
    fun stopPlayback() {
        playback?.cancel()
    }

    /**
     * Playback is about to move to the loudspeaker (headphones gone). A clip meant for headphones
     * stops at once instead of being played aloud.
     */
    fun onBecomingNoisy() {
        if (fullDuplex) stopPlayback()
    }

    /** Stops capture and playback; call when the host activity is destroyed. */
    fun release() {
        sink = null
        stopCapture()
        stopPlayback()
    }

    private fun onPlaybackFinished(finished: Playback) {
        if (playback !== finished) return
        playback = null
        playing = false
        mutedUntil = SystemClock.elapsedRealtime() + POST_PLAYBACK_MUTE_MS
    }

    private fun isMuted(): Boolean =
        !fullDuplex && (playing || SystemClock.elapsedRealtime() < mutedUntil)

    /** One microphone session: the recorder, its effects, and the thread reading frames from it. */
    private class Capture {
        private val recorder: AudioRecord
        private val effects: List<AudioEffect>

        @Volatile
        private var running = true
        private var reader: Thread? = null

        /** [SystemClock.uptimeMillis] of the last audio the recorder gave. */
        @Volatile
        private var heardAt = 0L

        /**
         * A recorder whose device failed can leave the reader waiting for ever. The Dart side starts
         * the capture again when it is told.
         */
        private val watch = object : Runnable {
            override fun run() {
                if (!running) return
                if (SystemClock.uptimeMillis() - heardAt > SILENT_RECORDER_MS) {
                    fail("The microphone gives no sound")
                } else {
                    mainHandler.postDelayed(this, SILENT_RECORDER_MS)
                }
            }
        }

        init {
            val minBuffer = AudioRecord.getMinBufferSize(
                CAPTURE_SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            check(minBuffer > 0) { "Unsupported capture configuration ($minBuffer)" }
            recorder = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                CAPTURE_SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                max(minBuffer * 2, MIN_RECORD_BUFFER_BYTES),
            )
            if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                recorder.release()
                throw IllegalStateException("AudioRecord failed to initialise")
            }
            effects = attachEffects(recorder.audioSessionId)
        }

        fun start() {
            try {
                recorder.startRecording()
                check(recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                    "AudioRecord did not start"
                }
            } catch (e: IllegalStateException) {
                releaseResources()
                throw e
            }
            heardAt = SystemClock.uptimeMillis()
            reader = thread(name = "tradai-capture", isDaemon = true) { readLoop() }
            mainHandler.postDelayed(watch, SILENT_RECORDER_MS)
        }

        fun stop() {
            running = false
            mainHandler.removeCallbacks(watch)
            stopRecorder()
            // Stopping ends the read that is in progress; this waits for the thread, but not for
            // ever, as it is the main thread that waits.
            reader?.join(STOP_TIMEOUT_MS)
            releaseResources()
        }

        private fun stopRecorder() {
            try {
                recorder.stop()
            } catch (e: IllegalStateException) {
                Log.w(TAG, "The recorder was not running", e)
            }
        }

        private fun releaseResources() {
            effects.forEach { it.release() }
            recorder.release()
        }

        /** Tells the Dart side that this capture is dead; must run on the main thread. */
        private fun fail(message: String) {
            if (running && capture === this) sink?.error("CAPTURE_FAILED", message, null)
        }

        private fun attachEffects(sessionId: Int): List<AudioEffect> {
            val attached = mutableListOf<AudioEffect>()
            try {
                if (AcousticEchoCanceler.isAvailable()) {
                    AcousticEchoCanceler.create(sessionId)?.let {
                        it.enabled = true
                        attached += it
                    }
                }
                if (NoiseSuppressor.isAvailable()) {
                    NoiseSuppressor.create(sessionId)?.let {
                        it.enabled = true
                        attached += it
                    }
                }
            } catch (e: RuntimeException) {
                Log.w(TAG, "Audio effects unavailable", e)
            }
            return attached
        }

        private fun readLoop() {
            val shorts = ShortArray(FRAME_SAMPLES)
            while (running) {
                var filled = 0
                while (running && filled < FRAME_SAMPLES) {
                    val count = recorder.read(shorts, filled, FRAME_SAMPLES - filled)
                    if (!running) return
                    if (count < 0) {
                        Log.e(TAG, "AudioRecord.read failed ($count)")
                        mainHandler.post { fail("The microphone stopped ($count)") }
                        return
                    }
                    if (count > 0) heardAt = SystemClock.uptimeMillis()
                    filled += count
                }
                if (filled < FRAME_SAMPLES || isMuted() || sink == null) continue
                val frame = ByteBuffer.allocate(FRAME_SAMPLES * BYTES_PER_FLOAT)
                    .order(ByteOrder.LITTLE_ENDIAN)
                for (s in shorts) frame.putFloat(s / 32768f)
                mainHandler.post { sink?.success(frame.array()) }
            }
        }
    }

    /** One clip rendered through an [AudioTrack] on its own thread. */
    private class Playback(
        private val samples: FloatArray,
        private val sampleRate: Int,
        private val onFinished: (Boolean) -> Unit,
    ) {
        private val lock = Any()
        private var track: AudioTrack? = null
        private var released = false

        @Volatile
        private var cancelled = false

        fun start() {
            thread(name = "tradai-playback", isDaemon = true) {
                val completed = try {
                    render()
                } catch (e: RuntimeException) {
                    Log.e(TAG, "Playback failed", e)
                    false
                } finally {
                    release()
                }
                mainHandler.post {
                    onPlaybackFinished(this)
                    onFinished(completed && !cancelled)
                }
            }
        }

        /** Silences the track immediately; the playback thread then ends and reports false. */
        fun cancel() {
            synchronized(lock) {
                cancelled = true
                if (!released) {
                    track?.pause()
                    track?.flush()
                }
            }
        }

        /** Writes the clip and waits for the head position to reach its end. */
        private fun render(): Boolean {
            if (samples.isEmpty()) return true
            val audioTrack = createTrack()
            synchronized(lock) {
                if (cancelled) {
                    audioTrack.release()
                    return false
                }
                track = audioTrack
            }
            audioTrack.play()
            var offset = 0
            val chunk = max(sampleRate / 5, 1)
            while (offset < samples.size && !cancelled) {
                val written = audioTrack.write(
                    samples, offset, min(chunk, samples.size - offset), AudioTrack.WRITE_BLOCKING,
                )
                if (written < 0) error("AudioTrack.write failed ($written)")
                offset += written
            }
            // The head position only advances while data is still queued, so it is the one way to
            // know the speaker has really finished. The timeout keeps a stalled device from hanging.
            val durationMs = samples.size * 1000L / sampleRate
            val deadline = SystemClock.elapsedRealtime() + durationMs + HEAD_TIMEOUT_SLACK_MS
            while (!cancelled &&
                audioTrack.playbackHeadPosition < samples.size &&
                SystemClock.elapsedRealtime() < deadline
            ) {
                Thread.sleep(HEAD_POLL_MS)
            }
            return !cancelled
        }

        private fun createTrack(): AudioTrack {
            val minBuffer = AudioTrack.getMinBufferSize(
                sampleRate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_FLOAT,
            )
            check(minBuffer > 0) { "Unsupported playback configuration ($minBuffer)" }
            return AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                        .setSampleRate(sampleRate)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setBufferSizeInBytes(minBuffer * 2)
                .build()
        }

        private fun release() {
            synchronized(lock) {
                released = true
                track?.let {
                    try {
                        it.stop()
                    } catch (_: IllegalStateException) {
                        // Never started; releasing is all that is left to do.
                    }
                    it.release()
                }
            }
        }
    }
}
