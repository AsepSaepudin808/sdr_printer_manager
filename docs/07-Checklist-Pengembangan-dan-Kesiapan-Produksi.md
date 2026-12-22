# Dokumen 07: Checklist Pengembangan & Kesiapan Produksi

| Atribut Dokumen | Keterangan |
|---|---|
| **Nama Aplikasi** | dPrinter Mart (`sdr_printer_manager`) |
| **Kode Dokumen** | `DPM-DOC-07-CHECKLIST` |
| **Versi Aplikasi** | 1.0.4 (belum dirilis); temuan di bagian 1 mengacu pada 1.0.3, commit `2e355cc` |
| **Cakupan** | App Flutter, modul `sdr_print_direct_pos` 18.0.1.2.0, `sdr_pos_pac_payment` (QRIS) |
| **Acuan** | [01 BRD/FSD](01-BRD-dan-FSD-Spesifikasi-Fungsional.md), [02 TDD](02-TDD-Arsitektur-dan-Spesifikasi-Teknis.md), [04 API](04-Spesifikasi-API-dan-Titik-Ekstensi.md), [06 Operasional dan QA](06-Panduan-Operasional-dan-QA.md), pedoman Flutter Android dRetail |
| **Posisi Checklist** | No. 28 (DoD), 31 (change log), 42 (release notes), 46 (known issues), 47 (completion report); digabung dalam satu file |
| **Tanggal Pembaruan** | 22 Desember 2026 |
| **Status** | Belum siap produksi; lihat gerbang go-live di bagian 4 |
| **Penyusun** | Tim Pengembang dRetail (PT Sarana Digital Ritel) |

Lambang status: ✔ selesai dengan bukti, ◐ sebagian atau belum dikonfirmasi, ✖ belum. Kotak `[ ]` = tugas belum dikerjakan. **P0** blokir operasional, **P1** penting, **P2** mutu.

---

## Ringkasan Status per Tahap

| Tahap | Status | Catatan |
|---|---|---|
| 0 Pastikan di tablet | ◐ | Video dan git sudah dianalisis; tablet belum dicek |
| 1a Rilis 1.0.4 | ◐ | Kode dan test selesai; uji perangkat nyata, kunci rilis, dan pilot belum |
| 1b Rilis 1.1.0 | ✖ | Cetak tanpa UI |
| 2 Keandalan cetak | ✖ | |
| 3 Keamanan | ✖ | 6 poin fail di dokumen 06 |
| 4 Kualitas kode | ✖ | |
| 5 Pengujian | ◐ | 68 test lulus; uji perangkat belum |
| 5b Modul Odoo | ✖ | |
| 6 Dokumentasi | ◐ | Draf 01 sampai 07 dibuat; README, CHANGELOG, ADR belum |
| 7 Rilis | ✖ | |

## Definition of Done (setiap perubahan)

1. `dart format`, `flutter analyze`, dan `flutter test` lulus.
2. Test ditambah atau disesuaikan.
3. Teks UI lewat lokalisasi ID dan EN.
4. Dokumen 01 sampai 07, README, dan CHANGELOG diperbarui pada perubahan yang sama.
5. Versi dan `versionCode` naik sekali per rilis.
6. Diuji di perangkat nyata dengan printer nyata.
7. Kontrak payload kompatibel mundur.

---
## 1. Ringkasan temuan

### 1.1 Kendala utama (dari video, dianalisis ulang 22 Desember 2026)

| Detik video | Kejadian | Arti |
|---|---|---|
| 0:07 | Kasir menekan Validate di POS | Request cetak dikirim |
| 0:12 | Printer masih kosong | Request belum diproses |
| 0:14 | Recents dibuka, kartu dPrinter ada | Aplikasi tidak ditutup |
| 0:16 | dPrinter langsung tampil tanpa splash | Aplikasi melanjutkan, bukan mulai ulang |
| 0:17 | Struk keluar; log `19:28:29 Request masuk dari Odoo` | Request baru diproses saat aplikasi tampil |
| 0:21 | Log 18:59 dan 19:26 masih ada (log hanya di memori) | Proses tidak mati |
| 0:27 | Pengaturan menampilkan **V1.0.2** | Tablet belum memakai 1.0.3 |

