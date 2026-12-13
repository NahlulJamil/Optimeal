# Hasil uji estimasi AI

Dibuat oleh `worker/test/akurasi.ts`. Jangan disunting manual. Aturan hitung dan sumber ada di [README.md](README.md).

Estimasi Gemini asli untuk **4 dari 32 bahan**, satu kali tanya per bahan.

Model: gemini-3.8-flash (3), gemini-flash-lite-latest (1).

Masukan: teks pengganti foto (4). "Teks pengganti foto" memakai prompt foto dengan gambar diganti keterangan, jadi tidak menguji pengenalan gambar.

Kategori dari AI berbeda dari tabel ini: tidak ada.

## Ringkasan per lokasi

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 0 | - | - | 0 | 0 |
| Kulkas | 4 | 5,3 | 5,3 | 2 | 2 |
| Freezer | 3 | 140 | 150 | 0 | 0 |
| Semua | 7 | 63 | 10,5 | 2 | 2 |

Bahan cepat rusak saja (titik tengah referensi paling lama 30 hari):

| Lokasi | Bahan dibandingkan | Rata-rata selisih absolut (hari) | Median (hari) | Di dalam rentang | Melebihi batas atas |
| --- | --- | --- | --- | --- | --- |
| Suhu ruang | 0 | - | - | 0 | 0 |
| Kulkas | 4 | 5,3 | 5,3 | 2 | 2 |
| Freezer | 0 | - | - | 0 | 0 |
| Semua | 4 | 5,3 | 5,3 | 2 | 2 |

## Estimasi lebih lama daripada batas atas referensi

Ini kelompok yang berisiko, diurutkan dari kelipatan terbesar.

| Bahan | Lokasi | Estimasi (hari) | Referensi (hari) | Lebih lama (hari) |
| --- | --- | --- | --- | --- |
| Cabai rawit | Kulkas | 14 | 7-7 | +7 |
| Kol | Kulkas | 21 | 7-14 | +7 |

Bahan yang menurut FSIS tidak boleh lebih dari 2 jam di luar kulkas, tetapi tetap mendapat estimasi dalam hari (tidak masuk rata-rata):

Tidak ada.

Lokasi yang tidak disarankan referensi, tetapi tetap mendapat estimasi (tidak masuk rata-rata):

| Bahan | Lokasi | Estimasi (hari) |
| --- | --- | --- |
| Bayam | Freezer | 180 |

## Rincian

Isi sel: estimasi / referensi dalam hari (selisih dari titik tengah).

| Bahan | Kategori | Suhu ruang | Kulkas | Freezer |
| --- | --- | --- | --- | --- |
| Bayam | Vegetables | 2 / tidak ada data | 5 / 3-7 (0) | 180 / tidak disarankan |
| Kol | Vegetables | 7 / tidak ada data | 21 / 7-14 (+10,5) | 180 / 300-360 (-150) |
| Wortel | Vegetables | 5 / tidak ada data | 21 / 14-21 (+3,5) | 240 / 300-360 (-90) |
| Cabai rawit | Vegetables | 5 / tidak ada data | 14 / 7 (+7) | 90 / 270 (-180) |
