package com.pomelo.pomelo

import java.lang.reflect.Proxy

/**
 * Reflection bridge to the gomobile-generated `com.pomelo.core.Core` class
 * packaged in `android/app/libs/mihomo-core.aar`.
 *
 * Allows the Android project to compile cleanly even before `build_android.sh`
 * produces the AAR, while seamlessly invoking the native mihomo core once present.
 */
object MihomoCoreBridge {
    private val CORE_CLASS_CANDIDATES = listOf(
        "com.pomelo.core.core.Core",
        "com.pomelo.core.Core"
    )
    private val PROTECTOR_INTERFACE_CANDIDATES = listOf(
        "com.pomelo.core.core.SocketProtector",
        "com.pomelo.core.SocketProtector"
    )

    private fun coreClassOrNull(): Class<*>? {
        for (name in CORE_CLASS_CANDIDATES) {
            try {
                return Class.forName(name)
            } catch (_: ClassNotFoundException) {
            }
        }
        return null
    }

    private fun protectorInterfaceOrNull(): Class<*>? {
        for (name in PROTECTOR_INTERFACE_CANDIDATES) {
            try {
                return Class.forName(name)
            } catch (_: ClassNotFoundException) {
            }
        }
        return null
    }

    val isAvailable: Boolean
        get() = coreClassOrNull() != null

    fun registerSocketProtector(protectFn: ((Int) -> Boolean)?) {
        val cls = coreClassOrNull() ?: return
        val iface = protectorInterfaceOrNull() ?: return
        val method = cls.getMethod("registerSocketProtector", iface)
        if (protectFn == null) {
            method.invoke(null, null)
            return
        }
        val proxy = Proxy.newProxyInstance(
            iface.classLoader,
            arrayOf(iface)
        ) { _, m, args ->
            if (m.name == "protect" && args != null && args.isNotEmpty()) {
                val fd = (args[0] as Number).toInt()
                protectFn(fd)
            } else {
                false
            }
        }
        method.invoke(null, proxy)
    }

    fun start(
        homeDir: String,
        configPath: String,
        controllerAddr: String,
        secret: String,
        tunFd: Int
    ) {
        val cls = coreClassOrNull()
            ?: throw IllegalStateException(
                if (java.util.Locale.getDefault().language.equals("zh", ignoreCase = true)) {
                    "代理内核加载失败，请重新安装应用"
                } else {
                    "Failed to load proxy core; please reinstall the app"
                }
            )
        val method = cls.getMethod(
            "start",
            String::class.java,
            String::class.java,
            String::class.java,
            String::class.java,
            Long::class.javaPrimitiveType
        )
        method.invoke(null, homeDir, configPath, controllerAddr, secret, tunFd.toLong())
    }

    fun stop() {
        val cls = coreClassOrNull() ?: return
        val method = cls.getMethod("stop")
        method.invoke(null)
    }

    fun validateConfig(homeDir: String, configPath: String): String? {
        val cls = coreClassOrNull() ?: return null
        val method = cls.getMethod(
            "validateConfig",
            String::class.java,
            String::class.java
        )
        val res = method.invoke(null, homeDir, configPath) as? String
        return if (res.isNullOrEmpty()) null else res
    }

    fun notifyNetworkChanged(dnsServers: List<String>, resetConnections: Boolean) {
        runCatching {
            val cls = coreClassOrNull() ?: return
            val method = cls.getMethod(
                "notifyNetworkChanged",
                String::class.java,
                Boolean::class.javaPrimitiveType
            )
            method.invoke(null, dnsServers.joinToString(","), resetConnections)
        }
    }
}
