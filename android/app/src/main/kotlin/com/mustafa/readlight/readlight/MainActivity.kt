package com.mustafa.readlight.readlight

import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.graphics.ImageFormat
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.mustafa.readlight/sensors"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapabilities" -> result.success(readSensorCapabilities())
                    "keepScreenOn" -> {
                        val enabled = call.arguments as? Boolean ?: false
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun readSensorCapabilities(): Map<String, Any> {
        var frontDepth = false
        val formats = mutableSetOf<String>()
        try {
            val manager = getSystemService(CAMERA_SERVICE) as CameraManager
            for (id in manager.cameraIdList) {
                val characteristics = manager.getCameraCharacteristics(id)
                if (characteristics.get(CameraCharacteristics.LENS_FACING) !=
                    CameraCharacteristics.LENS_FACING_FRONT) continue

                val capabilities = characteristics.get(
                    CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES
                ) ?: continue
                val hasDepthCapability = capabilities.contains(
                    CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_DEPTH_OUTPUT
                )
                val map = characteristics.get(
                    CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP
                )
                val outputFormats = map?.outputFormats?.toSet() ?: emptySet()
                if (hasDepthCapability && outputFormats.contains(ImageFormat.DEPTH16)) {
                    frontDepth = true
                    formats.add("DEPTH16")
                }
                if (hasDepthCapability &&
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                    outputFormats.contains(ImageFormat.DEPTH_POINT_CLOUD)) {
                    frontDepth = true
                    formats.add("DEPTH_POINT_CLOUD")
                }
            }
        } catch (_: Exception) {
            // Capability probing must never prevent the reader from opening.
        }
        return mapOf(
            "platform" to "android",
            "trueDepthFaceTracking" to false,
            "frontDepthOutput" to frontDepth,
            "depthFormats" to formats.toList(),
            "rgbCameraFallback" to true,
            "note" to if (frontDepth) {
                "Front depth stream advertised by Camera2; stream capture is not yet connected."
            } else {
                "No front-facing Camera2 depth output advertised by this device."
            }
        )
    }
}
