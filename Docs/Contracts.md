# KONTRAK DATA & API — OPTIMEAL

**Versi:** 1.6

**Mengacu pada:** PRD Optimeal v1.20 dan DevelopmentPlan v1.14

**Pemilik:** Developer 1 (Core Application, Backend & Integrasi)

**Berlaku untuk:** Developer 1, Developer 2, Developer 3, kode Cloudflare Worker, dan fixture mock.

> **Posisi dokumen ini:** penjabaran teknis dari PRD Bagian 6 (Data Requirements) dan kontrak Cloudflare Worker pada DevelopmentPlan. Dokumen ini **tidak menambah aturan produk**. Jika ada pertentangan, PRD dan DevelopmentPlan yang menang, dan kontrak ini wajib diperbaiki (lihat Bagian 7).

---

## 1. KONVENSI

| Hal | Aturan |
|---|---|
| Penamaan field | `camelCase` di JSON, Dart, dan dokumen Firestore. |
| Penamaan enum value | `snake_case`, huruf kecil semua. |
| Tipe ID | `String`. Tidak ada ID numerik. |
| Waktu di database | Firestore `Timestamp`. |
| Waktu di JSON API | ISO-8601 UTC dengan akhiran `Z`, contoh `2026-05-18T00:00:00.000Z`. |
| Waktu di UI | Di-format di client dengan `intl`. **Jangan menyimpan string tanggal hasil format.** |
| Format tanggal UI | `d MMM yyyy`, locale `id` → `18 Mei 2026` |
| Uang | Rupiah, Number ≥ 0 tanpa simbol. Tampilan UI: `Rp14.000`. |
| Field opsional | Boleh `null`. Field yang tidak ada dianggap `null`. |
| Boolean | Awalan `has`/`is` (mis. `hasPhoto`). |
| Satuan | String bebas: `g`, `kg`, `pcs`, `bunch`, `ml`, `L`, dll. |
| Angka hari | Integer ≥ 1. Tidak boleh 0 atau negatif. |

**Aturan penting tanggal:** contoh di Figma `May 18, 2026` adalah **format tampilan**, bukan format penyimpanan. Database dan API selalu memakai ISO-8601/Timestamp agar bisa dihitung, diurutkan, dan dikonversi ke bahasa apa pun.

---

## 2. ENUM

### 2.1 `StorageLocation`

| Nilai data | Label UI | Keterangan |
|---|---|---|
| `room_temperature` | **Pantry** | Penyimpanan suhu ruang. |
| `fridge` | **Fridge** | Kulkas. |
| `freezer` | **Freezer** | Freezer. |

- Label UI **tidak** diterjemahkan antar bahasa; tetap `Pantry` / `Fridge` / `Freezer`.
- Catatan: Home di Figma masih menulis *Room* / *Chiller*; Figma perlu dirapikan agar sama dengan tabel ini.

### 2.2 `ThemeMode`

`light` · `dark` — default `light`.

### 2.3 `Language`

`en` · `id` — default `id`. Antarmuka hanya berbahasa Indonesia; nilai `en` pada akun lama diabaikan.

### 2.4 `NotificationStatus`

`scheduled` · `delivered` · `read` · `cancelled`.

### 2.5 `AgentRunStatus`

`needs_input` · `awaiting_approval` · `completed`.

`completed` ditetapkan aplikasi ketika tidak ada lagi aksi berstatus `pending`. Worker tidak pernah mengirim nilai ini.

### 2.6 `AgentActionType`

`deduct_stock` · `save_shopping_list` · `draft_supplier_order`.

### 2.7 `AgentActionStatus`

| Nilai | Arti |
|---|---|
| `pending` | Menunggu keputusan pengguna. Satu-satunya status yang dikirim Worker. |
| `executed` | Disetujui dan berhasil dijalankan. Untuk `draft_supplier_order` artinya draf dibuka, bukan pesanan terkirim. |
| `rejected` | Ditolak pengguna. |
| `failed` | Disetujui tetapi dibatalkan karena data sudah berubah (mis. stok tidak cukup). |

Kegagalan jaringan tidak mengubah status; aksi tetap `pending`. Status selain `pending` bersifat final.

### 2.8 `PriceSource`

