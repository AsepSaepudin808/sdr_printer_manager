# Dokumen 01: Business Requirements Document (BRD), Functional Specification Document (FSD) & User Stories

| Atribut Dokumen | Keterangan |
|---|---|
| **Nama Aplikasi** | dPrinter Mart (`sdr_printer_manager`) |
| **Kode Dokumen** | `DPM-DOC-01-BRD-FSD` |
| **Versi Aplikasi** | 1.0.4 (belum dirilis) |
| **Platform** | Android (Flutter) + Odoo 18.0 Community POS (PWA) |
| **Acuan** | [02 TDD](02-TDD-Arsitektur-dan-Spesifikasi-Teknis.md), [04 API](04-Spesifikasi-API-dan-Titik-Ekstensi.md), [05 UI/UX](05-Desain-UI-UX.md), [07 Checklist](07-Checklist-Pengembangan-dan-Kesiapan-Produksi.md) |
| **Posisi Checklist** | No. 1 (BRD), 6 sampai 7 (FSD), 8 (user stories), 12 (business rules) dalam checklist dokumen pengembangan dRetail; digabung dalam satu file |
| **Tanggal Pembaruan** | 22 Desember 2026 |
| **Status** | Draf; disusun dari kode dan video lapangan, belum dikonfirmasi pemilik produk |
| **Penyusun** | Tim Pengembang dRetail (PT Sarana Digital Ritel) |

Penanda **[Target]** = belum ada di kode, direncanakan. Tanpa penanda = perilaku versi 1.0.4 menurut kode.

---

## 1. Tujuan Bisnis (BRD)

### 1.1 Latar Belakang & Pernyataan Masalah

Merchant dRetail memakai POS Odoo 18 sebagai PWA di tablet Android dan mencetak struk ke printer thermal Bluetooth. Browser tidak dapat mengendalikan printer Bluetooth secara langsung, sehingga dPrinter Mart bertindak sebagai server cetak lokal tanpa IoT Box.

Kendala lapangan (video 21 Desember 2026): struk tidak tercetak sampai dPrinter Mart dibuka lebih dulu. Kasir harus berpindah aplikasi di tengah antrean.

### 1.2 Sasaran Bisnis

1. **Cetak tanpa membuka aplikasi:** setelah disiapkan sekali, struk tercetak walau dPrinter tidak di layar, termasuk sesudah tablet dinyalakan ulang. **[Target]**
2. **Tidak ada struk hilang:** job yang gagal disimpan dan dapat dicetak ulang. **[Target]**
3. **Status terlihat:** kasir tahu printer siap atau tidak sebelum transaksi. **[Target]**
4. **Tanpa perangkat tambahan:** satu tablet atau HP, satu printer.
5. **Berlaku di semua outlet:** multi-company dan multi-branch, dengan merek, ukuran layar, versi Android, dan printer yang berbeda-beda. Tidak ada perilaku yang hanya benar di satu model perangkat. **[Target]**

Ukuran keberhasilan (usulan, perlu persetujuan): 100% struk tercetak pada uji 3 skenario (aplikasi ditutup, reboot, idle 30 menit), 10 dari 10 percobaan.

### 1.3 Ruang Lingkup

| Termasuk | Tidak termasuk |
|---|---|
| Struk penjualan lengkap dan ringkas | Printer Wi-Fi dan USB (ada di layar pengaturan, belum dinyatakan didukung: To be confirmed) |
| Session summary dan struk QRIS PAC | iOS |
| Cetak teks, gambar, PDF, dan lewat layanan cetak Android | Label barcode |
| Laci kasir | Cetak dari perangkat lain lewat LAN (skema 2, To be confirmed) |

## 2. Profil Pengguna

| Pengguna | Kebutuhan |
|---|---|
| Kasir | Struk keluar otomatis; pesan jelas bila gagal |
| Admin merchant | Menyiapkan printer, URL, dan auto print di Odoo |
| Tim support dRetail | Log dan status untuk diagnosis jarak jauh |

## 3. Spesifikasi Fungsional per Layar (FSD)

### 3.1 Beranda
Status printer dan server, tombol aktifkan/nonaktifkan, pilih printer, port (1024 sampai 65535, bawaan 8080), tes cetak pendek dan lengkap, log aktivitas, opsi **Aktifkan Otomatis** (bawaan aktif).

