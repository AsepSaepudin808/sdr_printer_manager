# Changelog

Format mengikuti [Keep a Changelog](https://keepachangelog.com/) dan [SemVer](https://semver.org/).

## [1.0.4] - Belum dirilis

### Diperbaiki
- Server cetak tetap melayani POS saat aplikasi di latar belakang atau di-swipe dari daftar aplikasi terakhir.
- Server menyala walau printer masih mati; printer tersambung otomatis saat menyala.
- Aplikasi tidak lagi macet saat printer lambat atau kehabisan kertas.
- Sambung ulang gagal bila koneksi lama masih tersisa.
- Struk dapat tercetak belakangan setelah POS melaporkan gagal.
- Job yang datang bersamaan tidak lagi bercampur.
- Perubahan auto cut, feed, dan karakter per baris langsung berlaku.
- Notifikasi menampilkan status sebenarnya; tombol Stop menghentikan server.
- Hasil pemeriksaan di layar Troubleshoot kini tampil.
- Beranda membedakan "Printer Aktif" dan "Menunggu Printer".

### Ditambahkan
- Pemeriksaan server, izin baterai, dan ketahanan di latar belakang.
- Informasi perangkat di log diagnosis.
- Kode error pada jawaban API.
- Dukungan kunci tanda tangan rilis lewat `android/key.properties`.

### Diubah
- Kegagalan printer dijawab HTTP 503, sebelumnya 500.
- Aktifkan Otomatis menyala secara bawaan.

### Dihapus
- Sakelar Langsung Cetak dan Layanan Cetak Android, yang tidak berpengaruh.

## Versi sebelumnya
Lihat [RELEASE_NOTES_v1.0.2.md](RELEASE_NOTES_v1.0.2.md) dan riwayat git.
