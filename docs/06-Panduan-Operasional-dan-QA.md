# Dokumen 06: Panduan Operasional, Keamanan 20 Poin & QA

| Atribut Dokumen | Keterangan |
|---|---|
| **Nama Aplikasi** | dPrinter Mart |
| **Kode Dokumen** | `DPM-DOC-06-OPS-QA` |
| **Versi Aplikasi** | 1.0.4 (belum dirilis) |
| **Acuan** | [07 Checklist](07-Checklist-Pengembangan-dan-Kesiapan-Produksi.md) |
| **Posisi Checklist** | Operasional, keamanan, dan QA (nomor checklist: To be confirmed) |
| **Tanggal Pembaruan** | 22 Desember 2026 |
| **Status** | Draf; uji perangkat belum dijalankan |
| **Penyusun** | Tim Pengembang dRetail (PT Sarana Digital Ritel) |

---

## 1. Prasyarat

Tablet/HP Android 7.0 (API 24) ke atas sesuai bawaan Flutter 3.44.1 (README masih menulis API 21), printer thermal Bluetooth ESC/POS (58/80/100 mm), Odoo 18 dengan modul `sdr_print_direct_pos`, Flutter SDK ^3.5 untuk build.

## 2. Runbook Instalasi & Upgrade

### 2.1 Build

```bash
flutter pub get
```

```bash
flutter build apk --release
```

Hasil di `build/app/outputs/flutter-apk/`. 

**Kunci rilis.** Buat sekali, lalu simpan cadangannya di tempat aman. Kehilangan kunci berarti aplikasi tidak dapat diperbarui tanpa uninstall.

```bash
keytool -genkey -v -keystore android/dprinter-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias dprinter
```

Salin `android/key.properties.example` menjadi `android/key.properties` dan isi. Tanpa berkas itu, build rilis memakai kunci debug dan menampilkan peringatan.

### 2.2 Pasang di tablet
1. Pasang APK.
2. Berikan semua izin di onboarding, termasuk abaikan optimasi baterai dan auto-start merek.
3. Pairing dan pilih printer.
4. Pastikan **Aktifkan Otomatis** menyala (bawaan sejak 1.0.4).
5. Tekan aktifkan printer, lalu tes cetak.
6. Tekan Home, pakai POS minimal 1 menit, buka dPrinter, lalu jalankan **Troubleshoot > Jalankan semua**. Ketujuh pemeriksaan harus hijau.

### 2.3 Modul Odoo
Upgrade di staging lebih dulu, tutup sesi POS, muat ulang PWA.

### 2.4 Rollback
Simpan APK versi sebelumnya. Versi lebih rendah tidak bisa dipasang di atas versi lebih tinggi tanpa uninstall, dan uninstall menghapus pengaturan.

## 3. Konfigurasi Awal di Odoo

POS > Pengaturan: aktifkan **PoS Direct Print**, URL `http://127.0.0.1:8080`, timeout 5, auto print sesuai kebutuhan. Tutup sesi aktif sebelum mengubah.

## 4. Pemecahan Masalah

| Gejala | Tindakan sementara (versi 1.0.3) |
|---|---|
| Tidak bisa cetak sampai aplikasi dibuka | Buka dPrinter, pastikan server aktif, tekan Home, jangan swipe dari recents |
| Tidak cetak sesudah restart tablet | Buka dPrinter sekali |
| Server aktif tetapi gagal cetak | Cek daya printer dan Bluetooth; pastikan printer tidak dipakai perangkat lain |
| Layanan mati sendiri | Matikan optimasi baterai; izinkan auto-start |
| Struk QRIS memunculkan dialog browser | Keterbatasan diketahui (dokumen 07, O7) |

## 5. Keamanan

### 5.1 Posisi
Status memakai standar 20 poin dRetail berdasarkan pembacaan kode 22 Desember 2026. Belum ada review formal. Dokumen ini tidak menyatakan sistem aman.

### 5.2 Lingkup & Asumsi
Lingkup: aplikasi Android dan antarmuka cetaknya. Di luar lingkup: server Odoo dan infrastruktur.

### 5.3 Status 20 Poin