**Kesimpulan:** aplikasi **dibekukan Android di latar belakang**, bukan mati. Request tertahan lalu diproses saat aplikasi dibuka.

### 1.2 Akar masalah

| # | Temuan | Bukti | Tingkat keyakinan |
|---|---|---|---|
| A | Rilis 1.0.2 (commit `8763039`, 26 Mei 2026) **belum punya foreground service**; baru ditambahkan 5 Juni (`ef4ab58`), sedangkan label versi tetap 1.0.2 sampai 21 Agustus. | Riwayat git | Kuat; APK di tablet perlu dicek apakah dibangun sebelum atau sesudah 5 Juni |
| B | `versionCode` selalu 1 (pubspec tanpa `+build`; dibuktikan dari metadata hasil build), sedangkan release notes 1.0.2 menulis 13. Bila tablet berisi 13, 1.0.3 ditolak sebagai downgrade. | `output-metadata.json` | Perlu dicek di tablet |

Masalah berikut masih ada di 1.0.3, jadi memasang 1.0.3 saja belum cukup:

| # | Temuan | Lokasi | Dampak |
|---|---|---|---|
| C | Server dimiliki `MainShell`; mati bila Activity dihancurkan atau di-swipe. | `main_shell.dart:251` | Tidak bisa cetak |
| D | Notifikasi "siap menerima print job" tampil walau server tidak jalan: service dinyalakan sebelum Bluetooth tersambung dan tidak dihentikan bila gagal; `START_STICKY` bisa menghidupkan notifikasi tanpa server; tombol Stop hanya menghentikan service. | `main_shell.dart:342-351`, `SdrForegroundService.kt` | Status palsu |
| E | Server hanya menyala bila printer tersambung lebih dulu. Printer mati saat aplikasi dibuka = server tidak pernah menyala. | `main_shell.dart:345` | Tidak bisa cetak |
| F | Auto-start bawaan mati dan tidak ada penerima boot. | `main_shell.dart:307`, manifest | Tidak pulih sesudah reboot |
| G | Plugin: `connect` selalu `false` bila stream lama masih ada (`outputStream == null;` adalah perbandingan, bukan pengosongan). | `PrintBluetoothThermalPlugin.kt:138-142` | Aplikasi dibuka ulang gagal menyambung |
| H | Plugin menulis ke Bluetooth di main thread. | `PrintBluetoothThermalPlugin.kt:157` | Aplikasi macet bila printer lambat atau kertas habis |
| I2 | Plugin tidak menjawab bila izin Bluetooth ditolak (`return` tanpa `result`). | `PrintBluetoothThermalPlugin.kt:83` | Cetak menggantung selamanya |
| J2 | Cek koneksi mengirim spasi ke printer. | `PrintBluetoothThermalPlugin.kt:106` | Tidak boleh dipakai untuk heartbeat |
| K2 | Socket tidak ditutup saat gagal menyambung atau menulis. | `PrintBluetoothThermalPlugin.kt:172,309` | Printer dapat tertahan |
| L2 | POS menyerah pada 5 detik, sedangkan app mencoba menyambung sampai 5 kali (masing-masing maks. 15 detik). | `bluetooth_service.dart:20-23` | POS menampilkan gagal, struk keluar belakangan, risiko cetak ganda |
| M2 | Job tidak diserialkan; tidak ada antrean. | `print_server_service.dart` | Struk bercampur atau hilang |
| N2 | Formatter diambil sekali saat server menyala. | `main_shell.dart:357` | Auto cut, feed, dan karakter per baris baru berlaku setelah server dinyalakan ulang |
| O2b | Sakelar **Langsung Cetak** dan **Layanan Cetak Android** hanya disimpan, tidak pernah dibaca. | `settings_screen.dart:37-60` | Menyesatkan kasir: di video keduanya aktif, sedangkan **Aktifkan Otomatis** mati |

### 1.3 Temuan mutu & rilis

