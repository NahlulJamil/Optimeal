# Uji Akurasi Masa Simpan

Tanggal: 13 Desember 2026. Menjawab PRD bagian 10 dan DevelopmentPlan ("Uji akurasi masa simpan").

## Status

| Bagian | Status | Berkas |
|---|---|---|
| Referensi 32 bahan | Selesai | [referensi.json](referensi.json) |
| (a) Katalog cadangan terhadap referensi | Selesai | [hasil-katalog.md](hasil-katalog.md) |
| (b) Estimasi AI, model cadangan `gemini-flash-lite-latest` | Selesai, 32 bahan | [hasil-ai-cadangan.md](hasil-ai-cadangan.md) |
| (b) Estimasi AI, model utama `gemini-3.8-flash` | **Belum selesai: 3 dari 32 bahan.** Kuota gratis harian dan server sibuk | [hasil-ai.md](hasil-ai.md) |
| Uji ke pemilik warung | **Belum dilakukan.** Lembar kosong tersedia | [LEMBAR-UJI-WARUNG.md](LEMBAR-UJI-WARUNG.md) |

Jadi **akurasi model utama belum diketahui**. Hasil AI yang lengkap baru untuk model cadangan, yang dipakai aplikasi bila model sebelumnya gagal.

## Yang dibandingkan

- **Katalog cadangan** di `lib/features/pantry/domain/shelf_life.dart`, dipakai saat AI tidak memberi estimasi. Satu angka per kategori, ditambah angka khusus untuk beberapa bahan segar.
- **Estimasi AI**: jawaban Gemini lewat Worker (`worker/src/index.ts`), khusus untuk tiap bahan.

Bahan dipilih karena umum di warung makan dan mencakup kedelapan kategori aplikasi. Ini pilihan praktis, bukan sampel acak.

## Sumber