### 3.2 Pindai dan Koneksi Printer
Daftar perangkat terpasang dan hasil pindai; pairing dengan PIN `0000`; pelepasan pairing; bantuan troubleshooting.

### 3.3 Pengaturan Printer
Ukuran kertas (58/80/100 mm), karakter per baris, feed tambahan, auto cut, mode laci kasir, laci kasir pada session summary, cetak QRIS.

### 3.4 Pengaturan Aplikasi
Bahasa (ID/EN), pintasan pengaturan cetak Android, kirim log, reset data. Sakelar **Langsung Cetak** dihapus di 1.0.4 karena tidak pernah berpengaruh.

### 3.5 Teks, Gambar, PDF, Statistik
Cetak teks bebas, gambar dari galeri, PDF per halaman; riwayat cetak (maksimal 500 entri) dengan filter tanggal.

### 3.6 Odoo POS
Pengaturan POS **PoS Direct Print**: URL, timeout (bawaan 5 detik), auto print. Notifikasi berhasil atau gagal di POS. Indikator status printer di POS **[Target]**.

## 4. Aturan Bisnis (BR)

| Kode | Aturan |
|---|---|
| BR-01 | Server dapat aktif setelah printer dipilih, walau printer belum menyala; printer disambungkan otomatis. |
| BR-02 | Laci kasir dibuka sebelum atau sesudah cetak hanya untuk struk penjualan, sesuai pengaturan. |
| BR-03 | Laci kasir pada session summary mengikuti pengaturan terpisah. |
| BR-04 | Bila cetak QRIS dimatikan, permintaan dijawab `ok` tanpa mencetak. |
| BR-05 | Pengaturan POS Direct Print terkunci selama ada sesi POS aktif. |
| BR-07 | Pengaturan printer, ukuran kertas, dan izin berlaku per perangkat; pengaturan Direct Print berlaku per POS (`pos.config`) sehingga tiap cabang dapat berbeda. |
| BR-08 | Perangkat yang belum siap cetak harus menampilkan sebabnya, tidak boleh terlihat siap. **[Target]** |
| BR-06 | Satu order tidak boleh tercetak ganda akibat retry. **[Target]** |

## 5. User Stories & Kriteria Penerimaan

| Kode | Sebagai | Saya ingin | Kriteria penerimaan |
|---|---|---|---|
| US-01 | Kasir | struk tercetak tanpa membuka dPrinter | Dengan aplikasi ditutup dari recents, validasi pembayaran menghasilkan struk. **[Target]** |
| US-02 | Kasir | printer siap sesudah tablet dinyalakan | Sesudah reboot, tanpa membuka aplikasi, struk tercetak. **[Target]** |
| US-03 | Kasir | tahu bila cetak gagal | POS menampilkan sebab dan tombol cetak ulang. **[Target]** |
| US-04 | Kasir | mencetak struk QRIS | Struk berisi QR, nominal, ID, dan tanggal keluar di printer Bluetooth tanpa dialog browser. **[Target]** |
| US-05 | Kasir | mencetak session summary saat tutup sesi | Ringkasan penjualan, pembayaran, dan kas tercetak. |
| US-06 | Admin | mengatur ukuran kertas | Struk rapi pada 58 dan 80 mm. |
| US-08 | Kasir dengan HP | memakai semua fungsi di layar kecil | Tidak ada tombol terpotong pada lebar 360 dp dan font sistem besar. **[Target]** |
| US-09 | Support | tahu kondisi perangkat outlet tanpa datang | Laporan diagnosis memuat merek, model, versi Android, versi aplikasi, izin, dan status printer. **[Target]** |
| US-07 | Support | mengambil log | Log dapat dikirim dari Pengaturan. |

## 6. Keamanan

Data struk (nama toko, kasir, item, nominal) diproses dan riwayatnya disimpan di perangkat. Status kontrol keamanan ada di [06 bagian 5](06-Panduan-Operasional-dan-QA.md).

## 7. Belum Diputuskan

Daftar lengkap ada di [07 bagian 5](07-Checklist-Pengembangan-dan-Kesiapan-Produksi.md).
