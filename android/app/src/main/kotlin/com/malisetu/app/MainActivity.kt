package com.malisetu.app

import android.app.PictureInPictureParams
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val pipChannelName = "com.malisetu.app/pip"
    private val audioChannelName = "com.malisetu.app/audio"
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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, audioChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAudioDevices" -> {
                        result.success(getConnectedAudioDevices())
                    }
                    "setAudioRoute" -> {
                        val route = call.argument<String>("route") ?: "speaker"
                        result.success(applyAudioRoute(route))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun getConnectedAudioDevices(): Map<String, Any> {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        var hasBluetooth = false
        var bluetoothName = ""
        var hasWiredHeadset = false

        val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        for (device in devices) {
            when (device.type) {
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                AudioDeviceInfo.TYPE_BLE_HEADSET,
                AudioDeviceInfo.TYPE_BLE_SPEAKER -> {
                    hasBluetooth = true
                    if (bluetoothName.isEmpty()) {
                        bluetoothName = device.productName?.toString()?.trim() ?: ""
                    }
                }
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                AudioDeviceInfo.TYPE_USB_HEADSET -> {
                    hasWiredHeadset = true
                }
            }
        }
        return mapOf(
            "hasBluetooth" to hasBluetooth,
            "bluetoothName" to bluetoothName,
            "hasWiredHeadset" to hasWiredHeadset,
        )
    }

    @Suppress("DEPRECATION")
    private fun applyAudioRoute(route: String): Boolean {
        return try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val targetTypes = when (route) {
                    "bluetooth" -> listOf(
                        AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                        AudioDeviceInfo.TYPE_BLE_HEADSET,
                        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                    )
                    "earpiece" -> listOf(
                        AudioDeviceInfo.TYPE_WIRED_HEADSET,
                        AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                        AudioDeviceInfo.TYPE_USB_HEADSET,
                        AudioDeviceInfo.TYPE_BUILTIN_EARPIECE,
                    )
                    else -> listOf(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER)
                }
                val match = audioManager.availableCommunicationDevices
                    .firstOrNull { it.type in targetTypes }
                if (match != null) {
                    audioManager.setCommunicationDevice(match)
                } else if (route == "speaker") {
                    audioManager.clearCommunicationDevice()
                    audioManager.isSpeakerphoneOn = true
                } else {
                    audioManager.clearCommunicationDevice()
                    audioManager.isSpeakerphoneOn = false
                }
            } else {
                when (route) {
                    "bluetooth" -> {
                        audioManager.isSpeakerphoneOn = false
                        audioManager.startBluetoothSco()
                        audioManager.isBluetoothScoOn = true
                    }
                    "earpiece" -> {
                        if (audioManager.isBluetoothScoOn) {
                            audioManager.stopBluetoothSco()
                            audioManager.isBluetoothScoOn = false
                        }
                        audioManager.isSpeakerphoneOn = false
                    }
                    else -> {
                        if (audioManager.isBluetoothScoOn) {
                            audioManager.stopBluetoothSco()
                            audioManager.isBluetoothScoOn = false
                        }
                        audioManager.isSpeakerphoneOn = true
                    }
                }
            }
            true
        } catch (_: Exception) {
            false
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