`pantry` (dari `unitPrice`) · `user` (diisi pengguna) · `estimate` (perkiraan AI, wajib berlabel "perkiraan").

### 2.9 `MenuStockStatus`

| Nilai di aplikasi | Label UI dan nilai dari Worker |
|---|---|
| `enough` | `Cukup` |
| `short` | `Kurang` |
| `unknown` | `Belum bisa dicek` |

Tidak pernah disimpan ke Firestore. Aturan hitungnya ada di PRD 3.10 dan dijalankan oleh `lib/features/menu/domain/menu_stock.dart` serta `worker/src/menu.ts`. Keduanya **wajib diubah bersamaan**.

---

## 3. MODEL

### 3.1 `FoodItem`

Path: `users/{uid}/pantry/{foodId}`

| Field | Tipe | Nullable | Sumber | Keterangan |
|---|---|---|---|---|
| `foodId` | String | ❌ | Sistem | ID dokumen. |
| `userId` | String | ❌ | Sistem | Sama dengan `uid`. |
| `name` | String | ❌ | AI / pengguna | Bisa dikoreksi. |
| `category` | String | ❌ | AI / pengguna | Mis. `Fruit`, `Vegetable`. |
| `quantity` | Number | ✅ | Pengguna | Boleh kosong. |
| `unit` | String | ✅ | Pengguna | Wajib diisi bila `quantity` diisi. |
| `unitPrice` | Number | ✅ | Pengguna | Rupiah per `unit`, ≥ 0. Wajib `null` bila `unit` kosong. |
| `storageLocation` | `StorageLocation` | ❌ | Pengguna | `room_temperature` / `fridge` / `freezer`. |
| `purchaseDate` | Timestamp | ❌ | Pengguna | Default hari ini, pukul 00:00 lokal. |
| `shelfLifeDays` | Integer | ❌ | AI / pengguna | ≥ 1. Bisa di-override manual. |
| `estimatedEndDate` | Timestamp | ❌ | Sistem | `purchaseDate + shelfLifeDays`. Dihitung ulang setiap kali salah satu berubah. |
| `visualCondition` | String | ✅ | AI / pengguna | Boleh kosong untuk hasil barcode. Dapat dikoreksi sebelum disimpan. |
| `aiNote` | String | ✅ | AI | Opsional. |
| `hasPhoto` | Boolean | ❌ | Sistem | Default `false`. |
| `createdAt` | Timestamp | ❌ | Sistem | — |
| `updatedAt` | Timestamp | ❌ | Sistem | — |

**Contoh JSON (wire format):**

```json
{
  "foodId": "f_9x2Kp",
  "userId": "uid_123",
  "name": "Strawberries",
  "category": "Fruit",
  "quantity": 1,
  "unit": "punnet",
  "unitPrice": 25000,
  "storageLocation": "fridge",
  "purchaseDate": "2026-11-07T00:00:00.000Z",
  "shelfLifeDays": 4,
  "estimatedEndDate": "2026-11-11T00:00:00.000Z",
  "visualCondition": "Starting to soften, color is still red.",
  "aiNote": "Slight moisture in the container, no visible mold.",
  "hasPhoto": true,
  "createdAt": "2026-11-07T03:12:44.000Z",
  "updatedAt": "2026-11-07T03:12:44.000Z"
}
```

**Aturan turunan:**

- `quantity` tanpa `unit` dianggap tidak valid → tampilkan `—` di UI, jangan menebak satuan.
- Mengubah `unit` mengosongkan `unitPrice`, kecuali pengguna mengisi harga baru pada form yang sama.
- Dokumen lama tanpa `unitPrice` tetap valid dan dibaca sebagai `null`.
- Mengubah `storageLocation` memilih ulang `shelfLifeDays` default, kecuali pengguna sudah mengisi manual.
- `estimatedEndDate` **tidak pernah** dikirim dari client; selalu dihitung sistem.

### 3.2 `Recipe`

