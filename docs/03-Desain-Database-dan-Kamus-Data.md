# Dokumen 03: Desain Data & Kamus Data

| Atribut Dokumen | Keterangan |
|---|---|
| **Nama Aplikasi** | dPrinter Mart |
| **Kode Dokumen** | `DPM-DOC-03-DATA` |
| **Versi Aplikasi** | 1.0.3 |
| **Acuan** | [02 TDD](02-TDD-Arsitektur-dan-Spesifikasi-Teknis.md) |
| **Posisi Checklist** | Desain database dan kamus data (nomor checklist: To be confirmed) |
| **Tanggal Pembaruan** | 22 Desember 2026 |
| **Status** | Draf |
| **Penyusun** | Tim Pengembang dRetail (PT Sarana Digital Ritel) |

---

## 1. Prinsip Desain

Aplikasi tidak memakai database. Data disimpan di SharedPreferences dan berkas log. Antrean cetak persisten **[Target]** memerlukan penyimpanan baru (usulan: Drift, diputuskan lewat ADR).

## 2. Relasi Data

```text
Pengaturan (1) ── printer terpilih (0..1)
Riwayat cetak (0..500)        Log crash (0..1000 baris)
Odoo pos.config (1) ── konfigurasi Direct Print (URL, timeout)
```

## 3. Kamus Data Aplikasi

### 3.1 Preferensi

| Kunci | Tipe | Bawaan | Arti |
|---|---|---|---|
| `printer_address`, `printer_name` | String | kosong | Printer terpilih |
| `server_port` | int | 8080 | Port HTTP |
| `auto_start` | bool | false | Nyalakan server saat aplikasi dibuka |
| `paper_size` | String | `mm58` | `mm58`, `mm80`, `mm100` |
| `chars_per_line` | int | 0 | 0 = ikut ukuran kertas |
| `extra_feed` | int | 3 | Baris kosong di akhir |
| `auto_cut` | bool | false | Potong otomatis |
| `cash_drawer_mode` | String | `off` | `off`, `before`, `after` |
| `session_summary_cash_drawer` | bool | false | Laci pada session summary |
| `print_qris` | bool | true | Izinkan cetak QRIS |
| `direct_print_on` | bool | true | Langsung Cetak; disimpan tetapi tidak dibaca |
| `android_print_service` | bool | false | Layanan cetak Android; disimpan tetapi tidak dibaca |
| `print_count` | int | 0 | Penghitung cetak |
| `language`, `language_code` | String | To be confirmed | Bahasa |

Disimpan juga di preferensi native `sdr_prefs`: `autostart_acknowledged` (bool).

### 3.2 `PrintHistory` (kunci `print_history_v1`, JSON)

| Field | Tipe | Arti |
|---|---|---|
| `id` | String | Pengenal entri |
| `type` | String | `receipt_full`, `receipt_basic`, `session_summary`, `qris`, `text`, `image`, `pdf`, `test`, `escpos` |
| `label` | String | Judul, bisa memuat nomor order |
| `timestamp` | ISO 8601 | Waktu |
| `success` | bool | Berhasil |
| `dataSize` | int | Byte |
| `source` | String | Bawaan `pos` |

### 3.3 Berkas
`dprinter_crash.log` di direktori dokumen aplikasi. PDF sementara di cache, dihapus setelah 60 detik.

## 4. Data di Odoo (`pos.config`, modul `sdr_print_direct_pos`)

| Field | Tipe | Bawaan |
|---|---|---|
| `sdr_direct_print_enabled` | Boolean | False |
| `sdr_printer_url` | Char | `http://127.0.0.1:8080` |
| `sdr_print_timeout` | Integer (detik) | 5 |

Auto print memakai field standar `iface_print_auto`.

## 5. Keamanan Data

- Riwayat dan log tidak dienkripsi; berada di penyimpanan privat aplikasi.
- Cek aturan backup Android (`allowBackup` tidak diatur di manifest, sehingga mengikuti bawaan).
- Retensi: berdasarkan jumlah entri, bukan umur.

## 6. Migrasi

Bila package ID atau format penyimpanan berubah, pengaturan printer tidak boleh hilang: sediakan langkah migrasi atau panduan setup ulang.
