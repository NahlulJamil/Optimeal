# Hasil uji estimasi AI: model cadangan

Dibuat oleh `worker/test/akurasi.ts`. Jangan disunting manual. Aturan hitung dan sumber ada di [README.md](README.md).

Hanya model cadangan terakhir Worker, yang dipakai aplikasi bila model sebelumnya gagal. **Ini bukan akurasi model utama.**

Estimasi Gemini asli untuk **32 dari 32 bahan**, satu kali tanya per bahan.

Model: gemini-flash-lite-latest (32).

Masukan: teks pengganti foto (20), nama produk (12). "Teks pengganti foto" memakai prompt foto dengan gambar diganti keterangan, jadi tidak menguji pengenalan gambar.

Kategori dari AI berbeda dari tabel ini: Bawang merah → Vegetables, Tahu → Dairy, Tempe → Grains & Cereals, Santan kemasan → Dairy.

## Ringkasan per lokasi

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 19 | 208,7 | 90 | 4 | 6 |
| Kulkas | 19 | 7,8 | 4 | 10 | 8 |
| Freezer | 20 | 137 | 75 | 7 | 6 |
| Semua | 58 | 118,1 | 15 | 21 | 20 |

Bahan cepat rusak saja (titik tengah referensi paling lama 30 hari):

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 8 | 22,8 | 4,5 | 1 | 3 |
| Kulkas | 17 | 8,7 | 4 | 8 | 8 |
| Freezer | 1 | 335 | 335 | 0 | 1 |
| Semua | 26 | 25,6 | 4,8 | 9 | 12 |

## Estimasi lebih lama daripada batas atas referensi

Ini kelompok yang berisiko, diurutkan dari kelipatan terbesar.

| Bahan | Lokasi | Estimasi (hari) | Referensi (hari) | Lebih lama (hari) |
| --- | --- | --- | --- | --- |
| Bawang putih | Freezer | 365 | 30-30 | +335 |
| Bawang putih | Suhu ruang | 180 | 30-30 | +150 |
| Kentang | Kulkas | 60 | 7-14 | +46 |
| Semangka | Suhu ruang | 7 | 1-2 | +5 |
| Semangka | Kulkas | 14 | 3-4 | +10 |
| Kopi bubuk | Freezer | 1.095 | 180-360 | +735 |
| Keripik kentang | Suhu ruang | 180 | 60-60 | +120 |
| Pisang | Kulkas | 7 | 3-3 | +4 |
| Bawang putih | Kulkas | 30 | 3-14 | +16 |
| Keju cheddar blok | Freezer | 365 | 180-180 | +185 |
| Minyak goreng | Suhu ruang | 730 | 180-360 | +370 |
| Cabai rawit | Kulkas | 14 | 7-7 | +7 |
| Wortel | Kulkas | 30 | 14-21 | +9 |
| Jeruk nipis | Kulkas | 30 | 10-21 | +9 |
| Jahe | Suhu ruang | 7 | 2-5 | +2 |
| Jahe | Kulkas | 28 | 14-21 | +7 |
| Kol | Freezer | 365 | 300-360 | +5 |
| Wortel | Freezer | 365 | 300-360 | +5 |
| Semangka | Freezer | 365 | 360-360 | +5 |
| Tepung terigu | Suhu ruang | 365 | 180-360 | +5 |

Bahan yang menurut FSIS tidak boleh lebih dari 2 jam di luar kulkas, tetapi tetap mendapat estimasi dalam hari (tidak masuk rata-rata):

| Bahan | Lokasi | Estimasi (hari) |
| --- | --- | --- |
| Ayam potong | Suhu ruang | 1 |
| Daging sapi | Suhu ruang | 1 |
| Ikan kembung | Suhu ruang | 1 |
| Udang | Suhu ruang | 1 |

Lokasi yang tidak disarankan referensi, tetapi tetap mendapat estimasi (tidak masuk rata-rata):

| Bahan | Lokasi | Estimasi (hari) |
| --- | --- | --- |
| Bayam | Freezer | 30 |
| Jeruk nipis | Freezer | 120 |
| Telur ayam | Freezer | 365 |

## Rincian

Isi sel: estimasi / referensi dalam hari (selisih dari titik tengah).