Path: `users/{uid}/recipes/{recipeId}`

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `recipeId` | String | ❌ | ID unik. |
| `name` | String | ❌ | — |
| `description` | String | ❌ | — |
| `illustrationKey` | String | ❌ | Kunci ikon cadangan, bukan URL. Gambar resep tidak disimpan di model ini (PRD 6.3). |
| `cuisine` | String | ❌ | Mis. `Western`, `Indonesian`. |
| `cookingTechnique` | String | ❌ | Mis. `Saute`, `Steam`. |
| `cookingTimeMinutes` | Integer | ❌ | ≥ 1. |
| `ingredientsAvailable` | List\<String\> | ❌ | Bahan yang ada di Pantry. |
| `ingredientsMissing` | List\<String\> | ❌ | Bahan tambahan. |
| `equipment` | List\<String\> | ❌ | Peralatan. |
| `steps` | List\<String\> | ❌ | Urut langkah memasak. |
| `generatedAt` | Timestamp | ❌ | — |
| `lastAccessedAt` | Timestamp | ❌ | Untuk kebijakan cache. |

**Contoh JSON:**

```json
{
  "recipeId": "r_001",
  "name": "Spinach Pasta",
  "description": "Creamy pasta with fresh spinach and garlic.",
  "illustrationKey": "recipe_western_pasta",
  "cuisine": "Western",
  "cookingTechnique": "Saute",
  "cookingTimeMinutes": 15,
  "ingredientsAvailable": ["150 g pasta", "100 g fresh spinach"],
  "ingredientsMissing": ["100 ml cooking cream", "30 g Parmesan"],
  "equipment": ["Cooking pot", "Frying pan", "Strainer"],
  "steps": ["Boil the pasta until al dente.", "Saute garlic and onion.", "Add spinach and cream.", "Combine and serve."],
  "generatedAt": "2026-11-19T04:00:00.000Z",
  "lastAccessedAt": "2026-11-19T04:00:00.000Z"
}
```

### 3.3 `FavoriteRecipe`

Path: `users/{uid}/favorites/{recipeId}`

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `favoriteId` | String | ❌ | Sama dengan `recipeId`. |
| `userId` | String | ❌ | — |
| `recipeSnapshot` | Map\<Recipe\> | ❌ | Salinan lengkap untuk mode offline. |
| `savedAt` | Timestamp | ❌ | — |

### 3.4 `NotificationRecord`

Path: `users/{uid}/notifications/{notificationId}`

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `notificationId` | String | ❌ | ID notifikasi lokal. |
| `userId` | String | ❌ | — |
| `foodId` | String | ❌ | ID bahan, atau `"summary"` untuk notifikasi ringkasan. |
| `title` | String | ❌ | — |
| `body` | String | ❌ | — |
| `scheduledAt` | Timestamp | ❌ | — |
| `status` | `NotificationStatus` | ❌ | — |

### 3.5 `UserProfile`

Path: `users/{uid}`

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `uid` | String | ❌ | Firebase UID. |
| `name` | String | ❌ | Display Name pengguna. |
| `fullName` | String | ✅ | Nama lengkap pengguna (opsional). |
| `email` | String | ❌ | — |
| `photoUrl` | String | ✅ | URL foto profil Firebase (bukan foto bahan). |
| `phoneCountryCode` | String | ✅ | Kode negara telepon, default `+62`. |
| `phoneNumber` | String | ✅ | Nomor telepon pengguna (opsional). |
| `themeMode` | `ThemeMode` | ❌ | Default `light`. |
| `language` | `Language` | ❌ | Default `id`. |
| `notificationsEnabled` | Boolean | ❌ | Default `true`. |
| `notificationThresholdDays` | Integer | ❌ | Default `1`; tidak ada kontrol UI pada versi ini. |
| `createdAt` | Timestamp | ❌ | — |
| `updatedAt` | Timestamp | ❌ | — |

### 3.6 `ShelfLifeEstimate`

Dipakai bersama oleh `analyze-food` dan `analyze-barcode`.

```json
{
  "room_temperature": 1,
  "fridge": 4,
  "freezer": 30
}
```

Ketiga key wajib ada dan bernilai integer ≥ 1. Bila AI gagal memberi nilai valid, client memakai `foodCatalog/{category}`, kecuali bahan segar dalam `fallbackShelfLifeByName` (jahe, bawang merah, bawang putih, cabai, roti tawar) yang punya angka sendiri.

### 3.7 `AgentRun`

