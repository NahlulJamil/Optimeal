# Hasil uji katalog cadangan

Dibuat oleh `worker/test/akurasi.ts`. Jangan disunting manual. Aturan hitung dan sumber ada di [README.md](README.md).

Yang diuji adalah `fallbackShelfLifeCatalog` di `lib/features/pantry/domain/shelf_life.dart`, yaitu satu angka per kategori yang dipakai saat AI tidak memberi estimasi. **Ini bukan akurasi AI.**

## Ringkasan per lokasi

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 19 | 307,3 | 150 | 2 | 6 |
| Kulkas | 19 | 65,8 | 4 | 5 | 6 |
| Freezer | 20 | 136 | 120 | 2 | 6 |
| Semua | 58 | 169,1 | 90 | 9 | 18 |

Bahan cepat rusak saja (titik tengah referensi paling lama 30 hari):

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 8 | 83,4 | 81,5 | 0 | 5 |
| Kulkas | 17 | 45,4 | 3,5 | 5 | 5 |
| Freezer | 1 | 335 | 335 | 0 | 1 |
| Semua | 26 | 68,2 | 5,5 | 5 | 11 |

## Estimasi lebih lama daripada batas atas referensi

Ini kelompok yang berisiko, diurutkan dari kelipatan terbesar.

| Bahan | Lokasi | Estimasi (hari) | Referensi (hari) | Lebih lama (hari) |
| --- | --- | --- | --- | --- |
| Jahe | Suhu ruang | 180 | 2-5 | +175 |
| Bawang putih | Kulkas | 365 | 3-14 | +351 |
| Jahe | Kulkas | 365 | 14-21 | +344 |
| Bawang putih | Freezer | 365 | 30-30 | +335 |
| Roti tawar | Suhu ruang | 180 | 14-18 | +162 |
| Bawang merah | Kulkas | 365 | 60-60 | +305 |
| Bawang merah | Suhu ruang | 180 | 30-30 | +150 |
| Bawang putih | Suhu ruang | 180 | 30-30 | +150 |
| Tomat | Freezer | 240 | 60-60 | +180 |
| Pisang | Freezer | 240 | 60-90 | +150 |
| Roti tawar | Freezer | 365 | 90-150 | +215 |
| Pisang | Kulkas | 7 | 3-3 | +4 |
| Jahe | Freezer | 365 | 180-180 | +185 |
| Semangka | Kulkas | 7 | 3-4 | +3 |
| Semangka | Suhu ruang | 3 | 1-2 | +1 |
| Keripik kentang | Suhu ruang | 90 | 60-60 | +30 |
| Kangkung | Kulkas | 5 | 1-4 | +1 |
| Bawang merah | Freezer | 365 | 300-360 | +5 |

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
| Cabai rawit | Vegetables | 2 / tidak ada data | 5 / 7 (-2) | 240 / 270 (-30) |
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
| Roti tawar | Grains & Cereals | 180 / 14-18 (+164) | 180 / tidak ada data | 365 / 90-150 (+245) |
| Teh celup | Snacks & Beverages | 90 / 540-1.080 (-720) | 120 / tidak ada data | 180 / tidak ada data |
| Kopi bubuk | Snacks & Beverages | 90 / 730 (-640) | 120 / tidak ada data | 180 / 180-360 (-90) |
| Keripik kentang | Snacks & Beverages | 90 / 60 (+30) | 120 / tidak ada data | 180 / tidak ada data |
| Bawang merah | Condiments & Spices | 180 / 30 (+150) | 365 / 60 (+305) | 365 / 300-360 (+35) |
| Bawang putih | Condiments & Spices | 180 / 30 (+150) | 365 / 3-14 (+356,5) | 365 / 30 (+335) |
| Jahe | Condiments & Spices | 180 / 2-5 (+176,5) | 365 / 14-21 (+347,5) | 365 / 180 (+185) |
| Kecap manis | Condiments & Spices | 180 / 1.095 (-915) | 365 / tidak ada data | 365 / tidak ada data |
| Minyak goreng | Condiments & Spices | 180 / 180-360 (-90) | 365 / tidak ada data | 365 / tidak ada data |
| Tahu | Others | 3 / tidak ada data | 7 / 7 (0) | 30 / 150 (-120) |
| Tempe | Others | 3 / tidak ada data | 7 / tidak ada data | 30 / 180 (-150) |
| Santan kemasan | Others | 3 / 730-1.825 (-1.274,5) | 7 / tidak ada data | 30 / 90 (-60) |

## Pengaruh pilihan kategori

Bumbu segar bisa dicatat sebagai sayuran atau bumbu, dan angkanya jauh berbeda (estimasi / referensi, hari).

| Bahan | Kategori | Suhu ruang | Kulkas | Freezer |
| --- | --- | --- | --- | --- |
| Cabai rawit | Vegetables (dipakai di atas) | 2 / tidak ada data | 5 / 7-7 | 240 / 270-270 |
| Cabai rawit | Condiments & Spices | 180 / tidak ada data | 365 / 7-7 | 365 / 270-270 |
| Bawang merah | Vegetables | 2 / 30-30 | 5 / 60-60 | 240 / 300-360 |
| Bawang merah | Condiments & Spices (dipakai di atas) | 180 / 30-30 | 365 / 60-60 | 365 / 300-360 |
| Bawang putih | Vegetables | 2 / 30-30 | 5 / 3-14 | 240 / 30-30 |
| Bawang putih | Condiments & Spices (dipakai di atas) | 180 / 30-30 | 365 / 3-14 | 365 / 30-30 |
| Jahe | Vegetables | 2 / 2-5 | 5 / 14-21 | 240 / 180-180 |
| Jahe | Condiments & Spices (dipakai di atas) | 180 / 2-5 | 365 / 14-21 | 365 / 180-180 |