| Bahan | Kategori | Suhu ruang | Kulkas | Freezer |
| --- | --- | --- | --- | --- |
| Bayam | Vegetables | 1 / tidak ada data | 3 / 3-7 (-2) | 30 / tidak disarankan |
| Kangkung | Vegetables | 1 / tidak ada data | 3 / 1-4 (+0,5) | 30 / 300-360 (-300) |
| Kol | Vegetables | 3 / tidak ada data | 14 / 7-14 (+3,5) | 365 / 300-360 (+35) |
| Wortel | Vegetables | 3 / tidak ada data | 30 / 14-21 (+12,5) | 365 / 300-360 (+35) |
| Tomat | Vegetables | 5 / 7 (-2) | 14 / tidak ada data | 60 / 60 (0) |
| Kentang | Vegetables | 30 / 30-60 (-15) | 60 / 7-14 (+49,5) | 365 / tidak ada data |
| Cabai rawit | Vegetables | 5 / tidak ada data | 14 / 7 (+7) | 90 / 270 (-180) |
| Pisang | Fruits | 4 / tidak ada data | 7 / 3 (+4) | 30 / 60-90 (-45) |
| Jeruk nipis | Fruits | 7 / 10 (-3) | 30 / 10-21 (+14,5) | 120 / tidak disarankan |
| Semangka | Fruits | 7 / 1-2 (+5,5) | 14 / 3-4 (+10,5) | 365 / 360 (+5) |
| Ayam potong | Meat & Seafood | 1 / maksimal 2 jam | 2 / 1-2 (+0,5) | 180 / 270 (-90) |
| Daging sapi | Meat & Seafood | 1 / maksimal 2 jam | 4 / 3-5 (0) | 180 / 120-360 (-60) |
| Ikan kembung | Meat & Seafood | 1 / maksimal 2 jam | 2 / 1-2 (+0,5) | 90 / 60-90 (+15) |
| Udang | Meat & Seafood | 1 / maksimal 2 jam | 2 / 1-3 (0) | 180 / 180-540 (-180) |
| Telur ayam | Dairy | 7 / 14 (-7) | 35 / 21-35 (+7) | 365 / tidak disarankan |
| Susu UHT | Dairy | 180 / 180-360 (-90) | 7 / tidak ada data | 90 / tidak ada data |
| Keju cheddar blok | Dairy | 7 / tidak ada data | 180 / 180 (0) | 365 / 180 (+185) |
| Beras | Grains & Cereals | 365 / 730 (-365) | 365 / tidak ada data | 730 / tidak ada data |
| Tepung terigu | Grains & Cereals | 365 / 180-360 (+95) | 730 / tidak ada data | 1.095 / tidak ada data |
| Mi telur kering | Grains & Cereals | 180 / 730 (-550) | 365 / tidak ada data | 730 / tidak ada data |
| Roti tawar | Grains & Cereals | 5 / 14-18 (-11) | 14 / tidak ada data | 90 / 90-150 (-30) |
| Teh celup | Snacks & Beverages | 730 / 540-1.080 (-80) | 730 / tidak ada data | 1.095 / tidak ada data |
| Kopi bubuk | Snacks & Beverages | 365 / 730 (-365) | 730 / tidak ada data | 1.095 / 180-360 (+825) |
| Keripik kentang | Snacks & Beverages | 180 / 60 (+120) | 180 / tidak ada data | 365 / tidak ada data |
| Bawang merah | Condiments & Spices | 30 / 30 (0) | 60 / 60 (0) | 180 / 300-360 (-150) |
| Bawang putih | Condiments & Spices | 180 / 30 (+150) | 30 / 3-14 (+21,5) | 365 / 30 (+335) |
| Jahe | Condiments & Spices | 7 / 2-5 (+3,5) | 28 / 14-21 (+10,5) | 180 / 180 (0) |
| Kecap manis | Condiments & Spices | 365 / 1.095 (-730) | 730 / tidak ada data | 1.095 / tidak ada data |
| Minyak goreng | Condiments & Spices | 730 / 180-360 (+460) | 730 / tidak ada data | 730 / tidak ada data |
| Tahu | Others | 1 / tidak ada data | 3 / 7 (-4) | 30 / 150 (-120) |
| Tempe | Others | 2 / tidak ada data | 7 / tidak ada data | 30 / 180 (-150) |
| Santan kemasan | Others | 365 / 730-1.825 (-912,5) | 7 / tidak ada data | 90 / 90 (0) |
