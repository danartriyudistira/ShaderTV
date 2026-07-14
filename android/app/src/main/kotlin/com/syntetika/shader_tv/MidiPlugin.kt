package com.syntetika.shader_tv

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.*
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer

class MidiPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var usbManager: UsbManager? = null
    private var usbDevice: UsbDevice? = null
    private var usbConnection: UsbDeviceConnection? = null
    private var usbInterface: UsbInterface? = null
    private var inEndpoint: UsbEndpoint? = null
    private var outEndpoint: UsbEndpoint? = null
    private var readThread: Thread? = null
    private var running = false
    private val handler = Handler(Looper.getMainLooper())
    private var permissionIntent: PendingIntent? = null
    private var pendingDevice: UsbDevice? = null
    private var pendingConnectId: Int? = null
    private var pendingResult: MethodChannel.Result? = null

    private val ACTION_USB_PERMISSION = "com.syntetika.shader_tv.USB_PERMISSION"

    private val usbReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            if (ACTION_USB_PERMISSION == intent.action) {
                val device = intent.getParcelableExtra<UsbDevice>(UsbManager.EXTRA_DEVICE)
                if (intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false) && device != null) {
                    doConnectDevice(device, pendingResult)
                } else {
                    pendingResult?.error("PERMISSION_DENIED", "USB permission denied", null)
                }
                pendingDevice = null
                pendingConnectId = null
            } else if (UsbManager.ACTION_USB_DEVICE_ATTACHED == intent.action) {
                val device = intent.getParcelableExtra<UsbDevice>(UsbManager.EXTRA_DEVICE)
                if (device != null) {
                    handler.post {
                        channel.invokeMethod("onDeviceAttached", usbDeviceToMap(device, context))
                    }
                }
            } else if (UsbManager.ACTION_USB_DEVICE_DETACHED == intent.action) {
                val device = intent.getParcelableExtra<UsbDevice>(UsbManager.EXTRA_DEVICE)
                if (device != null) {
                    handler.post {
                        channel.invokeMethod("onDeviceDetached", usbDeviceToMap(device, context))
                    }
                }
                if (usbDevice?.deviceName == device?.deviceName) {
                    disconnectDevice()
                    handler.post {
                        channel.invokeMethod("onDeviceDisconnected", emptyMap<String, Any>())
                    }
                }
            }
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "com.syntetika.shader_tv/midi")
        channel.setMethodCallHandler(this)

        usbManager = context.getSystemService(Context.USB_SERVICE) as UsbManager

        val filter = IntentFilter().apply {
            addAction(ACTION_USB_PERMISSION)
            addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        if (Build.VERSION.SDK_INT >= 34) {
            @Suppress("DEPRECATION")
            val flags = android.content.Context::class.java.getDeclaredField("RECEIVER_EXPORTED").getInt(null)
            context.registerReceiver(usbReceiver, filter, flags)
        } else {
            @Suppress("DEPRECATION")
            context.registerReceiver(usbReceiver, filter)
        }
    }

    fun notifyDeviceAttached(device: UsbDevice) {
        handler.post {
            if (::channel.isInitialized) {
                channel.invokeMethod("onDeviceAttached", usbDeviceToMap(device, context))
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        disconnectDevice()
        try { context.unregisterReceiver(usbReceiver) } catch (_: Exception) {}
        channel.setMethodCallHandler(null)
        usbManager = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listDevices" -> {
                var errorMessage = ""
                var deviceList: List<Map<String, Any>> = emptyList()
                try {
                    val devices = usbManager?.deviceList?.values?.toList() ?: emptyList()
                    if (devices.isEmpty() && usbManager == null) {
                        errorMessage = "usbManager is null"
                    } else if (devices.isEmpty()) {
                        errorMessage = "deviceList is empty (connected: ${usbManager?.deviceList?.size ?: 0})"
                    }
                    // Only include devices with at least one MIDI interface (class=1, subclass=3)
                    deviceList = devices.filter { device ->
                        (0 until device.interfaceCount).any { i ->
                            val iface = device.getInterface(i)
                            iface.interfaceClass == 1 && iface.interfaceSubclass == 3
                        }
                    }.map { usbDeviceToMap(it, context) }
                } catch (e: Exception) {
                    deviceList = emptyList()
                    errorMessage = "Exception: ${e.message}"
                }
                result.success(mapOf(
                    "devices" to deviceList,
                    "error" to errorMessage,
                    "count" to deviceList.size
                ))
            }
            "connectDevice" -> {
                val deviceId = call.argument<Int>("deviceId") ?: 0
                connectToDevice(deviceId, result)
            }
            "disconnect" -> {
                disconnectDevice()
                result.success(true)
            }
            "isConnected" -> {
                result.success(usbDevice != null && usbConnection != null)
            }
            "sendNoteOn" -> {
                val channel = call.argument<Int>("channel") ?: 0
                val note = call.argument<Int>("note") ?: 0
                val velocity = call.argument<Int>("velocity") ?: 0
                sendMidiMessage(0x90 or channel, note, velocity)
                result.success(true)
            }
            "sendNoteOff" -> {
                val channel = call.argument<Int>("channel") ?: 0
                val note = call.argument<Int>("note") ?: 0
                sendMidiMessage(0x80 or channel, note, 0)
                result.success(true)
            }
            "sendCC" -> {
                val channel = call.argument<Int>("channel") ?: 0
                val cc = call.argument<Int>("cc") ?: 0
                val value = call.argument<Int>("value") ?: 0
                sendMidiMessage(0xB0 or channel, cc, value)
                result.success(true)
            }
            "sendProgramChange" -> {
                val channel = call.argument<Int>("channel") ?: 0
                val program = call.argument<Int>("program") ?: 0
                sendMidiMessage(0xC0 or channel, program, 0)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun connectToDevice(deviceId: Int, result: MethodChannel.Result) {
        disconnectDevice()

        val devices = usbManager?.deviceList?.values?.toList() ?: emptyList()
        val device = devices.find { it.deviceId == deviceId }
        if (device == null) {
            result.error("NOT_FOUND", "Device not found", null)
            return
        }

        pendingDevice = device
        pendingConnectId = deviceId
        pendingResult = result

        if (!usbManager!!.hasPermission(device)) {
            permissionIntent = PendingIntent.getBroadcast(
                context, 0, Intent(ACTION_USB_PERMISSION),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            usbManager?.requestPermission(device, permissionIntent)
        } else {
            doConnectDevice(device, result)
        }
    }

    private fun doConnectDevice(device: UsbDevice, result: MethodChannel.Result?) {
        try {
            val conn = usbManager?.openDevice(device)
            if (conn == null) {
                result?.error("OPEN_FAILED", "Cannot open device", null)
                return
            }

            var foundInterface: UsbInterface? = null
            var foundEndpoint: UsbEndpoint? = null
            var foundOutEndpoint: UsbEndpoint? = null

            for (i in 0 until device.interfaceCount) {
                val iface = device.getInterface(i)
                for (j in 0 until iface.endpointCount) {
                    val ep = iface.getEndpoint(j)
                    if (ep.direction == UsbConstants.USB_DIR_IN && ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                        foundInterface = iface
                        foundEndpoint = ep
                    } else if (ep.direction == UsbConstants.USB_DIR_OUT && ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                        foundOutEndpoint = ep
                    }
                }
                if (foundEndpoint != null) break
            }

            if (foundInterface == null || foundEndpoint == null) {
                result?.error("NO_MIDI", "No MIDI endpoint found", null)
                conn.close()
                return
            }

            if (!conn.claimInterface(foundInterface, true)) {
                result?.error("CLAIM_FAILED", "Cannot claim interface", null)
                conn.close()
                return
            }

            usbDevice = device
            usbConnection = conn
            usbInterface = foundInterface
            inEndpoint = foundEndpoint
            outEndpoint = foundOutEndpoint

            startReading()

            handler.post {
                result?.success(usbDeviceToMap(device, context))
            }
        } catch (e: Exception) {
            result?.error("ERROR", e.message ?: "Unknown error", null)
        }
    }

    private fun startReading() {
        running = true
        val ep = inEndpoint ?: return
        val conn = usbConnection ?: return
        val maxPacketSize = ep.maxPacketSize

        readThread = Thread {
            val buffer = ByteBuffer.allocate(maxPacketSize)
            while (running && conn.claimInterface(usbInterface, true)) {
                try {
                    val bytesRead = conn.bulkTransfer(ep, buffer.array(), buffer.array().size, 100)
                    // USB MIDI data is 4-byte packets: [CIN+Cable, MIDI_0, MIDI_1, MIDI_2]
                    var i = 0
                    while (i + 4 <= bytesRead) {
                        val cin = buffer[i].toInt() and 0x0F  // Code Index Number
                        val midi0 = buffer[i + 1].toInt() and 0xFF
                        val midi1 = buffer[i + 2].toInt() and 0xFF
                        val midi2 = buffer[i + 3].toInt() and 0xFF

                        when (cin) {
                            0x5 -> {
                                // Single-byte System Common / System Real-Time
                                if (midi0 == 0xF8) {
                                    handler.post {
                                        channel.invokeMethod("onMidiEvent", mapOf(
                                            "type" to 0xF8, "channel" to 0,
                                            "data1" to 0, "data2" to 0
                                        ))
                                    }
                                }
                            }
                            0x9, 0xA, 0xB, 0xC, 0xF -> {
                                // 3-byte: Note Off, Note On, Poly AT, CC, Pitch Bend
                                val status = midi0
                                handler.post {
                                    channel.invokeMethod("onMidiEvent", mapOf(
                                        "type" to (status and 0xF0),
                                        "channel" to (status and 0x0F),
                                        "data1" to midi1,
                                        "data2" to midi2
                                    ))
                                }
                            }
                            0xD, 0xE -> {
                                // 2-byte: Program Change, Channel Pressure
                                val status = midi0
                                handler.post {
                                    channel.invokeMethod("onMidiEvent", mapOf(
                                        "type" to (status and 0xF0),
                                        "channel" to (status and 0x0F),
                                        "data1" to midi1,
                                        "data2" to 0
                                    ))
                                }
                            }
                            // SysEx (0x0-0x4, 0x6-0x8): not handled
                        }
                        i += 4
                    }
                    if (bytesRead < 4) Thread.sleep(10)
                } catch (_: Exception) {
                    Thread.sleep(50)
                }
            }
        }
        readThread?.start()
    }

    private fun sendMidiMessage(status: Int, data1: Int, data2: Int) {
        val conn = usbConnection ?: return
        val ep = outEndpoint ?: return

        // USB MIDI: 4-byte packet [CIN, MIDI_0, MIDI_1, MIDI_2]
        val cin = when (status and 0xF0) {
            0x80 -> 0x8  // Note Off
            0x90 -> 0x9  // Note On
            0xA0 -> 0xA  // Poly Aftertouch
            0xB0 -> 0xB  // Control Change
            0xC0 -> 0xC  // Program Change
            0xD0 -> 0xD  // Channel Pressure
            0xE0 -> 0xE  // Pitch Bend
            else -> 0xF   // System
        }

        val packet = byteArrayOf(
            cin.toByte(),
            (status and 0xFF).toByte(),
            (data1 and 0xFF).toByte(),
            (data2 and 0xFF).toByte()
        )

        try {
            conn.bulkTransfer(ep, packet, packet.size, 100)
        } catch (_: Exception) {}
    }

    private fun disconnectDevice() {
        running = false
        try {
            readThread?.interrupt()
            readThread?.join(500)
        } catch (_: Exception) {}
        readThread = null
        try {
            usbInterface?.let { usbConnection?.releaseInterface(it) }
        } catch (_: Exception) {}
        try { usbConnection?.close() } catch (_: Exception) {}
        usbConnection = null
        usbInterface = null
        inEndpoint = null
        outEndpoint = null
        usbDevice = null
    }

    private fun usbDeviceToMap(device: UsbDevice, ctx: Context): Map<String, Any> {
        val name = device.productName ?: device.deviceName ?: "USB MIDI"
        return mapOf(
            "id" to device.deviceId,
            "name" to name,
            "manufacturer" to (device.manufacturerName ?: ""),
            "productName" to (device.productName ?: ""),
            "vendorId" to device.vendorId,
            "productId" to device.productId
        )
    }
}
