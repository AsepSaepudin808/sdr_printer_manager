package app.web.groons.print_bluetooth_thermal

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

private const val TAG = "PrintBtThermal"
private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
private const val CHUNK_SIZE = 16 * 1024

/**
 * Dimodifikasi oleh dRetail (1.0.4):
 * - semua I/O Bluetooth berjalan di satu thread latar, bukan main thread;
 * - setiap pemanggilan selalu dijawab, termasuk saat izin ditolak;
 * - socket selalu ditutup saat gagal, putus, atau diganti.
 */
class PrintBluetoothThermalPlugin : FlutterPlugin, MethodCallHandler {
  private lateinit var mContext: Context
  private lateinit var channel: MethodChannel
  private lateinit var io: ExecutorService
  private val mainHandler = Handler(Looper.getMainLooper())

  @Volatile private var socket: BluetoothSocket? = null
  @Volatile private var pendingSocket: BluetoothSocket? = null

  private val disconnectReceiver = object : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
      @Suppress("DEPRECATION")
      val device: BluetoothDevice? = intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
      val current = socket ?: return
      if (device != null && device.address == current.remoteDevice.address) closeSocket()
    }
  }

  override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
    mContext = flutterPluginBinding.applicationContext
    io = Executors.newSingleThreadExecutor()
    channel = MethodChannel(flutterPluginBinding.binaryMessenger, "groons.web.app/print")
    channel.setMethodCallHandler(this)
    // Broadcast ini dilindungi sistem dan dikirim oleh proses Bluetooth.
    ContextCompat.registerReceiver(
      mContext,
      disconnectReceiver,
      IntentFilter(BluetoothDevice.ACTION_ACL_DISCONNECTED),
      ContextCompat.RECEIVER_EXPORTED
    )
  }

  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    channel.setMethodCallHandler(null)
    try { mContext.unregisterReceiver(disconnectReceiver) } catch (_: Exception) {}
    abort()
    io.shutdown()
  }

  private fun bluetoothAdapter(): BluetoothAdapter? =
    (mContext.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

  private fun hasPermission(): Boolean =
    Build.VERSION.SDK_INT < 31 ||
      ContextCompat.checkSelfPermission(mContext, Manifest.permission.BLUETOOTH_CONNECT) ==
      PackageManager.PERMISSION_GRANTED

  override fun onMethodCall(call: MethodCall, result: Result) {
    when (call.method) {
      "ispermissionbluetoothgranted" -> return result.success(hasPermission())
      "getPlatformVersion" -> return result.success("Android ${Build.VERSION.RELEASE}")
      "getBatteryLevel" -> {
        val level = getBatteryLevel()
        return if (level != -1) result.success(level)
        else result.error("UNAVAILABLE", "Battery level not available.", null)
      }
    }

    if (!hasPermission()) {
      Log.w(TAG, "BLUETOOTH_CONNECT belum diizinkan; ${call.method} dibatalkan")
      return when (call.method) {
        "pairedbluetooths" -> result.success(emptyList<String>())
        "bluetoothenabled", "connectionstatus", "isconnected", "connect", "writebytes",
        "writebytesChinese", "printstring", "disconnect", "abort" -> result.success(false)
        else -> result.notImplemented()
      }
    }

    when (call.method) {
      "bluetoothenabled" ->
        result.success(bluetoothAdapter()?.isEnabled == true)
      "pairedbluetooths" -> result.success(dispositivosVinculados())
      // Pasif: tidak mengirim byte apa pun ke printer.
      "isconnected" -> result.success(socket?.isConnected == true)
      "connectionstatus" -> runIo(result) { write(" ".toByteArray()) }
      "connect" -> {
        val address = call.arguments?.toString().orEmpty()
        runIo(result) { connect(address) }
      }
      "writebytes", "writebytesChinese" -> {
        val bytes = byteArrayOf('\n'.code.toByte()) + toBytes(call.arguments)
        runIo(result) { write(bytes) }
      }
      "printstring" -> {
        val text = call.arguments?.toString().orEmpty()
        runIo(result) { write(textBytes(text)) }
      }
      "disconnect" -> {
        abort()
        result.success(true)
      }
      "abort" -> {
        abort()
        result.success(true)
      }
      else -> result.notImplemented()
    }
  }

  private fun runIo(result: Result, block: () -> Boolean) {
    io.execute {
      val ok = try {
        block()
      } catch (e: Exception) {
        Log.e(TAG, "Operasi Bluetooth gagal: ${e.message}")
        false
      }
      mainHandler.post { result.success(ok) }
    }
  }

  private fun connect(address: String): Boolean {
    if (!BluetoothAdapter.checkBluetoothAddress(address)) return false
    val adapter = bluetoothAdapter() ?: return false
    if (!adapter.isEnabled) return false

    val current = socket
    if (current != null && current.isConnected && current.remoteDevice.address == address) return true
    closeSocket()

    val candidate = adapter.getRemoteDevice(address).createRfcommSocketToServiceRecord(SPP_UUID)
    pendingSocket = candidate
    return try {
      try { adapter.cancelDiscovery() } catch (_: SecurityException) {}
      candidate.connect()
      // abort() saat connect menutup candidate dan mengosongkan pendingSocket.
      if (pendingSocket !== candidate) throw IllegalStateException("dibatalkan")
      socket = candidate
      true
    } catch (e: Exception) {
      Log.w(TAG, "connect gagal: ${e.message}")
      try { candidate.close() } catch (_: Exception) {}
      false
    } finally {
      if (pendingSocket === candidate) pendingSocket = null
    }
  }

  private fun write(bytes: ByteArray): Boolean {
    val current = socket ?: return false
    return try {
      val out = current.outputStream
      var offset = 0
      while (offset < bytes.size) {
        val count = minOf(CHUNK_SIZE, bytes.size - offset)
        out.write(bytes, offset, count)
        out.flush()
        offset += count
      }
      true
    } catch (e: Exception) {
      Log.w(TAG, "write gagal: ${e.message}")
      closeSocket()
      false
    }
  }

  /** Boleh dipanggil dari thread mana pun; membebaskan connect atau write yang tertahan. */
  private fun abort() {
    val pending = pendingSocket
    pendingSocket = null
    try { pending?.close() } catch (_: Exception) {}
    closeSocket()
  }

  private fun closeSocket() {
    val current = socket
    socket = null
    try { current?.close() } catch (_: Exception) {}
  }

  private fun toBytes(arguments: Any?): ByteArray = when (arguments) {
    is ByteArray -> arguments
    is List<*> -> ByteArray(arguments.size) { (arguments[it] as Number).toByte() }
    else -> ByteArray(0)
  }

  private fun textBytes(input: String): ByteArray {
    val parts = input.split("///")
    var size = 2
    var text = input
    if (parts.size > 1) {
      size = parts[0].toIntOrNull()?.takeIf { it in 1..5 } ?: 2
      text = parts[1]
    }
    return setBytes.size[0] + setBytes.cancelar_chino + setBytes.caracteres_escape +
      setBytes.size[size] + text.toByteArray(Charsets.ISO_8859_1)
  }

  private fun getBatteryLevel(): Int =
    (mContext.getSystemService(Context.BATTERY_SERVICE) as BatteryManager)
      .getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)

  private fun dispositivosVinculados(): List<String> =
    bluetoothAdapter()?.bondedDevices.orEmpty().map { "${it.name}#${it.address}" }

  class setBytes(){
    companion object {
      //val info = "This is info"
      //fun getMoreInfo():String { return "This is more fun" }

      val enter = "\n".toByteArray()
      val resetear_impresora = byteArrayOf(0x1b, 0x40, 0x0a)
      val cancelar_chino = byteArrayOf(0x1C, 0x2E)
      val caracteres_escape = byteArrayOf(0x1B, 0x74, 0x10)

      val size = arrayOf(
        byteArrayOf(0x1d, 0x21, 0x00), // La fuente no se agranda 0
        byteArrayOf(0x1b, 0x4d, 0x01), // Fuente ASCII comprimida 1
        byteArrayOf(0x1b, 0x4d, 0x00), //Fuente estándar ASCII    2
        byteArrayOf(0x1d, 0x21, 0x11), // Altura doblada 3
        byteArrayOf(0x1d, 0x21, 0x22), // Altura doblada 4
        byteArrayOf(0x1d, 0x21, 0x33) // Altura doblada 5
      )


      //codigos en desuso
      const val HT: Byte = 9
      const val LF: Byte = 10
      const val CR: Byte = 13
      const val ESC: Byte = 27
      const val DLE: Byte = 16
      const val GS: Byte = 29
      const val FS: Byte = 28
      const val STX: Byte = 2
      const val US: Byte = 31
      const val CAN: Byte = 24
      const val CLR: Byte = 12
      const val EOT: Byte = 4
      val INIT = byteArrayOf(27, 64)
      var FEED_LINE = byteArrayOf(10)
      var SELECT_FONT_A = byteArrayOf(20, 33, 0)
      var SET_BAR_CODE_HEIGHT = byteArrayOf(29, 104, 100)
      var PRINT_BAR_CODE_1 = byteArrayOf(29, 107, 2)
      var SEND_NULL_BYTE = byteArrayOf(0)
      var SELECT_PRINT_SHEET = byteArrayOf(27, 99, 48, 2)
      var FEED_PAPER_AND_CUT = byteArrayOf(29, 86, 66, 0)
      var SELECT_CYRILLIC_CHARACTER_CODE_TABLE = byteArrayOf(27, 116, 17)
      var SELECT_BIT_IMAGE_MODE = byteArrayOf(27, 42, 33, -128, 0)
      var SET_LINE_SPACING_24 = byteArrayOf(27, 51, 24)
      var SET_LINE_SPACING_30 = byteArrayOf(27, 51, 30)
      var TRANSMIT_DLE_PRINTER_STATUS = byteArrayOf(16, 4, 1)
      var TRANSMIT_DLE_OFFLINE_PRINTER_STATUS = byteArrayOf(16, 4, 2)
      var TRANSMIT_DLE_ERROR_STATUS = byteArrayOf(16, 4, 3)
      var TRANSMIT_DLE_ROLL_PAPER_SENSOR_STATUS = byteArrayOf(16, 4, 4)
      val ESC_FONT_COLOR_DEFAULT = byteArrayOf(27, 114, 0)
      val FS_FONT_ALIGN = byteArrayOf(28, 33, 1, 27, 33, 1)
      val ESC_ALIGN_LEFT = byteArrayOf(27, 97, 0)
      val ESC_ALIGN_RIGHT = byteArrayOf(27, 97, 2)
      val ESC_ALIGN_CENTER = byteArrayOf(27, 97, 1)
      val ESC_CANCEL_BOLD = byteArrayOf(27, 69, 0)
      val ESC_HORIZONTAL_CENTERS = byteArrayOf(27, 68, 20, 28, 0)
      val ESC_CANCLE_HORIZONTAL_CENTERS = byteArrayOf(27, 68, 0)
      val ESC_ENTER = byteArrayOf(27, 74, 64)
      val PRINTE_TEST = byteArrayOf(29, 40, 65)
    }
  }
}
