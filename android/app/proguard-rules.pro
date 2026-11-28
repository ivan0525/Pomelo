# Keep gomobile-generated mihomo core classes invoked via reflection & JNI
-keep class com.pomelo.core.** { *; }
-keep class go.** { *; }
-dontwarn go.**
-dontwarn com.pomelo.core.**

# Keep Pomelo native VPN & Tile services
-keep class com.pomelo.pomelo.PomeloVpnService { *; }
-keep class com.pomelo.pomelo.PomeloTileService { *; }
-keep class com.pomelo.pomelo.PomeloAppWidgetProvider { *; }
-keep class com.pomelo.pomelo.MihomoCoreBridge { *; }