| No | Poin | Status | Bukti | Tindak lanjut |
|---|---|---|---|---|
| 1 | Hide API keys | needs_confirmation | Tidak terlihat key pada berkas yang dibaca; belum dipindai penuh | Pindai repo |
| 2 | Environment variables | na | Tidak ada konfigurasi env | |
| 3 | Protect admin routes | fail | `/test-print` dan `/print` tanpa autentikasi | Token |
| 4 | Correct authentication | fail | Tidak ada autentikasi HTTP | Token |
| 5 | User access | na | Tidak ada akun pengguna | |
| 6 | Form and upload validation | fail | JSON rusak ditolak 400 sejak 1.0.4; ukuran dan skema belum dibatasi | Batas ukuran dan skema |
| 7 | Prevent XSS | na | Tidak merender HTML dari input | |
| 8 | Rate limiting | fail | Tidak ada | Batasi dan antrekan |
| 9 | Secure API endpoints | fail | Semua app di perangkat dapat memanggil | Token dan origin |
| 10 | CORS | fail | `*` di `print_server_service.dart` | Allowlist |
| 11 | Security headers | needs_confirmation | Hanya header CORS | Tentukan yang relevan |
| 12 | Debug off | needs_confirmation | `debugPrint` aktif; konfigurasi kunci rilis siap, kuncinya belum dibuat | Buat keystore, saring log |
| 13 | Update dependencies | needs_confirmation | Belum diperiksa | `flutter pub outdated` |
| 14 | Remove unused packages | needs_confirmation | Belum diperiksa | Audit `pubspec.yaml` |
| 15 | Exposed files | needs_confirmation | APK belum diperiksa | Periksa isi APK |
| 16 | Secure database | na | Tidak ada database | |
| 17 | Password hashing | na | Tidak menyimpan kata sandi | |
| 18 | Secrets in git history | needs_confirmation | Belum dipindai | Pindai riwayat |
| 19 | Full audit | needs_confirmation | Belum ada audit | Review sebelum rilis |
| 20 | Evidence rule | needs_confirmation | Bukti berupa pembacaan kode | Lampirkan log uji |

Ringkasan: pass 0, fail 6, na 5, needs_confirmation 9 (total 20).

## 6. QA

### 6.1 Uji Otomatis (22 Desember 2026, 1.0.4)

| Pemeriksaan | Hasil |
|---|---|
| `flutter analyze` | Tanpa temuan |
| `flutter test` | 68 lulus, 0 gagal |
| Cakupan baru | Antrean dan batas waktu Bluetooth, semua jalur server lewat HTTP, monitor latar belakang, konsistensi versi |
| Uji emulator | HP Android 17, build rilis, tanpa printer: lihat tabel di bawah |
| Printer Bluetooth nyata | Belum diuji |

| Skenario di emulator | Hasil |
|---|---|
| Aplikasi dibuka, printer mati | Server menyala sendiri; status "Menunggu Printer" |
| POS mencetak saat printer mati | HTTP 503 dalam 4,0 sampai 4,2 detik, di bawah timeout POS 5 detik |
| Di latar belakang 71 detik | Server tetap menjawab; jeda terpanjang 2 detik |
| Ditutup dari recents | Proses tetap hidup dan server tetap menjawab |
| Dibuka lagi | Melanjutkan sesi yang sama |
| Tombol Stop di notifikasi | Server dan service berhenti; beranda menampilkan "Printer Tidak Aktif" |
| Proses dimatikan | Muncul notifikasi "Layanan cetak terhenti" |

Emulator tidak meniru penghemat baterai merek seperti Xiaomi atau Oppo, sehingga matriks 6.3 tetap wajib.

### 6.2 Uji Manual (belum dijalankan)

| Kode | Skenario | Harapan |
|---|---|---|
| M01 | Cetak dengan aplikasi di latar | Struk keluar |
| M02 | Aplikasi di-swipe dari recents | Struk keluar **[Target]** |
| M03 | Sesudah reboot | Struk keluar **[Target]** |
| M04 | Idle 30 menit, layar mati | Struk keluar |
| M05 | Printer mati lalu hidup | Job tidak hilang **[Target]** |
| M06 | 10 transaksi beruntun | 10 struk, urut, tanpa ganda |
| M07 | Laci: sebelum, sesudah, mati | Sesuai pengaturan |
| M08 | Session summary | Angka sama dengan POS |
| M09 | QRIS | Tercetak tanpa dialog **[Target]** |
| M10 | 58 mm dan 80 mm | Tidak terpotong |
| M11 | Cetak PDF lewat layanan Android saat aplikasi ditutup | Tercetak **[Target]** |

### 6.3 Matriks Perangkat (belum dijalankan)

Isi akhir mengikuti data perangkat outlet. Usulan minimum sebelum rilis luas:

| Kelompok | Contoh | Alasan |
|---|---|---|
| Xiaomi, Redmi, Poco | Tablet dan HP | Penghemat baterai ketat |
| Samsung | Tablet dan HP | Banyak dipakai; fitur aplikasi tidur |
| Oppo, Realme, Vivo | HP | Auto-start tertutup secara bawaan |
| Infinix, Tecno, Advan | HP atau tablet murah | RAM kecil; belum ada pintasan auto-start |

Sebaran wajib: Android terendah yang didukung, 12, 14, dan 16; RAM kecil; HP dan tablet; kertas 58 dan 80 mm; minimal dua merek printer. M01 sampai M06 dijalankan pada setiap perangkat.

### 6.4 Perbaikan diagnosis
Rekam merek tablet, versi Android, versi Chrome, model printer, jam kejadian, dan log.