Path: `users/{uid}/agentRuns/{runId}`. Ditulis oleh aplikasi, bukan Worker.

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `runId` | String | ❌ | ID dokumen, dibuat aplikasi. |
| `userId` | String | ❌ | — |
| `goal` | String | ❌ | 1–500 karakter. |
| `portions` | Integer | ❌ | 1–500. |
| `cookDate` | Timestamp | ❌ | Pukul 00:00 lokal. |
| `budget` | Number | ✅ | Rupiah. `null` berarti tanpa batas. |
| `status` | `AgentRunStatus` | ❌ | — |
| `clarifications` | List\<Map\> | ❌ | `{ question, answer }`; boleh kosong. |
| `steps` | List\<AgentStep\> | ❌ | Jejak langkah. |
| `plan` | Map\<AgentPlan\> | ✅ | `null` selama `needs_input`. |
| `actions` | List\<AgentAction\> | ❌ | — |
| `warnings` | List\<String\> | ❌ | — |
| `rescuedValue` | Number | ❌ | Nilai bahan terselamatkan (Rp). Default `0`; diisi saat `deduct_stock` dijalankan. |
| `createdAt` | Timestamp | ❌ | — |
| `updatedAt` | Timestamp | ❌ | — |

**`AgentStep`:** `order` (Integer), `tool` (String), `summary` (String, Bahasa Indonesia), `ok` (Boolean).

**`AgentPlan`:**

| Field | Tipe | Keterangan |
|---|---|---|
| `summary` | String | Ringkasan rencana. |
| `menus` | List | `{ name, portions, ingredients: [{ name, foodId?, quantity, unit }] }`. `quantity` adalah total untuk seluruh porsi. |
| `shopping` | Map | `{ items, total, overBudgetBy }`. |

Butir `shopping.items`: `name`, `quantity`, `unit`, `unitPrice`, `subtotal`, `priceSource`.
`overBudgetBy` bernilai `0` bila sesuai batas atau tanpa batas belanja.

**`AgentAction`:**

| Field | Tipe | Keterangan |
|---|---|---|
| `actionId` | String | Unik dalam satu `AgentRun`. |
| `type` | `AgentActionType` | — |
| `title` | String | Judul kartu. |
| `reason` | String | Alasan agen mengusulkan aksi. |
| `payload` | Map | Lihat tabel berikut. |
| `status` | `AgentActionStatus` | — |
| `wasEdited` | Boolean | Default `false`; `true` bila pengguna mengubah `payload`. |
| `decidedAt` | Timestamp? | Waktu keputusan pengguna. |

| `type` | `payload` |
|---|---|
| `deduct_stock` | `{ items: [{ foodId, name, quantity, unit, stockBefore, stockAfter }] }` — `quantity` memakai `unit` yang tersimpan di Pantry. |
| `save_shopping_list` | `{ title, items }` — `items` sama dengan `shopping.items`. |
| `draft_supplier_order` | `{ items: [{ name, quantity, unit }] }` — pemasok dipilih pengguna pada kartu; teks pesan disusun aplikasi. |

### 3.8 `ShoppingList`

Path: `users/{uid}/shoppingLists/{listId}`

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `listId` | String | ❌ | — |
| `userId` | String | ❌ | — |
| `runId` | String | ❌ | `AgentRun` asal. |
| `title` | String | ❌ | — |
| `items` | List\<Map\> | ❌ | Butir `shopping.items` ditambah `isBought` (Boolean, default `false`). |
| `total` | Number | ❌ | Dihitung ulang aplikasi bila butir diedit. |
| `createdAt` | Timestamp | ❌ | — |
| `updatedAt` | Timestamp | ❌ | — |

### 3.9 `Supplier`

Path: `users/{uid}/suppliers/{supplierId}`

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `supplierId` | String | ❌ | — |
| `userId` | String | ❌ | — |
| `name` | String | ❌ | — |
| `whatsappNumber` | String | ❌ | Format internasional, angka saja, mis. `628xxxxxxxxxx`. Tidak pernah dikirim ke Worker. |
| `createdAt` | Timestamp | ❌ | — |
| `updatedAt` | Timestamp | ❌ | — |

### 3.10 `Menu`

