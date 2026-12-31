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

    private val tunnelLock = Any()
    @Volatile private var startGeneration: Long = 0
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
                    synchronized(tunnelLock) {
                        tunnelState = "failed"
                        tunnelError = "Missing Xray configuration"
                    }
                    stopSelf()
                    return START_NOT_STICKY
                }
                createNotificationChannel()
                startForeground(42, buildNotification())

                val generation: Long
                synchronized(tunnelLock) {
                    if (tunnelState == "starting") {
                        updateNotification("Connection startup already in progress")
                        return START_NOT_STICKY
                    }
                    if (tunnelState == "connected") stopTunnelLocked()
                    startGeneration += 1
                    generation = startGeneration
                    tunnelState = "starting"
                    tunnelError = null
                }
                Thread({ startTunnel(config, generation) }, "zvc-xray-start").start()
                return START_NOT_STICKY
            }
            else -> return START_NOT_STICKY
        }
    }

    private fun startTunnel(config: String, generation: Long) {
        var pendingInterface: ParcelFileDescriptor? = null
        var pendingController: CoreController? = null
        try {
            Seq.setContext(applicationContext)
            Libv2ray.initCoreEnv(filesDir.absolutePath, packageName)
            val builder = Builder()
                .setSession("ZERYNX VPN")
                .setMtu(1420)
                .addAddress("10.111.0.1", 30)
                .addRoute("0.0.0.0", 0)
                .addDnsServer("1.1.1.1")
                .addDnsServer("2606:4700:4700::1111")
                .addDnsServer("2606:4700:4700::1001")
                .addAddress("fd00:7a76:63::1", 126)
                .addRoute("::", 0)
                .addDisallowedApplication(packageName)

            val establishedInterface = builder.establish()
                ?: throw IllegalStateException("Android refused to establish the VPN interface")
            pendingInterface = establishedInterface

            ensureCurrentGeneration(generation)
            val startedController = Libv2ray.newCoreController(callback)
            pendingController = startedController
            startedController.startLoop(config, establishedInterface.fd)
            if (!startedController.isRunning) {
                throw IllegalStateException("Xray core did not enter the running state")
            }

            synchronized(tunnelLock) {
                if (generation != startGeneration) {
                    throw IllegalStateException("VPN startup was cancelled")
                }
                vpnInterface = establishedInterface
                controller = startedController
                pendingInterface = null
                pendingController = null
                tunnelState = "connected"
                tunnelError = null
            }
            updateNotification("Connected • Xray TUN active")
        } catch (error: Throwable) {
            try { pendingController?.stopLoop() } catch (_: Throwable) {}
            try { pendingInterface?.close() } catch (_: Throwable) {}
            val shouldStop = synchronized(tunnelLock) {
                if (generation != startGeneration) {
                    false
                } else {
                    tunnelError = error.message ?: error.javaClass.simpleName
                    tunnelState = "failed"
                    true
                }
            }
            if (shouldStop) {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
    }

    private fun ensureCurrentGeneration(generation: Long) {
        synchronized(tunnelLock) {
            if (generation != startGeneration) {
                throw IllegalStateException("VPN startup was cancelled")
            }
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
        synchronized(tunnelLock) {
            stopTunnelLocked()
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    private fun stopTunnelLocked() {
        // Invalidate any in-flight start before closing the active TUN/core.
        startGeneration += 1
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
        tunnelError = null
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