| # | Temuan | Keterangan |
|---|---|---|
| I | Versi tidak seragam | pubspec/`/status`/splash 1.0.3 (hardcoded di 3 tempat); README & release notes 1.0.2. |
| J | Package ID tidak seragam | `applicationId = id.dprinter.mart`, namespace/Kotlin/MethodChannel `id.dretail.sdr_printer_manager`. |
| K | Release memakai kunci **debug** | `build.gradle.kts` → `signingConfig = debug`. Tidak layak untuk distribusi. |
| L | Tidak ada versionCode eksplisit | `pubspec` tanpa `+build`; update APK bisa ditolak/tertimpa. |
| M | Test smoke gagal | `test/widget_test.dart`: timer 3 detik di `SplashScreen` belum selesai saat test berakhir. 47 test lain lulus. `flutter analyze`: bersih. |
| N | File raksasa | `main_shell.dart` 1717 baris, `strings.dart` 1537, `printer_screen.dart` 1419 — logika bisnis bercampur UI. |
| O | Kode warisan | `EscPosHelper` berisi stub yang melempar `StateError`; `extract_comments.py` tidak terpakai. |
| P | Penanganan error | ±40 blok `catch`, sebagian menelan error (`catch (_)`). |
| Q | Keamanan lokal | CORS `*` di semua endpoint; tidak ada token/validasi sumber; payload tidak dibatasi ukurannya. |
| R | Pairing | PIN default `0000` dikirim lewat refleksi (`setPin`/`confirmPairing`) — rapuh antar versi Android. |
| S | Dokumentasi | Draf `docs/` 01 sampai 07 sudah dibuat; CHANGELOG dan panduan kontribusi belum ada; struktur di README usang. |
| U | Layanan cetak Android | `SdrPrintService` hanya broadcast ke `MainActivity`; bila aplikasi tertutup job ditandai selesai tetapi tidak tercetak (P0, pembacaan kode). |
| V | Kontrak mata uang | Modul mengirim `decimals`, app membaca `decimal_places`. |
| T | CI/CD | Tidak ada pipeline build/test. |

### 1.4 Temuan modul Odoo `sdr_print_direct_pos` (v18.0.1.2.0)

Lokasi: `odoo18-staging/sdr_print_direct_pos`. Modul ini adalah sisi klien: JS di PWA POS memanggil `POST {url}/print` ke dPrinter Mart. Bergantung pada `point_of_sale`, `point_of_sale_sdr`, `dretail_backend`.

