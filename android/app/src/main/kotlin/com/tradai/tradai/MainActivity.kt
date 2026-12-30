package com.tradai.tradai

import android.Manifest
import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/**
 * Hosts the Flutter UI and exposes the platform services Dart needs: permissions, device
 * information, microphone capture, speaker playback, the screen-on flag, the import of language
 * packs from a folder the user picks, finding other phones on the local network ([LocalLink]) and
 * whether headphones are connected ([AudioRoutes]) and whether the network is metered.
 */
class MainActivity : FlutterActivity() {
    private var methodChannel: MethodChannel? = null
    private var micChannel: EventChannel? = null
    private var importChannel: EventChannel? = null
    private var linkChannel: EventChannel? = null
    private var routeChannel: EventChannel? = null
    private var link: LocalLink? = null
    private var routes: AudioRoutes? = null
    private var focusChannel: EventChannel? = null
    private var focus: AudioFocus? = null
    private var memoryChannel: EventChannel? = null
    private var memory: MemoryWatch? = null
    private val micPermission by lazy { MicPermission(this) }
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingImport: MethodChannel.Result? = null
    private var importSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        methodChannel = MethodChannel(messenger, "tradai/native").also {
            it.setMethodCallHandler(::onMethodCall)
        }
        micChannel = EventChannel(messenger, "tradai/mic").also {
            it.setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                        TradaiAudio.sink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        TradaiAudio.sink = null
                    }
                },
            )
        }
        val localLink = LocalLink(applicationContext).also { link = it }
        linkChannel = EventChannel(messenger, "tradai/link").also {
            it.setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                        localLink.sink = events
                        localLink.startBrowsing()
                    }

                    override fun onCancel(arguments: Any?) {
                        localLink.stopBrowsing()
                        localLink.sink = null
                    }
                },
            )
        }
        val audioRoutes = AudioRoutes(applicationContext).also { routes = it }
        routeChannel = EventChannel(messenger, "tradai/route").also {
            it.setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                        audioRoutes.start(events)
                    }

                    override fun onCancel(arguments: Any?) {
                        audioRoutes.stop()
                    }
                },
            )
        }
        val audioFocus = AudioFocus(applicationContext).also { focus = it }
        focusChannel = EventChannel(messenger, "tradai/focus").also {
            it.setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                        audioFocus.sink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        audioFocus.sink = null
                    }
                },
            )
        }
        val memoryWatch = MemoryWatch(applicationContext).also { memory = it }
        memoryChannel = EventChannel(messenger, "tradai/memory").also {
            it.setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                        memoryWatch.start(events)
                    }

                    override fun onCancel(arguments: Any?) {
                        memoryWatch.stop()
                    }
                },
            )
        }
        importChannel = EventChannel(messenger, "tradai/import").also {
            it.setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                        importSink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        importSink = null
                    }
                },
            )
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        methodChannel?.setMethodCallHandler(null)
        micChannel?.setStreamHandler(null)
        importChannel?.setStreamHandler(null)
        linkChannel?.setStreamHandler(null)
        routeChannel?.setStreamHandler(null)
        focusChannel?.setStreamHandler(null)
        memoryChannel?.setStreamHandler(null)
        link?.release()
        routes?.stop()
        focus?.abandon()
        memory?.stop()
        methodChannel = null
        micChannel = null
        importChannel = null
        linkChannel = null
        routeChannel = null
        link = null
        routes = null
        focusChannel = null
        focus = null
        memoryChannel = null
        memory = null
        importSink = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        TradaiAudio.release()
        TradaiAudio.fullDuplex = false
        link?.release()
        routes?.stop()
        focus?.abandon()
        memory?.stop()
        CaptureService.stop(this)
        // The download runs in the Flutter engine, which ends with this activity.
        DownloadService.end(this)
        pendingPermission?.success(false)
        pendingPermission = null
        // A copy that is still running finishes on its own; its reply is dropped.
        pendingImport = null
        super.onDestroy()
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        memory?.onTrimMemory(level)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != IMPORT_REQUEST_CODE) return
        val result = pendingImport ?: return
        val tree = data?.data
        if (resultCode != RESULT_OK || tree == null) {
            pendingImport = null
            result.success(null)
            return
        }
        copyPacks(tree, result)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST_CODE) return
        val micIndex = permissions.indexOf(Manifest.permission.RECORD_AUDIO)
        val granted = micIndex >= 0 && grantResults[micIndex] == PackageManager.PERMISSION_GRANTED
        micPermission.onAnswer(granted)
        pendingPermission?.success(granted)
        pendingPermission = null
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ensureMicPermission" -> ensureMicPermission(result)
            "deviceInfo" -> result.success(deviceInfo())
            "isUnmetered" -> result.success(isUnmetered())
            "freeBytes" -> result.success(freeBytes())
            "startCapture" -> startCapture(result)
            "stopCapture" -> {
                TradaiAudio.stopCapture()
                CaptureService.stop(this)
                result.success(null)
            }
            // The service stays, or the microphone could not go on from the background.
            "pauseCapture" -> {
                TradaiAudio.stopCapture()
                result.success(null)
            }
            "requestAudioFocus" -> result.success(focus?.request())
            "abandonAudioFocus" -> {
                focus?.abandon()
                result.success(null)
            }
            "microphoneRefusedForGood" -> result.success(micPermission.refusedForGood)
            "openAppSettings" -> result.success(micPermission.openSettings())
            "play" -> play(call, result)
            "stopPlayback" -> {
                TradaiAudio.stopPlayback()
                result.success(null)
            }
            "importPacks" -> importPacks(result)
            "setFullDuplex" -> {
                TradaiAudio.fullDuplex = call.argument<Boolean>("on") ?: false
                result.success(null)
            }
            "linkAdvertise" -> linkAdvertise(call, result)
            "linkStopAdvertising" -> {
                link?.stopAdvertising()
                result.success(null)
            }
            "linkGateway" -> result.success(link?.gateway())
            "linkSetActive" -> {
                link?.setActive(call.argument<Boolean>("on") ?: false)
                result.success(null)
            }
            "setKeepScreenOn" -> {
                val on = call.argument<Boolean>("on") ?: false
                if (on) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }
            else -> if (!DownloadService.onMethodCall(this, call, result)) result.notImplemented()
        }
    }

    private fun hasMicPermission(): Boolean =
        checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    /** Replies with whether the microphone is permitted, asking the user first when needed. */
    private fun ensureMicPermission(result: MethodChannel.Result) {
        if (hasMicPermission()) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.error("PERMISSION_REQUEST_PENDING", "A permission request is already open", null)
            return
        }
        pendingPermission = result
        val permissions = buildList {
            add(Manifest.permission.RECORD_AUDIO)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        micPermission.onAsk()
        requestPermissions(permissions.toTypedArray(), PERMISSION_REQUEST_CODE)
    }

    private fun deviceInfo(): Map<String, Any> {
        val memory = ActivityManager.MemoryInfo()
        getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        val packs = File(getExternalFilesDir(null) ?: filesDir, "packs").apply { mkdirs() }
        return mapOf(
            "totalRamBytes" to memory.totalMem,
            "packsDir" to packs.absolutePath,
            "supportDir" to filesDir.absolutePath,
            "cacheDir" to cacheDir.absolutePath,
            "sdkInt" to Build.VERSION.SDK_INT,
            "abi" to Build.SUPPORTED_ABIS[0],
            // The model, not the name the owner gave the phone: it is shown to the other phones
            // on the network.
            "deviceName" to Build.MODEL,
        )
    }

    /**
     * Whether the network the app's traffic uses is not metered, or null when that is not known.
     * While the link screen is open the process is bound to Wi-Fi ([LocalLink]); that network is
     * the one a download goes through, not the default one.
     */
    private fun isUnmetered(): Boolean? =
        try {
            val manager = getSystemService(ConnectivityManager::class.java)
            val network = manager?.boundNetworkForProcess ?: manager?.activeNetwork
            manager?.getNetworkCapabilities(network)
                ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
        } catch (e: RuntimeException) {
            null
        }

    /** Free bytes where the language packs are kept, or null when that is not known. */
    private fun freeBytes(): Long? =
        try {
            StatFs((getExternalFilesDir(null) ?: filesDir).path).availableBytes
        } catch (e: IllegalArgumentException) {
            null
        }

    private fun linkAdvertise(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name")
        val port = call.argument<Int>("port")
        val attributes = call.argument<Map<String, String>>("attributes")
        if (name == null || port == null || attributes == null) {
            result.error("BAD_ARGUMENTS", "linkAdvertise needs a name, a port and attributes", null)
            return
        }
        val localLink = link
        if (localLink == null) {
            result.error("LINK_UNAVAILABLE", "The local network link is not ready", null)
            return
        }
        localLink.advertise(name, port, attributes)
        result.success(null)
    }

    /** Lets the user pick a folder of packs and copies it; replies with null when cancelled. */
    @Suppress("DEPRECATION")
    private fun importPacks(result: MethodChannel.Result) {
        if (pendingImport != null) {
            result.error("IMPORT_PENDING", "An import is already running", null)
            return
        }
        pendingImport = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            startActivityForResult(intent, IMPORT_REQUEST_CODE)
        } catch (e: ActivityNotFoundException) {
            pendingImport = null
            result.error("IMPORT_NO_PICKER", "No folder picker is available on this device", null)
        }
    }

    /** Copies the packs in [tree] on a background thread and replies on the main thread. */
    private fun copyPacks(tree: Uri, result: MethodChannel.Result) {
        val packsDir = File(getExternalFilesDir(null) ?: filesDir, "packs").apply { mkdirs() }
        val resolver = contentResolver
        thread(name = "pack-import") {
            val outcome = runCatching {
                PackImporter(resolver, packsDir) { bytes, files ->
                    mainHandler.post { importSink?.success(mapOf("bytes" to bytes, "files" to files)) }
                }.import(tree)
            }
            mainHandler.post {
                if (pendingImport !== result) return@post
                pendingImport = null
                outcome.onSuccess {
                    result.success(mapOf("packs" to it.packs, "files" to it.files, "bytes" to it.bytes))
                }.onFailure {
                    result.error(PackImporter.errorCode(it), it.message ?: it.javaClass.simpleName, null)
                }
            }
        }
    }

    private fun startCapture(result: MethodChannel.Result) {
        if (!hasMicPermission()) {
            result.error("NO_PERMISSION", "Microphone permission is not granted", null)
            return
        }
        try {
            // The recorder first: a service that was asked for cannot be taken back at once.
            TradaiAudio.startCapture()
            CaptureService.start(this)
            result.success(null)
        } catch (e: RuntimeException) {
            TradaiAudio.stopCapture()
            CaptureService.stop(this)
            result.error("CAPTURE_FAILED", e.message, null)
        }
    }

    private fun play(call: MethodCall, result: MethodChannel.Result) {
        val samples = call.argument<ByteArray>("samples")
        val sampleRate = call.argument<Int>("sampleRate")
        if (samples == null || sampleRate == null || sampleRate <= 0) {
            result.error("BAD_ARGUMENTS", "play needs samples and a positive sampleRate", null)
            return
        }
        TradaiAudio.play(samples, sampleRate) { completed -> result.success(completed) }
    }

    private companion object {
        const val PERMISSION_REQUEST_CODE = 1
        const val IMPORT_REQUEST_CODE = 2
    }
}
