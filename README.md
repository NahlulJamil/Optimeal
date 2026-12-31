# Optimeal — Smart Food Management

Aplikasi mobile Android berbasis **Flutter** dan **Artificial Intelligence (AI)** untuk membantu **pemilik warung makan** mengelola persediaan bahan makanan secara praktis, memantau estimasi masa simpan, serta menyusun menu dan belanja dari bahan yang tersedia guna mengurangi *food waste*. Lewat **Agen Dapur**, pengguna cukup menulis satu tujuan; agen AI menyusun rencananya, dan setiap aksi baru dijalankan setelah disetujui.

---

## Daftar Isi

- [Fitur Utama](#fitur-utama)
- [Contoh Penggunaan](#contoh-penggunaan)
- [Arsitektur & Tech Stack (Zero-Cost)](#arsitektur--tech-stack-zero-cost)
- [Mode Operasi (Online & Offline)](#mode-operasi-online--offline)
- [Struktur Direktori](#struktur-direktori)
- [Prasyarat Sistem](#prasyarat-sistem)
- [Variabel Lingkungan](#variabel-lingkungan)
- [Persiapan & Cara Menjalankan](#persiapan--cara-menjalankan)
  - [0. Memasang APK (tanpa membangun)](#0-memasang-apk-tanpa-membangun)
  - [1. Aplikasi Flutter](#1-aplikasi-flutter)
  - [2. Proxy AI (Cloudflare Worker)](#2-proxy-ai-cloudflare-worker)
- [Pengujian](#pengujian)
- [Dokumentasi Proyek](#dokumentasi-proyek)
- [Akun Demo](#akun-demo)
- [Lisensi dan Kredit](#lisensi-dan-kredit)

---

## Fitur Utama

1. **Agen Dapur (AI dengan persetujuan manusia)**
   - Menerima satu tujuan beserta jumlah porsi, tanggal masak, dan batas belanja (opsional). Agen Dapur bukan layar percakapan.
   - Memakai *function calling* Gemini untuk membaca stok, mencari bahan yang mendekati batas estimasi masa simpan, menyusun 1–3 menu, dan menghitung belanja. Bila belanja melebihi batas, agen diminta menyusun ulang menunya; bila batas tetap tidak tercapai, selisihnya ditampilkan.
   - Menanyakan data yang kurang, misalnya jumlah stok yang masih kosong, dan menampilkan jejak setiap langkahnya.
   - Mengusulkan tiga jenis aksi: menyimpan daftar belanja, mengurangi stok setelah memasak, dan menyiapkan draf pesanan WhatsApp ke pemasok. Setiap aksi diputuskan satu per satu dengan **Setujui**, **Edit**, atau **Tolak**.
   - Worker hanya membaca Firestore. Perubahan data dijalankan aplikasi setelah disetujui, dan seluruh angka belanja dihitung oleh kode, bukan oleh model AI.
   - Menyimpan riwayat rencana dan keputusan, serta menampilkan **perkiraan nilai bahan terselamatkan** dalam rupiah.
2. **Food Scanner (Scan Food & Barcode)**
   - **Scan Food:** Memotret bahan makanan langsung di dalam aplikasi (`camera`) atau memilih foto dari galeri (`image_picker`), mengompresi gambar (≤1024 px, ≤500 KB), lalu mengidentifikasi nama bahan, kategori, kondisi visual (*Condition*), catatan AI, dan estimasi masa simpan untuk tiga lokasi penyimpanan (**Pantry**, **Fridge**, **Freezer**).
   - **Barcode:** Memindai barcode kemasan produk (EAN/UPC maupun QR GS1 Digital Link) menggunakan `mobile_scanner`, mencocokkan data produk melalui katalog **Open Food Facts**, serta menentukan kategori dan estimasi masa simpan menggunakan AI.
3. **Pantry / Inventory**
   - Mengelola daftar persediaan bahan makanan yang diurutkan otomatis berdasarkan sisa estimasi masa simpan terdekat.
   - Mendukung pencarian nama bahan, filter lokasi penyimpanan (**Fridge**, **Pantry**, **Freezer**), filter kategori bahan, indikator status sinkronisasi (tersinkron, sedang menyinkronkan, offline, atau gagal), pengisian manual, serta pengubahan detail bahan.
   - Mencatat **harga satuan** bahan (opsional), misalnya harga per kg, yang dipakai Agen Dapur untuk menghitung belanja dan nilai bahan terselamatkan. Bahan tanpa harga memakai perkiraan AI yang diberi label "perkiraan".
4. **Recipe Finder & Resep Favorit**
   - Menghasilkan rekomendasi resep masakan berdasarkan bahan yang tersedia di Pantry dengan filter lokasi penyimpanan, *cuisine*, dan pemilihan bahan spesifik.
   - Membuat ilustrasi foto masakan secara otomatis menggunakan **Cloudflare Workers AI** (`@cf/black-forest-labs/flux-1-schnell`) yang disimpan di perangkat lokal.
   - Menampilkan detail resep dalam tab bahan, peralatan, dan langkah memasak.
   - Menyimpan **Resep Favorit** sebagai snapshot lokal lengkap sehingga tetap dapat dibaca tanpa koneksi internet.
5. **Smart Notification**
   - Menjadwalkan pengingat lokal pada perangkat (`flutter_local_notifications`) pada **H-1** dan **H-0** sebelum estimasi akhir masa simpan bahan makanan.
   - Menggabungkan pengingat secara cerdas (maksimal 3 notifikasi individual + 1 notifikasi ringkasan per jadwal) untuk mencegah spam notifikasi, dilengkapi *deep link* menuju detail bahan di Pantry.
6. **Home, Authentication & Profile**
   - **Authentication:** Registrasi dengan persetujuan Syarat & Ketentuan dan Kebijakan Privasi, verifikasi akun via link email Firebase, login, serta reset kata sandi.
   - **Home / Dashboard:** Ringkasan jumlah bahan per lokasi penyimpanan, pintu masuk **Agen Dapur**, banner peringatan bahan yang mendekati batas estimasi masa simpan, bottom sheet pengingat, pratinjau 3 bahan terdekat di Pantry, dan 1 rekomendasi resep AI.
   - **Profile & Settings:** Pengelolaan detail profil (nama tampilan, nama lengkap, telepon), ubah kata sandi, sakelar notifikasi, halaman bantuan dan tentang aplikasi, serta logout yang membersihkan data lokal perangkat.

---

## Contoh Penggunaan

**Menyusun menu dan belanja dengan Agen Dapur**

1. Daftar, verifikasi email, lalu masuk.
2. Tekan tombol tambah di tengah navigasi bawah untuk memindai bahan. Periksa hasilnya, isi jumlah dan satuan, lalu isi harga satuan bila ada.
3. Di Home, buka **Agen Dapur** dan isi formnya, misalnya:

   | Isian | Contoh |
   |---|---|
   | Tujuan | Susun menu besok, habiskan stok yang hampir kedaluwarsa |
   | Jumlah porsi | 40 |
   | Tanggal masak | Besok |
   | Batas belanja (opsional) | Rp150.000 |

4. Tekan **Susun rencana**. Bila ada data yang kurang, agen bertanya lebih dulu, misalnya jumlah stok suatu bahan. Isi jawabannya, lalu tekan **Jawab dan lanjutkan**. Jawaban jumlah stok juga disimpan ke Pantry.
5. Periksa langkah agen, rencana menu, perkiraan belanja, dan bagian **Perlu diperhatikan**.
6. Putuskan setiap kartu di bagian **Butuh persetujuanmu**:
   - **Daftar belanja:** setelah disetujui, daftarnya tersimpan di menu **Daftar belanja** dan dapat dicentang saat berbelanja.
   - **Pesanan ke pemasok:** hanya diusulkan bila tujuannya memang meminta pemesanan. Pilih pemasok, lalu WhatsApp terbuka dengan pesan terisi. Pengguna sendiri yang menekan kirim.
   - **Pengurangan stok:** setujui setelah selesai memasak. Kartunya dapat dibuka lagi dari **Riwayat**. Bila stok sudah berubah dan tidak cukup, tidak ada stok yang dikurangi.

Agen Dapur dibatasi 5 rencana per jam dan 15 per hari untuk setiap pengguna. Jawaban atas pertanyaan agen tidak dihitung. Jumlah bahan per porsi adalah rekomendasi; periksa kondisi bahan sebelum dimasak.

**Mencoba tanpa kuota AI**

Jalankan aplikasi dalam [Mode Mock](#1-aplikasi-flutter). Agen Dapur akan menampilkan rencana contoh yang tetap, apa pun isi formnya. Tulis kata "tanya" pada tujuan untuk melihat alur pertanyaan stok. Mode ini tetap memerlukan login.

> **Status Agen Dapur:** sudah terbukti di ponsel Android dengan Gemini dan Firestore asli: menyusun rencana, menyimpan riwayat dan daftar belanja, mengurangi stok, serta membuka draf pesanan WhatsApp.

---

## Arsitektur & Tech Stack (Zero-Cost)

Optimeal dirancang dengan prinsip **nol biaya dan tanpa billing account** (seluruh layanan berjalan di *free tier* tanpa kartu kredit):

| Komponen | Teknologi / Layanan | Keterangan |
|---|---|---|
| **Mobile Client** | Flutter (Dart `^3.14.0`), Riverpod | Tema terang (*Light Mode*), antarmuka berbahasa Indonesia, tipografi **Inter** & **Lora**. |
| **Authentication** | Firebase Authentication (Spark Plan) | Email/Password, verifikasi email link, dan reset sandi. |
| **Database** | Cloud Firestore (Spark Plan) | Menyimpan profil pengguna, Pantry, cache resep, favorit, riwayat notifikasi, riwayat agen, daftar belanja, dan pemasok dengan *offline persistence*. |
| **AI Proxy** | Cloudflare Workers (Free Plan) | Memverifikasi Firebase ID Token (JWKS) dan menyimpan `GEMINI_API_KEY` sebagai *secret* di sisi server. |
| **Vision, Recipe & Agent AI** | Google Gemini API (Free Tier) | Model utama `gemini-3.8-flash`; *function calling* Agen Dapur memakai `gemini-3.5-flash-lite`. Keduanya dengan dukungan *fallback models* saat sibuk/kuota tercapai. |
| **Recipe Image AI** | Cloudflare Workers AI (Free Plan) | Model `@cf/black-forest-labs/flux-1-schnell` melalui binding `AI` untuk membuat gambar resep. |
| **Product Lookup** | Open Food Facts API | Katalog produk kemasan gratis untuk mode pemindaian Barcode. |
| **Local Storage** | Penyimpanan Perangkat (`path_provider`, `shared_preferences`) | Menyimpan foto bahan makanan, gambar resep, snapshot favorit, dan waktu sinkronisasi terakhir secara lokal. |

---

## Mode Operasi (Online & Offline)

| Kemampuan | Online | Offline |
|---|:---:|:---:|
| Melihat daftar & detail Pantry (termasuk foto lokal) | ✅ | ✅ (dari cache lokal) |
| Mencari & memfilter bahan di Pantry | ✅ | ✅ (berbasis cache lokal) |
| Membuka daftar & detail Resep Favorit | ✅ | ✅ (dari snapshot lokal) |
| Menerima notifikasi pengingat masa simpan | ✅ | ✅ (notifikasi lokal terjadwal) |
| Melihat riwayat agen & daftar belanja | ✅ | ✅ (dari cache lokal) |
| Menjalankan Agen Dapur & memutuskan aksinya | ✅ | ❌ (tombol nonaktif + pesan offline) |
| Mengubah daftar belanja & data pemasok | ✅ | ❌ (tombol nonaktif + pesan offline) |
| Food Scanner (Scan Food & Barcode) | ✅ | ❌ (tombol nonaktif + pesan offline) |
| Menambah, mengubah, atau menghapus bahan Pantry | ✅ | ❌ (tombol nonaktif + pesan offline) |
| Generate rekomendasi resep & ubah favorit | ✅ | ❌ (tombol nonaktif + pesan offline) |
| Mengubah profil, kata sandi, & preferensi notifikasi | ✅ | ❌ (tombol nonaktif + pesan offline) |

---

## Struktur Direktori

```text
Optimeal/
├── android/                  # Konfigurasi platform Android & MainActivity
├── assets/
│   ├── fixtures/             # Data dummy JSON untuk mode mock & pengujian
│   ├── fonts/                # Font bundel lokal (Inter & Lora)
│   └── images/               # Aset gambar statis aplikasi
├── Docs/
│   ├── PRD.md                # Product Requirements Document
│   ├── DevelopmentPlan.md    # Rencana tahapan & pembagian modul tim
│   └── Contracts.md          # Kontrak skema data Firestore & endpoint Worker
├── lib/
│   ├── core/                 # Konfigurasi, konektivitas/sync, model utama, tema, widget bersama
│   ├── features/
│   │   ├── agent/            # Agen Dapur: form tujuan, rencana, kartu persetujuan, daftar belanja, pemasok
│   │   ├── auth/             # Login, Register, Verify Email, Forgot Password, Legal Sheet
│   │   ├── home/             # Home Dashboard & ringkasan inventaris
│   │   ├── notification/     # Planner notifikasi lokal, service, banner expiring soon
│   │   ├── pantry/           # Daftar Pantry, detail bahan, form Add/Edit Food, penyimpanan foto lokal
│   │   ├── profile/          # Profile Hub, Profile Details, Password, Support, About, Logout
│   │   ├── recipes/          # Recipe Finder, detail resep, favorit, cache & kuota, gambar resep AI
│   │   └── scanner/          # Kamera in-app Scan Food, pemindai Barcode, kompresi gambar, klien AI
│   ├── firebase_options.dart # Konfigurasi Firebase platform
│   └── main.dart             # Entry point aplikasi, AuthGate, dan AppShell (bottom navigation)
├── test/                     # Unit test & widget test per modul fitur
├── worker/                   # Kode sumber Cloudflare Worker (proxy Gemini & Workers AI)
│   ├── src/index.ts          # Handler endpoint AI & verifikasi token Firebase
│   ├── src/agent.ts          # Loop function calling Agen Dapur
│   ├── src/pantry.ts         # Membaca stok dari Firestore (hanya baca)
│   ├── src/shopping.ts       # Perhitungan belanja tanpa AI
│   ├── test/                 # Unit test Worker
│   └── wrangler.jsonc        # Konfigurasi deployment Cloudflare Worker
├── firestore.rules           # Aturan keamanan Cloud Firestore berbasis UID pemilik
└── pubspec.yaml              # Dependensi & konfigurasi aset Flutter
```

---

## Prasyarat Sistem

**Untuk memakai aplikasi**
- Ponsel Android 7.0 (API 24) atau lebih baru, terhubung ke internet.
- Akun email yang bisa menerima email verifikasi.
- Izin yang diminta aplikasi: kamera (memotret bahan dan memindai barcode) dan notifikasi (pengingat masa simpan).

**Untuk membangun dari kode**
- Flutter SDK versi stabil dengan Dart 3.14 atau lebih baru (dikembangkan dengan Flutter 3.50.3).
- Android SDK dan JDK 21 (sama dengan workflow rilis di `.github/workflows/release-apk.yml`).
- Perangkat Android atau emulator dengan USB debugging aktif.

**Untuk menjalankan Cloudflare Worker**
- Node.js 22.6 atau lebih baru (tes Worker memakai `--experimental-strip-types`).
- Akun Cloudflare untuk `wrangler dev` dan deploy. Binding Workers AI selalu memakai layanan Cloudflare asli, termasuk saat berjalan lokal.
- API key Gemini dari Google AI Studio.

---

## Variabel Lingkungan

Tidak ada rahasia yang disimpan di aplikasi. API key Gemini hanya ada di Worker.

**Aplikasi Flutter** (diatur saat build dengan `--dart-define`)

| Nama | Bawaan | Fungsi |
|---|---|---|
| `AI_PROXY_URL` | `https://optimeal-ai.nahluljamil-a.workers.dev` | Alamat Worker. Ganti ke Worker lokal, misalnya `http://127.0.0.1:8787` bersama `adb reverse tcp:8787 tcp:8787`. |
| `USE_MOCK` | `false` | `true` membuat fitur AI membaca data contoh dari `assets/fixtures` tanpa memanggil Worker. Login Firebase tetap diperlukan. |

Konfigurasi Firebase ada di `lib/firebase_options.dart` dan `android/app/google-services.json`. Isinya bukan rahasia; akses data dijaga oleh `firestore.rules`.

**Cloudflare Worker**

| Nama | Jenis | Tempat | Fungsi |
|---|---|---|---|
| `GEMINI_API_KEY` | Rahasia | `worker/.dev.vars` saat lokal (salin dari `.dev.vars.example`), `npx wrangler secret put GEMINI_API_KEY` saat deploy | Memanggil Gemini. Jangan di-commit. |
| `FIREBASE_PROJECT_ID` | Variabel | `worker/wrangler.jsonc` | Proyek Firebase untuk memeriksa token login dan membaca stok. |
| `GEMINI_MODEL` | Variabel | `worker/wrangler.jsonc` | Model utama untuk foto, barcode, dan resep. |
| `GEMINI_FALLBACK_MODELS` | Variabel | `worker/wrangler.jsonc` | Model cadangan, dipisah koma, dipakai saat model utama sibuk atau kuotanya habis. |
| `GEMINI_AGENT_MODELS` | Variabel | `worker/wrangler.jsonc` | Urutan model untuk Agen Dapur. |
| `AI` | Binding | `worker/wrangler.jsonc` | Cloudflare Workers AI untuk gambar resep. |

---

## Persiapan & Cara Menjalankan

### 0. Memasang APK (tanpa membangun)

1. Buka [rilis terbaru di GitHub](https://github.com/NahlulJamil/Optimeal/releases/latest) dari ponsel Android.
2. Unduh berkas `optimeal-v….apk` di bagian **Assets**.
3. Buka berkasnya. Bila Android meminta, izinkan pemasangan aplikasi dari browser atau pengelola berkas tersebut.
4. Jika versi lama masih terpasang dan pemasangan gagal, hapus aplikasi lama dulu, lalu ulangi. APK ditandatangani dengan kunci yang bisa berbeda antarrilis.
5. Buka Optimeal, lalu daftar atau masuk (lihat [Akun Demo](#akun-demo)).

### 1. Aplikasi Flutter

Pastikan [prasyarat](#prasyarat-sistem) sudah terpasang dan perangkat atau emulator Android aktif. Penjelasan setiap `--dart-define` ada di [Variabel Lingkungan](#variabel-lingkungan).

```powershell
# Unduh dependensi
flutter pub get

# Jalankan dalam mode nyata (terhubung ke Firebase & Cloudflare Worker default)
flutter run

# Atau jalankan dengan URL Worker kustom
flutter run --dart-define=AI_PROXY_URL=https://optimeal-ai.nahluljamil-a.workers.dev

# Atau jalankan dalam Mode Mock (membaca fixture lokal tanpa kuota AI)
flutter run --dart-define=USE_MOCK=true
```

### 2. Proxy AI (Cloudflare Worker)

Kode proxy berada di folder [`worker/`](worker/README.md).

```powershell
cd worker
npm install

# Menjalankan secara lokal
copy .dev.vars.example .dev.vars
# Isi GEMINI_API_KEY di dalam file .dev.vars
npx wrangler dev

# Pemeriksaan tipe TypeScript
npm run typecheck

# Deploy ke Cloudflare Workers
npx wrangler login
npx wrangler secret put GEMINI_API_KEY
npx wrangler deploy
```

Endpoint yang dilayani oleh Worker (seluruhnya wajib menyertakan header `Authorization: Bearer <Firebase ID Token>`):
- `POST /analyze-food` — Identifikasi bahan makanan dari foto terkompresi.
- `POST /analyze-barcode` — Identifikasi produk kemasan dari kode barcode/GTIN.
- `POST /generate-recipes` — Rekomendasi 3 resep berdasarkan daftar bahan Pantry & filter *cuisine*.
- `POST /generate-recipe-image` — Pembuatan gambar resep menggunakan Cloudflare Workers AI.
- `POST /agent` — Agen Dapur: menyusun rencana menu dan belanja, lalu mengembalikan usulan aksi yang menunggu persetujuan.

---

## Pengujian

Seluruh pengujian widget dan unit otomatis berjalan dalam *mock mode* melalui `test/flutter_test_config.dart`:

```powershell
# Menjalankan seluruh unit & widget test Flutter
flutter test

# Analisis statis kode Dart
flutter analyze
```

Unit test Worker memakai Node.js 22.6 ke atas dan model tiruan, sehingga tidak memakai kuota Gemini:

```powershell
cd worker
npm test
```

---

## Dokumentasi Proyek

- [**PANDUAN-PENGGUNA.md**](Docs/PANDUAN-PENGGUNA.md) — Cara memasang dan memakai aplikasi per layar, Agen Dapur langkah demi langkah, batasan, contoh skenario warung, dan cara melapor masalah.
- [**PRD.md**](Docs/PRD.md) — Spesifikasi kebutuhan produk, alur pengguna, batasan kuota, dan aturan desain.
- [**DevelopmentPlan.md**](Docs/DevelopmentPlan.md) — Pembagian tanggung jawab 3 developer, tahapan pengembangan, dan matriks pengujian offline.
- [**Contracts.md**](Docs/Contracts.md) — Spesifikasi model data (`FoodItem`, `Recipe`, `FavoriteRecipe`, `NotificationRecord`, `UserProfile`, `AgentRun`, `ShoppingList`, `Supplier`) dan kontrak API Worker.
- [**worker/README.md**](worker/README.md) — Panduan khusus setup, pengujian, dan deployment Cloudflare Worker.

---

## Akun Demo

Akun demo bersama dengan data contoh belum tersedia di repo ini. Kredensialnya tidak ditulis di repo publik; bila disediakan untuk juri, kredensial diberikan lewat berkas pengumpulan lomba.

Untuk mencoba sekarang, buat akun sendiri:

1. Pasang APK (lihat [Memasang APK](#0-memasang-apk-tanpa-membangun)), lalu pilih daftar.
2. Buka tautan verifikasi di email, lalu masuk.
3. Tambahkan beberapa bahan di Pantry, misalnya lewat isian manual, lalu coba Agen Dapur. Contoh lengkap ada di [Contoh Penggunaan](#contoh-penggunaan) dan [Panduan Pengguna](Docs/PANDUAN-PENGGUNA.md).

Agen Dapur dibatasi 5 kali per jam dan 15 kali per hari. Hitungannya disimpan di perangkat untuk tiap akun dan dihapus saat logout.

---

## Lisensi dan Kredit

Hak cipta © 2026 tim Optimeal. Kode ini dibuka agar dapat dilihat dan dinilai, tetapi tidak dirilis dengan lisensi open source. Untuk memakai, mengubah, atau menyebarkannya, minta izin tim lebih dulu.

Bahan pihak ketiga tetap memakai lisensinya masing-masing:

- Font Inter dan Lora di `assets/fonts`: SIL Open Font License 1.1.
- Data produk kemasan: [Open Food Facts](https://world.openfoodfacts.org), Open Database License.
- Gambar resep dibuat dengan model FLUX.1 schnell lewat Cloudflare Workers AI.
