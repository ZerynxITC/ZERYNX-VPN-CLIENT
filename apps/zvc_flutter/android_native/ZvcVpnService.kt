package com.zerynx.zvc

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import go.Seq
import libv2ray.CoreCallbackHandler
import libv2ray.CoreController
import libv2ray.Libv2ray

class ZvcVpnService : VpnService() {
    companion object {
        const val ACTION_CONNECT = "com.zerynx.zvc.action.CONNECT"
        const val ACTION_DISCONNECT = "com.zerynx.zvc.action.DISCONNECT"
        const val EXTRA_CONFIG = "config"
        @Volatile var tunnelState: String = "disconnected"
        @Volatile var tunnelError: String? = null
    }

    private var vpnInterface: ParcelFileDescriptor? = null
    private var controller: CoreController? = null
    private val callback = object : CoreCallbackHandler {
        override fun startup(): Long = 0
        override fun shutdown(): Long = 0
        override fun onEmitStatus(code: Long, message: String?): Long = 0
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_DISCONNECT -> {
                stopTunnel()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_CONNECT -> {
                val config = intent.getStringExtra(EXTRA_CONFIG)
                if (config.isNullOrBlank()) {
                    tunnelState = "failed"
                    tunnelError = "Missing Xray configuration"
                    stopSelf()
                    return START_NOT_STICKY
                }
                createNotificationChannel()
                startForeground(42, buildNotification())
                if (tunnelState == "starting") {
                    tunnelError = "A VPN startup is already in progress"
                    updateNotification("Connection startup already in progress")
                    return START_NOT_STICKY
                }
                if (tunnelState == "connected") stopTunnel()
                tunnelState = "starting"
                Thread({ startTunnel(config) }, "zvc-xray-start").start()
                return START_NOT_STICKY
            }
            else -> return START_NOT_STICKY
        }
    }

    private fun startTunnel(config: String) {
        tunnelState = "starting"
        tunnelError = null
        try {
            Seq.setContext(applicationContext)
            Libv2ray.initCoreEnv(filesDir.absolutePath, BuildConfig.APPLICATION_ID)
            val builder = Builder()
                .setSession("ZERYNX VPN")
                .setMtu(1420)
                .addAddress("10.111.0.1", 30)
                .addRoute("0.0.0.0", 0)
                .addDnsServer("1.1.1.1")
                .addAddress("fd00:7a76:63::1", 126)
                .addRoute("::", 0)
                .addDisallowedApplication(packageName)
            vpnInterface = builder.establish()
                ?: throw IllegalStateException("Android refused to establish the VPN interface")
            val core = Libv2ray.newCoreController(callback)
            controller = core
            core.startLoop(config, vpnInterface!!.fd)
            if (!core.isRunning) {
                throw IllegalStateException("Xray core did not enter the running state")
            }
            tunnelState = "connected"
            updateNotification("Connected • Xray TUN active")
        } catch (error: Throwable) {
            val failure = error.message ?: error.javaClass.simpleName
            stopTunnel()
            tunnelError = failure
            tunnelState = "failed"
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    private fun updateNotification(message: String) {
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(42, buildNotification(message))
    }

    private fun buildNotification(message: String = "Connecting…"): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, "zvc_vpn")
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle("ZERYNX VPN")
            .setContentText(message)
            .setSmallIcon(android.R.drawable.stat_sys_warning)
            .setOngoing(true)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "zvc_vpn",
                "VPN connection",
                NotificationManager.IMPORTANCE_LOW
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun stopTunnel() {
        tunnelState = "stopping"
        try {
            controller?.stopLoop()
        } catch (_: Throwable) {
        }
        controller = null
        try {
            vpnInterface?.close()
        } catch (_: Throwable) {
        }
        vpnInterface = null
        tunnelState = "disconnected"
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    override fun onRevoke() {
        stopTunnel()
        stopSelf()
        super.onRevoke()
    }

    override fun onDestroy() {
        if (tunnelState == "connected" || tunnelState == "starting" || tunnelState == "stopping") {
            stopTunnel()
        }
        super.onDestroy()
    }
}
