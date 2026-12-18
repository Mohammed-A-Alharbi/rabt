package io.github.rabt.rabt_mobile

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var camera: NativeCamera? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        // Camera capture and JPEG encoding stay native (see NativeCamera.kt).
        camera = NativeCamera(this, flutterEngine.renderer, messenger)
        MethodChannel(messenger, "rabt/wifi").setMethodCallHandler { call, result ->
            if (call.method == "lowLatency") {
                setLowLatency(call.arguments as? Boolean ?: false)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "rabt/system").setMethodCallHandler { call, result ->
            if (call.method == "usbTethering") {
                openUsbTethering()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    /**
     * Opens the page with the USB tethering switch. It has no public intent,
     * but the Settings activity below exists on Pixel and most brands; when
     * it doesn't, the general network settings open instead.
     */
    private fun openUsbTethering() {
        val tether = Intent().setComponent(
            ComponentName("com.android.settings", "com.android.settings.TetherSettings")
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(tether)
        } catch (_: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: Exception) {
            }
        }
    }

    /**
     * Keeps the Wi-Fi radio out of power-save while Rabt is in active use.
     * Without it the phone dozes between packets and anything the computer
     * sends waits for the next wake-up (measured: 60 ms average, up to
     * 180 ms). Android only honours the low-latency mode while the app is in
     * the foreground with the screen on, and Dart releases it as soon as no
     * feature needs it, so idle battery use is unchanged.
     */
    private fun setLowLatency(on: Boolean) {
        if (on) {
            if (wifiLock?.isHeld == true) return
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY
            } else {
                @Suppress("DEPRECATION")
                WifiManager.WIFI_MODE_FULL_HIGH_PERF
            }
            wifiLock = wm.createWifiLock(mode, "rabt:input").apply {
                setReferenceCounted(false)
                acquire()
            }
        } else {
            wifiLock?.let { if (it.isHeld) it.release() }
            wifiLock = null
        }
    }

    override fun onDestroy() {
        setLowLatency(false)
        camera?.dispose()
        camera = null
        super.onDestroy()
    }
}
