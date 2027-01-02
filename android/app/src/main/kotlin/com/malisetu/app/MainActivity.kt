package com.malisetu.app

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val pipChannelName = "com.malisetu.app/pip"
    private var pipChannel: MethodChannel? = null
    private var isPipEnabled = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pipChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, pipChannelName)
        pipChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setPipEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    isPipEnabled = enabled
                    updateAutoPipParams()
                    result.success(true)
                }
                "enterPip" -> {
                    result.success(tryEnterPip())
                }
                "isPipSupported" -> {
                    result.success(isSystemPipSupported())
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isSystemPipSupported(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
    }

    private fun buildPipParams(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(3, 4))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(isPipEnabled)
        }
        return builder.build()
    }

    private fun updateAutoPipParams() {
        if (!isSystemPipSupported()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            buildPipParams()?.let { params ->
                try {
                    setPictureInPictureParams(params)
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun tryEnterPip(): Boolean {
        if (!isSystemPipSupported() || isInPictureInPictureMode) return false
        val params = buildPipParams() ?: return false
        return try {
            enterPictureInPictureMode(params)
        } catch (_: Exception) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // For Android 8.0 - 11 (API 26-30); Android 12+ uses setAutoEnterEnabled
        if (isPipEnabled &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S
        ) {
            tryEnterPip()
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("onPipChanged", isInPictureInPictureMode)
    }
}
