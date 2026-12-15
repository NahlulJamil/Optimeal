import assert from "node:assert/strict";
import { test } from "node:test";
import {
  bacaKatalog,
  bacaReferensi,
  bandingkan,
  buatPenanya,
  keHari,
  ringkas,
} from "./akurasi_lib.ts";

const bahan = bacaReferensi();
const cari = (id: string) => bahan.find((b) => b.id === id)!;

test("rentang referensi diubah ke hari dengan titik tengah", () => {
  assert.deepEqual(keHari({ min: 3, maks: 5, satuan: "minggu" }), { min: 21, maks: 35, tengah: 28 });
  assert.equal(keHari({ status: "tidak ada data" }), null);
});

test("katalog terbaca dan setiap kategorinya punya bahan uji", () => {
  const { kategori, nama, untuk } = bacaKatalog();
  assert.equal(Object.keys(kategori).length, 8);
  assert.deepEqual(new Set(bahan.map((b) => b.kategori)), new Set(Object.keys(kategori)));
  for (const k of [...Object.values(kategori), ...Object.values(nama)]) {
    assert.ok(Object.values(k).every((n) => n >= 1));
  }
  assert.equal(untuk(cari("cabai-rawit")), nama.cabai);
  assert.equal(untuk(cari("kecap-manis")), kategori["Condiments & Spices"]);
});

test("selisih absolut dan estimasi yang terlalu lama", () => {
  // Pisang: kulkas 3 hari, freezer 60-90 hari, suhu ruang tanpa data.
  const baris = bandingkan([cari("pisang")], () => ({ suhuRuang: 99, kulkas: 7, freezer: 65 }));
  assert.deepEqual(baris.map((b) => b.selisih), [4, -10]);
  assert.deepEqual(ringkas(baris), { n: 2, rataRata: 7, median: 7, dalamRentang: 1, terlaluLama: 1 });
});

test("memakai prompt Worker; hanya gambar yang diganti teks", async () => {
  const terkirim: Array<{ contents: Array<{ parts: Array<Record<string, unknown>> }> }> = [];
  const tiruan = (async (_url, init) => {
    terkirim.push(JSON.parse(String(init!.body)));
    const jawaban = {
      name: "x",
      category: "Vegetables",
      confidence: 1,
      visualCondition: "",
      shelfLifeDays: { room_temperature: 1, fridge: 4, freezer: 300 },
    };
    return Response.json({ candidates: [{ content: { parts: [{ text: JSON.stringify(jawaban) }] } }] });
  }) as typeof fetch;
  const env = { GEMINI_API_KEY: "uji", FIREBASE_PROJECT_ID: "uji", GEMINI_MODEL: "model-uji" };
  const { tanya, selesai } = await buatPenanya(env as never, tiruan);
  try {
    const bayam = await tanya(cari("bayam"), null);
    assert.deepEqual(bayam.masaSimpan, { suhuRuang: 1, kulkas: 4, freezer: 300 });
    assert.equal(bayam.model, "model-uji");
    const [prompt, gambar] = terkirim[0].contents[0].parts;
    assert.match(String(prompt.text), /Identify the single food ingredient/);
    assert.deepEqual(gambar, { text: "Photo content: Bayam segar, satu ikat" });

    await tanya(cari("bayam"), { base64: "Zm90bw==", mimeType: "image/png" });
    assert.deepEqual(terkirim[1].contents[0].parts[1], {
      inlineData: { mimeType: "image/png", data: "Zm90bw==" },
    });

    await tanya(cari("beras"), null);
    assert.match(String(terkirim[2].contents[0].parts[0].text), /Product name: Beras putih$/);
  } finally {
    selesai();
  }
});

test("jalur barcode tanpa jawaban Gemini tidak dicatat sebagai hasil AI", async () => {
  const gagal = (async () => new Response("{}", { status: 403 })) as typeof fetch;
  const env = { GEMINI_API_KEY: "uji", FIREBASE_PROJECT_ID: "uji", GEMINI_MODEL: "model-uji" };
  const { tanya, selesai } = await buatPenanya(env as never, gagal);
  try {
    await assert.rejects(tanya(cari("beras"), null));
  } finally {
    selesai();
  }
});