| Kode | Sumber | Dipakai untuk |
|---|---|---|
| `foodkeeper` | [USDA FSIS, FoodKeeper Data](https://www.fsis.usda.gov/shared/data/EN/foodkeeper.json), versi 128 (6 September 2018), lisensi CC0 menurut [catatan data.gov](https://catalog.data.gov/harvest_record/4abc4dd1-c9bd-48e5-af6c-950078b18cdc/raw). Dibaca dari [salinan arsip 23 November 2026](https://web.archive.org/web/20261123184927/https://www.fsis.usda.gov/shared/data/EN/foodkeeper.json) karena situs FSIS menolak unduhan otomatis | Semua angka kecuali dua baris di bawah |
| `fsis-2-jam` | [USDA FSIS, Danger Zone](https://www.fsis.usda.gov/food-safety/safe-food-handling-and-preparation/food-safety-basics/danger-zone-40f-140f) ([arsip](https://web.archive.org/web/20261211155850/https://www.fsis.usda.gov/food-safety/safe-food-handling-and-preparation/food-safety-basics/danger-zone-40f-140f)): paling lama 2 jam di luar kulkas, 1 jam bila di atas 32 °C | Daging, ayam, ikan, dan udang di suhu ruang |
| `sni-telur` | SNI 3926:2008 sebagaimana dikutip [Apriliyani dkk. (2024), Universitas Padjadjaran](https://journals.unpad.ac.id/jsdh/article/download/61108/24700). Teks SNI aslinya belum diperiksa | Telur di suhu ruang |

Rentang asli, nomor entri FoodKeeper, dan catatan padanan tiap bahan ada di `referensi.json`.

Tempe di suhu ruang dan kulkas ditulis "tidak ada data". [Skripsi IPB](https://repository.ipb.ac.id/handle/123456789/67735) menyebut 3 hari dan 8 hari, tetapi untuk tempe berbumbu yang diblansir dan divakum, jadi tidak setara dengan tempe pasar.

## Aturan hitung

Aturan ini ditetapkan sebelum selisih dihitung.

1. Satu minggu 7 hari, satu bulan 30 hari, satu tahun 365 hari.
2. Angka patokan adalah titik tengah rentang. Contoh: 3-5 minggu menjadi 21-35 hari, patokannya 28.
3. Yang dipakai adalah masa simpan sejak dibeli atau belum dibuka. Angka "setelah dibuka" dan "setelah dimasak" tidak dipakai.
4. Tomat di suhu ruang memakai 7 hari setelah matang, sesuai keterangan FoodKeeper.
5. Selisih = estimasi − patokan. Yang dirata-ratakan adalah nilai mutlaknya.
6. Estimasi disebut **lebih lama daripada referensi** bila melewati batas *atas* rentang, bukan titik tengahnya.
7. "Tidak ada data", "tidak disarankan", "tanpa batas", dan batas 2 jam tidak diubah menjadi angka dan tidak masuk rata-rata. Dua yang berisiko dicantumkan terpisah.

## Hasil (a): katalog cadangan

Katalog diuji dua kali dengan bahan dan aturan yang sama: versi awal (satu angka per kategori), lalu versi sekarang setelah lima jenis bahan mendapat angka khusus.

| Lokasi | Bahan | Rata-rata selisih absolut: awal → sekarang | Median: awal → sekarang | Melebihi batas atas: awal → sekarang |
|---|---|---|---|---|
| Suhu ruang | 19 | 307,3 → 273,8 hari | 150 → 43 hari | 6 → 2 |
| Kulkas | 19 | 65,8 → 13,1 hari | 4 → 3,5 hari | 6 → 3 |
| Freezer | 20 | 136 → 97,5 hari | 120 → 90 hari | 6 → 2 |

**Cara membaca perbaikannya:** angka khusus diambil dari referensi yang sama dengan yang dipakai menguji. Jadi penurunan ini menunjukkan kesalahan sudah dikoreksi, bukan bukti akurasi untuk bahan lain.

Rata-rata suhu ruang tetap besar karena bahan kering seperti kecap dan beras punya referensi 2-3 tahun, sedangkan katalog sengaja pendek. Ini tidak berbahaya.

### Yang dikoreksi

Versi awal memberi bumbu segar dan roti angka bahan kering:

| Bahan | Awal (ruang / kulkas / freezer) | Sekarang | Referensi |
|---|---|---|---|
| Jahe | 180 / 365 / 365 | 2 / 14 / 180 | 2-5 / 14-21 / 180 |
| Bawang putih | 180 / 365 / 365 | 30 / 3 / 30 | 30 / 3-14 (siung lepas) / 30 |
| Bawang merah | 180 / 365 / 365 | 30 / 60 / 300 | 30 / 60 / 300-360 |
| Cabai sebagai Bumbu & Rempah | 180 / 365 / 365 | 2 / 7 / 270 | tidak ada data / 7 / 270 |
| Roti tawar | 180 / 180 / 365 | 14 / 14 / 90 | 14-18 / tidak ada data / 90-150 |

Angka sekarang adalah batas bawah referensi. Dua angka tanpa referensi dipilih hati-hati: cabai di suhu ruang mengikuti katalog sayuran, dan roti di kulkas disamakan dengan suhu ruang.

Angka khusus berlaku bila nama bahan diawali nama di atas, apa pun kategorinya. Bentuk olahan ("bubuk", "serbuk", "goreng", "instan") tetap memakai angka kategori. Estimasi AI dan tanggal yang diisi pengguna tetap didahulukan. Bahan yang sudah tersimpan tidak berubah sendiri.

### Yang masih lebih lama daripada referensi

- Pisang di kulkas (7, referensi 3) dan freezer (240, referensi 60-90).
- Semangka di kulkas (7, referensi 3-4) dan suhu ruang (3, referensi 1-2).
- Tomat di freezer (240, referensi 60).
- Kangkung di kulkas (5, referensi 1-4).
- Keripik kentang di suhu ruang (90, referensi 60).
- Daging, ayam, ikan, dan udang mentah mendapat 1 hari di suhu ruang, padahal FSIS memberi batas 2 jam. Batas bawah 1 hari juga berlaku untuk jawaban AI, karena Worker menolak angka di bawah 1. Usulan yang belum diterapkan: peringatan "simpan di kulkas, paling lama 2 jam di luar".

## Hasil (b): estimasi AI

### Model cadangan, 32 bahan

Bahan dan aturannya sama dengan hasil (a).

| Lokasi | Bahan | Rata-rata selisih absolut | Median | Di dalam rentang | Melebihi batas atas |
|---|---|---|---|---|---|
| Suhu ruang | 19 | 208,7 hari | 90 hari | 4 | 6 |
| Kulkas | 19 | 7,8 hari | 4 hari | 10 | 8 |
| Freezer | 20 | 137 hari | 75 hari | 7 | 6 |

- Dari 58 pasangan, 20 melebihi batas atas referensi. Empat di antaranya hanya berselisih 5 hari karena AI menjawab 365 sedangkan 12 bulan dihitung 360 (kol, wortel, semangka di freezer; tepung di suhu ruang). Sisanya 16.
- Katalog cadangan sekarang hanya 7 dari 58, tetapi sebagian angkanya diambil dari referensi yang sama, jadi perbandingan itu tidak adil bagi AI.
- Yang paling perlu diperhatikan karena cepat rusak: semangka di suhu ruang (7, referensi 1-2) dan kulkas (14, referensi 3-4), pisang di kulkas (7, referensi 3), cabai di kulkas (14, referensi 7), jahe di suhu ruang (7, referensi 2-5).
- Selisih besar lainnya: bawang putih di ketiga lokasi (180 / 30 / 365, referensi 30 / 3-14 / 30) dan kentang di kulkas (60, referensi 7-14).
- Daging, ayam, ikan, dan udang mentah mendapat 1 hari di suhu ruang, sama seperti katalog, padahal FSIS memberi batas 2 jam.

### Model utama, belum lengkap

Baru bayam, kol, dan wortel yang dijawab `gemini-3.8-flash`. Tiga bahan terlalu sedikit untuk menyimpulkan akurasi; jangan mengutip rata-ratanya. Sejak 15 Desember 2026 mode `ai` hanya memanggil model utama, supaya jawaban model cadangan tidak tercampur; jawaban cabai rawit dari model cadangan dikeluarkan dari `hasil-ai.json`.

Uji berhenti karena batas paket gratis: 20 permintaan per hari per model untuk `gemini-3.8-flash` (pesan kesalahan Gemini, 13 Desember 2026). Permintaan yang gagal tampaknya ikut dihitung. Sebelum itu ada jawaban 503 (server sibuk) dan tiga bahan yang melewati batas 55 detik.

Percobaan 15 Desember 2026 sore juga tidak menambah hasil: kangkung dan tomat melewati 55 detik, kentang ditolak 503, dan pesan pendek pun dijawab 503. Jadi yang menghambat saat ini adalah ketersediaan model, bukan hanya kuota.

## Batasan

- FoodKeeper disusun untuk dapur di Amerika Serikat. Suhu ruang warung di Indonesia umumnya lebih panas dan lembap, jadi masa simpan nyata di suhu ruang kemungkinan lebih pendek daripada referensinya.
- Beberapa bahan memakai padanan: kangkung (sayuran daun), bawang merah (bawang bombai), kecap manis (kecap asin), santan kemasan (santan kaleng), dan lainnya di `referensi.json`.
- Angka freezer umumnya soal mutu, bukan keamanan.
- Dari 96 pasangan bahan dan lokasi, 58 punya angka referensi.
- Ini perbandingan dengan tabel, bukan uji laboratorium.

## Mengulang

Dari folder `worker/`, setelah `npm install`:

```powershell
node --experimental-strip-types test/akurasi.ts
```

Untuk estimasi AI, isi `worker/.dev.vars` (lihat `.dev.vars.example`), lalu coba dua bahan dahulu:

```powershell
node --env-file=.dev.vars --experimental-strip-types test/akurasi.ts ai 2
```

```powershell
node --env-file=.dev.vars --experimental-strip-types test/akurasi.ts ai
```

Bila kuota harian habis, jalankan lagi perintah yang sama besoknya; bahan yang sudah ada dilewati. Untuk menguji model cadangan saja:

```powershell
node --env-file=.dev.vars --experimental-strip-types test/akurasi.ts ai-cadangan
```

Skrip memanggil kode Worker yang asli, jadi prompt, skema, model, dan validasinya sama dengan aplikasi. Yang ditiru hanya login dan jawaban Open Food Facts. Hal yang perlu disebut saat mengutip hasilnya:

- Bahan kemasan memakai prompt barcode dengan nama produk saja, tanpa merek dan ukuran.
- Bahan segar memakai prompt foto. Bila tidak ada foto di `worker/foto-uji/<id>.jpg`, gambar diganti keterangan teks, sehingga yang diuji hanya estimasi masa simpan, bukan pengenalan gambar.
- Tiap bahan ditanya satu kali; jawaban AI bisa berubah bila diulang.
