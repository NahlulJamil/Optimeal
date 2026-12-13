# Hasil uji katalog cadangan

Dibuat oleh `worker/test/akurasi.ts`. Jangan disunting manual. Aturan hitung dan sumber ada di [README.md](README.md).

Yang diuji adalah katalog cadangan di `lib/features/pantry/domain/shelf_life.dart`, yang dipakai saat AI tidak memberi estimasi: satu angka per kategori (`fallbackShelfLifeCatalog`) ditambah angka khusus beberapa bahan segar (`fallbackShelfLifeByName`). **Ini bukan akurasi AI.**

## Ringkasan per lokasi

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 19 | 273,8 | 43 | 6 | 2 |
| Kulkas | 19 | 13,1 | 3,5 | 9 | 3 |
| Freezer | 20 | 97,5 | 90 | 7 | 2 |
| Semua | 58 | 127,6 | 18 | 22 | 7 |

Bahan cepat rusak saja (titik tengah referensi paling lama 30 hari):

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 8 | 3,8 | 1,8 | 4 | 1 |
| Kulkas | 17 | 4,4 | 3,5 | 8 | 3 |
| Freezer | 1 | 0 | 0 | 1 | 0 |
| Semua | 26 | 4 | 2,3 | 13 | 4 |

## Estimasi lebih lama daripada batas atas referensi

Ini kelompok yang berisiko, diurutkan dari kelipatan terbesar.

| Bahan | Lokasi | Estimasi (hari) | Referensi (hari) | Lebih lama (hari) |
| --- | --- | --- | --- | --- |
| Tomat | Freezer | 240 | 60-60 | +180 |
| Pisang | Freezer | 240 | 60-90 | +150 |
| Pisang | Kulkas | 7 | 3-3 | +4 |
| Semangka | Kulkas | 7 | 3-4 | +3 |
| Semangka | Suhu ruang | 3 | 1-2 | +1 |
| Keripik kentang | Suhu ruang | 90 | 60-60 | +30 |
| Kangkung | Kulkas | 5 | 1-4 | +1 |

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
| Bayam | Freezer | 240 |
| Jeruk nipis | Freezer | 240 |
| Telur ayam | Freezer | 60 |

## Rincian

Isi sel: estimasi / referensi dalam hari (selisih dari titik tengah).

| Bahan | Kategori | Suhu ruang | Kulkas | Freezer |
| --- | --- | --- | --- | --- |
| Bayam | Vegetables | 2 / tidak ada data | 5 / 3-7 (0) | 240 / tidak disarankan |
| Kangkung | Vegetables | 2 / tidak ada data | 5 / 1-4 (+2,5) | 240 / 300-360 (-90) |
| Kol | Vegetables | 2 / tidak ada data | 5 / 7-14 (-5,5) | 240 / 300-360 (-90) |
| Wortel | Vegetables | 2 / tidak ada data | 5 / 14-21 (-12,5) | 240 / 300-360 (-90) |
| Tomat | Vegetables | 2 / 7 (-5) | 5 / tidak ada data | 240 / 60 (+180) |
| Kentang | Vegetables | 2 / 30-60 (-43) | 5 / 7-14 (-5,5) | 240 / tidak ada data |
| Cabai rawit | Vegetables | 2 / tidak ada data | 7 / 7 (0) | 270 / 270 (0) |
| Pisang | Fruits | 3 / tidak ada data | 7 / 3 (+4) | 240 / 60-90 (+165) |
| Jeruk nipis | Fruits | 3 / 10 (-7) | 7 / 10-21 (-8,5) | 240 / tidak disarankan |
| Semangka | Fruits | 3 / 1-2 (+1,5) | 7 / 3-4 (+3,5) | 240 / 360 (-120) |
| Ayam potong | Meat & Seafood | 1 / maksimal 2 jam | 2 / 1-2 (+0,5) | 90 / 270 (-180) |
| Daging sapi | Meat & Seafood | 1 / maksimal 2 jam | 2 / 3-5 (-2) | 90 / 120-360 (-150) |
| Ikan kembung | Meat & Seafood | 1 / maksimal 2 jam | 2 / 1-2 (+0,5) | 90 / 60-90 (+15) |
| Udang | Meat & Seafood | 1 / maksimal 2 jam | 2 / 1-3 (0) | 90 / 180-540 (-270) |
| Telur ayam | Dairy | 1 / 14 (-13) | 7 / 21-35 (-21) | 60 / tidak disarankan |
| Susu UHT | Dairy | 1 / 180-360 (-269) | 7 / tidak ada data | 60 / tidak ada data |
| Keju cheddar blok | Dairy | 1 / tidak ada data | 7 / 180 (-173) | 60 / 180 (-120) |
| Beras | Grains & Cereals | 180 / 730 (-550) | 180 / tidak ada data | 365 / tidak ada data |
| Tepung terigu | Grains & Cereals | 180 / 180-360 (-90) | 180 / tidak ada data | 365 / tidak ada data |
| Mi telur kering | Grains & Cereals | 180 / 730 (-550) | 180 / tidak ada data | 365 / tidak ada data |
| Roti tawar | Grains & Cereals | 14 / 14-18 (-2) | 14 / tidak ada data | 90 / 90-150 (-30) |
| Teh celup | Snacks & Beverages | 90 / 540-1.080 (-720) | 120 / tidak ada data | 180 / tidak ada data |
| Kopi bubuk | Snacks & Beverages | 90 / 730 (-640) | 120 / tidak ada data | 180 / 180-360 (-90) |
| Keripik kentang | Snacks & Beverages | 90 / 60 (+30) | 120 / tidak ada data | 180 / tidak ada data |
| Bawang merah | Condiments & Spices | 30 / 30 (0) | 60 / 60 (0) | 300 / 300-360 (-30) |
| Bawang putih | Condiments & Spices | 30 / 30 (0) | 3 / 3-14 (-5,5) | 30 / 30 (0) |
| Jahe | Condiments & Spices | 2 / 2-5 (-1,5) | 14 / 14-21 (-3,5) | 180 / 180 (0) |
| Kecap manis | Condiments & Spices | 180 / 1.095 (-915) | 365 / tidak ada data | 365 / tidak ada data |
| Minyak goreng | Condiments & Spices | 180 / 180-360 (-90) | 365 / tidak ada data | 365 / tidak ada data |
| Tahu | Others | 3 / tidak ada data | 7 / 7 (0) | 30 / 150 (-120) |
| Tempe | Others | 3 / tidak ada data | 7 / tidak ada data | 30 / 180 (-150) |
| Santan kemasan | Others | 3 / 730-1.825 (-1.274,5) | 7 / tidak ada data | 30 / 90 (-60) |