Path: `users/{uid}/menus/{menuId}`

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `menuId` | String | ❌ | ID dokumen. |
| `name` | String | ❌ | 1–120 karakter. |
| `dailyPortions` | Integer | ❌ | Target porsi per hari, 1–1000. |
| `ingredients` | List\<Map\> | ❌ | 1–30 bahan, lihat di bawah. |
| `createdAt` | Timestamp | ❌ | — |
| `updatedAt` | Timestamp | ❌ | — |

Isi tiap bahan:

| Field | Tipe | Nullable | Keterangan |
|---|---|---|---|
| `name` | String | ❌ | 1–80 karakter. |
| `pantryName` | String | ✅ | Nama bahan Pantry yang dipilih pemilik, maksimal 80 karakter. Kosong berarti belum dihubungkan. |
| `quantityPerPortion` | Number | ❌ | Lebih dari 0. |
| `unit` | String | ❌ | 1–20 karakter. |

Form wajib menegakkan batas ini. Worker melewati menu dengan `dailyPortions` di luar batas atau tanpa bahan yang sah, dan memotong sisanya, sehingga menu itu tidak terbaca oleh Agen Dapur.

---

## 4. API

### 4.1 Umum

- **Base URL:** `https://optimeal-ai.<subdomain>.workers.dev`
- **Auth:** `Authorization: Bearer <Firebase ID Token>` pada **setiap** request.
- **Content-Type:** `application/json`
- **Timeout:** 60 detik
- **Retry:** maksimal 2 kali untuk `500` dan `504`. Tidak retry untuk `400`, `401`, `404`, `422`, `429`.
- **Client tidak pernah memanggil Gemini langsung.**

**Format error (semua endpoint):**

```json
{
  "error": {
    "code": "UNAUTHORIZED",
    "message": "Invalid or expired token"
  }
}
```

| HTTP | `code` | Penyebab |
|---|---|---|
| 400 | `INVALID_INPUT` | Body tidak valid / field wajib kosong. |
| 401 | `UNAUTHORIZED` | Firebase ID token tidak ada atau kedaluwarsa. |
| 404 | `NOT_FOUND` | Produk barcode tidak dikenali. |
| 422 | `EMPTY_INGREDIENTS` | Daftar bahan kosong, atau Pantry kosong pada `/agent`. |
| 429 | `RATE_LIMITED` | Kuota AI / rate limit pengguna. |
| 500 | `AI_FAILURE` | Layanan AI gagal. |
| 504 | `TIMEOUT` | AI melewati batas waktu. |

Pesan error tidak boleh membocorkan detail internal (prompt, nama model, stack trace).

### 4.2 `POST /analyze-food`

**Input:**

```json
{
  "imageBase64": "string",
  "mimeType": "image/jpeg"
}
```

- Gambar sudah dikompresi client: maksimal 1024 px, ≤ 500 KB.
- `mimeType`: `image/jpeg` atau `image/png`.

**Output 200:**

```json
{
  "name": "Strawberries",
  "category": "Fruit",
  "confidence": 0.93,
  "visualCondition": "Color is still red, skin slightly soft.",
  "aiNote": "Slight moisture in the container.",
  "shelfLifeDays": { "room_temperature": 1, "fridge": 4, "freezer": 30 }
}
```

**Error:** `400`, `401`, `429`, `500`, `504`.

### 4.3 `POST /analyze-barcode`

**Input:**

```json
{ "barcode": "8991234567890" }
```

**Output 200:**

```json
{
  "name": "Greek Yogurt",
  "category": "Dairy",
  "brand": "Example Brand",
  "packageSize": "500 g",
  "confidence": 0.88,
  "shelfLifeDays": { "room_temperature": 1, "fridge": 14, "freezer": 60 }
}
```

**Error:** `400` (barcode tidak valid), `401`, `404` (produk tidak dikenali), `429`, `500`, `504`.

**Catatan implementasi:** strategi lookup (katalog produk vs model) diputuskan Developer 1. Kontrak respons tidak berubah apa pun strateginya.

### 4.4 `POST /generate-recipes`

**Input:**

```json
{
  "ingredients": [
    { "name": "Spinach", "quantity": 200, "unit": "g", "storageLocation": "fridge" }
  ],
  "filters": { "cuisine": "Western" },
  "excludeRecipeIds": ["r_001"]
}
```

