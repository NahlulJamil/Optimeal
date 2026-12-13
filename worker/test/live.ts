/**
 * Uji Agen Dapur dengan Gemini asli dan stok contoh, tanpa login Firebase.
 * Memakai kuota: satu skenario sekitar 3-6 panggilan model.
 *
 *   node --env-file=.dev.vars --experimental-strip-types test/live.ts
 *   node --env-file=.dev.vars --experimental-strip-types test/live.ts pindah
 *
 * "pindah" memaksa model utama menjawab 429 setelah giliran pertama, jadi
 * riwayatnya harus diterima model cadangan. Kuncinya tidak pernah dicetak.
 */
import { readFileSync } from "node:fs";
import { parseAgentInput, runAgent } from "../src/agent.ts";
import { createGeminiToolModel } from "../src/gemini_tools.ts";
import type { StockItem } from "../src/shopping.ts";

const key = process.env.GEMINI_API_KEY;
if (!key || key.startsWith("isi-")) {
  console.error("GEMINI_API_KEY belum diisi di .dev.vars");
  process.exit(1);
}
const switching = process.argv[2] === "pindah";

// Nama model selalu sama dengan yang dipakai Worker.
const config = readFileSync(new URL("../wrangler.jsonc", import.meta.url), "utf8");
const setting = (name: string) =>
  config.match(new RegExp(`"${name}":\\s*"([^"]+)"`))?.[1] ?? "";
const models = [
  setting("GEMINI_MODEL"),
  ...setting("GEMINI_FALLBACK_MODELS").split(","),
];

const item = (
  foodId: string,
  name: string,
  quantity: number,
  unit: string,
  unitPrice: number,
  daysLeft: number,
): StockItem => ({
  foodId,
  name,
  category: "Other",
  quantity,
  unit,
  unitPrice,
  storageLocation: "fridge",
  daysLeft,
  usable: daysLeft >= 1,
});
const stock = [
  item("f1", "Bayam", 2, "kg", 12_000, 1),
  item("f2", "Tahu", 40, "pcs", 1_000, 2),
  item("f3", "Ayam", 3, "kg", 38_000, 2),
  item("f4", "Beras", 10, "kg", 14_000, 90),
  item("f5", "Susu", 1, "liter", 18_000, -2),
];

let calls = 0;
const model = createGeminiToolModel(key, models, async (url, init) => {
  calls++;
  const name = String(url).match(/models\/([^:]+):/)?.[1];
  if (switching && calls > 1 && name === models[0]) {
    console.log(`#${calls} ${name}: 429 (dibuat-buat)`);
    return new Response("{}", { status: 429 });
  }
  const started = Date.now();
  const response = await fetch(url, init);
  console.log(`#${calls} ${name}: ${response.status}, ${Date.now() - started} ms`);
  return response;
});

const day = (offset: number) =>
  new Date(Date.now() + 7 * 3_600_000 + offset * 86_400_000)
    .toISOString()
    .slice(0, 10);
const result = await runAgent(
  parseAgentInput({
    goal: "Menu makan siang warung, utamakan bahan yang mendekati batas",
    portions: 20,
    today: day(0),
    cookDate: day(1),
    utcOffsetMinutes: 420,
    budget: 150_000,
  }),
  stock,
  model,
  Date.now() + 52_000,
);
console.log(JSON.stringify(result, null, 2));
