package com.zerynx.zvc

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import go.Seq
import libv2ray.Libv2ray
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val channelName = "com.zerynx.zvc/vpn"
    private var pendingConfig: String? = null
    private var pendingResult: MethodChannel.Result? = null
    private val vpnRequestCode = 4107

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connect" -> {
                        val config = call.argument<String>("config")
                        if (config.isNullOrBlank()) {
                            result.error("INVALID_CONFIG", "Missing Xray configuration", null)
                        } else {
                            val prepare = VpnService.prepare(this)
                            if (prepare != null) {
                                pendingConfig = config
                                pendingResult = result
                                startActivityForResult(prepare, vpnRequestCode)
                            } else {
                                startVpn(config, result)
                            }
                        }
                    }
                    "disconnect" -> {
                        startService(Intent(this, ZvcVpnService::class.java).apply {
                            action = ZvcVpnService.ACTION_DISCONNECT
                        })
                        result.success(null)
                    }
                    "status" -> result.success(
                        mapOf(
                            "state" to ZvcVpnService.tunnelState,
                            "error" to ZvcVpnService.tunnelError
                        )
                    )
                    "testCandidate" -> {
                        val config = call.argument<String>("config")
                        if (config.isNullOrBlank()) {
                            result.error("INVALID_CONFIG", "Missing probe configuration", null)
                        } else {
                            Thread({
                                try {
                                    Seq.setContext(applicationContext)
                                    Libv2ray.initCoreEnv(filesDir.absolutePath, BuildConfig.APPLICATION_ID)
                                    val batch = UUID.randomUUID().toString()
                                    val latency = Libv2ray.measureOutboundDelayInBatch(
                                        batch,
                                        config,
                                        "https://www.gstatic.com/generate_204"
                                    )
                                    runOnUiThread {
                                        result.success(mapOf("latencyMs" to latency.toDouble()))
                                    }
                                } catch (error: Throwable) {
                                    runOnUiThread {
                                        result.success(mapOf("latencyMs" to -1.0, "error" to error.javaClass.simpleName))
                                    }
                                }
                            }, "zvc-xray-probe").start()
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Activity result is used for Android's VPN consent dialog")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != vpnRequestCode) return
        val reply = pendingResult
        pendingResult = null
        if (resultCode == Activity.RESULT_OK) {
            startVpn(pendingConfig ?: "", reply)
        } else {
            pendingConfig = null
            reply?.error("VPN_PERMISSION_DENIED", "Android VPN permission was not granted", null)
        }
    }

    private fun startVpn(config: String, result: MethodChannel.Result?) {
        if (config.isBlank()) {
            result?.error("INVALID_CONFIG", "Missing Xray configuration", null)
            return
        }
        val intent = Intent(this, ZvcVpnService::class.java).apply {
            action = ZvcVpnService.ACTION_CONNECT
            putExtra(ZvcVpnService.EXTRA_CONFIG, config)
        }
        try {
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            result?.success(null)
        } catch (error: Throwable) {
            result?.error("VPN_START_FAILED", error.message, null)
        } finally {
            pendingConfig = null
        }
    }
}
