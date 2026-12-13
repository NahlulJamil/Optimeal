/**
 * Perhitungan belanja Agen Dapur (PRD §3.9). Murni kode biasa tanpa AI dan
 * tanpa I/O, supaya setiap angka bisa diuji.
 */

export interface StockItem {
  foodId: string;
  name: string;
  category: string;
  quantity: number | null;
  unit: string | null;
  unitPrice: number | null;
  storageLocation: string;
  /** Sisa hari terhadap hari ini. */
  daysLeft: number;
  /** Masih dalam estimasi masa simpan pada tanggal masak. */
  usable: boolean;
}

export interface MenuIngredient {
  name: string;
  foodId: string | null;
  /** Total untuk seluruh porsi menu. */
  quantity: number;
  unit: string;
  /** Perkiraan AI, rupiah per `unit`. Dipakai hanya bila Pantry tanpa harga. */
  estimatedUnitPrice: number | null;
}

export interface Menu {
  name: string;
  portions: number;
  ingredients: MenuIngredient[];
}

export interface ShoppingItem {
  name: string;
  quantity: number;
  unit: string;
  unitPrice: number;
  subtotal: number;
  priceSource: "pantry" | "estimate";
}

export interface DeductItem {
  foodId: string;
  name: string;
  quantity: number;
  unit: string;
  stockBefore: number;
  stockAfter: number;
}

export type ShoppingResult =
  | {
      ok: true;
      items: ShoppingItem[];
      total: number;
      overBudgetBy: number;
      deductions: DeductItem[];
    }
  | { ok: false; missingQuantity: StockItem }
  | { ok: false; error: string };

const UNIT_ALIASES: Record<string, string> = {
  g: "g",
  gr: "g",
  gram: "g",
  grams: "g",
  kg: "kg",
  kilo: "kg",
  kilogram: "kg",
  ml: "ml",
  mililiter: "ml",
  l: "L",
  liter: "L",
  litre: "L",
};

/** Faktor ke satuan dasar; hanya massa dan volume yang boleh dikonversi. */
const CONVERTIBLE: Record<string, { base: string; factor: number }> = {
  g: { base: "g", factor: 1 },
  kg: { base: "g", factor: 1000 },
  ml: { base: "ml", factor: 1 },
  L: { base: "ml", factor: 1000 },
};

export function normalizeUnit(unit: string): string {
  const key = unit.trim().toLowerCase();
  return Object.hasOwn(UNIT_ALIASES, key) ? UNIT_ALIASES[key] : key;
}

/** Jumlah dalam satuan [to], atau `null` bila satuannya tidak sebanding. */
export function convertQuantity(
  quantity: number,
  from: string,
  to: string,
): number | null {
  const a = normalizeUnit(from);
  const b = normalizeUnit(to);
  if (a === b) return quantity;
  const source = Object.hasOwn(CONVERTIBLE, a) ? CONVERTIBLE[a] : undefined;
  const target = Object.hasOwn(CONVERTIBLE, b) ? CONVERTIBLE[b] : undefined;
  if (!source || !target || source.base !== target.base) return null;
  return (quantity * source.factor) / target.factor;
}

/** Membuang sisa pembulatan biner (0.1 + 0.2) tanpa mengubah nilai berarti. */
export function round3(value: number): number {
  return Math.round((value + Number.EPSILON) * 1000) / 1000;
}

interface Need {
  name: string;
  unit: string;
  quantity: number;
  estimatedUnitPrice: number | null;
}

/**
 * Menjumlahkan kebutuhan seluruh menu, membandingkannya dengan stok, lalu
 * menghitung belanja. Bahan yang sama di dua menu tidak boleh memakai stok
 * yang sama dua kali.
 */
