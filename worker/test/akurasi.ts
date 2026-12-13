/**
 * Uji akurasi masa simpan terhadap Docs/uji-masa-simpan/referensi.json.
 *
 * Katalog cadangan (tanpa AI, tanpa kunci):
 *   node --experimental-strip-types test/akurasi.ts
 *
 * Estimasi AI dengan Gemini asli, satu panggilan per bahan:
 *   node --env-file=.dev.vars --experimental-strip-types test/akurasi.ts ai
 *
 * Angka setelah "ai" membatasi jumlah bahan baru (mis. "ai 2" untuk coba-coba).
 * Hasil disimpan per bahan, jadi perintah yang sama melanjutkan bila kuota
 * habis. Hapus hasil-ai.json untuk mengulang dari awal. Foto asli boleh ditaruh
 * di worker/foto-uji/<id>.jpg atau .png (maks. 1 MB); tanpa foto, skrip mengirim
 * keterangan teks. Kunci tidak pernah dicetak.
 */
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import {
  LOKASI,
  bacaKatalog,
  bacaReferensi,
  bandingkan,
  buatPenanya,
  ringkas,
  type Bahan,
  type Baris,
  type HasilAi,
  type MasaSimpan,
} from "./akurasi_lib.ts";

const DOCS = new URL("../../Docs/uji-masa-simpan/", import.meta.url);
const bahan = bacaReferensi();
const angka = (n: number | null) =>
  n === null ? "-" : n.toLocaleString("id-ID", { maximumFractionDigits: 1 });
const tanda = (n: number) => (n > 0 ? "+" : "") + angka(n);
const label = (kunci: string) => LOKASI.find((l) => l.kunci === kunci)!.label;
const tabel = (kepala: string[], isi: (string | number)[][]) =>
  isi.length
    ? [kepala, kepala.map(() => "---"), ...isi].map((b) => `| ${b.join(" | ")} |`).join("\n")
    : "Tidak ada.";

function laporan(judul: string, pengantar: string, estimasi: (b: Bahan) => MasaSimpan | undefined) {
  const baris = bandingkan(bahan, estimasi);
  const tabelRingkas = (pilih: (b: Baris) => boolean) =>
    tabel(
      ["Lokasi", "Bahan dibandingkan", "Rata-rata selisih absolut (hari)", "Median (hari)", "Di dalam rentang", "Melebihi batas atas"],
      [...LOKASI.map((l) => [l.label, l.kunci] as const), ["Semua", ""] as const].map(([nama, k]) => {
        const r = ringkas(baris.filter((b) => pilih(b) && (!k || b.lokasi === k)));
        return [nama, r.n, angka(r.rataRata), angka(r.median), r.dalamRentang, r.terlaluLama];
      }),
    );
  const terlaluLama = baris
    .filter((b) => b.estimasi > b.maks)
    .sort((a, b) => b.estimasi / b.maks - a.estimasi / a.maks);
  const berstatus = (status: string) =>
    bahan.flatMap((b) =>
      LOKASI.filter((l) => b[l.kunci].status === status && estimasi(b)).map((l) => [
        b.nama,
        l.label,
        estimasi(b)![l.kunci],
      ]),
    );
  return `# ${judul}

Dibuat oleh \`worker/test/akurasi.ts\`. Jangan disunting manual. Aturan hitung dan sumber ada di [README.md](README.md).

${pengantar}

## Ringkasan per lokasi

${tabelRingkas(() => true)}

Bahan cepat rusak saja (titik tengah referensi paling lama 30 hari):

${tabelRingkas((b) => b.tengah <= 30)}

## Estimasi lebih lama daripada batas atas referensi

Ini kelompok yang berisiko, diurutkan dari kelipatan terbesar.

${tabel(
  ["Bahan", "Lokasi", "Estimasi (hari)", "Referensi (hari)", "Lebih lama (hari)"],
  terlaluLama.map((b) => [
    b.bahan.nama,
    label(b.lokasi),
    angka(b.estimasi),
    `${angka(b.min)}-${angka(b.maks)}`,
    tanda(b.estimasi - b.maks),
  ]),
)}

Bahan yang menurut FSIS tidak boleh lebih dari 2 jam di luar kulkas, tetapi tetap mendapat estimasi dalam hari (tidak masuk rata-rata):

${tabel(["Bahan", "Lokasi", "Estimasi (hari)"], berstatus("maksimal 2 jam"))}

Lokasi yang tidak disarankan referensi, tetapi tetap mendapat estimasi (tidak masuk rata-rata):

${tabel(["Bahan", "Lokasi", "Estimasi (hari)"], berstatus("tidak disarankan"))}

## Rincian

Isi sel: estimasi / referensi dalam hari (selisih dari titik tengah).

${tabel(
  ["Bahan", "Kategori", ...LOKASI.map((l) => l.label)],
  bahan.filter(estimasi).map((b) => [
    b.nama,
    b.kategori,
    ...LOKASI.map((l) => {
      const r = baris.find((x) => x.bahan === b && x.lokasi === l.kunci);
      return r
        ? `${angka(r.estimasi)} / ${r.min === r.maks ? angka(r.min) : `${angka(r.min)}-${angka(r.maks)}`} (${tanda(r.selisih)})`
        : `${angka(estimasi(b)![l.kunci])} / ${b[l.kunci].status}`;
    }),
  ]),
)}
`;
}

