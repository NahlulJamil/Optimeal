import assert from "node:assert/strict";
import { test } from "node:test";

import {
  cleanMenuIngredients,
  evaluateMenu,
  parseMenuName,
  type StoredMenu,
} from "../src/menu.ts";
import { readMenus, toStoredMenu } from "../src/menus.ts";
import type { StockItem } from "../src/shopping.ts";

// ---------------------------------------------------------------------------
// POST /analyze-menu: validasi input dan hasil AI
// ---------------------------------------------------------------------------

test("nama menu wajib diisi, dirapikan, dan dibatasi panjangnya", () => {
  assert.equal(parseMenuName({ name: "  Dimsum Sawi  " }), "Dimsum Sawi");
  assert.equal(parseMenuName({ name: "Sop\u0000Ayam" }), "Sop Ayam");
  assert.equal(parseMenuName({ name: "a".repeat(200) }).length, 120);
  for (const bad of [null, undefined, "Dimsum", {}, { name: "" }, { name: "   " }, { name: 5 }]) {
    assert.throws(() => parseMenuName(bad), { status: 400 }, JSON.stringify(bad));
  }
});

test("usulan bahan AI dibersihkan dari entri cacat dan nama kembar", () => {
  const result = cleanMenuIngredients({
    ingredients: [
      { name: " Sawi ", quantityPerPortion: 30.0004, unit: "g" },
      { name: "sawi", quantityPerPortion: 99, unit: "kg" },
      { name: "Ayam", quantityPerPortion: 0, unit: "g" },
      { name: "Bawang", quantityPerPortion: -2, unit: "siung" },
      { name: "Garam", quantityPerPortion: "1", unit: "g" },
      { name: "", quantityPerPortion: 5, unit: "g" },
      { name: "Kecap", quantityPerPortion: 5, unit: "" },
      null,
      "rusak",
      { name: "Kecap", quantityPerPortion: 5, unit: "ml" },
    ],
  });
  assert.deepEqual(result, [
    { name: "Sawi", quantityPerPortion: 30, unit: "g" },
    { name: "Kecap", quantityPerPortion: 5, unit: "ml" },
  ]);
});

test("usulan bahan AI dibatasi 30 dan aman untuk bentuk tak terduga", () => {
  const many = Array.from({ length: 50 }, (_, i) => ({
    name: `Bahan ${i}`,
    quantityPerPortion: 1,
    unit: "g",
  }));
  assert.equal(cleanMenuIngredients({ ingredients: many }).length, 30);
  assert.deepEqual(cleanMenuIngredients(null), []);
  assert.deepEqual(cleanMenuIngredients({}), []);
  assert.deepEqual(cleanMenuIngredients({ ingredients: "bukan array" }), []);
});

// ---------------------------------------------------------------------------
// Status menu
// ---------------------------------------------------------------------------

function stock(over: Partial<StockItem>): StockItem {
  return {
    foodId: "f",
    name: "Bayam",
    category: "Vegetables",
    quantity: 1,
    unit: "kg",
    unitPrice: null,
    storageLocation: "fridge",
    daysLeft: 2,
    usable: true,
    ...over,
  };
}

function menu(
  ingredients: StoredMenu["ingredients"],
  over: Partial<StoredMenu> = {},
): StoredMenu {
  return {
    menuId: "m1",
    name: "Dimsum Sawi",
    dailyPortions: 10,
    ingredients,
    ...over,
  };
}

const sawi = [{ name: "Sawi", pantryName: "Sawi", quantityPerPortion: 30, unit: "g" }];

test("cukup: kebutuhan harian dibandingkan dengan stok dan dikonversi g↔kg", () => {
  // 30 g × 10 porsi = 300 g; stok 1 kg = 1000 g.
  const check = evaluateMenu(menu(sawi), [stock({ name: "Sawi", quantity: 1, unit: "kg" })]);
  assert.equal(check.status, "Cukup");
  assert.equal(check.ingredients[0].need, 300);
  assert.equal(check.ingredients[0].stock, 1000);
  assert.equal(check.ingredients[0].status, "Cukup");
});