export function calculateShopping(
  menus: Menu[],
  stock: StockItem[],
  budget: number | null,
): ShoppingResult {
  const byId = new Map(stock.map((item) => [item.foodId, item]));
  const fromStock = new Map<string, Need>();
  const toBuy = new Map<string, Need>();

  for (const menu of menus) {
    for (const ingredient of menu.ingredients) {
      if (ingredient.foodId === null) {
        const unit = normalizeUnit(ingredient.unit);
        const family = Object.hasOwn(CONVERTIBLE, unit)
          ? CONVERTIBLE[unit].base
          : unit;
        addNeed(
          toBuy,
          `${ingredient.name.trim().toLowerCase()}|${family}`,
          ingredient,
          unit,
        );
        continue;
      }
      const item = byId.get(ingredient.foodId);
      if (!item) {
        return { ok: false, error: `foodId ${ingredient.foodId} tidak ada` };
      }
      if (item.quantity === null || item.unit === null) {
        return { ok: false, missingQuantity: item };
      }
      if (convertQuantity(1, ingredient.unit, item.unit) === null) {
        return {
          ok: false,
          error:
            `Satuan "${ingredient.unit}" untuk ${item.name} tidak cocok ` +
            `dengan satuan stok "${item.unit}". Pakai satuan stok.`,
        };
      }
      addNeed(fromStock, item.foodId, ingredient, item.unit);
    }
  }

  const items: ShoppingItem[] = [];
  const deductions: DeductItem[] = [];

  for (const [foodId, need] of fromStock) {
    const item = byId.get(foodId)!;
    const available = item.quantity!;
    const used = round3(Math.min(need.quantity, available));
    if (used > 0) {
      deductions.push({
        foodId,
        name: item.name,
        quantity: used,
        unit: item.unit!,
        stockBefore: available,
        stockAfter: round3(available - used),
      });
    }
    const missing = round3(need.quantity - available);
    if (missing <= 0) continue;
    const priced = buy(
      item.name,
      missing,
      item.unit!,
      item.unitPrice,
      need.estimatedUnitPrice,
    );
    if (!priced) return noPrice(item.name);
    items.push(priced);
  }

  for (const need of toBuy.values()) {
    const priced = buy(
      need.name,
      round3(need.quantity),
      need.unit,
      null,
      need.estimatedUnitPrice,
    );
    if (!priced) return noPrice(need.name);
    items.push(priced);
  }

  const total = items.reduce((sum, item) => sum + item.subtotal, 0);
  return {
    ok: true,
    items,
    total,
    overBudgetBy: budget === null ? 0 : Math.max(0, total - budget),
    deductions,
  };
}

function addNeed(
  needs: Map<string, Need>,
  key: string,
  ingredient: MenuIngredient,
  unit: string,
): void {
  const existing = needs.get(key);
  const targetUnit = existing?.unit ?? unit;
  // Kesebandingan satuan sudah dipastikan pemanggil.
  const quantity = convertQuantity(
    ingredient.quantity,
    ingredient.unit,
    targetUnit,
  )!;
  const onePer = convertQuantity(1, targetUnit, ingredient.unit)!;
  const price =
    ingredient.estimatedUnitPrice === null
      ? null
      : ingredient.estimatedUnitPrice * onePer;
  if (existing) {
    existing.quantity += quantity;
    existing.estimatedUnitPrice ??= price;
  } else {
    needs.set(key, {
      name: ingredient.name.trim(),
      unit: targetUnit,
      quantity,
      estimatedUnitPrice: price,
    });
  }
}

function buy(
  name: string,
  quantity: number,
  unit: string,
  pantryPrice: number | null,
  estimate: number | null,
): ShoppingItem | null {
  const unitPrice = pantryPrice ?? estimate;
  if (unitPrice === null) return null;
  return {
    name,
    quantity,
    unit,
    unitPrice,
    subtotal: Math.round(quantity * unitPrice),
    priceSource: pantryPrice !== null ? "pantry" : "estimate",
  };
}

function noPrice(name: string): ShoppingResult {
  return {
    ok: false,
    error: `Isi estimatedUnitPrice untuk ${name} karena harus dibeli.`,
  };
}
