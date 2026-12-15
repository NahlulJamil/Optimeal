/** Bagian yang dipakai bersama oleh uji akurasi masa simpan (akurasi.ts). */
import { readFileSync } from "node:fs";
import { SignJWT, exportJWK, generateKeyPair } from "jose";
import worker, { type Env } from "../src/index.ts";

export const LOKASI = [
  { kunci: "suhuRuang", label: "Suhu ruang", api: "room_temperature", dart: "roomTemperature" },
  { kunci: "kulkas", label: "Kulkas", api: "fridge", dart: "fridge" },
  { kunci: "freezer", label: "Freezer", api: "freezer", dart: "freezer" },
] as const;
type KunciLokasi = (typeof LOKASI)[number]["kunci"];
export type MasaSimpan = Record<KunciLokasi, number>;

/** Rentang asli dari referensi, atau alasan mengapa tidak ada angkanya. */
export interface Rujukan {
  min?: number;
  maks?: number;
  satuan?: keyof typeof HARI;
  status?: string;
  sumber?: string;
  asli?: string;
}
export interface Bahan extends Record<KunciLokasi, Rujukan> {
  id: string;
  nama: string;
  kategori: string;
  jalur: "foto" | "barcode";
  sampelAi: string;
  foodkeeperId: number;
  foodkeeperNama: string;
  catatan?: string;
}
export interface HasilAi {
  kategori: string;
  masaSimpan: MasaSimpan;
  model: string;
  masukan: "foto" | "teks pengganti foto" | "nama produk";
  waktu: string;
}

const HARI = { hari: 1, minggu: 7, bulan: 30, tahun: 365 };

export function bacaReferensi(): Bahan[] {
  const url = new URL("../../Docs/uji-masa-simpan/referensi.json", import.meta.url);
  return JSON.parse(readFileSync(url, "utf8")).bahan;
}

/** Tabel dibaca langsung dari kode aplikasi supaya selalu sama. */
function bacaTabel(nama: string): Record<string, MasaSimpan> {
  const url = new URL("../../lib/features/pantry/domain/shelf_life.dart", import.meta.url);
  const isi = readFileSync(url, "utf8")
    .split(`${nama} = {`)[1]
    .split("};")[0];
  const katalog: Record<string, MasaSimpan> = {};
  for (const [, kategori, argumen] of isi.matchAll(/'([^']+)':\s*ShelfLifeEstimate\(([^)]*)\)/g)) {
    katalog[kategori] = Object.fromEntries(
      LOKASI.map(({ kunci, dart }) => [
        kunci,
        Number(argumen.match(new RegExp(`${dart}:\\s*(\\d+)`))![1]),
      ]),
    ) as MasaSimpan;
  }
  return katalog;
}

/** Sama dengan fallbackEstimateFor di aplikasi: angka khusus menurut nama, lalu kategori. */
export function bacaKatalog() {
  const kategori = bacaTabel("fallbackShelfLifeCatalog");
  const nama = bacaTabel("fallbackShelfLifeByName");
  const untuk = (b: Bahan) => {
    const awalan = Object.keys(nama).find((n) => `${b.nama.toLowerCase()} `.startsWith(`${n} `));
    return awalan ? nama[awalan] : kategori[b.kategori];
  };
  return { kategori, nama, untuk };
}

/** Aturan konversi: minggu 7, bulan 30, tahun 365 hari; patokan = titik tengah. */
export function keHari(r: Rujukan) {
  if (r.min === undefined || r.maks === undefined || !r.satuan) return null;
  const min = r.min * HARI[r.satuan];
  const maks = r.maks * HARI[r.satuan];
  return { min, maks, tengah: (min + maks) / 2 };
}

export interface Baris {
  bahan: Bahan;
  lokasi: KunciLokasi;
  estimasi: number;
  min: number;
  maks: number;
  tengah: number;
  selisih: number;
}

export function bandingkan(
  bahan: Bahan[],
  estimasi: (b: Bahan) => MasaSimpan | undefined,
): Baris[] {
  return bahan.flatMap((b) => {
    const e = estimasi(b);
    if (!e) return [];
    return LOKASI.flatMap(({ kunci }) => {
      const r = keHari(b[kunci]);
      if (!r) return [];
      return [{ bahan: b, lokasi: kunci, estimasi: e[kunci], ...r, selisih: e[kunci] - r.tengah }];
    });
  });
}