function ujiKatalog() {
  const katalog = bacaKatalog();
  // Bahan segar ini wajar dimasukkan pengguna ke salah satu dari dua kategori.
  const ganda = ["cabai-rawit", "bawang-merah", "bawang-putih", "jahe"];
  const isi = bahan
    .filter((b) => ganda.includes(b.id))
    .flatMap((b) =>
      ["Vegetables", "Condiments & Spices"].map((k) => [
        b.nama,
        k + (k === b.kategori ? " (dipakai di atas)" : ""),
        ...LOKASI.map((l) => {
          const r = bandingkan([b], () => katalog[k]).find((x) => x.lokasi === l.kunci);
          return r ? `${r.estimasi} / ${r.min}-${r.maks}` : `${katalog[k][l.kunci]} / ${b[l.kunci].status}`;
        }),
      ]),
    );
  const teks =
    laporan(
      "Hasil uji katalog cadangan",
      "Yang diuji adalah `fallbackShelfLifeCatalog` di `lib/features/pantry/domain/shelf_life.dart`, yaitu satu angka per kategori yang dipakai saat AI tidak memberi estimasi. **Ini bukan akurasi AI.**",
      (b) => katalog[b.kategori],
    ) +
    `\n## Pengaruh pilihan kategori\n\nBumbu segar bisa dicatat sebagai sayuran atau bumbu, dan angkanya jauh berbeda (estimasi / referensi, hari).\n\n${tabel(["Bahan", "Kategori", ...LOKASI.map((l) => l.label)], isi)}\n`;
  writeFileSync(new URL("hasil-katalog.md", DOCS), teks);
  console.log(teks.split("## Rincian")[0]);
}

async function ujiAi(batas: number) {
  const key = process.env.GEMINI_API_KEY;
  if (!key || key.startsWith("isi-")) {
    console.error("GEMINI_API_KEY belum diisi di worker/.dev.vars");
    process.exit(1);
  }
  // Nama model selalu sama dengan yang dipakai Worker.
  const konfigurasi = readFileSync(new URL("../wrangler.jsonc", import.meta.url), "utf8");
  const setelan = (nama: string) =>
    konfigurasi.match(new RegExp(`"${nama}":\\s*"([^"]+)"`))?.[1] ?? "";
  const env = {
    GEMINI_API_KEY: key,
    FIREBASE_PROJECT_ID: setelan("FIREBASE_PROJECT_ID"),
    GEMINI_MODEL: setelan("GEMINI_MODEL"),
    GEMINI_FALLBACK_MODELS: setelan("GEMINI_FALLBACK_MODELS"),
  } as Parameters<typeof buatPenanya>[0];

  const berkas = new URL("hasil-ai.json", DOCS);
  const hasil: Record<string, HasilAi> = existsSync(berkas)
    ? JSON.parse(readFileSync(berkas, "utf8"))
    : {};
  const sisa = bahan.filter((b) => !hasil[b.id]).slice(0, batas);
  const { tanya, selesai } = await buatPenanya(env, globalThis.fetch);
  let gagalBeruntun = 0;
  for (const [i, b] of sisa.entries()) {
    // Jeda supaya tidak melewati batas panggilan per menit kuota gratis.
    if (i) await new Promise((r) => setTimeout(r, 7_000));
    try {
      hasil[b.id] = await tanya(b, fotoUji(b.id));
      writeFileSync(berkas, JSON.stringify(hasil, null, 2) + "\n");
      gagalBeruntun = 0;
      console.log(b.nama, JSON.stringify(hasil[b.id].masaSimpan), hasil[b.id].model);
    } catch (error) {
      console.error(`${b.nama}: gagal (${(error as Error).message})`);
      // Jalur barcode tidak menyebut sebabnya, jadi berhenti setelah tiga kali.
      if ((error as Error).message === "RATE_LIMITED" || ++gagalBeruntun === 3) break;
    }
  }
  selesai();

  const ada = bahan.filter((b) => hasil[b.id]);
  if (!ada.length) {
    console.error("Belum ada satu pun hasil AI; laporan tidak dibuat.");
    process.exit(1);
  }
  const hitung = (ambil: (h: HasilAi) => string) => {
    const jumlah: Record<string, number> = {};
    for (const b of ada) jumlah[ambil(hasil[b.id])] = (jumlah[ambil(hasil[b.id])] ?? 0) + 1;
    return Object.entries(jumlah).map(([k, n]) => `${k} (${n})`).join(", ");
  };
  const beda = ada.filter((b) => hasil[b.id].kategori !== b.kategori);
  const teks = laporan(
    "Hasil uji estimasi AI",
    [
      `Estimasi Gemini asli untuk **${ada.length} dari ${bahan.length} bahan**, satu kali tanya per bahan.`,
      `Model: ${hitung((h) => h.model)}.`,
      `Masukan: ${hitung((h) => h.masukan)}. "Teks pengganti foto" memakai prompt foto dengan gambar diganti keterangan, jadi tidak menguji pengenalan gambar.`,
      `Kategori dari AI berbeda dari tabel ini: ${beda.length ? beda.map((b) => `${b.nama} → ${hasil[b.id].kategori}`).join(", ") : "tidak ada"}.`,
    ].join("\n\n"),
    (b) => hasil[b.id]?.masaSimpan,
  );
  writeFileSync(new URL("hasil-ai.md", DOCS), teks);
  console.log(teks.split("## Rincian")[0]);
}

function fotoUji(id: string) {
  for (const [ekstensi, mimeType] of [["jpg", "image/jpeg"], ["png", "image/png"]]) {
    const berkas = new URL(`../foto-uji/${id}.${ekstensi}`, import.meta.url);
    if (existsSync(berkas)) return { base64: readFileSync(berkas).toString("base64"), mimeType };
  }
  return null;
}

if (process.argv[2] === "ai") await ujiAi(Number(process.argv[3] ?? Infinity));
else ujiKatalog();
