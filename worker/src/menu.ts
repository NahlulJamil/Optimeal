/**
 * Menu warung (Rancangan Fitur Menu): analisis usulan bahan dan status stok.
 * Murni kode tanpa I/O supaya setiap aturan bisa diuji.
 */
import { ApiError } from "./errors.ts";
import { convertQuantity, round3, type StockItem } from "./shopping.ts";

export const MAX_MENU_NAME = 120;
export const MAX_MENU_INGREDIENTS = 30;
export const MAX_DAILY_PORTIONS = 1000;

/** Satu bahan hasil usulan AI untuk `POST /analyze-menu`. */
export interface MenuIngredientSuggestion {
  name: string;
  quantityPerPortion: number;
  unit: string;
}

/** Menu tersimpan di `users/{uid}/menus/{menuId}` (Contracts §3.10). */
export interface StoredMenuIngredient {
  name: string;
  /** Nama bahan di Pantry yang dipilih pemilik; kosong bila belum dihubungkan. */
  pantryName: string;
  quantityPerPortion: number;
  unit: string;
}

export interface StoredMenu {
  menuId: string;
  name: string;
  dailyPortions: number;
  ingredients: StoredMenuIngredient[];
}

export type MenuStatus = "Cukup" | "Kurang" | "Belum bisa dicek";

export interface MenuIngredientCheck {
  name: string;
  pantryName: string;
  quantityPerPortion: number;
  unit: string;
  /** Kebutuhan harian: `quantityPerPortion * dailyPortions`. */
  need: number;
  /** Stok dalam satuan bahan menu; `null` bila belum bisa dicek. */
  stock: number | null;
  status: MenuStatus;
}

export interface MenuCheck {
  menuId: string;
  name: string;
  dailyPortions: number;
  status: MenuStatus;
  ingredients: MenuIngredientCheck[];
}

/** Nama menu dari body `POST /analyze-menu`, atau 400 bila tidak valid. */
export function parseMenuName(body: unknown): string {
  const raw =
    typeof body === "object" && body !== null && !Array.isArray(body)
      ? (body as { name?: unknown }).name
      : undefined;
  const name = oneLine(raw, MAX_MENU_NAME);
  if (!name) {
    throw new ApiError(400, "INVALID_INPUT", "name is required");
  }
  return name;
}

/**
 * Membersihkan usulan bahan dari AI. Entri cacat dibuang; urutan dipertahankan
 * dan nama kembar (tanpa membedakan huruf besar) memakai entri pertama.
 */
export function cleanMenuIngredients(raw: unknown): MenuIngredientSuggestion[] {
  const list =
    typeof raw === "object" &&
    raw !== null &&
    Array.isArray((raw as { ingredients?: unknown }).ingredients)
      ? (raw as { ingredients: unknown[] }).ingredients
      : [];
  const seen = new Set<string>();
  const ingredients: MenuIngredientSuggestion[] = [];

  for (const entry of list) {
    if (ingredients.length >= MAX_MENU_INGREDIENTS) break;
    if (typeof entry !== "object" || entry === null) continue;
    const value = entry as {
      name?: unknown;
      quantityPerPortion?: unknown;
      unit?: unknown;
    };
    const name = oneLine(value.name, 80);
    const unit = oneLine(value.unit, 20);
    const quantity = value.quantityPerPortion;
    if (
      !name ||
      !unit ||
      typeof quantity !== "number" ||
      !Number.isFinite(quantity) ||
      quantity <= 0
    ) {
      continue;
    }
    const rounded = round3(quantity);
    if (rounded <= 0) continue;
    const key = name.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    ingredients.push({ name, quantityPerPortion: rounded, unit });
  }
  return ingredients;
}

/**
 * Status satu bahan menu terhadap stok (Rancangan Fitur Menu §3):
 * - stok = jumlah semua bahan Pantry bernama sama yang belum melewati
 *   estimasi masa simpan (`daysLeft >= 0` terhadap hari ini);
 * - hanya g↔kg dan ml↔L yang dikonversi (`convertQuantity`);
 * - bahan belum dihubungkan, jumlah kosong, atau satuan tidak cocok →
 *   "Belum bisa dicek" (jangan menebak).
 */
export function checkMenuIngredient(
  ingredient: StoredMenuIngredient,
  dailyPortions: number,
  stock: StockItem[],
): MenuIngredientCheck {
  const need = round3(ingredient.quantityPerPortion * dailyPortions);
  const pantryName = ingredient.pantryName.trim();
  const base = {
    name: ingredient.name,
    pantryName,
    quantityPerPortion: ingredient.quantityPerPortion,
    unit: ingredient.unit,
    need,
  };
  if (!pantryName) {
    return { ...base, stock: null, status: "Belum bisa dicek" };
  }

  const key = pantryName.toLowerCase();
  const matches = stock.filter(
    (item) => item.name.trim().toLowerCase() === key && item.daysLeft >= 0,
  );
  let total = 0;
  for (const item of matches) {
    if (item.quantity === null || item.unit === null) {
      return { ...base, stock: null, status: "Belum bisa dicek" };
    }
    const converted = convertQuantity(item.quantity, item.unit, ingredient.unit);
    if (converted === null) {
      return { ...base, stock: null, status: "Belum bisa dicek" };
    }
    total += converted;
  }
  const available = round3(total);
  return {
    ...base,
    stock: available,
    status: available >= need ? "Cukup" : "Kurang",
  };
}

export function evaluateMenu(menu: StoredMenu, stock: StockItem[]): MenuCheck {
  const ingredients = menu.ingredients.map((ingredient) =>
    checkMenuIngredient(ingredient, menu.dailyPortions, stock),
  );
  let status: MenuStatus = "Cukup";
  if (ingredients.some((item) => item.status === "Kurang")) {
    status = "Kurang";
  } else if (
    ingredients.length === 0 ||
    ingredients.some((item) => item.status === "Belum bisa dicek")
  ) {
    status = "Belum bisa dicek";
  }
  return {
    menuId: menu.menuId,
    name: menu.name,
    dailyPortions: menu.dailyPortions,
    status,
    ingredients,
  };
}

function oneLine(value: unknown, max: number): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/[\u0000-\u001f\u007f]+/g, " ")
    .trim()
    .slice(0, max);
}
