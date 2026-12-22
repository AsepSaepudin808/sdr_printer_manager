# Dokumen 04: Spesifikasi Antarmuka (HTTP, Odoo) & Titik Ekstensi

| Atribut Dokumen | Keterangan |
|---|---|
| **Nama Aplikasi** | dPrinter Mart |
| **Kode Dokumen** | `DPM-DOC-04-API` |
| **Versi** | App 1.0.4 (belum dirilis), modul `sdr_print_direct_pos` 18.0.1.2.0 |
| **Acuan** | [02 TDD](02-TDD-Arsitektur-dan-Spesifikasi-Teknis.md) |
| **Posisi Checklist** | Spesifikasi API (nomor checklist: To be confirmed) |
| **Tanggal Pembaruan** | 22 Desember 2026 |
| **Status** | Draf dari kode |
| **Penyusun** | Tim Pengembang dRetail (PT Sarana Digital Ritel) |

---

## 1. Konvensi Umum

Basis `http://127.0.0.1:8080`. JSON UTF-8. Jawaban `{"status":"ok|error","message":"..."}`. Semua jawaban memuat `Access-Control-Allow-Origin: *`. Belum ada autentikasi dan versi kontrak. Sejak 1.0.4 kegagalan juga memuat `code`.

## 2. Route HTTP

| Method | Path | Fungsi | Jawaban |
|---|---|---|---|
| GET | `/status` | `status`, `server`, `version`, `printer_connected` | 200 |
| GET | `/test-print?type=test_short\|test_long` | Tes cetak | 200 / 500 / 503 |
| POST | `/print` | Cetak | 200 / 400 / 500 / 503 |
| POST | `/print-qris` | Struk QRIS | 200 / 400 / 500 / 503 |
| OPTIONS | `/status`, `/print`, `/print-qris` | Preflight, termasuk Private Network Access | 200 |

`printer_connected` berasal dari status tersimpan, bukan pemeriksaan saat itu.

| HTTP | `code` | Arti | Boleh cetak ulang |
|---|---|---|---|
| 400 | `invalid_payload` | Data tidak valid | Tidak, perbaiki data |
| 500 | `internal_error` | Gagal membentuk struk | Tidak |
| 503 | `printer_offline` | Printer tidak tersambung; tidak ada yang tercetak | Ya |
| 503 | `printer_busy` | Job lain masih berjalan; tidak ada yang tercetak | Ya |
| 503 | `print_interrupted` | Terputus saat mencetak | Periksa struk dulu |

Versi 1.0.3 menjawab 500 untuk semua kegagalan. Modul Odoo saat ini hanya memeriksa berhasil atau tidak, sehingga tetap kompatibel.

### 2.1 `POST /print`

| Content-Type / `format` | `data` |
|---|---|
| `application/json`, `odoo_json` | Objek order; `receipt_type` = `full` atau `basic` |
| `application/json`, `session_summary` | Objek ringkasan sesi |
| `application/json`, `text` | String |
| `application/json`, lainnya | String base64 ESC/POS |
| `text/plain` | Teks |
| Lainnya | Byte mentah |

Field `odoo_json`: `name`, `date`, `cashier`, `company{name, phone, email, street, logo, currency}`, `orderlines[{product_name, qty, price, price_with_tax, discount, discount_amount, discount_type, is_global_discount, customer_note, uom}]`, `paymentlines[{name, amount}]`, `total_with_tax`, `total_without_tax`, `total_tax`, `total_paid`, `total_discount`, `change`, `receipt_header`, `receipt_footer`.

```bash
curl -X POST http://127.0.0.1:8080/print -H 'Content-Type: application/json' -d '{"format":"text","data":"Tes cetak"}'
```

### 2.2 `POST /print-qris`
`store_name`, `merchant_name` (opsional), `amount`, `formatted_amount`, `order_id` atau `pac_order_id`, `qr_image_base64`, `date_str`. Boleh dibungkus `data`.

### 2.3 Ketidaksesuaian yang diketahui

| Hal | Modul mengirim | App membaca | Dampak |
|---|---|---|---|
| Desimal mata uang | `currency.decimals` | `currency.decimal_places` | Desimal selalu 0; tidak terasa pada IDR |
| Pemanggil QRIS | service `sdr_print_qris_service` tidak terdefinisi di staging | `/print-qris` | QRIS jatuh ke cetak browser |

## 3. Antarmuka di Odoo

| Elemen | Fungsi |
|---|---|
| Service `sdr_print_service` | `loadConfig`, `printOrder`, `printSessionSummary` |
| Service `sdr_printer_hook` | Membungkus `printer.print`; gagal jatuh ke cetak bawaan |
| `sdr_print_qris_service` | Diharapkan oleh `sdr_pos_pac_payment`; belum ada |

## 4. Titik Ekstensi

- Format baru ditambahkan sebagai nilai `format` pada `/print`.
- Builder struk baru di `lib/utils/escpos/`, didaftarkan di `escpos_receipts.dart`.
- Antarmuka native: MethodChannel `.../settings`, `.../print_job`, `.../foreground_service`, `.../bluetooth`, EventChannel `.../bluetooth_events`.

## 5. Kontrak Target (v1) **[Target]**

1. Header `X-SDR-Contract: 1`; `/status` melaporkan versi kontrak.
2. `job_id` idempoten pada setiap job.
3. Kode: 200 tercetak, 202 diantrekan, 400 payload salah, 401 token salah, 413 terlalu besar, 503 printer tidak tersedia.
4. Kompatibel mundur dengan payload 1.0.3.

## 6. Keamanan per Antarmuka

| Antarmuka | Kontrol sekarang |
|---|---|
| HTTP | Loopback saja |
| Broadcast job cetak | `setPackage`, receiver tidak diekspor (Android 13+) |
| `SdrPrintService` | `BIND_PRINT_SERVICE` |
| Receiver pairing | Diekspor; hanya bertindak pada MAC yang sedang dipasangkan |
