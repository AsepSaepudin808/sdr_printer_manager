# Dokumen 02: Technical Design Document (TDD) & Arsitektur

| Atribut Dokumen | Keterangan |
|---|---|
| **Nama Aplikasi** | dPrinter Mart |
| **Kode Dokumen** | `DPM-DOC-02-TDD` |
| **Versi Aplikasi** | 1.0.4 (belum dirilis) |
| **Platform** | Flutter (Dart ^3.5), Kotlin, Android target SDK 36 |
| **Acuan** | [01 BRD/FSD](01-BRD-dan-FSD-Spesifikasi-Fungsional.md), [04 API](04-Spesifikasi-API-dan-Titik-Ekstensi.md), [07 Checklist](07-Checklist-Pengembangan-dan-Kesiapan-Produksi.md) |
| **Posisi Checklist** | Desain teknis dan arsitektur (nomor checklist: To be confirmed) |
| **Tanggal Pembaruan** | 22 Desember 2026 |
| **Status** | Draf; kondisi sekarang dari kode, arsitektur target belum disetujui |
| **Penyusun** | Tim Pengembang dRetail (PT Sarana Digital Ritel) |

---

## 1. Gambaran Umum Arsitektur

### 1.1 Prinsip Desain

1. Cetak tidak boleh bergantung pada UI yang terbuka. **[Target]**
2. Satu pemilik koneksi Bluetooth dan server.
3. Sederhana dan proporsional; tidak menambah dependency tanpa kebutuhan.
4. Kontrak API berversi antara app dan modul Odoo. **[Target]**

### 1.2 Alur Sekarang (1.0.4)

```text
PWA POS Odoo ──POST http://127.0.0.1:8080/print──▶ PrintServerService
                                                     ▼
                                               EscPosFormatter (pengaturan terbaru)
                                                     ▼
                                               SdrBluetoothService (satu job pada satu waktu)
                                                     ▼
                                               Plugin Bluetooth (thread latar) ──▶ Printer

Semua di atas berjalan di engine Flutter yang dipertahankan MainActivity.
SdrForegroundService menjaga prosesnya tetap hidup selama server aktif.
```

### 1.3 Alur Target

```text
PWA ──HTTP──▶ Foreground Service (pemilik server + antrean + Bluetooth) ──▶ Printer
                ▲                     ▲
          BootReceiver          UI Flutter (hanya membaca status dan mengubah pengaturan)
```

## 2. Struktur Proyek

```text
lib/
  main.dart
  models/      print_history, printer_device, scanned_device
  providers/   app_state, bluetooth, server, history, logs, escpos_formatter
  screens/     splash, main_shell, scan, printer, printer_settings, settings,
               log, connection_troubleshoot, text_tab, image_tab, pdf_tab, widgets/
  services/    print_server, bluetooth, foreground_service_helper,
               print_history, crash_log, bluetooth_scan_helper, bluetooth_settings_helper
  utils/       escpos/ (commands, text, image, config, helpers,
               receipts, receipt_order, receipt_qris, receipt_session_summary),
               strings, colors, constants, test_print_template
android/app/src/main/kotlin/  MainActivity, SdrForegroundService, SdrPrintService
packages/print_bluetooth_thermal/   plugin lokal
```

Target struktur `app/ core/ features/` diterapkan bertahap (pedoman Flutter dRetail bagian 3 dan 4).

## 3. Manifest & Izin

Bluetooth (legacy, `CONNECT`, `SCAN`), lokasi, internet, status jaringan dan Wi-Fi, foreground service (`connectedDevice`), wake lock, abaikan optimasi baterai, notifikasi. Belum ada `RECEIVE_BOOT_COMPLETED`.

## 4. Komponen

| Komponen | Tanggung jawab | Catatan |
|---|---|---|
| `PrintServerService` | HTTP loopback, routing, laci kasir | Batas waktu job 4 detik, di bawah timeout POS |
| `EscPosFormatter` | JSON ke byte ESC/POS | Teruji sebagian oleh unit test |
| `SdrBluetoothService` | Antrean satu jalur, sambung ulang otomatis tiap 15 sampai 60 detik, batas waktu yang menghentikan operasi native | Job tidak disimpan ke disk |
| `PrinterTransport` | Batas antara layanan dan plugin; diganti printer tiruan saat test | |
| `BackgroundMonitor` | Mendeteksi aplikasi dibekukan di latar | Memakai jam monotonik |
| `SdrForegroundService` | Menjaga proses, notifikasi status printer, peringatan bila layanan terhenti | Server berjalan di engine Flutter |
| `SdrPrintService` | Layanan cetak Android, menyalin PDF lalu broadcast ke `MainActivity` | Lihat 5.4 |
| `PrintHistoryService` | Riwayat di SharedPreferences | Maks. 500 |
| `CrashLogService` | Log berkas | Maks. 1000 baris |

## 5. Mekanisme Kunci

### 5.1 Menyalakan server
Server HTTP dinyalakan lebih dulu, lalu foreground service, lalu printer disambungkan. Printer yang mati tidak menghalangi server.

