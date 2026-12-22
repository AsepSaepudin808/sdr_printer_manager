import 'dart:typed_data';

import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

/// Lapisan tipis di atas plugin Bluetooth agar layanan dapat diuji tanpa printer.
abstract class PrinterTransport {
  Future<bool> isEnabled();
  Future<bool> connect(String address);

  /// Status pasif, tidak mengirim apa pun ke printer.
  Future<bool> isConnected();

  /// Memastikan koneksi benar-benar hidup dengan mengirim satu spasi.
  Future<bool> probe();
  Future<bool> write(Uint8List bytes);

  /// Menutup socket seketika, termasuk connect atau write yang tertahan.
  Future<void> abort();
}

class BluetoothPrinterTransport implements PrinterTransport {
  const BluetoothPrinterTransport();

  @override
  Future<bool> isEnabled() => PrintBluetoothThermal.bluetoothEnabled;

  @override
  Future<bool> connect(String address) =>
      PrintBluetoothThermal.connect(macPrinterAddress: address);

  @override
  Future<bool> isConnected() => PrintBluetoothThermal.isConnected;

  @override
  Future<bool> probe() => PrintBluetoothThermal.connectionStatus;

  @override
  Future<bool> write(Uint8List bytes) =>
      PrintBluetoothThermal.writeBytes(bytes);

  @override
  Future<void> abort() => PrintBluetoothThermal.abort();
}