export function ringkas(baris: Baris[]) {
  const mutlak = baris.map((b) => Math.abs(b.selisih)).sort((a, b) => a - b);
  const n = mutlak.length;
  const t = Math.floor(n / 2);
  return {
    n,
    rataRata: n ? mutlak.reduce((a, b) => a + b, 0) / n : null,
    median: n ? (n % 2 ? mutlak[t] : (mutlak[t - 1] + mutlak[t]) / 2) : null,
    dalamRentang: baris.filter((b) => b.estimasi >= b.min && b.estimasi <= b.maks).length,
    terlaluLama: baris.filter((b) => b.estimasi > b.maks).length,
  };
}

/**
 * Memanggil handler Worker yang asli, jadi prompt, skema, model, dan validasi
 * sama persis dengan aplikasi. Yang ditiru hanya login Firebase (kunci sekali
 * pakai, berlaku di proses ini saja) dan jawaban Open Food Facts.
 */
export async function buatPenanya(env: Env, gemini: typeof fetch) {
  const { publicKey, privateKey } = await generateKeyPair("RS256");
  const jwk = { ...(await exportJWK(publicKey)), kid: "uji", alg: "RS256", use: "sig" };
  const token = await new SignJWT({})
    .setProtectedHeader({ alg: "RS256", kid: "uji" })
    .setSubject("uji-akurasi")
    .setIssuer(`https://securetoken.google.com/${env.FIREBASE_PROJECT_ID}`)
    .setAudience(env.FIREBASE_PROJECT_ID)
    .setIssuedAt()
    .setExpirationTime("6h")
    .sign(privateKey);

  let bahan: Bahan;
  let foto: { base64: string; mimeType: string } | null = null;
  let model = "";

  const fetchAsli = globalThis.fetch;
  globalThis.fetch = async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : String(input));
    if (url.hostname === "www.googleapis.com") return Response.json({ keys: [jwk] });
    if (url.hostname === "world.openfoodfacts.org") {
      return Response.json({ status: 1, product: { product_name: bahan.sampelAi } });
    }
    if (url.hostname !== "generativelanguage.googleapis.com") {
      throw new Error(`Permintaan tak terduga ke ${url.hostname}`);
    }
    let kirim = init;
    if (bahan.jalur === "foto" && !foto) {
      // Tanpa foto, hanya bagian gambar yang diganti keterangan teks.
      const isi = JSON.parse(String(init!.body));
      isi.contents[0].parts = isi.contents[0].parts.map((p: { inlineData?: unknown }) =>
        p.inlineData ? { text: `Photo content: ${bahan.sampelAi}` } : p,
      );
      kirim = { ...init, body: JSON.stringify(isi) };
    }
    const jawaban = await gemini(String(url), kirim);
    if (jawaban.ok) model = url.pathname.match(/models\/([^:]+):/)?.[1] ?? "";
    return jawaban;
  };

  return {
    selesai: () => {
      globalThis.fetch = fetchAsli;
    },
    tanya: async (b: Bahan, gambar: typeof foto): Promise<HasilAi> => {
      bahan = b;
      foto = gambar;
      model = "";
      const lewatFoto = b.jalur === "foto";
      const jawaban = await worker.fetch(
        new Request(`https://uji.test/${lewatFoto ? "analyze-food" : "analyze-barcode"}`, {
          method: "POST",
          headers: { Authorization: `Bearer ${token}` },
          body: JSON.stringify(
            lewatFoto
              ? { imageBase64: gambar?.base64 ?? "AA==", mimeType: gambar?.mimeType }
              : { barcode: "00000000" },
          ),
        }),
        env,
      );
      const data = (await jawaban.json()) as {
        category: string;
        shelfLifeDays: Record<string, number> | null;
        error?: { code: string };
      };
      // Jalur barcode mengembalikan null bila Gemini gagal: itu bukan hasil AI.
      if (!jawaban.ok || !data.shelfLifeDays) {
        throw new Error(data.error?.code ?? "Gemini tidak memberi estimasi");
      }
      const hari = data.shelfLifeDays;
      return {
        kategori: data.category,
        masaSimpan: {
          suhuRuang: hari.room_temperature,
          kulkas: hari.fridge,
          freezer: hari.freezer,
        },
        model,
        masukan: !lewatFoto ? "nama produk" : gambar ? "foto" : "teks pengganti foto",
        waktu: new Date().toISOString(),
      };
    },
  };
}
