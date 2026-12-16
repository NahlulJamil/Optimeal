# Panduan Pengguna Optimeal

Panduan ini untuk developer dan penguji yang ingin memakai Optimeal dari awal sampai akhir.
Nama tombol dan label di sini ditulis **persis seperti di kode** (`lib/`), termasuk huruf besar-kecilnya.
Lokasi simpan sengaja tetap berlabel **Pantry**, **Fridge**, dan **Freezer**.

Tanda yang dipakai:

- **[belum diuji di ponsel]**: perilaku dibaca dari kode atau lulus di tes otomatis, tetapi belum dicoba di perangkat asli.
- Tanpa tanda: sudah dipakai di ponsel Android dengan Firebase dan Gemini asli.

Jangan menulis akun, kata sandi, nomor telepon, atau data pelanggan asli di repo ini maupun di laporan uji. Pakai data contoh.

---

## Daftar Isi

1. [Memasang dan menjalankan](#1-memasang-dan-menjalankan)
2. [Akun: daftar, verifikasi, masuk](#2-akun-daftar-verifikasi-masuk)
3. [Navigasi dan Beranda](#3-navigasi-dan-beranda)
4. [Pantry](#4-pantry)
5. [Menambah bahan](#5-menambah-bahan)
6. [Detail bahan, ubah, dan hapus](#6-detail-bahan-ubah-dan-hapus)
7. [Notifikasi pengingat](#7-notifikasi-pengingat)
8. [Resep](#8-resep)
9. [Profil](#9-profil)
10. [Agen Dapur](#10-agen-dapur)
11. [Batasan yang terlihat pengguna](#11-batasan-yang-terlihat-pengguna)
12. [Contoh skenario warung makan](#12-contoh-skenario-warung-makan)
13. [Masalah yang diketahui dan cara melapor](#13-masalah-yang-diketahui-dan-cara-melapor)

---

## 1. Memasang dan menjalankan

### APK

APK dibangun otomatis oleh GitHub Actions (`.github/workflows/release-apk.yml`) setiap ada tag `v*`, lalu dilampirkan ke GitHub Release.

APK terbaru adalah [`v1.1.0`](https://github.com/NahlulJamil/Optimeal/releases/tag/v1.1.0) (15 Desember 2026), berkas `optimeal-v1.1.0.apk`. Versi ini sudah memuat Agen Dapur dan antarmuka berbahasa Indonesia, sesuai panduan ini. APK `v1.0.1` (1 Desember 2026) masih berbahasa Inggris dan tanpa Agen Dapur; jangan dipakai untuk uji.

Cara memasang APK di ponsel Android:

1. Unduh `optimeal-v1.1.0.apk` dari halaman rilis di atas.
2. Buka berkasnya di ponsel. Bila Android meminta, izinkan pemasangan dari sumber itu (browser atau aplikasi berkas).
3. Atau pasang dari komputer dengan kabel USB dan *USB debugging* aktif:

   ```powershell
   adb install -r optimeal-v1.1.0.apk
   ```

Nama paket aplikasinya `com.example.optimeal`. APK ditandatangani kunci debug yang dibuat ulang di setiap build GitHub Actions, jadi `v1.1.0` kemungkinan besar tidak bisa memperbarui `v1.0.1` yang sudah terpasang. Hapus dulu versi lama, lalu pasang yang baru.

### Dari kode

Perintah lengkapnya ada di [README.md](../README.md#persiapan--cara-menjalankan). Ringkasnya:

| Mode | Perintah | Keterangan |
|---|---|---|
| Nyata | `flutter run` | Memakai Firebase proyek tim dan Worker yang sudah di-deploy. Kuota Gemini terpakai. |
| Mock | `flutter run --dart-define=USE_MOCK=true` | Scanner, resep, dan Agen Dapur membaca fixture di `assets/fixtures/`, jadi tidak memakai kuota AI. Pantry, profil, riwayat agen, daftar belanja, dan pemasok disimpan di memori dan hilang saat aplikasi ditutup. Login tetap memakai Firebase Auth, jadi tetap butuh akun terverifikasi dan internet. |
| Worker lain | `flutter run --dart-define=AI_PROXY_URL=<url>` | Mengarahkan aplikasi ke Worker selain bawaan. |

Dalam mode mock, Agen Dapur selalu memberi rencana contoh yang sama apa pun isi formnya. Tulis kata **tanya** di kolom Tujuan untuk memunculkan pertanyaan stok satu kali.

### Worker lokal

Cara menjalankan Worker di komputer (`npx wrangler dev`, berkas `.dev.vars`) ada di [README.md](../README.md#2-proxy-ai-cloudflare-worker) dan [worker/README.md](../worker/README.md). Worker lokal mendengarkan di port 8787.

Untuk menyambungkan aplikasi ke Worker lokal **[belum diuji di ponsel]**:

- Emulator Android: alamat komputer dari dalam emulator adalah `10.0.2.2`.

  ```powershell
  flutter run --dart-define=AI_PROXY_URL=http://10.0.2.2:8787
  ```

- Ponsel lewat USB: teruskan port, lalu pakai alamat lokal.

  ```powershell
  adb reverse tcp:8787 tcp:8787
  ```

  ```powershell
  flutter run --dart-define=AI_PROXY_URL=http://127.0.0.1:8787
  ```

Aplikasi belum punya konfigurasi *cleartext* HTTP khusus di `android/`. Bila permintaan ke `http://` ditolak, laporkan sebagai temuan; jangan mengubah konfigurasi keamanan Android tanpa persetujuan tim.

Untuk uji Worker tanpa aplikasi dan tanpa kuota Gemini, jalankan `npm test` di folder `worker`.

---

## 2. Akun: daftar, verifikasi, masuk

Urutan layar saat aplikasi pertama kali dibuka:

1. **Splash** Optimeal.
2. **Onboarding** empat slide: *Pindai Belanjaan dalam Sekejap*, *Pantau Masa Simpan Sebelum Terlambat*, *Jangan Buang Makanan & Uang*, *Masak Lebih Cerdas dengan Resep AI*. Geser atau tekan tombol panah untuk lanjut, atau **Lewati** untuk langsung ke slide terakhir. Di slide terakhir ada **Mulai Sekarang** (ke layar daftar) dan **Masuk** (ke layar masuk). Onboarding hanya tampil sekali per pemasangan.

### Daftar

Layar **Buat akunmu**:

| Isian | Aturan |
|---|---|
| Nama lengkap | 2–60 karakter |
| Email | Alamat email yang valid |
| Kata sandi | Minimal 8 karakter, berisi minimal satu huruf dan satu angka |
| Ulangi kata sandi | Harus sama |

Centang **Saya menyetujui Syarat & Ketentuan dan Kebijakan Privasi**. Tautan **Syarat & Ketentuan** dan **Kebijakan Privasi** membuka lembar yang bisa ditutup dengan **Tutup**. Lalu tekan **Buat akun**.

### Verifikasi email

Layar **Cek kotak masukmu!** menampilkan alamat email tujuan.

1. Buka tautan verifikasi di email.
2. Kembali ke aplikasi dan tekan **Saya sudah verifikasi email**. Bila belum terverifikasi, muncul *Belum terverifikasi. Buka tautan di kotak masukmu, lalu coba lagi.*
3. Email belum datang? Tekan **Kirim lagi**. Tombol ini lalu menghitung mundur (*Kirim ulang dalam mm:ss*) sebelum bisa dipakai lagi.
4. Salah alamat? **Ganti email** mengeluarkan sesi ini dan kembali ke layar masuk, sehingga kamu bisa mendaftar ulang.

Teks email verifikasi diatur di Firebase Console, bukan di kode. Bahasanya belum dicek di ponsel (uji A1 di [UJI-SISA.md](UJI-SISA.md)).

### Masuk dan lupa kata sandi

Layar **Selamat datang kembali!**: isi **Email** dan **Kata sandi**, lalu **Masuk**. Belum punya akun: **Buat akun**.

**Lupa kata sandi?** membuka **Atur ulang kata sandi**. Isi email, tekan **Kirim tautan**, lalu buka tautan di email (berlaku satu jam).

Akun yang emailnya belum diverifikasi selalu diarahkan kembali ke layar verifikasi.

---

## 3. Navigasi dan Beranda

Navigasi bawah berisi **Beranda**, **Pantry**, tombol tengah **Tambah bahan** (ikon tambah, membuka scanner), **Resep**, dan **Profil**.

**Beranda** berisi, dari atas:

- Salam *Selamat datang kembali* dan tombol **Pengingat** (ikon lonceng). Saat offline muncul tanda **Mode offline**.
- Ringkasan jumlah bahan per lokasi: **Fridge**, **Pantry**, **Freezer**.
- Kartu **Agen Dapur** — *Susun menu dan belanja dari stok yang ada*. Lihat [bagian 10](#10-agen-dapur).
- Banner merah *N bahan mendekati batas* — *Cari resep untuk mengolahnya*, bila ada. Mengetuknya membuka **Resep**.
- **Pantry**: tiga bahan dengan sisa masa simpan terdekat, dan **Lihat Semua**.
- **Rekomendasi Resep AI**: satu resep.

Tombol **Pengingat** membuka lembar daftar bahan yang mendekati batas. Bila kosong: *Belum ada bahan yang mendekati batas estimasi masa simpan.*

---

## 4. Pantry

Layar **Pantry** menampilkan semua bahan, diurutkan dari sisa masa simpan terdekat.

- **Cari bahan...**: mencari menurut nama.
- Filter lokasi: **Fridge**, **Pantry**, **Freezer**.
- Filter kategori: **Semua**, **Sayuran**, **Buah**, **Daging & Seafood**, **Susu & Telur**, **Beras & Serealia**, **Camilan & Minuman**, **Bumbu & Rempah**, **Lainnya**.
- Baris status sinkron: **Tersinkron**, **Menyinkronkan…**, **Offline · Terakhir sinkron …**, atau **Gagal sinkron**.

Setiap bahan punya lencana sisa masa simpan:

| Lencana | Arti |
|---|---|
| **Sisa N hari** | Estimasi berakhir N hari lagi. Diberi warna peringatan bila 3 hari atau kurang. |
| **Pakai hari ini** | Hari ini hari terakhir estimasi. |
| **Lewat estimasi** | Tanggal estimasi sudah lewat. |

Aplikasi sengaja tidak memakai kata "busuk" atau "basi". Semua angka adalah **estimasi**, bukan jaminan kesegaran.

---

## 5. Menambah bahan

Tekan tombol **Tambah bahan** di tengah navigasi bawah. Layar scanner punya tiga tombol mode: **Pindai Bahan**, **Barcode**, dan **Isi manual**. Ketiganya butuh internet; saat offline tombolnya nonaktif dan muncul pesan, misalnya *Memindai bahan membutuhkan koneksi internet.*

Saat pertama dipakai, Android meminta izin kamera. Bila ditolak, muncul *Akses kamera belum diizinkan.* dan tombol **Coba lagi**.

### Pindai Bahan (foto)

1. Arahkan kamera ke bahan, tekan **Ambil foto**, atau pilih **Pilih dari galeri**. **Ganti kamera** menukar kamera depan dan belakang.
2. Foto dikecilkan (maksimal 1024 px, sekitar 500 KB) lalu dikirim ke AI. Tunggu tulisan **Menganalisis…**.
3. Form **Detail Bahan** terbuka berisi hasil AI. Lokasi awalnya **Fridge**.

Kamu bisa kembali ke scanner dan memotret bahan lain. Semua hasil terkumpul di form yang sama, masing-masing dengan **Hapus bahan ini** untuk membuang yang salah.

### Barcode

1. Pilih **Barcode** dan arahkan kamera ke barcode kemasan (EAN/UPC) atau kode QR GS1 Digital Link.
2. Nomor produk dicari di Open Food Facts, lalu AI menentukan kategori dan masa simpan. Ukuran kemasan, bila ada, mengisi **Jumlah / Ukuran**.
3. Lokasi awal: **Fridge** untuk susu, telur, daging, seafood, sayur, dan buah; **Pantry** untuk yang lain.

Bila kode QR tidak berisi nomor produk, muncul *Kode ini tidak berisi nomor produk. Pindai barcode di kemasan atau beralih ke Pindai Bahan.*

Bila produk tidak ditemukan, dialog **Produk tidak dikenali** menawarkan **Isi manual**, **Pindai Bahan**, atau **Pindai lagi**.

### Isi manual

**Isi manual** membuka form kosong tanpa memakai kuota AI. Lokasi awal **Fridge**, kategori *Lainnya*, tanggal beli hari ini. Estimasi masa simpan diisi dari katalog bawaan aplikasi menurut kategori dan nama bahan.

### Form Detail Bahan

| Isian | Keterangan |
|---|---|
| **Nama Bahan** | Wajib. Bila AI ragu, muncul *Hasil ini belum pasti. Periksa lagi namanya.* |
| **Kategori** | Wajib. |
| **Lokasi** | **Fridge**, **Pantry**, atau **Freezer**. AI memberi estimasi untuk ketiganya, jadi mengganti lokasi langsung mengganti estimasi, kecuali kamu sudah mengubah tanggal estimasi sendiri. |
| **Jumlah / Ukuran** | Jumlah dan satuan dalam satu isian, mis. `1 ikat` atau `500 g`. Agen Dapur butuh isian ini untuk menghitung stok. |
| **Harga per *satuan* (opsional)** | Muncul sebagai **Harga satuan (opsional)** sebelum satuan diisi. Tulis angka, mis. `14.000`. Harus mengisi jumlah dan satuan dulu. Bila satuan diganti setelah harga diisi, muncul peringatan dan harga lama dikosongkan saat disimpan. |
| **Tanggal Beli** | Tidak boleh setelah hari ini. |
| **Estimasi Masa Simpan** | Tanggal akhir estimasi = tanggal beli + jumlah hari. Bisa diganti, misalnya mengikuti tanggal di kemasan. Minimal 1 hari setelah tanggal beli. Jumlah bahan tidak memengaruhi estimasi. |
| **Kondisi** | Hanya tampil saat menambah bahan. Hasil foto mengisinya dengan deskripsi tampilan bahan dari AI; bisa dikoreksi atau diisi sendiri. Di bawahnya tampil **Catatan AI** bila ada. |

Tekan **Tambah Bahan**. Bila berhasil, aplikasi kembali ke layar awal dan menampilkan *… ditambahkan ke Pantry*. Bila sebagian gagal tersimpan, hanya bahan yang belum tersimpan yang tersisa di form, jadi **Tambah Bahan** lagi tidak membuat data ganda.

Harga dipakai Agen Dapur untuk menghitung belanja dan nilai bahan terselamatkan. Bahan tanpa harga diberi perkiraan AI berlabel "perkiraan".

---

## 6. Detail bahan, ubah, dan hapus

Ketuk bahan di Pantry untuk membuka **Detail Bahan**:

- **Informasi Bahan**: **Kategori**, **Jumlah**, **Tanggal disimpan**, **Harga satuan**.
- **Estimasi Masa Simpan**: sisa hari, dengan catatan *Hanya perkiraan, bukan jaminan kesegaran.*
- **Kondisi Bahan**: catatan kondisi, dengan pengingat *Periksa dulu sebelum dikonsumsi.*

**Ubah detail bahan** membuka form yang sama dengan tombol **Simpan**. Foto yang sudah tersimpan tidak bisa diganti. Estimasi per lokasi dari AI tidak disimpan, jadi mengganti lokasi saat mengubah bahan memakai estimasi katalog.

Di form ubah itu ada **Hapus bahan ini**, yang meminta konfirmasi **Hapus bahan ini?**. Setelah **Hapus**, bahan dihapus dari Pantry beserta foto lokal dan pengingatnya.

---

## 7. Notifikasi pengingat

- Pengingat lokal dijadwalkan pukul 09.00 pada **H-1** dan **H-0** sebelum estimasi berakhir. Ambang H-1 adalah bawaan; nilainya tersimpan di profil (1–3 hari), tetapi belum ada pengaturannya di layar.
- Per jadwal paling banyak 3 notifikasi per bahan ditambah 1 ringkasan (*Beberapa bahan mendekati batas*), supaya tidak membanjiri ponsel.
- Contoh isi: *Bahan mendekati batas* — *Tomat kamu tinggal ±1 hari lagi. Yuk segera diolah.* dan pada H-0 *Hari terakhir estimasi*.
- Mengetuk notifikasi membuka detail bahan di Pantry.
- Pengingat dijadwalkan ulang setiap kali Pantry berubah, termasuk setelah Agen Dapur mengurangi stok.
- Matikan atau nyalakan semua pengingat lewat sakelar **Notifikasi** di **Profil**. Android 13 ke atas akan meminta izin notifikasi.

---

## 8. Resep

Layar **Resep** punya dua tab: **Rekomendasi** dan **Favorit**.

1. Pilih **Lokasi** (resep hanya memakai bahan di lokasi itu) dan **Masakan**: **Semua masakan**, **Indonesia**, **Italia**, **Cina**, **Jepang**, **Korea**, atau **Barat**.
2. Opsional: **Cari bahan tertentu...** untuk memilih bahan yang wajib dipakai.
3. Tekan **Buat resep**. AI memberi tiga resep, masing-masing dengan gambar buatan AI (*Gambar dibuat oleh AI. Hasil masakanmu bisa berbeda.*).
4. Ketuk resep untuk detailnya: **Durasi**, **Masakan**, teknik memasak, dan tab **Bahan**, **Alat**, **Langkah**.
5. Ikon hati: **Tambah ke favorit** atau **Hapus dari favorit**. Favorit disimpan lengkap di perangkat sehingga bisa dibuka saat offline. Maksimal 50 favorit.

Membuat resep dibatasi 10 kali per jam dan 30 per hari. Bila tercapai: *Batas pembuatan resep sudah tercapai. Buka resep yang tersimpan atau coba lagi nanti.* Resep adalah saran AI; periksa bahan sebelum memasak.

---

## 9. Profil

Layar **Profil** berisi:

- **Detail Profil**: **Nama Tampilan**, **Nama Lengkap**, **Email** (hanya dibaca), **Telepon**, lalu **Simpan**.
- **Kata Sandi**: layar **Ubah Kata Sandi**. Isi **Kata Sandi Baru** dan **Ulangi Kata Sandi Baru** (minimal 8 karakter, dengan satu huruf besar dan satu angka), lalu **Simpan**. Bila Firebase meminta login ulang karena sesi sudah lama, muncul **Konfirmasi kata sandi saat ini**: isi **Kata Sandi Saat Ini**, lalu **Lanjutkan**.
- Sakelar **Notifikasi**.
- **Bantuan**: tombol **Hubungi bantuan** membuka tautan bantuan tim, juga untuk meminta penghapusan akun.
- **Tentang**.
- **Keluar**: keluar dari akun dan menghapus data lokal perangkat (foto bahan, gambar resep, favorit lokal, hitungan kuota agen dan resep, waktu sinkron). Data di Firestore tidak terhapus.

Semua perubahan profil butuh internet.

---

## 10. Agen Dapur

Agen Dapur menyusun menu dan belanja dari satu tujuan. Agen **hanya mengusulkan**; Worker hanya membaca Firestore. Data baru berubah di aplikasi setelah kamu menekan **Setujui** pada kartu aksi.

Buka dari kartu **Agen Dapur** di Beranda. Di atas layar ada pintasan **Daftar belanja** dan **Pemasok**, lalu form tujuan, kotak **Perkiraan nilai bahan terselamatkan**, dan **Riwayat**.

### Langkah 1: isi tujuan

| Isian | Aturan | Contoh |
|---|---|---|
| **Tujuan** | Wajib, maksimal 500 karakter | *Susun menu besok untuk 40 porsi, habiskan sayur yang hampir habis masa simpannya* |
| **Jumlah porsi** | 1–500 | 40 |
| **Tanggal masak** | Tidak boleh sebelum hari ini. Pilih lewat kalender, lalu **Pilih**. | Besok |
| **Batas belanja (opsional)** | Angka, mis. `150.000` | 150.000 |

Tekan **Susun rencana**. Selama bekerja tampil *Agen sedang bekerja. Biasanya selesai dalam satu menit.* Pantry harus berisi minimal satu bahan; bila kosong muncul *Pantry masih kosong. Tambahkan bahan dulu.*

Setiap **Susun rencana** dihitung ke kuota (lihat [bagian 11](#11-batasan-yang-terlihat-pengguna)), termasuk bila gagal.

### Langkah 2: baca rencana

Layar **Rencana agen** menampilkan ringkasan tujuan (*40 porsi · masak … · batas Rp…*), lalu:

- **Langkah agen**: jejak tiap langkah. Nama langkah: **Baca stok**, **Cek masa simpan**, **Susun menu**, **Hitung belanja**, **Bertanya**. Ikon menandai langkah yang berhasil atau yang diulang agen.
- **Rencana menu**: 1–3 menu. Bahan yang sudah ada ditandai **Memakai stok Pantry**.
- **Perkiraan belanja**: daftar bahan yang perlu dibeli dan **Total**. Angka belanja dihitung kode, bukan AI. Bila agen tidak berhasil menekan belanja di bawah batas setelah menyusun ulang menu, tampil **Melebihi batas Rp…**.
- **Perlu diperhatikan**: peringatan dari agen.
- **Perkiraan nilai bahan terselamatkan: Rp…** bila ada.
- Catatan: *Jumlah bahan per porsi adalah rekomendasi, bukan jaminan. Periksa kondisi bahan sebelum dimasak.*

### Langkah 3: jawab pertanyaan (bila ada)

Bila data kurang, rencana berstatus **Perlu jawaban** dan muncul bagian **Agen bertanya**.

- Pertanyaan jumlah stok: isi **Jumlah** dan **Satuan, mis. kg**. *Jawabanmu juga disimpan ke Pantry* — jumlah dan satuan bahan itu langsung diganti di Pantry.
- Pertanyaan lain: isi **Jawabanmu**.

Tekan **Jawab dan lanjutkan**. Jawaban **tidak** dihitung ke kuota **[belum diuji di ponsel dengan agen asli; uji K4]**. Pertanyaan yang belum dijawab hanya diingat selama aplikasi terbuka. Bila aplikasi ditutup dulu, rencana menampilkan *Rencana ini berhenti sebelum pertanyaan agen dijawab.* dan tombol **Susun ulang**, yang membuka form Agen Dapur berisi tujuan yang sama. Menekan **Susun rencana** di sana dihitung sebagai rencana baru.

### Langkah 4: putuskan setiap aksi

Bagian **Butuh persetujuanmu** berisi kartu aksi. Judul dan alasan tiap kartu ditulis agen, jadi kata-katanya bisa berbeda di tiap rencana; jenis aksinya hanya tiga (tabel di bawah). Putuskan satu per satu; tidak ada yang dijalankan sebelum kamu menyetujuinya. Setiap kartu punya tiga tombol:

- **Setujui**: menjalankan aksi.
- **Edit**: membuka lembar **Edit aksi** untuk mengubah jumlah, harga, atau menghapus baris, lalu **Simpan perubahan**. Kartu mendapat tanda **Diedit** dan *masih perlu disetujui*. Minimal satu baris harus tersisa.
- **Tolak**: *Aksi ditolak. Tidak ada data yang berubah.*

Status kartu: **Menunggu persetujuan**, **Dijalankan**, **Draf dibuka**, **Ditolak**, atau **Dibatalkan: stok berubah**. Aksi yang sudah diputuskan tidak bisa diputuskan lagi.

Apa yang berubah di data setelah **Setujui**:

| Jenis aksi | Yang terjadi |
|---|---|
| Simpan daftar belanja (`save_shopping_list`) | Daftar baru dibuat di Firestore (`shoppingLists`) dan muncul di layar **Daftar belanja**. Pantry tidak berubah. Pesan: *Daftar belanja disimpan.* |
| Kurangi stok setelah memasak (`deduct_stock`) | Kartu menampilkan *stok sekarang → stok sesudah* dan *Setujui setelah selesai memasak.* Setelah disetujui, jumlah di Pantry dikurangi dalam satu transaksi Firestore, memakai stok terbaru (bukan stok saat rencana dibuat). Bahan yang menjadi 0 **dihapus dari Pantry beserta notifikasinya**. Pengingat lalu dijadwalkan ulang. Pesan: *Stok diperbarui.* |
| Pengurangan stok, stok tidak cukup | Bila stok sudah berubah atau satuannya berbeda, kartu menandai baris itu dan tombol **Setujui** nonaktif sampai jumlahnya diedit. Bila stok berubah tepat saat disetujui, **tidak ada** bahan yang dikurangi dan status menjadi **Dibatalkan: stok berubah** (*Stok sudah berubah dan tidak cukup. Tidak ada stok yang dikurangi.*) **[belum diuji di ponsel; uji F6]** |
| Draf pesanan ke pemasok (`draft_supplier_order`) | Hanya diusulkan bila tujuanmu meminta pemesanan. **Setujui** membuka dialog **Pesan ke siapa?** untuk memilih pemasok (atau **Tambah pemasok**). WhatsApp lalu terbuka dengan pesan terisi; **kamu sendiri yang menekan kirim**. Status menjadi **Draf dibuka**. Tidak ada data Pantry yang berubah. Bila WhatsApp gagal dibuka, aksi tetap menunggu persetujuan. |

Setiap keputusan disimpan di riwayat rencana (`agentRuns`). Rencana selesai bila tidak ada lagi aksi yang menunggu.

### Riwayat

Bagian **Riwayat** di layar Agen Dapur menampilkan rencana terbaru lebih dulu, beserta status dan keputusannya. Ketuk untuk membuka lagi, misalnya untuk menyetujui pengurangan stok setelah selesai memasak. Riwayat bisa dibaca saat offline dari cache.

Kotak **Perkiraan nilai bahan terselamatkan** menjumlahkan jumlah × harga satuan bahan yang dikurangi lewat pengurangan stok yang disetujui, khusus bahan yang saat itu sisa masa simpannya 3 hari atau kurang. Bahan tanpa harga tidak ikut dihitung, dan jumlahnya disebut di bawah angka.

### Daftar belanja

Layar **Daftar belanja** berisi daftar yang sudah disetujui. Centang bahan saat membeli (*N dari M sudah dibeli*), lihat **Total**, atau **Hapus daftar**. Mencentang tidak menambah stok Pantry; tambahkan bahan yang dibeli lewat **Tambah bahan**.

### Pemasok dan draf WhatsApp

Layar **Pemasok**: **Tambah pemasok** dengan **Nama** dan **Nomor WhatsApp**. Nomor boleh ditulis `08…`, `8…`, `+62…`, atau `62…`; aplikasi menyimpannya dalam format `62…`. *Nomor ini tidak pernah dikirim ke layanan AI.* Ketuk pemasok untuk **Ubah pemasok**, atau hapus dengan ikon hapus.

Isi draf pesan disusun aplikasi, bukan AI:

```text
Halo <nama pemasok>, saya ingin memesan:
- <bahan> <jumlah> <satuan>

Mohon info harga dan ketersediaannya. Terima kasih.
```

---

## 11. Batasan yang terlihat pengguna

### Kuota Agen Dapur: 5 per jam, 15 per hari

- Dihitung per akun **di perangkat** setiap kali **Susun rencana** ditekan, sebelum permintaan dikirim. Jawaban atas pertanyaan agen tidak dihitung.
- Bila tercapai: *Batas pemakaian Agen Dapur tercapai. Coba lagi pukul hh.mm.* (atau *Coba lagi besok pukul …*).
- Worker belum menerapkan batas ini sendiri. Hitungan ikut terhapus saat **Keluar** atau saat aplikasi dipasang ulang. Ini diketahui; laporkan bila berpengaruh pada uji.
- Batas harian belum diuji di ponsel (uji K3 di [UJI-SISA.md](UJI-SISA.md)).

Kuota resep terpisah: 10 per jam, 30 per hari (bagian 8).

### Saat offline

Status koneksi terlihat di Beranda (**Mode offline**) dan di baris sinkron Pantry. Tabel lengkapnya ada di [README.md](../README.md#mode-operasi-online--offline). Ringkasnya:

- **Tetap bisa**: melihat Pantry dan detail bahan (dari cache), mencari dan memfilter, membuka resep favorit, menerima pengingat terjadwal, membaca riwayat agen dan daftar belanja.
- **Tidak bisa** (tombol nonaktif dengan pesan seperti *Kamu sedang offline. Agen Dapur membutuhkan koneksi internet.*): memindai, menambah/mengubah/menghapus bahan, membuat resep, mengubah favorit, menjalankan agen dan memutuskan aksinya, mengubah daftar belanja dan pemasok, mengubah profil.
- Bila koneksi putus di tengah penyimpanan: *Koneksi terputus. Tidak ada data yang berubah, coba lagi.*

### "Mendekati batas estimasi masa simpan"

- Masa simpan selalu **estimasi** dari AI atau katalog, bukan tanggal kedaluwarsa resmi.
- Sebuah bahan dianggap **mendekati batas** bila sisa estimasinya 0 sampai ambang pengingat (bawaan 1 hari). Ini yang dipakai banner Beranda, tombol **Pengingat**, dan notifikasi.
- Lencana daftar memakai ambang lain: warna peringatan bila **Sisa 3 hari** atau kurang.
- Agen Dapur menganggap bahan dengan sisa 3 hari atau kurang sebagai bahan yang perlu didahulukan, dan hanya bahan itu yang dihitung sebagai "terselamatkan".
- Bahan yang sudah **Lewat estimasi** tidak masuk banner. Periksa kondisinya sendiri sebelum dipakai.

---

## 12. Contoh skenario warung makan

Warung nasi rames dengan 40 porsi makan siang. Semua data di bawah adalah contoh.

1. **Daftar** dengan email uji, verifikasi, lalu masuk.
2. **Isi Pantry** lewat **Tambah bahan**:
   - Foto kangkung → AI mengisi *Kangkung*, *Sayuran*. Tetap di **Fridge**, isi `3 ikat`, harga `4.000` per ikat.
   - Foto tempe → isi `2 papan`, harga `6.000`.
   - Barcode kecap manis kemasan → lokasi otomatis **Pantry**, ukuran kemasan terisi.
   - **Isi manual**: *Telur*, **Fridge**, `2 kg`, harga `28.000`.
   - Ubah **Estimasi Masa Simpan** kangkung ke besok, untuk mensimulasikan bahan yang mendekati batas.
3. **Beranda** kini menampilkan banner *1 bahan mendekati batas*. **Pengingat** menampilkan kangkung.
4. Buka **Agen Dapur** → **Pemasok** → **Tambah pemasok**: *Toko Sayur Contoh* dengan nomor uji.
5. Kembali ke form agen dan isi:
   - **Tujuan**: *Susun menu makan siang besok, habiskan kangkung, dan pesan bahan yang kurang ke pemasok*
   - **Jumlah porsi**: 40
   - **Tanggal masak**: besok
   - **Batas belanja**: 150.000
6. **Susun rencana**. Bila agen bertanya, misalnya jumlah tempe, isi **Jumlah** dan satuan lalu **Jawab dan lanjutkan**. Jumlah tempe di Pantry ikut berubah.
7. Periksa **Langkah agen**, **Rencana menu** (misalnya tumis kangkung dan tempe orek), **Perkiraan belanja**, dan **Perlu diperhatikan**.
8. Di **Butuh persetujuanmu**:
   - Kartu daftar belanja → **Edit** untuk mengurangi satu jumlah → **Simpan perubahan** → **Setujui**. Daftar muncul di **Daftar belanja**.
   - Kartu pesanan ke pemasok → **Setujui** → pilih *Toko Sayur Contoh* → WhatsApp terbuka dengan pesan terisi. Jangan kirim ke nomor asli saat uji.
   - Kartu pengurangan stok → biarkan **Menunggu persetujuan**.
9. Di **Daftar belanja**, centang bahan saat berbelanja. Tambahkan bahan yang dibeli ke Pantry lewat **Tambah bahan**.
10. Setelah memasak, buka **Riwayat**, ketuk rencana tadi, lalu **Setujui** kartu pengurangan stok. Stok kangkung berkurang; bila habis, kangkung hilang dari Pantry beserta pengingatnya.
11. Kembali ke layar Agen Dapur. **Perkiraan nilai bahan terselamatkan** bertambah sebesar nilai kangkung yang dipakai.

Untuk mencoba tanpa kuota AI, ulangi langkah 5–10 dalam mode mock dengan kata **tanya** di tujuan. Rencananya akan selalu rencana contoh dari fixture.

---

## 13. Masalah yang diketahui dan cara melapor

### Masalah yang diketahui

- Daftar uji yang belum selesai dan masalah yang sudah diketahui (batas waktu Worker, estimasi AI yang terlalu lama untuk beberapa bahan, daging dan seafood mentah di suhu ruang) ada di [UJI-SISA.md](UJI-SISA.md). Isi kolom **Hasil** di sana bila kamu menjalankan salah satu uji.
- Tambahan dari panduan ini:
  - APK `v1.1.0` kemungkinan besar tidak bisa memperbarui `v1.0.1` yang sudah terpasang; hapus versi lama dulu (bagian 1).
  - Kuota Agen Dapur dan resep hanya dihitung di perangkat dan terhapus saat **Keluar** (bagian 11).
  - Ambang pengingat belum bisa diubah dari layar (bagian 7).
  - Koneksi ke Worker lokal lewat `http://` belum dicoba di ponsel (bagian 1).

### Cara melapor

Buat *issue* di GitHub repo ini, berisi:

1. Versi: commit atau tag, dan cara menjalankan (APK, `flutter run`, mock, atau Worker lokal).
2. Perangkat dan versi Android.
3. Langkah, memakai nama layar dan tombol seperti di panduan ini.
4. Yang diharapkan dan yang terjadi, termasuk teks pesan yang muncul.
5. Status koneksi saat itu (online, offline, atau putus di tengah).
6. Tangkapan layar bila perlu. Tutupi email, nomor telepon, dan data pribadi lain sebelum diunggah; repo ini publik.

Jangan menempelkan kunci API, token Firebase, isi `.dev.vars`, atau kata sandi di issue.
