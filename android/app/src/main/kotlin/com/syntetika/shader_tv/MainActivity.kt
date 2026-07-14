package com.syntetika.shader_tv

import android.hardware.usb.UsbManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var midiPlugin: MidiPlugin
    private lateinit var audioEngine: AudioEngine

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        midiPlugin = MidiPlugin()
        flutterEngine.plugins.add(midiPlugin)

        audioEngine = AudioEngine(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.syntetika.shader_tv/audio")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        audioEngine.start()
                        result.success(true)
                    }
                    "stop" -> {
                        audioEngine.stop()
                        result.success(true)
                    }
                    "reset" -> {
                        audioEngine.stop()
                        audioEngine.start()
                        result.success(true)
                    }
                    "noteOn" -> {
                        val channel = call.argument<Int>("channel") ?: 0
                        val note = call.argument<Int>("note") ?: 0
                        val velocity = call.argument<Int>("velocity") ?: 0
                        audioEngine.noteOn(channel, note, velocity)
                        result.success(true)
                    }
                    "noteOff" -> {
                        val channel = call.argument<Int>("channel") ?: 0
                        val note = call.argument<Int>("note") ?: 0
                        audioEngine.noteOff(channel, note)
                        result.success(true)
                    }
                    "setProgram" -> {
                        val pg = call.argument<Int>("program") ?: 0
                        audioEngine.setProgram(pg)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        handleUsbIntent(intent)
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        handleUsbIntent(intent)
    }

    private fun handleUsbIntent(intent: android.content.Intent?) {
        if (intent == null) return
        val device = intent.getParcelableExtra<android.hardware.usb.UsbDevice>(UsbManager.EXTRA_DEVICE)
        if (device != null && ::midiPlugin.isInitialized) {
            midiPlugin.notifyDeviceAttached(device)
        }
    }

    override fun onDestroy() {
        audioEngine.stop()
        super.onDestroy()
    }
}