| # | Temuan | Lokasi | Dampak |
|---|---|---|---|
| O1 | Pesan error dan panduan setup mengajarkan "pastikan app terbuka" / "Tekan Home, biarkan app di background". Itu adalah workaround kendala utama, sudah dilembagakan di UI. | `sdr_print_service.js` (`_directFetch`), `pos_config_views.xml` | Harus diubah setelah Tahap 1; sampai itu, kasir terus mengira ini perilaku normal. |
| O2 | Tidak ada retry atau pemulihan: satu `fetch`; bila `connection refused` langsung gagal. | `sdr_print_service.js:346` | Job pertama setelah app mati selalu hilang. |
| O3 | Timeout memakai `Promise.race` + `setTimeout` yang tidak dibatalkan, dan `fetch` tidak di-abort. | `sdr_print_service.js:351` | Request menggantung di latar belakang, timer bocor. Pakai `AbortController`. |
| O4 | Saat gagal, hook jatuh ke `origPrint` (printer bawaan Odoo). | `pos_store_print_patch.js:75` | Perilaku fallback tidak jelas (dialog cetak/IoT) dan bisa mencetak ganda bila app sebenarnya sudah menerima job. Perlu diuji dan diputuskan. |
| O5 | Tidak ada handshake: POS tidak memanggil `GET /status` saat buka sesi, jadi kasir baru tahu printer mati saat transaksi. Tidak ada cek versi kontrak antara modul dan app. | — | Tidak ada indikator status printer di POS; app dan modul bisa tidak cocok tanpa terdeteksi. |
| O6 | Pengecekan localhost hanya di `printSessionSummary`, tidak di `printOrder`. Skema 2 (proxy server) masih berupa kode yang di-comment. | `sdr_print_service.js:408`, `controllers/main.py` | Perilaku tidak konsisten; kode mati di controller. |
| O7 | **Cetak QRIS tidak tersambung ke app.** Pemanggilnya adalah `sdr_pos_pac_payment` (`pac_qris.js:590`, `_printQRReceipt`), yang mencari service `sdr_print_qris_service`. Service itu **tidak terdefinisi di mana pun** di repo staging (tidak di `sdr_print_direct_pos`, tidak di riwayat git), dan tidak ada panggilan ke `/print-qris`. Akibatnya `printQrisService` selalu `undefined` dan kode jatuh ke cetak HTML bawaan browser. | `pac_qris.js:590-640` vs `print_server_service.dart` (`/print-qris`) | Endpoint `/print-qris` di app tidak pernah dipakai dari staging. Bila di produksi QRIS tercetak lewat dPrinter, ada versi modul yang berbeda dari staging (perlu dicek). |
| O7b | Di `_printQRReceipt`, hasil `printQris` diabaikan: `if (success) return; return;` (kedua cabang sama). Saat gagal tidak ada notifikasi, tidak ada fallback, dan struk QRIS tidak tercetak. | `pac_qris.js:626-630` | Kegagalan cetak QRIS senyap. |
| O7c | `sdr_pos_pac_payment` bergantung pada `sdr_print_direct_pos` (`depends`), tetapi memakai service yang tidak disediakannya. | `__manifest__.py:33` | Ketergantungan semu; kontrak antar modul tidak jelas. |
| O8 | Kode duplikat (`parseNum`, normalisasi currency ada dua kali); blok kosong `else if (company.id) {}`; `_deprecated_sdr_escpos_builder.js` (271 baris) masih di repo, tidak dimuat. | `sdr_print_service.js`, `static/src/js/` | Sulit dirawat. |
| O9 | Logo di-fetch dengan `unique=Date.now()` pada setiap cetak (tanpa cache) lalu di-resize di canvas. | `sdr_print_service.js:313` | Latensi struk bertambah; payload JSON membesar tiap struk. |
| O10 | Tidak ada folder `tests/`, README, atau `docs/`; versi manifest 1.2.0 tanpa changelog. | modul | Tidak memenuhi standar modul lain di repo (mis. `point_of_sale_sdr` punya README, i18n, migrations, security). |
| O11 | Dugaan: Chrome terbaru meminta izin "akses jaringan lokal" untuk request dari situs publik ke `127.0.0.1`. Belum dibuktikan untuk PWA/WebAPK di tablet ini. | perilaku browser | Bila izin ditolak atau tidak muncul, cetak gagal walau app hidup. Masuk bukti Tahap 0. |

### 1.5 Kesenjangan terhadap pedoman Flutter Android (`FLUTTER_ANDROID_DEVELOPMENT_GUIDELINES.md`)

Pedoman bersifat "gunakan seperlunya, hindari overengineering"; kesenjangan di bawah dinilai proporsional terhadap aplikasi ini (print server, ±8 layar).

| Area pedoman | Kondisi sekarang | Tindakan |
|---|---|---|
| §3–4 Struktur feature-based + clean | Berbasis layer: `screens/ providers/ services/ utils/`. Logika bisnis di UI. | Migrasi bertahap ke `app/ core/ features/` untuk fitur yang disentuh (lihat Tahap 4); tidak perlu semua layer di fitur sederhana. |
| §5–6 Riverpod + DI | Riverpod dipakai, tetapi service dibuat dan dimiliki widget; ada state global (`langNotifierInstance`, `S` statis). | Service via provider, tanpa state global. |
| §7 Dio | Aplikasi ini **server**, bukan klien API. | **Tidak menambah Dio.** Catat di ADR sebagai penyimpangan sadar (hindari dependency tak perlu). |
| §9 Error handling | Pesan mentah (`e.toString()`) dikirim ke respons HTTP dan toast; `debugPrint` sebagai log. | Hierarki error + pesan ramah; log lewat `crash_log_service`. |
| §10 GoRouter | `Navigator.push` di 10 tempat. | Putuskan di ADR (opsional untuk 8 layar). |
| §11 Tema/UI | 122 pemakaian `Color(0x...)` di luar `colors.dart`; tidak ada `core/theme`. | Tema terpusat (`app_theme/app_colors/app_dimensions`). |
| §12.3 Izin saat dibutuhkan | Semua izin diminta di onboarding awal. | **Penyimpangan sadar** (service latar belakang harus siap sebelum dipakai) → catat di ADR; jelaskan alasan tiap izin ke pengguna. |
| §13 Keamanan | CORS `*`; kunci debug untuk rilis; tidak ada secret di kode. | Lihat Tahap 3. |
| §15 Environment | Tidak ada flavor. | Flavor `dev`/`prod` dengan `applicationIdSuffix` agar bisa berdampingan di tablet uji. |
| §17 Testing | 47 unit test ESC/POS lulus; test widget rusak; tak ada test server/service, `integration_test/`, atau Mocktail. | Lihat Tahap 5. |
| §18 Lint & format | `flutter analyze` bersih; **`dart format` belum dijalankan** (35 dari 56 file berubah). | Jalankan formatter sekali dalam commit terpisah. |
| §19 Git | Hanya branch `main`; commit konvensional sudah baik; tanpa tag. | Tambah `develop`, `feature/*`, tag rilis. |
| §20 Play Store | Rilis APK ber-split, kunci debug, tanpa privacy policy/Data Safety. | Jalur distribusi diputuskan dulu (lihat pertanyaan terbuka); bila Play: AAB, signing, deklarasi foreground service, tinjau izin `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` dan lokasi terhadap kebijakan terbaru. |