test("kurang: stok tidak ada atau di bawah kebutuhan, termasuk ml↔L", () => {
  const noStock = evaluateMenu(menu(sawi), []);
  assert.equal(noStock.status, "Kurang");
  assert.equal(noStock.ingredients[0].stock, 0);

  // 250 ml × 10 = 2,5 L; stok 2 L kurang.
  const kurang = evaluateMenu(
    menu([{ name: "Kaldu", pantryName: "Kaldu", quantityPerPortion: 250, unit: "ml" }]),
    [stock({ name: "kaldu", quantity: 2, unit: "L" })],
  );
  assert.equal(kurang.ingredients[0].need, 2500);
  assert.equal(kurang.ingredients[0].stock, 2000);
  assert.equal(kurang.status, "Kurang");
});

test("stok bahan bernama sama dijumlahkan tanpa membedakan huruf besar", () => {
  const check = evaluateMenu(menu(sawi), [
    stock({ foodId: "f1", name: "sawi", quantity: 100, unit: "g", daysLeft: 0 }),
    stock({ foodId: "f2", name: " Sawi ", quantity: 0.25, unit: "kg", daysLeft: 5 }),
  ]);
  assert.equal(check.ingredients[0].stock, 350);
  assert.equal(check.status, "Cukup");
});

test("bahan kedaluwarsa tidak dihitung sebagai stok", () => {
  const check = evaluateMenu(menu(sawi), [
    stock({ foodId: "f1", name: "Sawi", quantity: 5, unit: "kg", daysLeft: -1 }),
  ]);
  assert.equal(check.ingredients[0].stock, 0);
  assert.equal(check.status, "Kurang");
});

test("belum bisa dicek: belum dihubungkan, jumlah kosong, atau satuan tidak cocok", () => {
  const unlinked = evaluateMenu(
    menu([{ name: "Sawi", pantryName: "", quantityPerPortion: 30, unit: "g" }]),
    [stock({ name: "Sawi" })],
  );
  assert.equal(unlinked.status, "Belum bisa dicek");
  assert.equal(unlinked.ingredients[0].stock, null);

  const noQuantity = evaluateMenu(menu(sawi), [
    stock({ name: "Sawi", quantity: null, unit: "kg" }),
  ]);
  assert.equal(noQuantity.status, "Belum bisa dicek");
  assert.equal(noQuantity.ingredients[0].stock, null);

  const mismatch = evaluateMenu(menu(sawi), [
    stock({ name: "Sawi", quantity: 1, unit: "pcs" }),
  ]);
  assert.equal(mismatch.status, "Belum bisa dicek");
  assert.equal(mismatch.ingredients[0].stock, null);
});

test("status menu: kurang mengalahkan belum bisa dicek", () => {
  const both = evaluateMenu(
    menu([
      ...sawi,
      { name: "Jagung", pantryName: "Jagung", quantityPerPortion: 10, unit: "g" },
    ]),
    [stock({ name: "Sawi", quantity: 1, unit: "kg" })],
  );
  assert.equal(both.status, "Kurang");
  assert.deepEqual(
    both.ingredients.map((item) => item.status),
    ["Cukup", "Kurang"],
  );

  const unknownAndEnough = evaluateMenu(
    menu([
      ...sawi,
      { name: "Tepung", pantryName: "Tepung", quantityPerPortion: 10, unit: "g" },
    ]),
    [
      stock({ name: "Sawi", quantity: 1, unit: "kg" }),
      stock({ foodId: "f2", name: "Tepung", quantity: 5, unit: "pcs" }),
    ],
  );
  assert.equal(unknownAndEnough.status, "Belum bisa dicek");
});

// ---------------------------------------------------------------------------
// Pembacaan Firestore users/{uid}/menus
// ---------------------------------------------------------------------------

function mapValue(fields: Record<string, object>) {
  return { mapValue: { fields } };
}

