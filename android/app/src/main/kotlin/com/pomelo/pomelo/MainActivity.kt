package com.pomelo.pomelo

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.FileProvider
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.pomelo.pomelo/vpn"
        private const val EVENT_CHANNEL = "com.pomelo.pomelo/vpn_state"
        private const val REQ_VPN_PERMISSION = 4096
        private const val REQ_PICK_YAML = 4097
        private const val REQ_APP_UPDATE = 4098
        private const val REQ_NOTIFICATION_PERMISSION = 4099
        const val ACTION_SHORTCUT_TOGGLE_VPN = "com.pomelo.pomelo.shortcut.TOGGLE_VPN"
        private const val ACTION_SHORTCUT_SCAN_QR = "com.pomelo.pomelo.shortcut.SCAN_QR"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private lateinit var appUpdateManager: AppUpdateManager
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPickFileResult: MethodChannel.Result? = null
    private var pendingUpdateFlowResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var stateEventSink: EventChannel.EventSink? = null
    private var pendingDeepLink: String? = null
    private var pendingShortcutAction: String? = null

    private val installStateListener = InstallStateUpdatedListener { state ->
        if (state.installStatus() == InstallStatus.DOWNLOADED) {
            mainHandler.post {
                methodChannel?.invokeMethod("onUpdateDownloaded", null)
            }
        }
    }

    private val stateListener: (NativeVpnState) -> Unit = { state ->
        mainHandler.post {
            stateEventSink?.success(state.toMap())
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appUpdateManager = AppUpdateManagerFactory.create(this)
        appUpdateManager.registerListener(installStateListener)
        captureDeepLink(intent)
        captureShortcutAction(intent, dispatchIfReady = false)
    }

    override fun onResume() {
        super.onResume()
        if (::appUpdateManager.isInitialized) {
            appUpdateManager.appUpdateInfo.addOnSuccessListener { info ->
                if (info.installStatus() == InstallStatus.DOWNLOADED) {
                    mainHandler.post {
                        methodChannel?.invokeMethod("onUpdateDownloaded", null)
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        if (::appUpdateManager.isInitialized) {
            runCatching { appUpdateManager.unregisterListener(installStateListener) }
        }
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureDeepLink(intent)
        captureShortcutAction(intent, dispatchIfReady = true)
    }

    private fun captureDeepLink(intent: Intent?) {
        val data = intent?.dataString ?: return
        if (data.startsWith("clash://", ignoreCase = true) ||
            data.startsWith("mihomo://", ignoreCase = true)
        ) {
            pendingDeepLink = data
        }
    }

    private fun captureShortcutAction(intent: Intent?, dispatchIfReady: Boolean) {
        val shortcutAction = when (intent?.action) {
            ACTION_SHORTCUT_TOGGLE_VPN -> "toggle_vpn"
            ACTION_SHORTCUT_SCAN_QR -> "scan_qr"
            else -> return
        }
        val channel = methodChannel
        if (dispatchIfReady && channel != null) {
            pendingShortcutAction = null
            mainHandler.post {
                channel.invokeMethod("onShortcutAction", shortcutAction)
            }
        } else {
            pendingShortcutAction = shortcutAction
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
        channel.setMethodCallHandler { call, result -> handleMethodCall(call, result) }
        methodChannel = channel

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    stateEventSink = events
                    VpnStateHolder.addListener(stateListener)
                    events?.success(VpnStateHolder.current.toMap())
                }

                override fun onCancel(arguments: Any?) {
                    VpnStateHolder.removeListener(stateListener)
                    stateEventSink = null
                }
            })
    }

    @SuppressLint("BatteryLife")
    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "prepareVpn" -> {
                val intent = VpnService.prepare(this)
                if (intent == null) {
                    result.success(true)
                } else {
                    pendingPermissionResult?.success(false)
                    pendingPermissionResult = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQ_VPN_PERMISSION)
                }
            }
            "requestNotificationPermission" -> {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                    result.success(true)
                    return
                }
                if (checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
                ) {
                    result.success(true)
                    return
                }
                pendingNotificationPermissionResult?.success(false)
                pendingNotificationPermissionResult = result
                requestPermissions(
                    arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                    REQ_NOTIFICATION_PERMISSION
                )
            }
            "startVpn" -> {
                val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                val intent = Intent(this, PomeloVpnService::class.java).apply {
                    action = PomeloVpnService.ACTION_START
                    putExtra(PomeloVpnService.EXTRA_CONFIG_PATH, args["configPath"] as? String ?: "")
                    putExtra(PomeloVpnService.EXTRA_HOME_DIR, args["homeDir"] as? String ?: filesDir.absolutePath)
                    putExtra(
                        PomeloVpnService.EXTRA_CONTROLLER_ADDRESS,
                        args["controllerAddress"] as? String ?: "127.0.0.1:19090"
                    )
                    putExtra(
                        PomeloVpnService.EXTRA_CONTROLLER_SECRET,
                        args["controllerSecret"] as? String ?: ""
                    )
                    putExtra(PomeloVpnService.EXTRA_TUN_ENABLED, args["tunEnabled"] as? Boolean ?: true)
                    putExtra(PomeloVpnService.EXTRA_BYPASS_LAN, args["bypassLan"] as? Boolean ?: true)
                    putExtra(PomeloVpnService.EXTRA_IPV6_ENABLED, args["ipv6Enabled"] as? Boolean ?: false)
                    putExtra(PomeloVpnService.EXTRA_PER_APP_MODE, args["perAppMode"] as? String ?: "bypass")
                    putExtra(PomeloVpnService.EXTRA_MIXED_PORT, (args["mixedPort"] as? Number)?.toInt() ?: 7890)
                    val pkgs = (args["perAppPackages"] as? List<*>)
                        ?.mapNotNull { it as? String }
                        ?: emptyList()
                    putStringArrayListExtra(PomeloVpnService.EXTRA_PER_APP_PACKAGES, ArrayList(pkgs))
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(intent)
                } else {
                    startService(intent)
                }
                result.success(VpnStateHolder.current.toMap())
            }
            "stopVpn" -> {
                val intent = Intent(this, PomeloVpnService::class.java).apply {
                    action = PomeloVpnService.ACTION_STOP
                }
                startService(intent)
                result.success(null)
            }
            "getVpnState" -> {
                result.success(VpnStateHolder.current.toMap())
            }
            "validateConfig" -> {
                val configPath = call.argument<String>("configPath") ?: ""
                val homeDir = call.argument<String>("homeDir") ?: filesDir.absolutePath
                result.success(MihomoCoreBridge.validateConfig(homeDir, configPath))
            }
            "getInstalledApps" -> {
                val pm = packageManager
                val launcherIntent = Intent(Intent.ACTION_MAIN, null).apply {
                    addCategory(Intent.CATEGORY_LAUNCHER)
                }
                val resolveInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.queryIntentActivities(
                        launcherIntent,
                        PackageManager.ResolveInfoFlags.of(0L)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    pm.queryIntentActivities(launcherIntent, 0)
                }
                val seenPackages = linkedMapOf<String, Map<String, Any>>()
                for (resolveInfo in resolveInfos) {
                    val activityInfo = resolveInfo.activityInfo ?: continue
                    val pkg = activityInfo.packageName ?: continue
                    if (pkg == packageName || seenPackages.containsKey(pkg)) continue
                    val appInfo = activityInfo.applicationInfo
                    val label = (appInfo?.let { pm.getApplicationLabel(it).toString() }
                        ?: resolveInfo.loadLabel(pm).toString()).trim()
                    val displayName = if (label.isNotEmpty()) label else pkg
                    val isSystem = ((appInfo?.flags ?: 0) and ApplicationInfo.FLAG_SYSTEM) != 0
                    seenPackages[pkg] = mapOf(
                        "name" to displayName,
                        "packageName" to pkg,
                        "isSystemApp" to isSystem
                    )
                }
                val apps = seenPackages.values
                    .sortedBy { (it["name"] as String).lowercase() }
                result.success(apps)
            }
            "getSharedContainerDir" -> {
                result.success(filesDir.absolutePath)
            }
            "consumePendingDeepLink" -> {
                val link = pendingDeepLink
                pendingDeepLink = null
                result.success(link)
            }
            "consumePendingShortcutAction" -> {
                val action = pendingShortcutAction
                pendingShortcutAction = null
                result.success(action)
            }
            "pickLocalYamlFile" -> {
                pendingPickFileResult?.success(null)
                pendingPickFileResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf(
                            "application/x-yaml",
                            "text/yaml",
                            "text/plain",
                            "application/octet-stream"
                        )
                    )
                }
                @Suppress("DEPRECATION")
                startActivityForResult(intent, REQ_PICK_YAML)
            }
            "isIgnoringBatteryOptimizations" -> {
                val pm = getSystemService(PowerManager::class.java)
                val ignored = pm?.isIgnoringBatteryOptimizations(packageName) == true
                result.success(ignored)
            }
            "requestIgnoreBatteryOptimizations" -> {
                val pm = getSystemService(PowerManager::class.java)
                if (pm?.isIgnoringBatteryOptimizations(packageName) == true) {
                    result.success(true)
                } else {
                    try {
                        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                            data = Uri.parse("package:$packageName")
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Throwable) {
                        val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        runCatching { startActivity(fallback) }
                        result.success(false)
                    }
                }
            }
            "getAppVersion" -> {
                try {
                    @Suppress("DEPRECATION")
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        info.longVersionCode
                    } else {
                        @Suppress("DEPRECATION")
                        info.versionCode.toLong()
                    }
                    result.success(
                        mapOf(
                            "versionName" to (info.versionName ?: "1.0.0"),
                            "versionCode" to versionCode
                        )
                    )
                } catch (_: Throwable) {
                    result.success(mapOf("versionName" to "1.0.0", "versionCode" to 1L))
                }
            }
            "checkForAppUpdate" -> {
                if (!::appUpdateManager.isInitialized) {
                    result.success(mapOf("status" to "unavailable", "message" to "Not initialized"))
                    return
                }
                appUpdateManager.appUpdateInfo
                    .addOnSuccessListener { info ->
                        when {
                            info.installStatus() == InstallStatus.DOWNLOADED -> {
                                result.success(mapOf("status" to "downloaded"))
                            }
                            info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE -> {
                                result.success(
                                    mapOf(
                                        "status" to "available",
                                        "availableVersionCode" to info.availableVersionCode(),
                                        "flexibleAllowed" to info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE),
                                        "immediateAllowed" to info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)
                                    )
                                )
                            }
                            else -> {
                                result.success(mapOf("status" to "up_to_date"))
                            }
                        }
                    }
                    .addOnFailureListener { e ->
                        result.success(
                            mapOf(
                                "status" to "unavailable",
                                "message" to (e.message ?: "")
                            )
                        )
                    }
            }
            "startFlexibleUpdate" -> {
                if (!::appUpdateManager.isInitialized) {
                    result.success(false)
                    return
                }
                appUpdateManager.appUpdateInfo
                    .addOnSuccessListener { info ->
                        if (info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE &&
                            info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE)
                        ) {
                            try {
                                pendingUpdateFlowResult?.success(false)
                                pendingUpdateFlowResult = result
                                @Suppress("DEPRECATION")
                                appUpdateManager.startUpdateFlowForResult(
                                    info,
                                    this,
                                    AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build(),
                                    REQ_APP_UPDATE
                                )
                            } catch (_: Throwable) {
                                pendingUpdateFlowResult = null
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    .addOnFailureListener {
                        result.success(false)
                    }
            }
            "completeFlexibleUpdate" -> {
                if (::appUpdateManager.isInitialized) {
                    runCatching { appUpdateManager.completeUpdate() }
                }
                result.success(true)
            }
            "getDeviceAbi" -> {
                result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a")
            }
            "canRequestPackageInstalls" -> {
                val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    packageManager.canRequestPackageInstalls()
                } else {
                    true
                }
                result.success(allowed)
            }
            "installApk" -> {
                val rawPath = call.argument<String>("path")?.trim().orEmpty()
                if (rawPath.isEmpty()) {
                    result.success("error")
                    return
                }
                try {
                    val allowedDir = File(cacheDir, "pomelo-updates").canonicalFile
                    val apkFile = File(rawPath).canonicalFile
                    val allowedPrefix = allowedDir.path + File.separator
                    if (!apkFile.isFile ||
                        !apkFile.path.startsWith(allowedPrefix) ||
                        !apkFile.name.endsWith(".apk", ignoreCase = true)
                    ) {
                        result.success("error")
                        return
                    }

                    @Suppress("DEPRECATION")
                    val archiveInfo = packageManager.getPackageArchiveInfo(apkFile.absolutePath, 0)
                    if (archiveInfo != null && archiveInfo.packageName != packageName) {
                        result.success("error")
                        return
                    }

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        val settingsIntent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        runCatching { startActivity(settingsIntent) }
                        result.success("permission_required")
                        return
                    }

                    val apkUri = FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        apkFile
                    )
                    val installIntent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(apkUri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(installIntent)
                    result.success("launched")
                } catch (_: Throwable) {
                    result.success("error")
                }
            }
            "openExternalUrl" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                if (!url.startsWith("https://", ignoreCase = true) &&
                    !url.startsWith("http://", ignoreCase = true)
                ) {
                    result.success(false)
                    return
                }
                try {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                } catch (_: Throwable) {
                    result.success(false)
                }
            }
            else -> result.notImplemented()
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_NOTIFICATION_PERMISSION) {
            val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_APP_UPDATE) {
            pendingUpdateFlowResult?.success(resultCode == Activity.RESULT_OK)
            pendingUpdateFlowResult = null
            return
        }
        if (requestCode == REQ_VPN_PERMISSION) {
            pendingPermissionResult?.success(resultCode == Activity.RESULT_OK)
            pendingPermissionResult = null
            return
        }
        if (requestCode == REQ_PICK_YAML) {
            val callback = pendingPickFileResult
            pendingPickFileResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback?.success(null)
                return
            }
            val uri = data.data!!
            try {
                val isZh = java.util.Locale.getDefault().language.equals("zh", ignoreCase = true)
                val fileName = resolveDisplayName(uri) ?: (if (isZh) "本地订阅" else "Local Profile")
                val content = contentResolver.openInputStream(uri)
                    ?.bufferedReader(Charsets.UTF_8)
                    ?.use { it.readText() }
                    ?: ""
                callback?.success(mapOf("name" to fileName, "content" to content))
            } catch (t: Throwable) {
                val isZh = java.util.Locale.getDefault().language.equals("zh", ignoreCase = true)
                callback?.error(
                    "READ_YAML_FAILED",
                    t.message ?: (if (isZh) "读取文件失败" else "Failed to read file"),
                    null
                )
            }
        }
    }

    private fun resolveDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        return cursor.getString(idx)
                            ?.replace(Regex("\\.(ya?ml)$", RegexOption.IGNORE_CASE), "")
                    }
                }
            }
        return null
    }
}