- `quantity` dan `unit` boleh `null`.
- `filters.cuisine` boleh `null` (artinya lintas cuisine).
- `storageLocation` memakai nilai enum, **bukan** label UI.

**Output 200:**

```json
{
  "recipes": [
    {
      "recipeId": "r_002",
      "name": "Spinach Omelette",
      "description": "Quick breakfast using pantry staples.",
      "cuisine": "Western",
      "cookingTechnique": "Pan-fry",
      "cookingTimeMinutes": 10,
      "ingredientsAvailable": ["200 g spinach", "2 eggs"],
      "ingredientsMissing": ["Butter"],
      "equipment": ["Frying pan", "Spatula"],
      "steps": ["Beat the eggs.", "Saute spinach.", "Pour eggs and cook.", "Serve."]
    }
  ]
}
```

**Error:** `400`, `401`, `422`, `429`, `500`, `504`.

### 4.5 `POST /generate-recipe-image`

**Input:**

```json
{
  "name": "Spinach Omelette",
  "cuisine": "Western",
  "ingredients": ["Spinach", "Eggs", "Butter"]
}
```

- `cuisine` boleh `null`; `ingredients` boleh kosong.

**Output 200:**

```json
{ "imageBase64": "string", "mimeType": "image/jpeg" }
```

**Error:** `400`, `401`, `429` (kuota harian Workers AI habis), `500`, `504`.

**Pengecualian retry:** client **tidak** mengulang otomatis endpoint ini, karena setiap percobaan memakai kuota harian. Mode mock tidak memanggil endpoint ini dan menampilkan ikon cadangan.

### 4.6 `POST /agent`

**Input:**

```json
{
  "goal": "Susun menu besok, habiskan stok yang hampir kedaluwarsa",
  "portions": 40,
  "today": "2026-12-20",
  "cookDate": "2026-12-21",
  "utcOffsetMinutes": 420,
  "budget": 150000,
  "clarifications": []
}
```

- `today` dan `cookDate` berformat `YYYY-MM-DD` menurut tanggal lokal pengguna. Ini pengecualian dari aturan ISO-8601 UTC pada Bagian 1, karena yang dibutuhkan adalah tanggal kalender.
- `cookDate` tidak boleh lebih awal dari `today`.
- `utcOffsetMinutes` adalah selisih zona waktu pengguna dari UTC (WIB = 420). Diperlukan karena `estimatedEndDate` tersimpan sebagai tengah malam lokal.
- `budget` boleh `null`.
- `clarifications` berisi maksimal 3 pasang `{ "question", "answer" }`. Endpoint bersifat *stateless*: untuk melanjutkan, aplikasi mengirim ulang seluruh input beserta jawabannya.

**Output 200:**

```json
{
  "status": "awaiting_approval",
  "question": null,
  "steps": [
    { "order": 1, "tool": "get_stock", "summary": "Membaca 12 bahan dari Pantry", "ok": true },
    { "order": 2, "tool": "propose_menu", "summary": "Menyusun menu Sayur Bening Bayam", "ok": true },
    { "order": 3, "tool": "calculate_shopping", "summary": "Perkiraan belanja Rp42.000, sesuai batas", "ok": true }
  ],
  "plan": {
    "summary": "Satu menu untuk 40 porsi yang memakai bayam lebih dulu.",
    "menus": [
      {
        "name": "Sayur Bening Bayam",
        "portions": 40,
        "ingredients": [
          { "name": "Bayam", "foodId": "f_9x2Kp", "quantity": 2, "unit": "kg" },
          { "name": "Jagung manis", "foodId": null, "quantity": 3, "unit": "kg" }
        ]
      }
    ],
    "shopping": {
      "items": [
        { "name": "Jagung manis", "quantity": 3, "unit": "kg", "unitPrice": 14000, "subtotal": 42000, "priceSource": "estimate" }
      ],
      "total": 42000,
      "overBudgetBy": 0
    }
  },
  "actions": [
    {
      "actionId": "a_1",
      "type": "deduct_stock",
      "title": "Kurangi stok setelah memasak",
      "reason": "Bayam dipakai untuk Sayur Bening Bayam.",
      "payload": {
        "items": [
          { "foodId": "f_9x2Kp", "name": "Bayam", "quantity": 2, "unit": "kg", "stockBefore": 2.5, "stockAfter": 0.5 }
        ]
      },
      "status": "pending"
    }
  ],
  "warnings": []
}
```

