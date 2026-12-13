/** Pembacaan Pantry lewat Firestore REST memakai token pengguna (Contracts §4.6). */
import { ApiError } from "./errors.ts";
import type { StockItem } from "./shopping.ts";

const MAX_USABLE_ITEMS = 60;
const MAX_EXPIRED_ITEMS = 10;
const PAGE_SIZE = 300;
const MAX_PAGES = 4;
const DAY_MS = 86_400_000;

interface FirestoreValue {
  stringValue?: string;
  integerValue?: string;
  doubleValue?: number;
  timestampValue?: string;
}

export interface FirestoreDocument {
  name: string;
  fields?: Record<string, FirestoreValue>;
}

export interface PantryQuery {
  projectId: string;
  uid: string;
  idToken: string;
  today: string;
  cookDate: string;
  utcOffsetMinutes: number;
}

/**
 * Hanya operasi baca. Token pengguna diteruskan apa adanya, jadi Security
 * Rules tetap menentukan dokumen mana yang boleh dibaca.
 */
export async function readPantry(
  query: PantryQuery,
  fetcher: typeof fetch = (input, init) => fetch(input, init),
): Promise<StockItem[]> {
  const base =
    `https://firestore.googleapis.com/v1/projects/${query.projectId}` +
    `/databases/(default)/documents/users/${encodeURIComponent(query.uid)}/pantry`;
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
      console.error("Firestore network error", String(error).slice(0, 200));
      throw new ApiError(504, "TIMEOUT", "Pantry could not be read");
    }
    if (response.status === 401 || response.status === 403) {
      throw new ApiError(401, "UNAUTHORIZED", "Pantry access was denied");
    }
    if (!response.ok) {
      console.error("Firestore failure", response.status);
      throw new ApiError(500, "AI_FAILURE", "Pantry could not be read");
    }
    const body = (await response.json()) as {
      documents?: FirestoreDocument[];
      nextPageToken?: string;
    };
    documents.push(...(body.documents ?? []));
    pageToken = body.nextPageToken ?? "";
    if (!pageToken) break;
  }

  const items = documents
    .map((document) => toStockItem(document, query))
    .filter((item): item is StockItem => item !== null)
    .sort((a, b) => a.daysLeft - b.daysLeft || a.name.localeCompare(b.name));
  // Batas dipisah supaya bahan kedaluwarsa tidak menggeser bahan layak pakai.
  return [
    ...items.filter((item) => !item.usable).slice(-MAX_EXPIRED_ITEMS),
    ...items.filter((item) => item.usable).slice(0, MAX_USABLE_ITEMS),
  ];
}

/** Dokumen rusak dilewati, sama seperti perilaku aplikasi. */
export function toStockItem(
  document: FirestoreDocument,
  dates: Pick<PantryQuery, "today" | "cookDate" | "utcOffsetMinutes">,
): StockItem | null {
  const fields = document.fields ?? {};
  const name = text(fields.name, 80);
  const end = Date.parse(fields.estimatedEndDate?.timestampValue ?? "");
  const foodId = document.name.split("/").pop() ?? "";
  if (!name || !foodId || Number.isNaN(end)) return null;

  // Tanggal tersimpan sebagai tengah malam lokal, jadi harus digeser kembali
  // ke zona pengguna sebelum diambil tanggal kalendernya.
  const endDate = new Date(end + dates.utcOffsetMinutes * 60_000)
    .toISOString()
    .slice(0, 10);

  const unit = text(fields.unit, 20) || null;
  const quantity = number(fields.quantity);
  const price = number(fields.unitPrice);
  return {
    foodId,
    name,
    category: text(fields.category, 40),
    quantity:
      unit !== null && quantity !== null && quantity >= 0 ? quantity : null,
    unit,
    unitPrice: unit !== null && price !== null && price >= 0 ? price : null,
    storageLocation: text(fields.storageLocation, 20),
    daysLeft: Math.round(
      (Date.parse(endDate) - Date.parse(dates.today)) / DAY_MS,
    ),
    usable: endDate >= dates.cookDate,
  };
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
