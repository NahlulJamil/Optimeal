# Uji yang Masih Perlu Dikerjakan

Daftar ini untuk developer yang melanjutkan pengujian Agen Dapur dan masa simpan.
Uji yang lain sudah lulus di ponsel Android dengan Gemini dan Firestore asli pada 13 Desember 2026.
Pakai data contoh saja, dan isi hasilnya dengan **lulus**, **gagal**, atau **belum diuji**.

## 1. Security Rules

Butuh dua akun yang sudah terverifikasi (A dan B), atau Rules Playground di Firebase Console.

| No | Uji | Harus | Hasil |
|---|---|---|---|
| R2 | Akun B membaca dan membuat `/users/A/agentRuns/x` | ditolak | |
| R4 | Uji R2 juga untuk `shoppingLists` dan `suppliers` milik A | ditolak | |
| R3b | Membuat dokumen yang sama tanpa login | ditolak | |
| R5 | Akun A membuat `/foodCatalog/x` | ditolak | |

## 2. Akun

| No | Uji | Harus | Hasil |
|---|---|---|---|
| A1 | Daftar akun baru di ponsel | Email verifikasi diterima. Catat bahasanya; teks email diatur di Firebase Console, bukan di kode. | |

## 3. Uji di ponsel yang sejauh ini baru lulus di tes otomatis

| No | Langkah | Harus | Hasil |
|---|---|---|---|
| K3 | Pakai build debug, isi 15 waktu dalam 24 jam di `agent.runTimes.<uid>` (lewat `adb shell run-as com.example.optimeal`), lalu jalankan agen | Ditolak oleh batas harian | |
| K4 | Saat agen asli bertanya (status `needs_input`), jawab pertanyaannya. Tujuan yang kurang jelas, misalnya tanpa jumlah porsi, lebih mungkin memicu pertanyaan. | Hitungan kuota tidak bertambah | |
| F6 | Kecilkan stok satu bahan sampai kurang, lalu setujui `deduct_stock` | Aksi `failed` dan **tidak ada** bahan yang berkurang | |

## 4. Akurasi estimasi AI

Hasil sejauh ini ada di `Docs/uji-masa-simpan/`.

- `hasil-ai.md`: model utama `gemini-3.8-flash`, baru 4 dari 32 bahan karena jatah gratisnya habis.
- `hasil-ai-cadangan.md`: model cadangan, 32 dari 32 bahan.

Jatah gratis model utama hanya sekitar 20 permintaan per hari, jadi sisa 28 bahan butuh sekitar dua hari.
Isi `GEMINI_API_KEY` di `worker/.dev.vars`, lalu dari folder `worker` jalankan:

```powershell
node --env-file=.dev.vars --experimental-strip-types test/akurasi.ts ai
```

Hasil disimpan per bahan, jadi perintah yang sama melanjutkan dari bahan terakhir. Setelah selesai, commit `hasil-ai.md` dan `hasil-ai.json`.

## 5. Uji ke pemilik warung

Pakai `Docs/uji-masa-simpan/LEMBAR-UJI-WARUNG.md`. Jangan menaruh nama, nomor, atau alamat responden di repo publik.

## Masalah yang sudah diketahui

- **Batas waktu Worker:** semua model berbagi batas 55 detik. Kalau model pertama terlalu lama, model cadangan tidak sempat dicoba. Ini terjadi pada 3 bahan saat uji akurasi. Usulan perbaikannya adalah memberi tiap model batas waktu sendiri; belum diputuskan.
- **Estimasi AI terlalu lama:** model cadangan memberi masa simpan lebih lama daripada referensi pada 20 dari 58 perbandingan. Contohnya semangka 14 hari di kulkas (referensi 3–4 hari) dan kentang 60 hari di kulkas (referensi 7–14 hari).
- **Daging dan seafood mentah:** aplikasi memberi minimal 1 hari di suhu ruang, padahal FSIS membatasi 2 jam. Belum diputuskan apakah perlu peringatan khusus.