**Saat `status` = `needs_input`:** `plan` bernilai `null`, `actions` kosong, dan `question` berisi:

```json
{ "kind": "stock_quantity", "text": "Berapa stok bayam saat ini?", "foodId": "f_9x2Kp" }
```

| `kind` | Perilaku aplikasi |
|---|---|
| `stock_quantity` | Menampilkan isian jumlah dan satuan. Jawaban disimpan ke Pantry sebagai perubahan oleh pengguna sendiri, lalu `/agent` dipanggil lagi. |
| `free_text` | Mengirim jawaban lewat `clarifications`. `foodId` bernilai `null`. |

**Aturan Worker:**

1. Membaca `users/{uid}/pantry` lewat Firestore REST API dengan ID token dari request. `uid` diambil dari token terverifikasi, bukan dari body.
2. Maksimal 6 panggilan model per request dan total waktu maksimal 52 detik. Bila batas tercapai dan sudah ada rencana valid, rencana itu dikembalikan beserta `warnings`; bila belum ada, kembalikan `504` atau `500`.
3. Selain input request, data Pantry yang dikirim ke model hanya `foodId`, nama, kategori, jumlah, satuan, harga satuan, lokasi, sisa hari, dan kelayakan pada tanggal masak. Maksimal 60 bahan layak pakai dan 10 bahan yang melewati estimasi.
4. `foodId` dari model yang tidak ada di Pantry ditolak sebagai kesalahan tool dan dikembalikan ke model untuk diperbaiki.
5. `total`, `subtotal`, `overBudgetBy`, `stockBefore`, dan `stockAfter` dihitung kode Worker, tidak diambil dari teks model.
6. Tool persetujuan hanya menghasilkan `actions`. Worker tidak memiliki kode tulis Firestore.
7. Membaca `users/{uid}/menus` dengan cara yang sama (maksimal 50 menu). Isi yang dikirim ke model: nama menu, target porsi, bahan beserta takarannya, kebutuhan, stok, dan status. Bila gagal dibaca, agen tetap berjalan tanpa menu.

**Error:** `400`, `401`, `422`, `429`, `500`, `504`.

**Pengecualian retry:** client **tidak** mengulang otomatis endpoint ini, karena satu request memakai beberapa panggilan AI. Pengguna menekan tombol coba lagi.

### 4.7 `POST /analyze-menu`

**Input:**

```json
{ "name": "Dimsum Sawi" }
```

**Output 200:**

```json
{
  "ingredients": [
    { "name": "Sawi", "quantityPerPortion": 30, "unit": "g" },
    { "name": "Kulit dimsum", "quantityPerPortion": 2, "unit": "lembar" }
  ]
}
```

- Maksimal 30 bahan. Entri cacat dan nama kembar sudah dibuang Worker.
- Tidak mengembalikan `pantryName`; pemilik yang menghubungkannya di aplikasi.
- Tidak menulis database. Hasilnya usulan yang wajib diperiksa pemilik sebelum disimpan.

**Error:** `400` (nama kosong), `401`, `429`, `500`, `504`.

---

## 5. FIXTURE MOCK

Semua developer memakai fixture yang sama sampai backend siap:

| File | Isi | Dipakai untuk |
|---|---|---|
| `assets/fixtures/food_items.json` | 5 `FoodItem` | Home, Pantry, Detail Food, Edit food details |
| `assets/fixtures/recipes.json` | 3 `Recipe` | Recipe Finder, detail resep |
| `assets/fixtures/user_profile.json` | 1 `UserProfile` | Profile, Dark Mode, Language |
| `assets/fixtures/ai_responses.json` | `analyze-food`, `analyze-barcode`, `analyze-menu`, `generate-recipes` | Mock mode |
| `assets/fixtures/agent_responses.json` | `agent`: satu contoh `needs_input` dan satu `awaiting_approval` | Mock mode Agen Dapur |

Aturan fixture:

- Nilai enum wajib valid (terutama `room_temperature`).
- Tanggal memakai ISO-8601 UTC.
- Jangan menaruh URL gambar internet di fixture.
- Fixture diperbarui bersama; kalau kontrak berubah, fixture ikut berubah di commit yang sama.