---

## 2. Ceklis bertahap

### Tahap 0 — Pastikan di tablet (P0, tanpa mengubah kode)

- [ ] Kumpulkan data perangkat semua outlet: company, cabang, jenis (HP/tablet), merek, model, versi Android, RAM, versi Chrome, versi dPrinter, printer, ukuran kertas.
- [ ] Tetapkan Android minimum dari data itu, termasuk versi yang masih didukung Chrome untuk PWA.
- [ ] Pilih perangkat uji yang mewakili (dokumen 06 bagian 6.3).
- [ ] Baca `versionCode` dan tanggal pasang: `adb shell dumpsys package id.dprinter.mart | grep -E "versionCode|versionName|lastUpdateTime"`.
- [ ] Cek apakah APK terpasang punya foreground service: `adb shell dumpsys package id.dprinter.mart | grep -i foreground`.
- [ ] Ulangi kejadian di video pada 1.0.2, lalu pada 1.0.3, dengan aplikasi di latar 1, 10, dan 30 menit.
- [ ] Uji tambahan 1.0.3: swipe dari recents, reboot, printer mati saat aplikasi dibuka.

Sebelum memasang 1.0.3, catat pengaturan printer. Pemasangan bisa menuntut uninstall (beda `versionCode` atau kunci tanda tangan), dan uninstall menghapus pengaturan.

**Kriteria selesai:** kesimpulan 1.1 dan temuan A, B terbukti atau dibantah.

### Tahap 1a — Rilis 1.0.4: perbaikan berisiko rendah (P0)

- [x] `version: 1.0.4+14`; versi di kode satu sumber dan dijaga test.
- [x] Server menyala tanpa menunggu Bluetooth (E).
- [x] Notifikasi jujur, Stop menghentikan server, peringatan bila layanan terhenti (D).
- [x] Plugin: sambung ulang, thread latar, selalu menjawab, socket ditutup (G, H, I2, K2).
- [x] Job diserialkan (M2).
- [x] Batas waktu 4 detik, tanpa kirim ulang bila status tidak pasti (L2).
- [x] Formatter mengikuti pengaturan terbaru (N2).
- [x] Auto-start aktif secara bawaan. Perangkat yang pernah mematikannya tetap mati.
- [x] Dua sakelar tak berpengaruh dihapus (O2b).
- [x] Server tetap hidup saat aplikasi di-swipe dari recents (C); diajukan dari 1.1.0.
- [x] Troubleshoot: hasil pemeriksaan kini tampil (sebelumnya selalu kembali ke "belum dicek"), ditambah server, baterai, dan latar belakang.
- [x] Merek, model, dan versi Android di log diagnosis. Tidak ditampilkan di `/status` karena dapat dibaca halaman web mana pun.
- [x] Pintasan auto-start Infinix, Tecno, itel (belum diuji di perangkatnya).
- [x] Test server, layanan Bluetooth, dan monitor; test splash diperbaiki.
- [ ] Buat keystore rilis dan putuskan jadwal uninstall sekali di tiap outlet.
- [ ] Uji dengan printer nyata: M01 sampai M07.
- [ ] Panduan auto-start untuk merek lain dari data outlet.
- [ ] Pilot di beberapa outlet.