### 5.2 Siklus hidup
`MainActivity` memakai `FlutterEngine` bersama. Bila Activity ditutup selagi layanan aktif, engine dan server tetap berjalan; bila layanan tidak aktif, engine dihancurkan. Bila sistem mematikan proses, Android menghidupkan service tanpa server; service lalu menampilkan "Layanan cetak terhenti" dan berhenti.

Kendala di video disebabkan proses yang dibekukan pada versi 1.0.2 (lihat [07 bagian 1.1](07-Checklist-Pengembangan-dan-Kesiapan-Produksi.md)).

### 5.3 Pengiriman
- Job yang belum mulai dalam 4 detik dibatalkan dan tidak tercetak belakangan.
- Pengiriman yang terputus di tengah tidak diulang otomatis, karena sebagian struk mungkin sudah tercetak.
- Batas waktu menutup socket, sehingga printer yang tertahan (misalnya kertas habis) tidak memblokir job berikutnya.

### 5.4 Layanan cetak Android
Broadcast hanya diterima `MainActivity` yang hidup. Bila Activity tidak ada, job tetap ditandai selesai, berkas dihapus setelah 60 detik, dan tidak tercetak (pembacaan kode, belum diuji).

### 5.5 Keputusan Arsitektur (ADR ringkas)

| ADR | Keputusan | Status |
|---|---|---|
| 01 | Server cetak lokal, bukan IoT Box | Berlaku |
| 02 | Bind loopback saja | Berlaku; ditinjau bila skema LAN diperlukan |
| 03a | 1.0.4: engine Flutter dipertahankan melewati Activity | Diterapkan; perlu uji perangkat nyata |
| 03b | 1.1.0: engine dijalankan langsung oleh service agar hidup setelah boot | Usulan |
| 04 | Tidak memakai Dio karena aplikasi adalah server | Usulan |
| 05 | Riverpod untuk state | Berlaku |

### 5.6 Strategi Keragaman Perangkat **[Target]**

Prinsip: andalkan mekanisme resmi Android, jadikan pengaturan khusus merek sebagai pelengkap, dan ukur kesiapan di setiap perangkat.

| Perbedaan | Kondisi sekarang | Rancangan |
|---|---|---|
| Penghemat baterai tiap merek | Pintasan auto-start untuk Xiaomi, Oppo, Vivo, Huawei, Samsung, OnePlus, Asus, Letv, Meizu, dan Infinix/Tecno/itel (yang terakhir belum diuji); merek lain diarahkan ke info aplikasi | Foreground service sebagai dasar; panduan per merek; tambah merek dari data outlet (kandidat: Realme, Infinix, Tecno, itel, Advan) |
| Status auto-start | Dianggap selesai begitu halaman dibuka; Android tidak menyediakan cara membacanya | Buktikan dengan uji latar belakang, bukan centang |
| Versi Android | Minimum API 24, target API 36 | Tangani per versi: izin Bluetooth (31), notifikasi (33), tipe service (34) |
| Ukuran layar | Dikunci portrait; hampir tanpa tata letak adaptif | Tata letak menurut lebar: HP di bawah 600 dp, tablet 600 dp ke atas |
| Android 16 di tablet | Aplikasi bertarget API 36 tidak lagi dapat mengunci orientasi pada layar 600 dp ke atas | Landscape wajib didukung |
| RAM kecil | PWA dan dPrinter berjalan bersamaan | Service tanpa UI, batasi ukuran gambar, uji pada RAM 2 sampai 3 GB |
| Printer | Ukuran buffer dan kecepatan berbeda | Kirim bertahap dengan jeda yang dapat diatur, di luar main thread |

**Uji Kesiapan:** sejak 1.0.4, layar Troubleshoot memeriksa Bluetooth, izin, pairing, sambungan printer, server, izin baterai, dan ketahanan di latar belakang. Menghubungkan hasilnya ke status siap di beranda masih **[Target]**.

**Diagnosis:** merek, model, versi Android, versi aplikasi, dan status tiap pemeriksaan ikut dalam log yang dikirim ke support. Merek, model, dan versi Android sudah dicatat di log sejak 1.0.4.

## 6. Internasionalisasi

`utils/strings.dart` (ID/EN) dengan `LangNotifier`. Label struk session summary dikirim modul Odoo dalam bahasa Inggris.

## 7. Desain Keamanan

Server hanya loopback, tanpa autentikasi, CORS `*`. Aplikasi atau halaman web lain di tablet yang sama dapat memanggil cetak dan laci kasir. Target: allowlist origin dan token. Rincian di [06](06-Panduan-Operasional-dan-QA.md).

## 8. Skalabilitas & Batas

| Aspek | Batas sekarang |
|---|---|
| Perangkat | 1 tablet atau HP dan 1 printer per titik kasir; jumlah outlet tidak dibatasi karena setiap perangkat berdiri sendiri |
| Konkurensi | Satu job pada satu waktu |
| Ukuran payload | Tidak dibatasi |
| Antrean offline | Tidak ada |
