# Dokumen 05: Desain UI/UX & Katalog Layar

| Atribut Dokumen | Keterangan |
|---|---|
| **Nama Aplikasi** | dPrinter Mart |
| **Kode Dokumen** | `DPM-DOC-05-UIUX` |
| **Versi Aplikasi** | 1.0.4 (belum dirilis) |
| **Acuan** | [01 FSD](01-BRD-dan-FSD-Spesifikasi-Fungsional.md) |
| **Posisi Checklist** | Desain UI/UX (nomor checklist: To be confirmed) |
| **Tanggal Pembaruan** | 22 Desember 2026 |
| **Status** | Draf; katalog dari kode, belum ada tangkapan layar |
| **Penyusun** | Tim Pengembang dRetail (PT Sarana Digital Ritel) |

---

## 1. Prinsip Desain

1. Status siap atau tidak terlihat dalam satu pandangan.
2. Setiap masalah punya tombol perbaikan.
3. Bahasa kasir, tanpa istilah teknis atau pesan exception mentah. **[Target]**
4. Setup sekali; pemakaian harian tanpa membuka aplikasi. **[Target]**

## 2. Warna, Tipografi, Ikon

| Token | Nilai |
|---|---|
| primary | `#2BBCC4` |
| dark | `#2C3E50` |
| success | `#06C270` |
| danger | `#FF3B30` |
| background | `#F4F7FC` |
| purple, teal | `#7B2FBE`, `#008080` |

Material 3, tema terang, ikon Material. Token ada di `utils/colors.dart`, tetapi banyak warna masih ditulis langsung. Warna merek resmi dRetail `#213A63` berbeda dari primary aplikasi: keputusan diperlukan (To be confirmed).

## 3. Status Kesiapan di Beranda **[Target]**

| Indikator | Hijau | Merah dan tombol |
|---|---|---|
| Layanan cetak | Berjalan | Nyalakan |
| Printer | Tersambung | Pilih / sambungkan ulang |
| Izin | Lengkap | Perbaiki |
| Baterai dan auto-start | Diizinkan | Buka pengaturan |
| Antrean | Kosong | Cetak ulang |

## 4. Pola Komponen

Kartu status, kartu printer, baris statistik, kartu port, kartu tes cetak, kartu log, bottom sheet onboarding izin, SnackBar melayang hijau atau merah.

## 5. Katalog Layar

| Layar | Berkas | Isi |
|---|---|---|
| Splash | `splash_screen.dart` | Logo, versi, jeda 1,5 detik |
| Beranda dan navigasi bawah | `main_shell.dart` | Beranda, Teks, Statistik, Gambar, PDF, drawer |
| Printer | `printer_screen.dart` | Perangkat terpasang dan pindai |
| Pindai | `scan_screen.dart` | Cari perangkat |
| Pengaturan printer | `printer_settings_screen.dart` | Kertas, cut, laci, QRIS |
| Pengaturan | `settings_screen.dart` | Bahasa, pengaturan cetak Android, log, reset |
| Log | `log_screen.dart` | Aktivitas |
| Troubleshoot | `connection_troubleshoot_screen.dart` | Tujuh pemeriksaan: Bluetooth, izin, pairing, printer, server, baterai, latar belakang |
| POS Odoo | `pos_config_views.xml` | Print Management |

## 6. Responsivitas

Orientasi `sensorPortrait`. Video lapangan menunjukkan tablet: layar tampil sebagai kolom portrait di tengah layar landscape. 

| Lebar | Perangkat | Tata letak **[Target]** |
|---|---|---|
| 360 sampai 599 dp | HP | Satu kolom, navigasi bawah |
| 600 sampai 839 dp | Tablet kecil | Satu kolom lebar atau dua kolom kartu |
| 840 dp ke atas | Tablet landscape | Navigasi samping, dua kolom |

Orientasi mengikuti perangkat. Teks 8 sampai 11 dipakai di 45 tempat dan perlu dinaikkan agar terbaca di HP.

## 7. Aksesibilitas & Kriteria Penerimaan UI **[Target]**

- Target sentuh minimal 48 dp.
- Status tidak hanya dibedakan lewat warna; ada teks dan ikon.
- Kontras teks memenuhi 4.5:1.
- Tidak ada overflow pada font sistem besar.
- Semua teks lewat lokalisasi ID dan EN.

## 8. Keamanan

Log di layar dan yang dikirim tidak boleh memuat data pelanggan yang tidak perlu. Reset data meminta konfirmasi.