**Kriteria selesai:** skenario di video lulus 10/10 dengan aplikasi di latar 30 menit, pada minimal satu HP dan satu tablet dari merek berbeda.

### Tahap 1b — Rilis 1.1.0: cetak tanpa UI (P0)

- [ ] Prototipe: engine Flutter headless di foreground service (ADR-03), diuji di perangkat dari minimal tiga merek, termasuk RAM kecil.
- [ ] Jalankan engine dari service, bukan dari Activity, agar hidup setelah boot.
- [ ] Penerima boot dan pembaruan aplikasi (F).
- [ ] `SdrPrintService`: jangan tandai selesai sebelum tercetak (U).
- [ ] Indikator kesiapan dan izin di beranda.
- [ ] Tata letak adaptif HP dan tablet, portrait dan landscape (wajib untuk tablet Android 16).

**Kriteria selesai:** swipe dari recents dan reboot lulus 10/10.

### Tahap 2 — Keandalan cetak (P0/P1)

- [ ] Heartbeat Bluetooth (tanpa mengirim byte ke printer, J2; cek koneksi tiap N detik; reconnect di latar belakang dengan backoff dan batas).
- [ ] Antrean cetak persisten (job disimpan; retry otomatis saat printer kembali; deduplikasi per `order name`).
- [ ] Respons HTTP bermakna: `202 queued` / `503 printer offline` + kode error terdokumentasi; PWA menampilkan pesan jelas.
- [ ] Serialisasi job (satu per satu) agar dua struk tidak bertabrakan di Bluetooth.
- [ ] Batas ukuran body dan validasi skema payload (`odoo_json`, `session_summary`, `qris`, `text`, `escpos`).
- [ ] Cash drawer: pastikan urutan buka-laci tidak memblokir response (timeout, tidak `await` lama di handler).
- [ ] Metrik di log: durasi job, jumlah retry, alasan gagal.

### Tahap 3 — Keamanan & jaringan (P1)

- [ ] Putuskan bind `127.0.0.1` vs `0.0.0.0`; bila LAN: token/PIN pairing dengan Odoo, daftar origin yang diizinkan.
- [ ] Ganti CORS `*` dengan allowlist origin domain Odoo/PWA; pertahankan `Access-Control-Allow-Private-Network` untuk preflight.
- [ ] Rate limit dan batas ukuran request.
- [ ] Tidak mencatat data pelanggan sensitif di log aplikasi; atur retensi riwayat.
- [ ] Ganti penandatanganan release dari kunci debug ke keystore rilis (disimpan di luar repo).
- [ ] Review pairing PIN `0000` (opsi manual bila gagal); uji di Android 12–15.
- [ ] Jalankan review keamanan 20 poin sebelum rilis.

### Tahap 4 — Kualitas kode & UX, sesuai pedoman Flutter (P1/P2)

- [ ] Jalankan `dart format .` sekali dalam commit tersendiri (tanpa perubahan perilaku), lalu jadikan syarat CI.
- [ ] Tulis `docs/adr/0001-adopsi-pedoman-flutter-android.md`: apa yang diikuti dan penyimpangan sadar (tanpa Dio, izin di onboarding, GoRouter opsional).
- [ ] Siapkan kerangka `app/ core/ features/` dan pindahkan fitur per fitur saat disentuh (printer, server, riwayat, pengaturan); bukan big-bang.
- [ ] Tema terpusat `core/theme/`; ganti `Color(0x...)` yang tersebar.
- [ ] Hierarki error (jaringan/Bluetooth/validasi/tak terduga) + pesan pengguna yang ramah; hentikan `e.toString()` ke respons HTTP dan toast.
- [ ] Pecah `main_shell.dart` (logika cetak/PDF/server → service/controller; UI → widget).
- [ ] Satu sumber kebenaran versi: baca dari `package_info_plus`, hapus hardcode (`/status`, splash).
- [ ] Samakan package ID (`applicationId` vs namespace) — putuskan dan migrasikan dengan aman (data lama tidak boleh hilang).
- [ ] Hapus `EscPosHelper` stub dan `extract_comments.py`; rapikan catch yang menelan error.
- [ ] Splash: kurangi delay 3 detik tetap (muat state nyata).
- [ ] Beranda: indikator status jelas (Server · Bluetooth · Foreground service · Izin), tombol "Perbaiki" per masalah.
- [ ] Layar log: filter, ekspor, dan tombol salin untuk dukungan lapangan.
- [ ] Lokalisasi: pindahkan `strings.dart` ke ARB/`flutter_localizations`.

