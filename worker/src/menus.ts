/** Pembacaan menu tersimpan lewat Firestore REST memakai token pengguna (hanya baca). */
import { ApiError } from "./errors.ts";
import {
  MAX_DAILY_PORTIONS,
  MAX_MENU_INGREDIENTS,
  MAX_MENU_NAME,
  type StoredMenu,
  type StoredMenuIngredient,
} from "./menu.ts";

const MAX_MENUS = 50;
const PAGE_SIZE = 100;
const MAX_PAGES = 2;

interface FirestoreValue {
  stringValue?: string;
  integerValue?: string;
  doubleValue?: number;
  timestampValue?: string;
  nullValue?: null;
  arrayValue?: { values?: FirestoreValue[] };
  mapValue?: { fields?: Record<string, FirestoreValue> };
}

export interface FirestoreDocument {
  name: string;
  fields?: Record<string, FirestoreValue>;
}

export interface MenuQuery {
  projectId: string;
  uid: string;
  idToken: string;
}

/**
 * Hanya operasi baca. Token pengguna diteruskan apa adanya, jadi Security
 * Rules tetap menentukan dokumen mana yang boleh dibaca.
 */
export async function readMenus(
  query: MenuQuery,
  fetcher: typeof fetch = (input, init) => fetch(input, init),
): Promise<StoredMenu[]> {
  const base =
    `https://firestore.googleapis.com/v1/projects/${query.projectId}` +
    `/databases/(default)/documents/users/${encodeURIComponent(query.uid)}/menus`;
  const documents: FirestoreDocument[] = [];
  let pageToken = "";

  for (let page = 0; page < MAX_PAGES; page++) {
    const url = new URL(base);
    url.searchParams.set("pageSize", String(PAGE_SIZE));
    if (pageToken) url.searchParams.set("pageToken", pageToken);

    let response: Response;
    try {
      response = await fetcher(url.toString(), {
        headers: { Authorization: `Bearer ${query.idToken}` },
        signal: AbortSignal.timeout(4_000),
      });
    } catch (error) {
      console.error("Menus network error", String(error).slice(0, 200));
      throw new ApiError(504, "TIMEOUT", "Menus could not be read");
    }
    if (response.status === 401 || response.status === 403) {
      throw new ApiError(401, "UNAUTHORIZED", "Menus access was denied");
    }
    if (!response.ok) {
      console.error("Menus failure", response.status);
      throw new ApiError(500, "AI_FAILURE", "Menus could not be read");
    }
    const body = (await response.json()) as {
      documents?: FirestoreDocument[];
      nextPageToken?: string;
    };
    documents.push(...(body.documents ?? []));
    pageToken = body.nextPageToken ?? "";
    if (!pageToken) break;
  }

  return documents
    .map(toStoredMenu)
    .filter((menu): menu is StoredMenu => menu !== null)
    .sort(
      (a, b) =>
        a.name.localeCompare(b.name, "id") ||
        a.menuId.localeCompare(b.menuId),
    )
    .slice(0, MAX_MENUS);
}

/** Dokumen rusak dilewati, sama seperti perilaku Pantry. */
export function toStoredMenu(document: FirestoreDocument): StoredMenu | null {
  const fields = document.fields ?? {};
  const menuId = document.name.split("/").pop() ?? "";
  const name = text(fields.name, MAX_MENU_NAME);
  const dailyPortions = whole(fields.dailyPortions);
  if (
    !menuId ||
    !name ||
    dailyPortions === null ||
    dailyPortions < 1 ||
    dailyPortions > MAX_DAILY_PORTIONS
  ) {
    return null;
  }

  const rawIngredients = fields.ingredients?.arrayValue?.values;
  if (!Array.isArray(rawIngredients)) return null;
  const ingredients: StoredMenuIngredient[] = [];
  for (const raw of rawIngredients) {
    if (ingredients.length >= MAX_MENU_INGREDIENTS) break;
    const values = raw.mapValue?.fields;
    if (!values) continue;
    const ingredientName = text(values.name, 80);
    const unit = text(values.unit, 20);
    const quantityPerPortion = number(values.quantityPerPortion);
    if (
      !ingredientName ||
      !unit ||
      quantityPerPortion === null ||
      quantityPerPortion <= 0
    ) {
      continue;
    }
    ingredients.push({
      name: ingredientName,
      // Boleh kosong/belum dihubungkan ke bahan Pantry.
      pantryName: text(values.pantryName, 80),
      quantityPerPortion,
      unit,
    });
  }
  if (ingredients.length === 0) return null;
  return { menuId, name, dailyPortions, ingredients };
}

function text(value: FirestoreValue | undefined, max: number): string {
  return (value?.stringValue ?? "")
    .replace(/[\u0000-\u001f\u007f]+/g, " ")
    .trim()
    .slice(0, max);
}

function number(value: FirestoreValue | undefined): number | null {
  const raw = value?.integerValue ?? value?.doubleValue;
  if (raw === undefined) return null;
  const parsed = Number(raw);
  return Number.isFinite(parsed) ? parsed : null;
}

function whole(value: FirestoreValue | undefined): number | null {
  const parsed = number(value);
  return parsed !== null && Number.isInteger(parsed) ? parsed : null;
}
