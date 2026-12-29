package com.phonemasterpro.app

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.math.BigInteger
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.interfaces.RSAPublicKey
import java.util.concurrent.Executors

/**
 * Hosts the Flutter UI and the read-only USB/ADB diagnostics channel.
 *
 * The USB channel only performs these operations:
 *  - report facts about the Android device running the app,
 *  - enumerate USB devices and their interface descriptors,
 *  - request the standard Android USB permission for a device,
 *  - open an ADB session (CNXN / AUTH signature / OPEN shell:getprop) and read build properties.
 *
 * It never sends flashing, erase, unlock, EDL, BROM or other destructive commands.
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.phonemasterpro.app/usb_host"
        private const val ACTION_USB_PERMISSION = "com.phonemasterpro.app.USB_PERMISSION"
        private const val ADB_KEY_ALIAS = "pmp_adb_key"
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var permissionReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getSystemInfo" -> result.success(systemInfo())
                "listUsbDevices" -> result.success(listUsbDevices())
                "requestUsbPermission" -> requestUsbPermission(call, result)
                "probeAdb" -> {
                    val deviceId = call.argument<Int>("deviceId") ?: -1
                    executor.execute {
                        val res = probeAdb(deviceId)
                        mainHandler.post { result.success(res) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        pendingPermissionResult?.success(false)
        pendingPermissionResult = null
        unregisterPermissionReceiver()
        executor.shutdownNow()
        super.onDestroy()
    }

    // ------------------------------------------------------------------ device facts

    private fun systemInfo(): Map<String, Any?> {
        var batteryLevel: Int? = null
        var batteryStatus: String? = null
        try {
            val batteryIntent: Intent? = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            if (batteryIntent != null) {
                val level = batteryIntent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
                val scale = batteryIntent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
                if (level >= 0 && scale > 0) batteryLevel = (level * 100) / scale
                batteryStatus = when (batteryIntent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)) {
                    BatteryManager.BATTERY_STATUS_CHARGING -> "Charging"
                    BatteryManager.BATTERY_STATUS_DISCHARGING -> "Discharging"
                    BatteryManager.BATTERY_STATUS_FULL -> "Full"
                    BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "Not charging"
                    else -> null
                }
            }
        } catch (_: Exception) {
            // Battery facts are best-effort only.
        }
        var total: Long? = null
        var free: Long? = null
        try {
            val stat = StatFs(Environment.getDataDirectory().path)
            total = stat.totalBytes
            free = stat.availableBytes
        } catch (_: Exception) {
            // Storage facts are best-effort only.
        }
        return mapOf(
            "manufacturer" to Build.MANUFACTURER,
            "model" to Build.MODEL,
            "brand" to Build.BRAND,
            "androidVersion" to Build.VERSION.RELEASE,
            "sdkInt" to Build.VERSION.SDK_INT,
            "buildId" to Build.ID,
            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
            "batteryLevel" to batteryLevel,
            "batteryStatus" to batteryStatus,
            "storageTotalBytes" to total,
            "storageFreeBytes" to free
        )
    }

    // ------------------------------------------------------------------ USB enumeration

    private fun usbManager(): UsbManager? = getSystemService(Context.USB_SERVICE) as? UsbManager

    private fun listUsbDevices(): List<Map<String, Any?>> {
        val manager = usbManager() ?: return emptyList()
        val out = ArrayList<Map<String, Any?>>()
        try {
            for (device in manager.deviceList.values) {
                val interfaces = ArrayList<Map<String, Any?>>()
                for (i in 0 until device.interfaceCount) {
                    val intf = device.getInterface(i)
                    interfaces.add(
                        mapOf(
                            "class" to intf.interfaceClass,
                            "subclass" to intf.interfaceSubclass,
                            "protocol" to intf.interfaceProtocol
                        )
                    )
                }
                out.add(
                    mapOf(
                        "deviceId" to device.deviceId,
                        "vendorId" to device.vendorId,
                        "productId" to device.productId,
                        "deviceClass" to device.deviceClass,
                        "deviceSubclass" to device.deviceSubclass,
                        "deviceProtocol" to device.deviceProtocol,
                        "manufacturerName" to safeString { device.manufacturerName },
                        "productName" to safeString { device.productName },
                        "serial" to safeString { device.serialNumber },
                        "permissionGranted" to manager.hasPermission(device),
                        "interfaces" to interfaces
                    )
                )
            }
        } catch (_: Exception) {
            // Return whatever could be enumerated.
        }
        return out
    }

    private inline fun safeString(block: () -> String?): String? = try {
        block()
    } catch (_: Exception) {
        null
    }

    private fun findByDeviceId(deviceId: Int): UsbDevice? {
        val manager = usbManager() ?: return null
        return try {
            manager.deviceList.values.firstOrNull { it.deviceId == deviceId }
        } catch (_: Exception) {
            null
        }
    }

    // ------------------------------------------------------------------ USB permission

    private fun requestUsbPermission(call: MethodCall, result: MethodChannel.Result) {
        val deviceId = call.argument<Int>("deviceId") ?: -1
        val manager = usbManager()
        val device = findByDeviceId(deviceId)
        if (manager == null || device == null) {
            result.success(false)
            return
        }
        if (manager.hasPermission(device)) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("BUSY", "Another USB permission request is already in progress.", null)
            return
        }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != ACTION_USB_PERMISSION) return
                val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                completePermission(granted)
            }
        }
        permissionReceiver = receiver
        pendingPermissionResult = result
        try {
            val filter = IntentFilter(ACTION_USB_PERMISSION)
            if (Build.VERSION.SDK_INT >= 33) {
                registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(receiver, filter)
            }
            val intent = Intent(ACTION_USB_PERMISSION).setPackage(packageName)
            val flags = if (Build.VERSION.SDK_INT >= 31) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pi = PendingIntent.getBroadcast(this, 0, intent, flags)
            manager.requestPermission(device, pi)
            mainHandler.postDelayed({
                if (pendingPermissionResult === result) completePermission(false)
            }, 60_000)
        } catch (e: Exception) {
            permissionReceiver = null
            pendingPermissionResult = null
            unregisterPermissionReceiver()
            result.error("PERMISSION_ERROR", e.message ?: "Could not request USB permission.", null)
        }
    }

    private fun completePermission(granted: Boolean) {
        val result = pendingPermissionResult ?: return
        pendingPermissionResult = null
        unregisterPermissionReceiver()
        result.success(granted)
    }

    private fun unregisterPermissionReceiver() {
        val receiver = permissionReceiver ?: return
        permissionReceiver = null
        try {
            unregisterReceiver(receiver)
        } catch (_: Exception) {
            // Already unregistered.
        }
    }

    // ------------------------------------------------------------------ ADB protocol

    private class AdbPacket(val command: Int, val arg0: Int, val arg1: Int, val data: ByteArray)

    private class AdbTimeoutException : IOException("timeout")

    private class AdbEndpoints(val intf: UsbInterface, val input: UsbEndpoint, val output: UsbEndpoint)

    private fun findAdbEndpoints(device: UsbDevice, connection: UsbDeviceConnection): AdbEndpoints? {
        for (i in 0 until device.interfaceCount) {
            val intf = device.getInterface(i)
            val isAdb = intf.interfaceClass == 0xFF && intf.interfaceSubclass == 0x42 && intf.interfaceProtocol == 0x01
            var input: UsbEndpoint? = null
            var output: UsbEndpoint? = null
            for (e in 0 until intf.endpointCount) {
                val ep = intf.getEndpoint(e)
                if (ep.type != UsbConstants.USB_ENDPOINT_XFER_BULK) continue
                if (ep.direction == UsbConstants.USB_DIR_IN) input = ep else output = ep
            }
            if (isAdb && input != null && output != null) {
                return AdbEndpoints(intf, input, output)
            }
        }
        return null
    }

    private fun writePacket(connection: UsbDeviceConnection, ep: UsbEndpoint, command: Int, arg0: Int, arg1: Int, data: ByteArray) {
        val checksum = checksum(data)
        val buffer = ByteBuffer.allocate(24 + data.size).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(command)
        buffer.putInt(arg0)
        buffer.putInt(arg1)
        buffer.putInt(data.size)
        buffer.putInt(checksum)
        buffer.putInt(command.inv())
        buffer.put(data)
        val bytes = buffer.array()
        val sent = connection.bulkTransfer(ep, bytes, bytes.size, 5000)
        if (sent != bytes.size) throw IOException("USB write failed ($sent of ${bytes.size} bytes)")
    }

    private fun readFully(connection: UsbDeviceConnection, ep: UsbEndpoint, buffer: ByteArray, deadlineMs: Long) {
        var read = 0
        var idle = 0
        val start = System.currentTimeMillis()
        while (read < buffer.size) {
            if (System.currentTimeMillis() - start > deadlineMs) throw AdbTimeoutException()
            val n = connection.bulkTransfer(ep, buffer, read, buffer.size - read, 400)
            if (n < 0) throw IOException("USB read failed")
            if (n == 0) {
                idle++
                if (idle > 25) throw AdbTimeoutException()
                continue
            }
            read += n
            idle = 0
        }
    }

    private fun readPacket(connection: UsbDeviceConnection, ep: UsbEndpoint, timeoutMs: Long): AdbPacket {
        val header = ByteArray(24)
        readFully(connection, ep, header, timeoutMs)
        val bb = ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN)
        val command = bb.int
        val arg0 = bb.int
        val arg1 = bb.int
        val length = bb.int
        val checksum = bb.int
        val magic = bb.int
        if (magic != command.inv()) throw IOException("Malformed ADB packet (bad magic)")
        if (length < 0 || length > 1024 * 1024) throw IOException("Malformed ADB packet (length $length)")
        val data = ByteArray(length)
        if (length > 0) readFully(connection, ep, data, timeoutMs)
        if (length > 0 && checksum != checksum(data)) throw IOException("Malformed ADB packet (checksum mismatch)")
        return AdbPacket(command, arg0, arg1, data)
    }

    private fun checksum(data: ByteArray): Int {
        var sum = 0
        for (b in data) sum += b.toInt() and 0xFF
        return sum
    }

    private fun getOrCreateAdbPrivateKey(): PrivateKey? {
        return try {
            val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            if (!store.containsAlias(ADB_KEY_ALIAS)) {
                val generator = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_RSA, "AndroidKeyStore")
                generator.initialize(
                    KeyGenParameterSpec.Builder(
                        ADB_KEY_ALIAS,
                        KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY
                    )
                        .setKeySize(2048)
                        .setDigests(KeyProperties.DIGEST_SHA1, KeyProperties.DIGEST_SHA256)
                        .setSignaturePaddings(KeyProperties.SIGNATURE_PADDING_RSA_PKCS1)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .build()
                )
                generator.generateKeyPair()
            }
            val reloaded = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            (reloaded.getEntry(ADB_KEY_ALIAS, null) as? KeyStore.PrivateKeyEntry)?.privateKey
        } catch (_: Exception) {
            null
        }
    }

    private fun signToken(token: ByteArray): ByteArray? {
        return try {
            val key = getOrCreateAdbPrivateKey() ?: return null
            val signer = Signature.getInstance("SHA1withRSA")
            signer.initSign(key)
            signer.update(token)
            signer.sign()
        } catch (_: Exception) {
            null
        }
    }

    /** Builds the ADB RSA public key payload: base64(struct RSAPublicKey) + " user@host\0". */
    private fun adbPublicKeyPayload(): ByteArray? {
        return try {
            val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            val cert = store.getCertificate(ADB_KEY_ALIAS) ?: return null
            val publicKey = cert.publicKey as? RSAPublicKey ?: return null
            val modulus = publicKey.modulus
            val exponent = publicKey.publicExponent.toLong() and 0xFFFFFFFFL
            val sizeBytes = 256
            if (modulus.bitLength() > sizeBytes * 8) return null
            val n0inv = BigInteger.ONE.shiftLeft(32)
                .subtract(modulus.modInverse(BigInteger.ONE.shiftLeft(32)))
                .toLong() and 0xFFFFFFFFL
            val r = BigInteger.ONE.shiftLeft(sizeBytes * 8)
            val rr = r.multiply(r).mod(modulus)
            val buffer = ByteBuffer.allocate(4 + 4 + sizeBytes + sizeBytes + 4).order(ByteOrder.LITTLE_ENDIAN)
            buffer.putInt((modulus.bitLength() + 31) / 32)
            buffer.putInt(n0inv.toInt())
            buffer.put(littleEndian(modulus, sizeBytes))
            buffer.put(littleEndian(rr, sizeBytes))
            buffer.putInt(exponent.toInt())
            val encoded = Base64.encodeToString(buffer.array(), Base64.NO_WRAP)
            (encoded + " pmp@phone-master-pro\u0000").toByteArray(Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    private fun littleEndian(value: BigInteger, size: Int): ByteArray {
        val bigEndian = value.toByteArray()
        val out = ByteArray(size)
        var i = 0
        while (i < size) {
            val src = bigEndian.size - 1 - i
            out[i] = if (src >= 0) bigEndian[src] else 0
            i++
        }
        return out
    }

    private fun parseGetprop(text: String): Map<String, String> {
        val regex = Regex("^\\[([^\\]]+)]\\s*:\\s*\\[(.*)]\\s*$")
        val out = LinkedHashMap<String, String>()
        for (rawLine in text.split('\n')) {
            val match = regex.find(rawLine.trim())
            if (match != null) {
                out[match.groupValues[1]] = match.groupValues[2]
            }
        }
        return out
    }

    private fun probeFailure(stage: String, message: String, banner: String? = null, connectionType: String? = null): Map<String, Any?> {
        return mapOf(
            "ok" to false,
            "stage" to stage,
            "error" to message,
            "banner" to banner,
            "connectionType" to connectionType,
            "properties" to emptyMap<String, String>()
        )
    }

    /**
     * Performs the standard ADB handshake with the phone and reads `getprop` output.
     * Runs on the background executor; never called on the main thread.
     */
    private fun probeAdb(deviceId: Int): Map<String, Any?> {
        val manager = usbManager() ?: return probeFailure("usb", "USB host service is not available on this phone.")
        val device = findByDeviceId(deviceId)
            ?: return probeFailure("device", "The USB device is no longer connected. Re-plug it and scan again.")
        if (!manager.hasPermission(device)) {
            return probeFailure("permission", "USB permission has not been granted for this device yet. Tap Grant access first.")
        }
        val openedConnection: UsbDeviceConnection? = try {
            manager.openDevice(device)
        } catch (_: Exception) {
            null
        }
        val connection: UsbDeviceConnection = openedConnection
            ?: return probeFailure("open", "Android could not open the USB device. Re-plug the cable and try again.")

        var intf: UsbInterface? = null
        var banner: String? = null
        var connectionType: String? = null
        var firstToken: ByteArray? = null
        var opened = false
        var shellClosed = false
        var stage = "connect"
        try {
            val endpoints = findAdbEndpoints(device, connection)
                ?: return probeFailure(
                    "interface",
                    "No ADB interface (class 0xFF, subclass 0x42, protocol 0x01) was found on this USB device. " +
                        "Enable USB debugging in Developer options and set the USB mode to File transfer / ADB."
                )
            intf = endpoints.intf
            if (!connection.claimInterface(intf, true)) {
                return probeFailure("claim", "Android could not claim the ADB interface. Another app may be using the USB device; reconnect and retry.")
            }

            writePacket(connection, endpoints.output, A_CNXN, A_VERSION, 4096, "host::features=cmd\u0000".toByteArray(Charsets.UTF_8))

            val output = ByteArrayOutputStream()
            val deadline = System.currentTimeMillis() + 45_000
            var authTokens = 0
            var lastPublicKeySent = 0L

            while (System.currentTimeMillis() < deadline && !shellClosed) {
                val packet = try {
                    readPacket(connection, endpoints.input, 1500)
                } catch (_: AdbTimeoutException) {
                    continue
                }
                when (packet.command) {
                    A_CNXN -> {
                        val text = String(packet.data, Charsets.UTF_8)
                        banner = text
                        connectionType = text.substringBefore(':')
                        if (connectionType == "device") {
                            if (!opened) {
                                stage = "open"
                                writePacket(connection, endpoints.output, A_OPEN, 1, 0, "shell:getprop\u0000".toByteArray(Charsets.UTF_8))
                                opened = true
                            }
                        } else {
                            return probeFailure(
                                "auth",
                                "The phone reports the ADB connection as \"$connectionType\". Unlock the phone, accept the USB debugging prompt on screen and run the probe again.",
                                banner,
                                connectionType
                            )
                        }
                    }
                    A_AUTH -> {
                        stage = "auth"
                        if (packet.arg0 == AUTH_TOKEN) {
                            authTokens++
                            if (authTokens == 1) {
                                firstToken = packet.data
                                val signature = signToken(packet.data)
                                    ?: return probeFailure("auth", "This phone could not create the ADB signing key in its secure keystore.", banner, connectionType)
                                writePacket(connection, endpoints.output, A_AUTH, AUTH_SIGNATURE, 0, signature)
                            } else {
                                val now = System.currentTimeMillis()
                                if (now - lastPublicKeySent > 2000) {
                                    val payload = adbPublicKeyPayload()
                                        ?: return probeFailure("auth", "This phone could not export the ADB public key.", banner, connectionType)
                                    writePacket(connection, endpoints.output, A_AUTH, AUTH_RSAPUBLICKEY, 0, payload)
                                    lastPublicKeySent = now
                                }
                                if (authTokens > 20) {
                                    return probeFailure(
                                        "auth",
                                        "The phone has not accepted this computer's debugging key. Unlock the phone and tap \"Allow\" on the USB debugging dialog (tick \"Always allow\"), then run the probe again.",
                                        banner,
                                        connectionType
                                    )
                                }
                            }
                        }
                    }
                    A_WRTE -> {
                        if (opened && packet.arg1 == 1) {
                            output.write(packet.data)
                            writePacket(connection, endpoints.output, A_OKAY, 1, packet.arg0, ByteArray(0))
                            if (output.size() > 512 * 1024) {
                                // Guard against an unexpectedly chatty shell; stop reading and parse what we have.
                                shellClosed = true
                            }
                        }
                    }
                    A_CLSE -> {
                        if (packet.arg1 == 1 || packet.arg0 == 1) {
                            shellClosed = true
                        }
                    }
                    else -> {
                        // Ignore SYNCHRONOUS / unknown control packets.
                    }
                }
            }

            if (!opened) {
                val message = if (stage == "auth") {
                    "The phone did not authorize ADB within 45 seconds. Unlock the phone, tap \"Allow\" on the USB debugging prompt (tick \"Always allow\"), then run the probe again."
                } else {
                    "No ADB response was received from the phone. Check the cable, enable USB debugging and retry."
                }
                return probeFailure(stage, message, banner, connectionType)
            }

            val text = String(output.toByteArray(), Charsets.UTF_8)
            val props = parseGetprop(text)
            if (props.isEmpty()) {
                val hint = if (firstToken != null) " The phone may still be waiting for USB debugging authorization." else ""
                return probeFailure(
                    "read",
                    "The ADB shell opened but getprop returned no readable properties.$hint",
                    banner,
                    connectionType
                )
            }
            return mapOf(
                "ok" to true,
                "stage" to "done",
                "banner" to banner,
                "connectionType" to connectionType,
                "properties" to props,
                "error" to null
            )
        } catch (e: AdbTimeoutException) {
            return probeFailure(stage, "The USB transfer timed out. Reconnect the phone and try again.", banner, connectionType)
        } catch (e: Exception) {
            return probeFailure(
                "usb",
                "USB communication failed: ${e.message ?: e.javaClass.simpleName}. Reconnect the phone and try again.",
                banner,
                connectionType
            )
        } finally {
            try {
                intf?.let { connection.releaseInterface(it) }
            } catch (_: Exception) {
            }
            try {
                connection.close()
            } catch (_: Exception) {
            }
        }
    }
}

// ADB wire constants (little-endian ASCII command words).
private const val A_CNXN = 0x4E584E43
private const val A_AUTH = 0x48545541
private const val A_OPEN = 0x4E45504F
private const val A_OKAY = 0x59414B4F
private const val A_CLSE = 0x45534C43
private const val A_WRTE = 0x45545257
private const val A_VERSION = 0x01000001
private const val AUTH_TOKEN = 1
private const val AUTH_SIGNATURE = 2
private const val AUTH_RSAPUBLICKEY = 3
