# Uji Akurasi Masa Simpan

Tanggal: 13 Desember 2026. Menjawab PRD bagian 10 dan DevelopmentPlan ("Uji akurasi masa simpan").

## Status

| Bagian | Status | Berkas |
|---|---|---|
| Referensi 32 bahan | Selesai | [referensi.json](referensi.json) |
| (a) Katalog cadangan terhadap referensi | Selesai | [hasil-katalog.md](hasil-katalog.md) |
| (b) Estimasi AI terhadap referensi | **Belum dijalankan.** Skrip siap dan sudah diuji dengan Gemini tiruan; menunggu `GEMINI_API_KEY` di `worker/.dev.vars` | `hasil-ai.md` (belum ada) |
| Uji ke pemilik warung | **Belum dilakukan.** Lembar kosong tersedia | [LEMBAR-UJI-WARUNG.md](LEMBAR-UJI-WARUNG.md) |

Jadi **akurasi AI belum diketahui**. Semua angka di bawah ini tentang katalog cadangan.

## Yang dibandingkan

- **Katalog cadangan**: `fallbackShelfLifeCatalog` di `lib/features/pantry/domain/shelf_life.dart`. Satu angka untuk seluruh kategori, dipakai saat AI tidak memberi estimasi.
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

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut | Median | Melebihi batas atas |
|---|---|---|---|---|
| Suhu ruang | 19 | 307,3 hari | 150 hari | 6 |
| Kulkas | 19 | 65,8 hari | 4 hari | 6 |
| Freezer | 20 | 136 hari | 120 hari | 6 |

Rata-ratanya besar karena dua hal. Bahan kering seperti kecap dan beras punya referensi 2-3 tahun, sedangkan katalog sengaja pendek; ini tidak berbahaya. Sebaliknya, beberapa bumbu segar mendapat angka bumbu kering; ini yang berisiko.

Yang jelas terlalu lama:

| Bahan | Katalog (ruang / kulkas) | Referensi (ruang / kulkas) |
|---|---|---|
| Jahe | 180 / 365 hari | 2-5 / 14-21 hari |
| Bawang putih | 180 / 365 hari | 30 / 3-14 hari (siung lepas) |
| Bawang merah | 180 / 365 hari | 30 / 60 hari |
| Cabai, bila dicatat sebagai Bumbu & Rempah | 180 / 365 hari | tidak ada data / 7 hari |
| Roti tawar | 180 / 180 hari | 14-18 hari / tidak ada data |

Selisih kecil tetapi tetap melewati batas: pisang di kulkas (7, referensi 3), semangka di kulkas (7, referensi 3-4) dan suhu ruang (3, referensi 1-2), serta kangkung di kulkas (5, referensi 1-4).

Aplikasi juga memberi sedikitnya 1 hari di suhu ruang untuk daging, ayam, ikan, dan udang mentah, padahal FSIS memberi batas 2 jam. Batas bawah 1 hari ini juga berlaku untuk jawaban AI, karena Worker menolak angka di bawah 1.

### Usulan, belum diterapkan

1. Beri pengecualian menurut nama untuk bahan segar yang masuk kategori bahan kering, dengan batas bawah referensi (ruang / kulkas / freezer): jahe 2 / 14 / 180, bawang putih 30 / 3 / 30, bawang merah 30 / 60 / 300, cabai 2 / 7 / 270, roti tawar 14 / 14 / 90. Dua angka tidak punya referensi dan dipilih hati-hati: cabai di suhu ruang (mengikuti katalog sayuran) dan roti di kulkas (disamakan dengan suhu ruang).
2. Untuk daging dan seafood di suhu ruang, tampilkan peringatan "simpan di kulkas, paling lama 2 jam di luar".

Mengecilkan angka seluruh kategori Bumbu & Rempah tidak disarankan, karena kecap dan minyak akan terus-menerus ditandai mendekati batas.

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

Skrip memanggil kode Worker yang asli, jadi prompt, skema, model, dan validasinya sama dengan aplikasi. Yang ditiru hanya login dan jawaban Open Food Facts. Hal yang perlu disebut saat mengutip hasilnya:

- Bahan kemasan memakai prompt barcode dengan nama produk saja, tanpa merek dan ukuran.
- Bahan segar memakai prompt foto. Bila tidak ada foto di `worker/foto-uji/<id>.jpg`, gambar diganti keterangan teks, sehingga yang diuji hanya estimasi masa simpan, bukan pengenalan gambar.
- Tiap bahan ditanya satu kali; jawaban AI bisa berubah bila diulang.
