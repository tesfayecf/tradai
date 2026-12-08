package com.tradai.tradai

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.EventChannel
import java.net.Inet4Address
import java.net.InetAddress

/**
 * The network side of linking two phones: announcing this phone and finding the others with
 * DNS-SD ([NsdManager], mDNS on the local network), the Wi-Fi gateway (the phone whose hotspot
 * this one joined), and keeping Wi-Fi awake and reachable while linked. The connection itself is
 * a TCP socket opened by the Dart side; nothing goes through a server.
 *
 * All public functions must be called from the main thread; events are sent on it.
 */
class LocalLink(private val context: Context) {
    private val nsd = context.getSystemService(NsdManager::class.java)
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val mainHandler = Handler(Looper.getMainLooper())

    /** Receives found and lost services while browsing. */
    var sink: EventChannel.EventSink? = null

    private var registration: NsdManager.RegistrationListener? = null
    private var discovery: NsdManager.DiscoveryListener? = null
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()
    private var resolving = false
    private var wifiLock: WifiManager.WifiLock? = null
    private var active = false
    private var boundTo: Network? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    /** Announces this phone as [name] on [port], with the TXT [attributes]. */
    fun advertise(name: String, port: Int, attributes: Map<String, String>) {
        stopAdvertising()
        val info = NsdServiceInfo().apply {
            serviceName = name
            serviceType = SERVICE_TYPE
            setPort(port)
            attributes.forEach { (key, value) -> setAttribute(key, value) }
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {}

            override fun onRegistrationFailed(info: NsdServiceInfo, errorCode: Int) {
                Log.w(TAG, "Announcing failed ($errorCode)")
            }

            override fun onServiceUnregistered(info: NsdServiceInfo) {}

            override fun onUnregistrationFailed(info: NsdServiceInfo, errorCode: Int) {}
        }
        registration = listener
        nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    /** Stops announcing; safe when not announcing. */
    fun stopAdvertising() {
        val listener = registration ?: return
        registration = null
        try {
            nsd.unregisterService(listener)
        } catch (e: IllegalArgumentException) {
            // Its registration failed, so there is nothing to withdraw.
        }
    }

    /** Looks for other phones; found services are resolved one at a time and sent to [sink]. */
    fun startBrowsing() {
        if (discovery != null) return
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) {}

            override fun onServiceFound(info: NsdServiceInfo) {
                mainHandler.post { enqueueResolve(info) }
            }

            override fun onServiceLost(info: NsdServiceInfo) {
                mainHandler.post {
                    sink?.success(mapOf("event" to "lost", "key" to info.serviceName))
                }
            }

            override fun onDiscoveryStopped(serviceType: String) {}

            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                mainHandler.post {
                    if (discovery === this) discovery = null
                    sink?.error("DISCOVERY_FAILED", "Looking for phones failed ($errorCode)", null)
                }
            }

            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}
        }
        discovery = listener
        nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    /** Stops looking; safe when not looking. */
    fun stopBrowsing() {
        val listener = discovery ?: return
        discovery = null
        resolveQueue.clear()
        try {
            nsd.stopServiceDiscovery(listener)
        } catch (e: IllegalArgumentException) {
            // Discovery never started.
        }
    }

    private fun enqueueResolve(info: NsdServiceInfo) {
        if (discovery == null) return
        resolveQueue.removeAll { it.serviceName == info.serviceName }
        resolveQueue.addLast(info)
        resolveNext()
    }

    /** Before Android 14 only one resolution may run at a time, so they are queued. */
    @Suppress("DEPRECATION")
    private fun resolveNext() {
        if (resolving || discovery == null) return
        val next = resolveQueue.removeFirstOrNull() ?: return
        resolving = true
        nsd.resolveService(
            next,
            object : NsdManager.ResolveListener {
                override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {
                    mainHandler.post {
                        resolving = false
                        resolveNext()
                    }
                }

                override fun onServiceResolved(info: NsdServiceInfo) {
                    mainHandler.post {
                        resolving = false
                        report(info)
                        resolveNext()
                    }
                }
            },
        )
    }

    private fun report(info: NsdServiceInfo) {
        if (discovery == null) return
        val host = addressOf(info) ?: return
        val attributes = info.attributes.mapValues { (_, value) ->
            value?.toString(Charsets.UTF_8) ?: ""
        }
        sink?.success(
            mapOf(
                "event" to "found",
                "key" to info.serviceName,
                "host" to host,
                "port" to info.port,
                "attributes" to attributes,
            ),
        )
    }

    /** IPv4 first: a link-local IPv6 address needs a scope the socket may not carry. */
    @Suppress("DEPRECATION")
    private fun addressOf(info: NsdServiceInfo): String? {
        val addresses: List<InetAddress> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            info.hostAddresses
        } else {
            listOfNotNull(info.host)
        }
        return (addresses.firstOrNull { it is Inet4Address } ?: addresses.firstOrNull())?.hostAddress
    }

    /** The IPv4 gateway of the Wi-Fi network, or null without Wi-Fi. */
    fun gateway(): String? {
        val wifi = wifiNetwork() ?: return null
        val routes = connectivity.getLinkProperties(wifi)?.routes ?: return null
        return routes.firstOrNull { it.isDefaultRoute && it.gateway is Inet4Address }
            ?.gateway?.hostAddress
    }

    @Suppress("DEPRECATION")
    private fun wifiNetwork(): Network? = connectivity.allNetworks.firstOrNull {
        connectivity.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
    }

    /**
     * While [active]: Wi-Fi does not doze between packets (a low-latency lock), and when the Wi-Fi
     * network has no internet and another network (mobile data) is the default, the app's sockets
     * go through the Wi-Fi network, where the other phone is. Downloads also go through it then.
     * The binding follows the networks as they come and go: a process bound to a Wi-Fi network
     * that is gone would have no network at all.
     */
    @Suppress("DEPRECATION")
    fun setActive(active: Boolean) {
        if (active == this.active) {
            if (active) followWifi()
            return
        }
        this.active = active
        if (active) {
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY
            } else {
                WifiManager.WIFI_MODE_FULL_HIGH_PERF
            }
            val wifiManager = context.getSystemService(WifiManager::class.java)
            wifiLock = wifiManager.createWifiLock(mode, "tradai:link").apply {
                setReferenceCounted(false)
                acquire()
            }
            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    mainHandler.post { followWifi() }
                }

                override fun onLost(network: Network) {
                    mainHandler.post { followWifi() }
                }

                override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) {
                    mainHandler.post { followWifi() }
                }
            }
            networkCallback = callback
            // Every network with internet access, validated or not: Wi-Fi and mobile data.
            connectivity.registerNetworkCallback(NetworkRequest.Builder().build(), callback)
            followWifi()
        } else {
            wifiLock?.release()
            wifiLock = null
            networkCallback?.let {
                try {
                    connectivity.unregisterNetworkCallback(it)
                } catch (e: IllegalArgumentException) {
                    // Not registered.
                }
            }
            networkCallback = null
            if (boundTo != null) {
                connectivity.bindProcessToNetwork(null)
                boundTo = null
            }
        }
    }

    /** Binds the app to Wi-Fi when another network is the default, and unbinds otherwise. */
    private fun followWifi() {
        if (!active) return
        val wifi = wifiNetwork()
        val target = if (wifi != null && connectivity.activeNetwork != wifi) wifi else null
        if (target == boundTo) return
        boundTo = if (connectivity.bindProcessToNetwork(target)) target else null
    }

    /** Stops everything; call when the activity goes away. */
    fun release() {
        stopAdvertising()
        stopBrowsing()
        setActive(false)
        sink = null
    }

    private companion object {
        const val TAG = "LocalLink"
        const val SERVICE_TYPE = "_tradai._tcp"
    }
}