---

## 6. ATURAN INTEGRASI

1. **Validasi hasil AI di client:** `name` dan `category` tidak kosong, `confidence` 0–1, semua `shelfLifeDays` integer ≥ 1, `storageLocation` termasuk enum.
2. **Fallback estimasi:** jika `shelfLifeDays` tidak valid, pakai `foodCatalog/{category}` atau angka khusus menurut nama (§3.6).
3. **Offline:** seluruh operasi tulis, `analyze-food`, `analyze-barcode`, `analyze-menu`, `generate-recipes`, dan `agent` nonaktif. Baca Pantry dan favorit tetap jalan dari cache.
4. **Foto:** hanya `hasPhoto` yang masuk Firestore. Path file disimpan lokal di `foodPhotos/{foodId}`.
5. **Rate limit aplikasi:** generate resep maksimal 10/jam dan 30/hari per pengguna; dicek di client sebelum memanggil Worker.
6. **Mock mode:** `--dart-define=USE_MOCK=true` membuat layer API membaca fixture, bukan HTTP.
7. **Rate limit agen:** maksimal 5/jam dan 15/hari per pengguna; dicek di client sebelum memanggil `/agent`. Melanjutkan setelah `needs_input` tidak dihitung lagi.
8. **Eksekusi `deduct_stock`:** perubahan Pantry dan status aksi ditulis dalam **satu transaksi Firestore**. Transaksi membaca stok terbaru, memastikan aksi masih `pending` dan satuan tidak berubah, lalu menghitung ulang sisanya. Bila stok tidak cukup, tidak ada stok yang berubah dan status menjadi `failed`. Bahan dengan sisa 0 dihapus.
9. **Nilai terselamatkan:** dijumlahkan dari `quantity × unitPrice` untuk bahan yang sisa harinya ≤ 3 saat transaksi dijalankan. Bahan tanpa `unitPrice` dilewati.
10. **Draf WhatsApp:** aplikasi membuka `https://wa.me/{whatsappNumber}?text=...` melalui `externalUrlLauncherProvider` yang sudah ada.
11. **Security Rules:** `agentRuns`, `shoppingLists`, `suppliers`, dan `menus` memakai aturan `isOwner(uid)` yang sama dengan koleksi pengguna lain. Aturan harus di-deploy sebelum fitur dirilis.

---

## 7. PROSES PERUBAHAN KONTRAK

1. Perubahan field/enum/endpoint **wajib** dibahas dengan Developer 2 dan Developer 3.
2. Jika perubahan menyentuh perilaku produk, perbarui **PRD** dan naikkan versinya lebih dulu.
3. Perbarui `Contracts.md` beserta fixture pada commit yang sama.
4. Naikkan versi dokumen ini dan catat perubahannya di tabel bawah.

| Versi | Tanggal | Perubahan |
|---|---|---|
| 1.0 | 19 Nov 2026 | Versi awal: model `FoodItem`, `Recipe`, `FavoriteRecipe`, `NotificationRecord`, `UserProfile`; endpoint `analyze-food`, `analyze-barcode`, `generate-recipes`; enum `storageLocation` memakai `room_temperature`. |
| 1.1 | 27 Nov 2026 | `illustrationKey` menjadi kunci ikon cadangan karena foto resep kini dari Wikimedia Commons (PRD v1.14). Tidak ada perubahan field atau endpoint. |
| 1.2 | 27 Nov 2026 | `visualCondition` dapat dikoreksi pengguna pada form *Add Food* (PRD v1.15). Tidak ada perubahan field atau endpoint. |
| 1.3 | 27 Nov 2026 | Endpoint baru `generate-recipe-image` untuk gambar resep buatan AI (PRD v1.16). Tidak ada perubahan field. |
| 1.5 | 13 Des 2026 | Agen Dapur (PRD v1.18): endpoint `agent`; model `AgentRun`, `ShoppingList`, `Supplier`; enum 2.5–2.8; field opsional `unitPrice` pada `FoodItem`; default `language` menjadi `id`. |
| 1.6 | 31 Des 2026 | Menu Warung (PRD v1.20): model `Menu`; enum 2.9; endpoint `analyze-menu`; `/agent` membaca `menus`. |
