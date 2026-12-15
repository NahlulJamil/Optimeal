import assert from "node:assert/strict";
import { test } from "node:test";

import {
  calculateShopping,
  convertQuantity,
  type MenuIngredient,
  type StockItem,
} from "../src/shopping.ts";

const bayam: StockItem = {
  foodId: "f_bayam",
  name: "Bayam",
  category: "Vegetables",
  quantity: 2.5,
  unit: "kg",
  unitPrice: 12000,
  storageLocation: "fridge",
  daysLeft: 1,
  usable: true,
};

function ingredient(over: Partial<MenuIngredient>): MenuIngredient {
  return {
    name: "Bayam",
    foodId: "f_bayam",
    quantity: 1,
    unit: "kg",
    estimatedUnitPrice: null,
    ...over,
  };
}

function calc(
  ingredients: MenuIngredient[],
  stock = [bayam],
  budget: number | null = null,
) {
  return calculateShopping(
    [{ name: "Menu", portions: 40, ingredients }],
    stock,
    budget,
  );
}

test("hanya mengonversi massa dengan massa dan volume dengan volume", () => {
  assert.equal(convertQuantity(500, "gram", "kg"), 0.5);
  assert.equal(convertQuantity(2, "Liter", "ml"), 2000);
  assert.equal(convertQuantity(1, "ikat", "ikat"), 1);
  assert.equal(convertQuantity(1, "kg", "ml"), null);
  assert.equal(convertQuantity(1, "ikat", "kg"), null);
  assert.equal(convertQuantity(1, "constructor", "kg"), null);
});

test("stok cukup: tidak belanja dan sisa stok tepat", () => {
  const result = calc([ingredient({ quantity: 2000, unit: "g" })]);
  assert.ok(result.ok);
  assert.deepEqual(result.items, []);
  assert.equal(result.total, 0);
  assert.equal(result.deductions[0].quantity, 2);
  assert.equal(result.deductions[0].stockAfter, 0.5);
});

test("stok kurang: membeli selisihnya dengan harga Pantry", () => {
  const result = calc([ingredient({ quantity: 4, estimatedUnitPrice: 99999 })]);
  assert.ok(result.ok);
  assert.equal(result.items[0].quantity, 1.5);
  assert.equal(result.items[0].subtotal, 18000);
  assert.equal(result.items[0].priceSource, "pantry");
  assert.equal(result.deductions[0].stockAfter, 0);
});

test("dua menu tidak memakai stok yang sama dua kali", () => {
  const result = calculateShopping(
    [
      { name: "A", portions: 20, ingredients: [ingredient({ quantity: 2 })] },
      { name: "B", portions: 20, ingredients: [ingredient({ quantity: 2 })] },
    ],
    [bayam],
    null,
  );
  assert.ok(result.ok);
  assert.equal(result.items[0].quantity, 1.5);
  assert.equal(result.deductions.length, 1);
  assert.equal(result.deductions[0].quantity, 2.5);
});

test("bahan baru digabung lintas satuan dan harga ikut dikonversi", () => {
  const result = calc([
    ingredient({
      name: "Jagung",
      foodId: null,
      quantity: 2,
      estimatedUnitPrice: 14000,
    }),
    ingredient({
      name: "jagung",
      foodId: null,
      quantity: 500,
      unit: "g",
      estimatedUnitPrice: 14,
    }),
  ]);
  assert.ok(result.ok);
  assert.equal(result.items.length, 1);
  assert.equal(result.items[0].quantity, 2.5);
  assert.equal(result.total, 35000);
  assert.equal(result.items[0].priceSource, "estimate");
});

test("melaporkan kelebihan dari batas belanja", () => {
  const items = [
    ingredient({ name: "Ayam", foodId: null, quantity: 5, estimatedUnitPrice: 38000 }),
  ];
  const over = calc(items, [bayam], 150000);
  assert.ok(over.ok);
  assert.equal(over.overBudgetBy, 40000);
  const unlimited = calc(items);
  assert.ok(unlimited.ok);
  assert.equal(unlimited.overBudgetBy, 0);
});

test("stok tanpa jumlah tidak ditebak", () => {
  const result = calc([ingredient({})], [{ ...bayam, quantity: null }]);
  assert.ok(!result.ok && "missingQuantity" in result);
  assert.equal(result.missingQuantity.foodId, "f_bayam");
});

test("menolak satuan tidak cocok dan bahan beli tanpa harga", () => {
  const unit = calc([ingredient({ unit: "ikat" })]);
  assert.ok(!unit.ok && "error" in unit && unit.error.includes("Satuan"));
  const price = calc([ingredient({ name: "Garam", foodId: null })]);
  assert.ok(!price.ok && "error" in price && price.error.includes("Garam"));
});