### Tahap 5 — Pengujian (P1)

- [ ] Perbaiki `widget_test.dart` (matikan timer splash atau injeksi delay; `pumpAndSettle`).
- [ ] Unit test: parsing payload, formatter struk (58/80/100 mm), antrean, state machine Bluetooth (dengan fake).
- [ ] Test integrasi server: `shelf` handler dengan fake `SdrBluetoothService` (semua endpoint, error path).
- [ ] Golden/uji visual struk (output byte ESC/POS vs fixture).
- [ ] Uji perangkat nyata (matriks): Android 10/12/14 × merek (Xiaomi/Oppo/Samsung) × printer 58/80 mm.
- [ ] Skenario uji lapangan tertulis (UAT) dengan kasir: shift penuh, banyak transaksi beruntun, printer mati-hidup, kertas habis.
- [ ] Target cakupan minimal ditetapkan (mis. ≥70% di lapisan service/formatter).

### Tahap 5b — Modul Odoo `sdr_print_direct_pos` (P0/P1, dikerjakan di repo Odoo, terpisah dari app)

Tahap A (bersamaan dengan Tahap 1 app):
- [ ] Tetapkan **kontrak API v1** (`docs/api.md` di app): payload, kode error, header `X-SDR-Contract`. Modul dan app memeriksanya.
- [ ] `GET /status` saat sesi POS dibuka dan berkala (mis. 30 dtk): tampilkan indikator printer (hijau/merah) di POS.
- [ ] Ganti timeout `Promise.race` dengan `AbortController`; bersihkan timer.
- [ ] Retry terbatas untuk `connection refused`/timeout (backoff pendek, maks 2–3 kali); sertakan ID job idempoten agar tidak tercetak ganda.
- [ ] Putuskan perilaku fallback `origPrint` saat gagal (tampilkan tombol "Cetak ulang" daripada jatuh diam-diam ke printer bawaan).
- [ ] Setelah Tahap 1 lulus: ubah pesan error dan teks "Cara Setup" (hapus "tekan Home, biarkan app di background", ganti dengan status nyata dan langkah pemulihan).
- [ ] Opsi "bangunkan app" bila tetap gagal: tombol di POS yang membuka dPrinter lewat intent/App Link (uji di PWA; fallback saja, bukan solusi utama).

Tahap B:
- [ ] Hapus kode mati: `_deprecated_sdr_escpos_builder.js`, blok kosong, komentar Skema 2 di `controllers/main.py` (atau pindah ke branch/ADR).
- [ ] Gabungkan `parseNum`/normalisasi currency ke satu helper; samakan pengecekan URL di semua jalur cetak.
- [ ] Cache logo (hapus `Date.now()`), kirim logo sekali per sesi atau minta app menyimpannya.
- [ ] Selesaikan jalur QRIS (O7): cek apakah `sdr_print_qris_service` ada di branch/produksi. Bila tidak, implementasikan di `sdr_print_direct_pos` (`printQris` → `POST /print-qris`, memakai URL, timeout, retry, dan handshake yang sama dengan `/print`) dan daftarkan sebagai service.
- [ ] Perbaiki `_printQRReceipt` di `sdr_pos_pac_payment`: tangani `success === false` (notifikasi + tombol cetak ulang atau fallback yang jelas), dan satukan kontrak payload (`store_name`, `formatted_amount`, `qr_image_base64`, `order_id`, `date_str`) dengan `buildQRISReceipt` di app.
- [ ] Uji ujung ke ujung: bayar QRIS (mode test) → struk QRIS tercetak di printer Bluetooth tanpa dialog browser.
- [ ] Tambah `README.md`, `CHANGELOG`, `i18n/`, `tests/` (tour/JS test untuk normalisasi payload; unit test Python untuk onchange/settings), dan naikkan versi manifest.
- [ ] Review `depends` (`point_of_sale_sdr`, `dretail_backend`): jelaskan alasan atau kurangi ketergantungan.
- [ ] Rilis modul dan app berurutan: app yang kompatibel mundur dulu, baru modul.