function menuDoc(id: string, over: Record<string, object> = {}) {
  return {
    name: `projects/p/databases/(default)/documents/users/u/menus/${id}`,
    fields: {
      name: { stringValue: "Dimsum Sawi" },
      dailyPortions: { integerValue: "40" },
      ingredients: {
        arrayValue: {
          values: [
            mapValue({
              name: { stringValue: "Sawi" },
              pantryName: { stringValue: "Sawi Hijau" },
              quantityPerPortion: { integerValue: "30" },
              unit: { stringValue: "g" },
            }),
            mapValue({
              name: { stringValue: "Garam" },
              quantityPerPortion: { doubleValue: 1.5 },
              unit: { stringValue: "g" },
            }),
          ],
        },
      },
      createdAt: { timestampValue: "2026-12-27T00:00:00Z" },
      ...over,
    },
  };
}

test("dokumen menu dibaca; pantryName kosong menjadi string kosong", () => {
  const parsed = toStoredMenu(menuDoc("m1"));
  assert.deepEqual(parsed, {
    menuId: "m1",
    name: "Dimsum Sawi",
    dailyPortions: 40,
    ingredients: [
      { name: "Sawi", pantryName: "Sawi Hijau", quantityPerPortion: 30, unit: "g" },
      { name: "Garam", pantryName: "", quantityPerPortion: 1.5, unit: "g" },
    ],
  });
});

test("dokumen menu rusak dilewati atau entri cacatnya dibuang", () => {
  assert.equal(toStoredMenu(menuDoc("m1", { name: {} })), null);
  assert.equal(toStoredMenu(menuDoc("m1", { dailyPortions: { integerValue: "0" } })), null);
  assert.equal(toStoredMenu(menuDoc("m1", { dailyPortions: { doubleValue: 2.5 } })), null);
  assert.equal(toStoredMenu(menuDoc("m1", { ingredients: {} })), null);
  assert.equal(toStoredMenu(menuDoc("m1", { ingredients: { arrayValue: { values: [] } } })), null);

  const partial = toStoredMenu(
    menuDoc("m1", {
      ingredients: {
        arrayValue: {
          values: [
            mapValue({ name: { stringValue: "" }, quantityPerPortion: { integerValue: "1" }, unit: { stringValue: "g" } }),
            mapValue({ name: { stringValue: "Garam" }, quantityPerPortion: { integerValue: "0" }, unit: { stringValue: "g" } }),
            mapValue({ name: { stringValue: "Gula" }, quantityPerPortion: { integerValue: "2" }, unit: { stringValue: "" } }),
            mapValue({ name: { stringValue: "Kecap" }, quantityPerPortion: { integerValue: "5" }, unit: { stringValue: "ml" } }),
          ],
        },
      },
    }),
  );
  assert.deepEqual(partial?.ingredients, [
    { name: "Kecap", pantryName: "", quantityPerPortion: 5, unit: "ml" },
  ]);
});

const query = { projectId: "p", uid: "u", idToken: "token-user" };
const reply = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status });

test("menu dibaca semua halaman memakai token pengguna, hanya GET", async () => {
  const requests: Array<{ url: string; init?: RequestInit }> = [];
  const menus = await readMenus(query, async (url, init) => {
    requests.push({ url: String(url), init });
    return requests.length === 1
      ? reply({ documents: [menuDoc("m2")], nextPageToken: "next" })
      : reply({ documents: [menuDoc("m1", { name: { stringValue: "Bakso" } })] });
  });
  assert.deepEqual(menus.map((m) => m.menuId), ["m1", "m2"]);
  assert.match(requests[1].url, /pageToken=next/);
  for (const { url, init } of requests) {
    assert.match(url, /\/users\/u\/menus\?/);
    assert.equal(init?.method, undefined);
    assert.equal(new Headers(init?.headers).get("Authorization"), "Bearer token-user");
  }
});

test("kegagalan membaca menu dipetakan ke kode error kontrak", async () => {
  await assert.rejects(readMenus(query, async () => reply({}, 403)), { status: 401 });
  await assert.rejects(readMenus(query, async () => reply({}, 500)), { status: 500 });
  await assert.rejects(
    readMenus(query, async () => {
      throw new Error("offline");
    }),
    { status: 504 },
  );
});
