package com.pomelo.pomelo

import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * Android Quick Settings Tile for one-tap Pomelo VPN toggling from the notification shade.
 */
class PomeloTileService : TileService() {
    private val stateListener: (NativeVpnState) -> Unit = { syncTile(it) }

    override fun onStartListening() {
        super.onStartListening()
        VpnStateHolder.addListener(stateListener)
        syncTile(VpnStateHolder.current)
    }

    override fun onStopListening() {
        VpnStateHolder.removeListener(stateListener)
        super.onStopListening()
    }

    override fun onClick() {
        super.onClick()
        val current = VpnStateHolder.current
        if (current.status == "connected" || current.status == "connecting") {
            val stopIntent = Intent(this, PomeloVpnService::class.java).apply {
                action = PomeloVpnService.ACTION_STOP
            }
            startService(stopIntent)
        } else {
            // Open MainActivity so Flutter prepares runtime config and VPN permission if needed.
            val launchIntent = Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val pending = android.app.PendingIntent.getActivity(
                    this,
                    2001,
                    launchIntent,
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
                )
                startActivityAndCollapse(pending)
            } else {
                @Suppress("DEPRECATION")
                startActivityAndCollapse(launchIntent)
            }
        }
    }

    private fun syncTile(state: NativeVpnState) {
        val tile = qsTile ?: return
        tile.label = "Pomelo"
        when (state.status) {
            "connected" -> {
                tile.state = Tile.STATE_ACTIVE
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    tile.subtitle = "已连接"
                }
            }
            "connecting" -> {
                tile.state = Tile.STATE_ACTIVE
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    tile.subtitle = "连接中..."
                }
            }
            else -> {
                tile.state = Tile.STATE_INACTIVE
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    tile.subtitle = "未连接"
                }
            }
        }
        tile.updateTile()
    }
}
