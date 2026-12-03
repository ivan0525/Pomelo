package com.pomelo.pomelo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.IpPrefix
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.service.quicksettings.TileService
import android.util.Log
import java.net.InetAddress
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.Executors

data class NativeVpnState(
    val status: String = "disconnected",
    val startedAtMs: Long = 0L,
    val controllerAddress: String? = null,
    val controllerSecret: String? = null,
    val errorMessage: String? = null
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "status" to status,
        "startedAtMs" to startedAtMs,
        "controllerAddress" to controllerAddress,
        "controllerSecret" to controllerSecret,
        "errorMessage" to errorMessage
    )
}

object VpnStateHolder {
    @Volatile
    var current: NativeVpnState = NativeVpnState()
        private set

    private val listeners = CopyOnWriteArraySet<(NativeVpnState) -> Unit>()

    fun update(state: NativeVpnState) {
        current = state
        listeners.forEach { it(state) }
    }

    fun addListener(listener: (NativeVpnState) -> Unit) {
        listeners.add(listener)
    }

    fun removeListener(listener: (NativeVpnState) -> Unit) {
        listeners.remove(listener)
    }
}

class PomeloVpnService : VpnService() {
    companion object {
        const val ACTION_START = "com.pomelo.pomelo.action.START_VPN"
        const val ACTION_START_LAST = "com.pomelo.pomelo.action.START_LAST_VPN"
        const val ACTION_STOP = "com.pomelo.pomelo.action.STOP_VPN"

        const val EXTRA_CONFIG_PATH = "configPath"
        const val EXTRA_HOME_DIR = "homeDir"
        const val EXTRA_CONTROLLER_ADDRESS = "controllerAddress"
        const val EXTRA_CONTROLLER_SECRET = "controllerSecret"
        const val EXTRA_TUN_ENABLED = "tunEnabled"
        const val EXTRA_BYPASS_LAN = "bypassLan"
        const val EXTRA_IPV6_ENABLED = "ipv6Enabled"
        const val EXTRA_PER_APP_MODE = "perAppMode"
        const val EXTRA_PER_APP_PACKAGES = "perAppPackages"
        const val EXTRA_MIXED_PORT = "mixedPort"

        private const val TAG = "PomeloVpnService"
        private const val PREFS_NAME = "pomelo_vpn_last_config"
        private const val CHANNEL_ID = "pomelo_vpn_channel"
        private const val NOTIFICATION_ID = 1001

        fun hasSavedRuntimeConfig(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
            val savedConfig = prefs.getString(EXTRA_CONFIG_PATH, null)
            return !savedConfig.isNullOrEmpty() && java.io.File(savedConfig).exists()
        }

        fun tryStartLastConfigFromBackground(context: Context): Boolean {
            if (VpnService.prepare(context) != null || !hasSavedRuntimeConfig(context)) {
                return false
            }
            return runCatching {
                val intent = Intent(context, PomeloVpnService::class.java).apply {
                    action = ACTION_START_LAST
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
                true
            }.getOrDefault(false)
        }
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val networkCallbackLock = Any()
    private var tunInterface: ParcelFileDescriptor? = null

    @Volatile
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    @Volatile
    private var lastUnderlyingNetwork: Network? = null

    @Volatile
    private var lastDnsSignature: String? = null

    private fun isZh(): Boolean =
        java.util.Locale.getDefault().language.equals("zh", ignoreCase = true)

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                executor.execute { stopTunnel() }
                return START_NOT_STICKY
            }
            ACTION_START -> {
                val configPath = intent.getStringExtra(EXTRA_CONFIG_PATH) ?: ""
                val homeDir = intent.getStringExtra(EXTRA_HOME_DIR) ?: filesDir.absolutePath
                val controllerAddress = intent.getStringExtra(EXTRA_CONTROLLER_ADDRESS) ?: "127.0.0.1:19090"
                val controllerSecret = intent.getStringExtra(EXTRA_CONTROLLER_SECRET) ?: ""
                val tunEnabled = intent.getBooleanExtra(EXTRA_TUN_ENABLED, true)
                val bypassLan = intent.getBooleanExtra(EXTRA_BYPASS_LAN, true)
                val ipv6Enabled = intent.getBooleanExtra(EXTRA_IPV6_ENABLED, false)
                val perAppMode = intent.getStringExtra(EXTRA_PER_APP_MODE) ?: "bypass"
                val perAppPackages = intent.getStringArrayListExtra(EXTRA_PER_APP_PACKAGES) ?: arrayListOf()
                val mixedPort = intent.getIntExtra(EXTRA_MIXED_PORT, 7890)

                saveLastConfig(
                    configPath = configPath,
                    homeDir = homeDir,
                    controllerAddress = controllerAddress,
                    controllerSecret = controllerSecret,
                    tunEnabled = tunEnabled,
                    bypassLan = bypassLan,
                    ipv6Enabled = ipv6Enabled,
                    perAppMode = perAppMode,
                    perAppPackages = perAppPackages,
                    mixedPort = mixedPort
                )

                startForegroundCompat(
                    if (isZh()) "Pomelo 正在连接..." else "Pomelo connecting..."
                )
                executor.execute {
                    startTunnel(
                        configPath = configPath,
                        homeDir = homeDir,
                        controllerAddress = controllerAddress,
                        controllerSecret = controllerSecret,
                        tunEnabled = tunEnabled,
                        bypassLan = bypassLan,
                        ipv6Enabled = ipv6Enabled,
                        perAppMode = perAppMode,
                        perAppPackages = perAppPackages,
                        mixedPort = mixedPort
                    )
                }
                return START_STICKY
            }
            ACTION_START_LAST -> {
                return startSavedConfigIfAvailable(isAutoRestore = false)
            }
            else -> {
                // Support Android Always-on VPN / system restart recovery using last saved runtime config
                return startSavedConfigIfAvailable(isAutoRestore = true)
            }
        }
    }

    private fun startSavedConfigIfAvailable(isAutoRestore: Boolean): Int {
        val prefs = getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
        val savedConfig = prefs.getString(EXTRA_CONFIG_PATH, null)
        if (!savedConfig.isNullOrEmpty() && java.io.File(savedConfig).exists()) {
            val homeDir = prefs.getString(EXTRA_HOME_DIR, filesDir.absolutePath) ?: filesDir.absolutePath
            val controllerAddress = prefs.getString(EXTRA_CONTROLLER_ADDRESS, "127.0.0.1:19090") ?: "127.0.0.1:19090"
            val controllerSecret = prefs.getString(EXTRA_CONTROLLER_SECRET, "") ?: ""
            val tunEnabled = prefs.getBoolean(EXTRA_TUN_ENABLED, true)
            val bypassLan = prefs.getBoolean(EXTRA_BYPASS_LAN, true)
            val ipv6Enabled = prefs.getBoolean(EXTRA_IPV6_ENABLED, false)
            val perAppMode = prefs.getString(EXTRA_PER_APP_MODE, "bypass") ?: "bypass"
            val perAppPackages = prefs.getStringSet(EXTRA_PER_APP_PACKAGES, emptySet())?.toList() ?: emptyList()
            val mixedPort = prefs.getInt(EXTRA_MIXED_PORT, 7890)

            val statusMsg = if (isAutoRestore) {
                if (isZh()) "Pomelo 自动恢复连接..." else "Pomelo reconnecting..."
            } else {
                if (isZh()) "Pomelo 正在连接..." else "Pomelo connecting..."
            }
            startForegroundCompat(statusMsg)
            executor.execute {
                startTunnel(
                    configPath = savedConfig,
                    homeDir = homeDir,
                    controllerAddress = controllerAddress,
                    controllerSecret = controllerSecret,
                    tunEnabled = tunEnabled,
                    bypassLan = bypassLan,
                    ipv6Enabled = ipv6Enabled,
                    perAppMode = perAppMode,
                    perAppPackages = perAppPackages,
                    mixedPort = mixedPort
                )
            }
            return START_STICKY
        }
        return START_NOT_STICKY
    }

    private fun saveLastConfig(
        configPath: String,
        homeDir: String,
        controllerAddress: String,
        controllerSecret: String,
        tunEnabled: Boolean,
        bypassLan: Boolean,
        ipv6Enabled: Boolean,
        perAppMode: String,
        perAppPackages: List<String>,
        mixedPort: Int
    ) {
        getSharedPreferences(PREFS_NAME, MODE_PRIVATE).edit()
            .putString(EXTRA_CONFIG_PATH, configPath)
            .putString(EXTRA_HOME_DIR, homeDir)
            .putString(EXTRA_CONTROLLER_ADDRESS, controllerAddress)
            .putString(EXTRA_CONTROLLER_SECRET, controllerSecret)
            .putBoolean(EXTRA_TUN_ENABLED, tunEnabled)
            .putBoolean(EXTRA_BYPASS_LAN, bypassLan)
            .putBoolean(EXTRA_IPV6_ENABLED, ipv6Enabled)
            .putString(EXTRA_PER_APP_MODE, perAppMode)
            .putStringSet(EXTRA_PER_APP_PACKAGES, perAppPackages.toSet())
            .putInt(EXTRA_MIXED_PORT, mixedPort)
            .apply()
    }

    private fun updateVpnState(state: NativeVpnState) {
        VpnStateHolder.update(state)
        runCatching { PomeloAppWidgetProvider.refreshAll(applicationContext) }
        runCatching {
            TileService.requestListeningState(
                applicationContext,
                ComponentName(applicationContext, PomeloTileService::class.java)
            )
        }
    }

    private fun startTunnel(
        configPath: String,
        homeDir: String,
        controllerAddress: String,
        controllerSecret: String,
        tunEnabled: Boolean,
        bypassLan: Boolean,
        ipv6Enabled: Boolean,
        perAppMode: String,
        perAppPackages: List<String>,
        mixedPort: Int
    ) {
        updateVpnState(
            NativeVpnState(
                status = "connecting",
                controllerAddress = controllerAddress,
                controllerSecret = controllerSecret
            )
        )

        var detachedTunFd = 0
        try {
            Log.i(TAG, "startTunnel: tunEnabled=$tunEnabled, bypassLan=$bypassLan, ipv6Enabled=$ipv6Enabled, perAppMode=$perAppMode, mixedPort=$mixedPort")
            var tunFd = 0
            if (tunEnabled) {
                val builder = Builder()
                    .setSession("Pomelo")
                    .setMtu(9000)
                    // 198.18.0.1/30 (DNS 198.18.0.2) matches mihomo parseTun() derived from fake-ip-range 198.18.0.1/16
                    .addAddress("198.18.0.1", 30)
                    .addDnsServer("198.18.0.2")
                    .addRoute("0.0.0.0", 0)

                if (ipv6Enabled) {
                    builder
                        .addAddress("fdfe:dcba:9876::1", 126)
                        .addDnsServer("fdfe:dcba:9876::2")
                        .addRoute("::", 0)
                }

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    builder.setMetered(false)
                }

                if (bypassLan && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    // Do NOT exclude 127.0.0.0/8 (VpnService.Builder rejects loopback) or fc00::/7 (overlaps fdfe:dcba:9876::1/126)
                    val lanCidrs = buildList {
                        add("10.0.0.0" to 8)
                        add("172.16.0.0" to 12)
                        add("192.168.0.0" to 16)
                        add("169.254.0.0" to 16)
                        if (ipv6Enabled) {
                            add("fe80::" to 10)
                        }
                    }
                    lanCidrs.forEach { (addr, prefix) ->
                        runCatching {
                            builder.excludeRoute(IpPrefix(InetAddress.getByName(addr), prefix))
                        }.onFailure {
                            Log.w(TAG, "excludeRoute skipped for $addr/$prefix: ${it.message}")
                        }
                    }
                }

                if (perAppMode == "proxyOnly" && perAppPackages.isNotEmpty()) {
                    perAppPackages.forEach { pkg ->
                        if (pkg != packageName) {
                            runCatching { builder.addAllowedApplication(pkg) }
                        }
                    }
                } else {
                    runCatching { builder.addDisallowedApplication(packageName) }
                    perAppPackages.forEach { pkg ->
                        runCatching { builder.addDisallowedApplication(pkg) }
                    }
                }

                tunInterface?.close()
                tunInterface = builder.establish()
                    ?: throw IllegalStateException(
                        if (isZh()) {
                            "系统未能建立 TUN 虚拟网卡，请确认已授予 VPN 权限"
                        } else {
                            "Failed to establish TUN interface; please grant VPN permission"
                        }
                    )
                // Hand fd ownership cleanly to mihomo sing-tun to avoid Android fdsan double-close
                tunFd = tunInterface!!.detachFd()
                detachedTunFd = tunFd
                tunInterface = null
                Log.i(TAG, "TUN interface established: fd=$tunFd")
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // HTTP-only proxy mode when TUN is disabled: route apps honoring Android system HTTP proxy
                val builder = Builder()
                    .setSession("Pomelo (HTTP Proxy)")
                    .addAddress("198.18.0.1", 30)
                    .setHttpProxy(android.net.ProxyInfo.buildDirectProxy("127.0.0.1", mixedPort))
                runCatching { builder.addDisallowedApplication(packageName) }
                tunInterface?.close()
                tunInterface = builder.establish()
                Log.i(TAG, "HTTP-proxy-only VPN interface established on 127.0.0.1:$mixedPort")
            }

            MihomoCoreBridge.registerSocketProtector { fd -> protect(fd) }
            MihomoCoreBridge.start(
                homeDir = homeDir,
                configPath = configPath,
                controllerAddr = controllerAddress,
                secret = controllerSecret,
                tunFd = tunFd
            )
            // Ownership of detached fd now belongs to mihomo sing-tun
            detachedTunFd = 0
            Log.i(TAG, "Mihomo core started successfully (tunEnabled=$tunEnabled, controller=$controllerAddress)")
            if (tunEnabled) {
                registerNetworkMonitor()
            }

            updateNotification(
                if (tunEnabled) {
                    if (isZh()) "Pomelo 已连接 · TUN 接管中" else "Pomelo Connected · TUN Active"
                } else {
                    if (isZh()) "Pomelo 已连接 · 系统 HTTP 代理" else "Pomelo Connected · HTTP Proxy"
                }
            )
            updateVpnState(
                NativeVpnState(
                    status = "connected",
                    startedAtMs = System.currentTimeMillis(),
                    controllerAddress = controllerAddress,
                    controllerSecret = controllerSecret
                )
            )
        } catch (t: Throwable) {
            val message = (t.cause?.message ?: t.message)
                ?: (if (isZh()) "启动 VPN 内核失败" else "Failed to start VPN core")
            Log.e(TAG, "startTunnel failed: $message", t)
            if (detachedTunFd > 0) {
                runCatching { ParcelFileDescriptor.adoptFd(detachedTunFd).close() }
                detachedTunFd = 0
            }
            cleanupResources()
            updateVpnState(
                NativeVpnState(
                    status = "error",
                    errorMessage = message
                )
            )
            stopSelf()
        }
    }

    private fun stopTunnel() {
        updateVpnState(VpnStateHolder.current.copy(status = "disconnecting"))
        cleanupResources()
        updateVpnState(NativeVpnState(status = "disconnected"))
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun registerNetworkMonitor() {
        unregisterNetworkMonitor()
        val cm = getSystemService(ConnectivityManager::class.java) ?: return

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                handleNetworkUpdate(cm, network, null)
            }

            override fun onLinkPropertiesChanged(network: Network, linkProperties: LinkProperties) {
                handleNetworkUpdate(cm, network, linkProperties)
            }

            override fun onLost(network: Network) {
                if (network == lastUnderlyingNetwork) {
                    lastUnderlyingNetwork = null
                    lastDnsSignature = null
                    runCatching {
                        executor.execute {
                            runCatching { setUnderlyingNetworks(null) }
                        }
                    }
                }
            }
        }

        synchronized(networkCallbackLock) {
            networkCallback = callback
        }
        runCatching {
            cm.registerDefaultNetworkCallback(callback)
            cm.activeNetwork?.let { active ->
                handleNetworkUpdate(cm, active, cm.getLinkProperties(active))
            }
        }.onFailure {
            Log.w(TAG, "registerDefaultNetworkCallback failed: ${it.message}")
        }
    }

    private fun handleNetworkUpdate(
        cm: ConnectivityManager,
        network: Network,
        linkProperties: LinkProperties?
    ) {
        val caps = runCatching { cm.getNetworkCapabilities(network) }.getOrNull()
        if (caps != null && !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)) {
            return
        }

        val props = linkProperties ?: runCatching { cm.getLinkProperties(network) }.getOrNull()
        val dnsList = props?.dnsServers
            ?.mapNotNull { it.hostAddress?.substringBefore('%')?.trim() }
            ?.filter { it.isNotEmpty() && it != "198.18.0.2" && it != "fdfe:dcba:9876::2" }
            ?: emptyList()
        val dnsSig = dnsList.joinToString(",")

        val previousNetwork = lastUnderlyingNetwork
        val networkChanged = previousNetwork != null && previousNetwork != network
        val dnsChanged = dnsSig != lastDnsSignature
        if (previousNetwork == network && !dnsChanged) {
            return
        }

        lastUnderlyingNetwork = network
        lastDnsSignature = dnsSig

        runCatching {
            executor.execute {
                runCatching { setUnderlyingNetworks(arrayOf(network)) }
                MihomoCoreBridge.notifyNetworkChanged(dnsList, resetConnections = networkChanged)
            }
        }
    }

    private fun unregisterNetworkMonitor() {
        val cb = synchronized(networkCallbackLock) {
            val current = networkCallback
            networkCallback = null
            current
        } ?: return
        lastUnderlyingNetwork = null
        lastDnsSignature = null
        val cm = getSystemService(ConnectivityManager::class.java)
        runCatching { cm?.unregisterNetworkCallback(cb) }
        runCatching { setUnderlyingNetworks(null) }
    }

    private fun cleanupResources() {
        unregisterNetworkMonitor()
        runCatching { MihomoCoreBridge.stop() }
        runCatching { MihomoCoreBridge.registerSocketProtector(null) }
        runCatching { tunInterface?.close() }
        tunInterface = null
    }

    override fun onRevoke() {
        executor.execute { stopTunnel() }
        super.onRevoke()
    }

    override fun onDestroy() {
        cleanupResources()
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun startForegroundCompat(contentText: String) {
        val notification = buildNotification(contentText)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun updateNotification(contentText: String) {
        val nm = getSystemService(NotificationManager::class.java)
        nm?.notify(NOTIFICATION_ID, buildNotification(contentText))
    }

    private fun buildNotification(contentText: String): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                if (isZh()) "Pomelo 代理服务" else "Pomelo VPN Service",
                NotificationManager.IMPORTANCE_LOW
            )
            nm?.createNotificationChannel(channel)
        }

        val launchIntent = Intent(this, MainActivity::class.java)
        val contentPending = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val stopIntent = Intent(this, PomeloVpnService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(
            this,
            1,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("Pomelo")
            .setContentText(contentText)
            .setSmallIcon(R.drawable.ic_stat_pomelo)
            .setOngoing(true)
            .setContentIntent(contentPending)
            .addAction(
                Notification.Action.Builder(
                    null,
                    if (isZh()) "断开" else "Disconnect",
                    stopPending
                ).build()
            )
            .build()
    }
}
