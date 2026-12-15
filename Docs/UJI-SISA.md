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

- `hasil-ai.md`: model utama `gemini-3.8-flash`, baru 3 dari 32 bahan (bayam, kol, wortel). Penyebabnya jatah gratis harian yang habis dan server yang sibuk (503 atau tidak menjawab). Tiga bahan terlalu sedikit untuk disimpulkan, jadi jangan kutip rata-ratanya.
- `hasil-ai-cadangan.md`: model cadangan `gemini-flash-lite-latest`, 32 dari 32 bahan.

Sejak 15 Desember 2026, mode `ai` hanya memanggil model utama, jadi jawaban model cadangan tidak tercampur. Jatah gratis model utama sekitar 20 permintaan per hari, jadi sisa 29 bahan butuh dua hari atau lebih. Kalau server sedang sibuk, uji berhenti sendiri setelah tiga kegagalan berturut-turut; coba lagi di jam lain.
Isi `GEMINI_API_KEY` di `worker/.dev.vars`, lalu dari folder `worker` jalankan:

```powershell
node --env-file=.dev.vars --experimental-strip-types test/akurasi.ts ai
```

Hasil disimpan per bahan, jadi perintah yang sama melanjutkan dari bahan terakhir. Setelah selesai, commit `hasil-ai.md` dan `hasil-ai.json`.

## 5. Uji ke pemilik warung

Pakai `Docs/uji-masa-simpan/LEMBAR-UJI-WARUNG.md`. Jangan menaruh nama, nomor, atau alamat responden di repo publik.

## Masalah yang sudah diketahui

- **Batas waktu Worker (sudah diperbaiki, perlu dicek ulang):** dulu satu model yang menggantung bisa menghabiskan seluruh 55 detik sehingga model cadangan tidak sempat dicoba. Sekarang `attemptTimeout` di `worker/src/gemini_tools.ts` menyisakan 10 detik untuk tiap model berikutnya. Perbaikan ini sudah di-deploy 15 Desember 2026, tetapi baru diuji dengan tes otomatis. Coba lagi bahan yang dulu gagal (kangkung, tomat, kentang) saat model utama sibuk.
- **Estimasi AI terlalu lama:** model cadangan memberi masa simpan lebih lama daripada referensi pada 20 dari 58 perbandingan. Contohnya semangka 14 hari di kulkas (referensi 3–4 hari) dan kentang 60 hari di kulkas (referensi 7–14 hari).
- **Kuota agen hanya dicek di ponsel:** batas 5 per jam dan 15 per hari disimpan di SharedPreferences (`agent.runTimes.<uid>`), jadi hilang bila data aplikasi dihapus atau pengguna logout. Worker tidak membatasi pemakaian per pengguna.
- **Koleksi `foodCatalog` belum dipakai aplikasi:** Security Rules menyiapkannya (uji R5), tetapi katalog cadangan masa simpan yang dipakai adalah konstanta di `lib/features/pantry/domain/shelf_life.dart`.
- **Daging dan seafood mentah:** aplikasi memberi minimal 1 hari di suhu ruang, padahal FSIS membatasi 2 jam. Belum diputuskan apakah perlu peringatan khusus.