### Tahap 6 — Dokumentasi standar pengembangan (P1)

- [x] Draf dokumen 01 sampai 07 di `docs/`.
- [ ] Konfirmasi isi bertanda To be confirmed dan [Target] bersama pemilik produk.
- [ ] `README.md` diperbarui: versi, struktur nyata, hapus fitur yang tidak ada, skema jaringan.
- [ ] `CHANGELOG.md`, menggantikan `RELEASE_NOTES_v1.0.2.md`.
- [ ] `docs/adr/` (lokasi server, skema jaringan, adopsi pedoman, penandatanganan).
- [ ] `CONTRIBUTING.md`.
- [ ] Panduan pengguna PDF berlogo dRetail (dibuat setelah Tahap 1, dengan tangkapan layar).

### Tahap 7 — Rilis & operasi (P2)

- [ ] CI (analyze, test, build APK) pada setiap PR.
- [ ] Penomoran: naikkan ke `1.1.0+<versionCode>`; tag git `v1.1.0`.
- [ ] Rilis bertahap: outlet pilot (merek berbeda, HP dan tablet) → satu company → semua company.
- [ ] Pemantauan pasca-rilis 1–2 minggu (log kegagalan cetak, laporan kasir).
- [ ] Mekanisme crash/log dikumpulkan (`crash_log_service` → ekspor/kirim manual).

---

## 3. Urutan eksekusi yang disarankan

1. Tahap 0: cek tablet di video dan data perangkat outlet.
2. Tahap 1a: rilis 1.0.4 ke beberapa outlet pilot dengan merek berbeda, termasuk satu yang memakai HP.
3. Tahap 1b dan 2: rilis 1.1.0.
4. Tahap 5b gelombang A sesudah kontrak API stabil.
5. Tahap 3, 4, 5, 6 menyertai setiap rilis; Tahap 7 untuk perluasan ke semua toko.

## 4. Gerbang Go-Live (semua wajib ✔)

| Gerbang | Status |
|---|---|
| 3 skenario (ditutup, reboot, idle) lulus 10/10 di setiap perangkat pada matriks (dokumen 06 bagian 6.3) | ✖ |
| Tidak ada job hilang saat printer mati lalu hidup | ✖ |
| Release ditandatangani keystore rilis | ✖ |
| Poin keamanan fail ditutup atau diterima tertulis | ✖ |
| Test suite lulus penuh | ✖ |
| QRIS tercetak lewat dPrinter | ✖ |
| UAT kasir ditandatangani | ✖ |
| Rencana rollback diuji | ✖ |

## 5. Pertanyaan terbuka (butuh keputusan Anda)

1. Skema jaringan: tetap **1 perangkat (localhost)** atau perlu cetak dari perangkat lain (LAN)?
2. Package ID final: `id.dprinter.mart` atau `id.dretail.sdr_printer_manager`? (Mengubahnya membuat aplikasi baru di perangkat.)
3. Ada akses ke tablet kasir (adb/remote debug Chrome) untuk Tahap 0?
4. Distribusi APK: sideload manual atau Play Store/MDM? Menentukan penandatanganan dan pembaruan.
5. Daftar perangkat dan printer di semua outlet, sebagai dasar Android minimum dan matriks uji.
6. Siapa pemilik rilis modul Odoo, dan apakah modul boleh diubah bersamaan dengan app (perubahan di repo Odoo butuh jalurnya sendiri: branch, review, deploy staging)?
7. `sdr_print_qris_service` (dipakai `sdr_pos_pac_payment`) ada di branch atau server produksi? Di staging tidak ada. Apakah QRIS di toko saat ini tercetak lewat dPrinter atau lewat dialog browser?
8. Bila diubah, apakah kontrak payload `odoo_json` harus tetap kompatibel dengan versi app lama yang sudah terpasang di toko?
