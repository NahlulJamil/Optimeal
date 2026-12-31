/**
 * Agen Dapur (PRD §3.9, Contracts §4.6).
 *
 * Model memilih tool, kode ini menjalankannya, lalu hasilnya dikembalikan ke
 * model. Tidak ada tool yang menulis data: aksi hanya menjadi usulan yang
 * dijalankan aplikasi setelah disetujui pengguna.
 */
import { SYSTEM_PROMPT, TOOL_DECLARATIONS } from "./agent_prompt.ts";
import { ApiError } from "./errors.ts";
import type { Content, Part, ToolModel } from "./gemini_tools.ts";
import { evaluateMenu, type StoredMenu } from "./menu.ts";
import {
  calculateShopping,
  type DeductItem,
  type Menu,
  type MenuIngredient,
  round3,
  type ShoppingItem,
  type StockItem,
} from "./shopping.ts";

export const MAX_MODEL_CALLS = 6;
const MAX_CLARIFICATIONS = 3;
const ACTION_TOOLS = new Set([
  "deduct_stock",
  "save_shopping_list",
  "draft_supplier_order",
]);

export interface AgentInput {
  goal: string;
  portions: number;
  today: string;
  cookDate: string;
  utcOffsetMinutes: number;
  budget: number | null;
  clarifications: Array<{ question: string; answer: string }>;
}

export interface AgentStep {
  order: number;
  tool: string;
  summary: string;
  ok: boolean;
}

export interface Question {
  kind: "stock_quantity" | "free_text";
  text: string;
  foodId: string | null;
}

export interface AgentPlan {
  summary: string;
  menus: Array<{
    name: string;
    portions: number;
    ingredients: Array<Omit<MenuIngredient, "estimatedUnitPrice">>;
  }>;
  shopping: { items: ShoppingItem[]; total: number; overBudgetBy: number };
}

export interface AgentAction {
  actionId: string;
  type: string;
  title: string;
  reason: string;
  payload: Record<string, unknown>;
  status: "pending";
}

export interface AgentResult {
  status: "needs_input" | "awaiting_approval";
  question: Question | null;
  steps: AgentStep[];
  plan: AgentPlan | null;
  actions: AgentAction[];
  warnings: string[];
}

type ToolResponse = Record<string, unknown>;

// ---------------------------------------------------------------------------
// Validasi input
// ---------------------------------------------------------------------------

export function parseAgentInput(body: unknown): AgentInput {
  const raw = isRecord(body) ? body : {};
  const goal = line(raw.goal, 500);
  if (!goal) throw invalid("goal is required");
  if (!isWhole(raw.portions) || raw.portions < 1 || raw.portions > 500) {
    throw invalid("portions must be 1-500");
  }
  if (!isCalendarDate(raw.today) || !isCalendarDate(raw.cookDate)) {
    throw invalid("today and cookDate must be YYYY-MM-DD");
  }
  if (raw.cookDate < raw.today) {
    throw invalid("cookDate must not be before today");
  }
  if (
    !isWhole(raw.utcOffsetMinutes) ||
    Math.abs(raw.utcOffsetMinutes) > 14 * 60
  ) {
    throw invalid("utcOffsetMinutes is invalid");
  }
  const budget = raw.budget ?? null;
  if (budget !== null && (!isNumber(budget) || budget < 0)) {
    throw invalid("budget must be zero or more, or null");
  }
  const clarifications = raw.clarifications ?? [];
  if (
    !Array.isArray(clarifications) ||
    clarifications.length > MAX_CLARIFICATIONS
  ) {
    throw invalid("clarifications must hold at most 3 entries");
  }
  return {
    goal,
    portions: raw.portions,
    today: raw.today,
    cookDate: raw.cookDate,
    utcOffsetMinutes: raw.utcOffsetMinutes,
    budget,
    clarifications: clarifications.map((entry) => {
      const question = isRecord(entry) ? line(entry.question, 300) : "";
      const answer = isRecord(entry) ? line(entry.answer, 300) : "";
      if (!question || !answer) {
        throw invalid("clarifications need question and answer");
      }
      return { question, answer };
    }),
  };
}

// ---------------------------------------------------------------------------
// Loop agen
// ---------------------------------------------------------------------------

/** [deadline] adalah batas waktu seluruh request (epoch ms). */
export async function runAgent(
  input: AgentInput,
  stock: StockItem[],
  model: ToolModel,
  deadline: number,
  menus: StoredMenu[] = [],
): Promise<AgentResult> {
  if (stock.length === 0) {
    throw new ApiError(422, "EMPTY_INGREDIENTS", "Pantry is empty");
  }
  const run = new AgentRun(input, stock, menus);
  const contents: Content[] = [
    { role: "user", parts: [{ text: userPrompt(input) }] },
  ];

  for (let call = 1; call <= MAX_MODEL_CALLS; call++) {
    let reply: Content;
    try {
      reply = await model({
        system: SYSTEM_PROMPT,
        contents,
        tools: TOOL_DECLARATIONS,
        deadline,
      });
    } catch (error) {
      // Rencana yang sudah dihitung tetap berguna walau AI berhenti di tengah.
      if (run.hasPlan) return run.finish("AI berhenti sebelum selesai.");
      throw error;
    }
    contents.push(reply);

    const responses: Part[] = [];
    for (const { functionCall } of reply.parts) {
      if (!functionCall) continue;
      const response = run.execute(
        functionCall.name,
        isRecord(functionCall.args) ? functionCall.args : {},
        MAX_MODEL_CALLS - call,
      );
      if (run.question) return run.needsInput();
      responses.push({
        functionResponse: {
          ...(functionCall.id ? { id: functionCall.id } : {}),
          name: functionCall.name,
          response,
        },
      });
    }
    if (run.isReady) return run.finish();
    contents.push({ role: "user", parts: responses });
  }

  if (run.hasPlan) return run.finish("Batas langkah agen tercapai.");
  throw new ApiError(500, "AI_FAILURE", "AI could not finish the plan");
}

interface Candidate {
  summary: string;
  menus: Menu[];
  items: ShoppingItem[];
  total: number;
  overBudgetBy: number;
  deductions: DeductItem[];
}

class AgentRun {
  question: Question | null = null;

  private readonly input: AgentInput;
  private readonly stock: StockItem[];
  private readonly menus: StoredMenu[];
  private readonly steps: AgentStep[] = [];
  private readonly reasons = new Map<string, string>();
  private stockRead = false;
  private calculations = 0;
  private draft: { summary: string; menus: Menu[] } | null = null;
  /** Hasil hitung untuk menu terakhir; kosong lagi bila menu diganti. */
  private current: Candidate | null = null;
  /** Rencana dengan kelebihan belanja paling kecil sejauh ini. */
  private best: Candidate | null = null;

  constructor(input: AgentInput, stock: StockItem[], menus: StoredMenu[]) {
    this.input = input;
    this.stock = stock;
    this.menus = menus;
  }

  get hasPlan(): boolean {
    return this.best !== null;
  }

  get isReady(): boolean {
    return this.reasons.size > 0;
  }

  execute(tool: string, args: ToolResponse, callsLeft: number): ToolResponse {
    if (ACTION_TOOLS.has(tool)) {
      return this.proposeAction(tool, args, callsLeft);
    }
    switch (tool) {
      case "get_stock":
        return this.getStock();
      case "get_expiring_items":
        return this.getExpiring(args);
      case "get_menus":
        return this.getMenus();
      case "propose_menu":
        return this.proposeMenu(args);
      case "calculate_shopping":
        return this.calculate();
      case "ask_user":
        return this.askUser(args);
      default:
        return { error: "Tool tidak dikenal" };
    }
  }

  private getStock(): ToolResponse {
    this.stockRead = true;
    this.log("get_stock", `Membaca ${this.stock.length} bahan dari Pantry`);
    return { items: this.stock.map(forModel) };
  }

  private getExpiring(args: ToolResponse): ToolResponse {
    const within = isNumber(args.withinDays)
      ? Math.min(30, Math.max(0, Math.round(args.withinDays)))
      : 3;
    const items = this.stock.filter(
      (item) => item.usable && item.daysLeft <= within,
    );
    this.stockRead = true;
    this.log(
      "get_expiring_items",
      `Menemukan ${items.length} bahan dengan sisa masa simpan ≤ ${within} hari`,
    );
    return { items: items.map(forModel) };
  }

  /** Menu Saya beserta status cukup/kurang; hanya baca, angka dihitung kode. */
  private getMenus(): ToolResponse {
    const checks = this.menus.map((menu) => evaluateMenu(menu, this.stock));
    this.log(
      "get_menus",
      checks.length === 0
        ? "Belum ada menu tersimpan di Menu Saya"
        : `Membaca ${checks.length} menu tersimpan`,
    );
    return {
      menus: checks.map((menu) => ({
        name: menu.name,
        dailyPortions: menu.dailyPortions,
        status: menu.status,
        ingredients: menu.ingredients.map((item) => ({
          name: item.name,
          pantryName: item.pantryName || null,
          quantityPerPortion: item.quantityPerPortion,
          unit: item.unit,
          need: item.need,
          stock: item.stock,
          status: item.status,
        })),
      })),
      note:
        checks.length === 0
          ? "Belum ada menu tersimpan. Susun menu baru dari stok seperti biasa."
          : "Utamakan menu tersimpan bila cocok dengan tujuan pemilik.",
    };
  }

  private proposeMenu(args: ToolResponse): ToolResponse {
    if (!this.stockRead) {
      return this.fail(
        "propose_menu",
        "Stok belum dibaca",
        "Panggil get_stock dulu.",
      );
    }
    // Menu lama tidak boleh ikut terhitung bila penggantinya cacat.
    this.draft = null;
    this.current = null;
    const menus = parseMenus(args, this.stock, this.input.portions);
    if (typeof menus === "string") {
      return this.fail("propose_menu", "Susunan menu perlu diperbaiki", menus);
    }
    this.draft = { summary: line(args.summary, 300), menus };
    this.log(
      "propose_menu",
      `${this.calculations > 0 ? "Menyusun ulang menu" : "Menyusun menu"}: ` +
        joinNames(menus),
    );
    return { ok: true, next: "Panggil calculate_shopping." };
  }

  private calculate(): ToolResponse {
    if (!this.draft) {
      return this.fail(
        "calculate_shopping",
        "Belum ada menu untuk dihitung",
        "Panggil propose_menu dulu.",
      );
    }
    const result = calculateShopping(
      this.draft.menus,
      this.stock,
      this.input.budget,
    );
    if (!result.ok) {
      if ("missingQuantity" in result) {
        const item = result.missingQuantity;
        this.log("ask_user", `Menanyakan jumlah stok ${item.name}`);
        this.question = {
          kind: "stock_quantity",
          text: `Berapa stok ${item.name} saat ini?`,
          foodId: item.foodId,
        };
        return {};
      }
      return this.fail(
        "calculate_shopping",
        "Perhitungan belanja belum bisa dilakukan",
        result.error,
      );
    }
    const { items, total, overBudgetBy, deductions } = result;
    this.calculations++;
    this.current = { ...this.draft, items, total, overBudgetBy, deductions };
    if (!this.best || overBudgetBy <= this.best.overBudgetBy) {
      this.best = this.current;
    }
    const budgetNote =
      this.input.budget === null
        ? ""
        : overBudgetBy > 0
          ? `, melebihi batas ${rupiah(overBudgetBy)}`
          : ", sesuai batas";
    this.log(
      "calculate_shopping",
      `Perkiraan belanja ${rupiah(total)}${budgetNote}`,
    );
    return {
      items,
      total,
      overBudgetBy,
      next:
        overBudgetBy > 0
          ? "Melebihi batas. Susun ulang menu dengan propose_menu agar lebih murah."
          : "Ajukan aksi persetujuan.",
    };
  }

  private askUser(args: ToolResponse): ToolResponse {
    const text = line(args.text, 300);
    if (!text) return { error: "text wajib diisi" };
    if (this.input.clarifications.length >= MAX_CLARIFICATIONS) {
      return { error: "Batas pertanyaan tercapai. Pakai asumsi paling wajar." };
    }
    this.log("ask_user", "Mengajukan pertanyaan kepada pemilik warung");
    this.question = { kind: "free_text", text, foodId: null };
    return {};
  }

  private proposeAction(
    tool: string,
    args: ToolResponse,
    callsLeft: number,
  ): ToolResponse {
    if (!this.current) {
      return { error: "Panggil propose_menu lalu calculate_shopping dulu." };
    }
    // Minimal satu kali mencoba menekan biaya sebelum menyerah pada batas.
    if (
      this.current.overBudgetBy > 0 &&
      this.calculations < 2 &&
      callsLeft >= 2
    ) {
      return { error: "Masih melebihi batas belanja. Susun ulang menu dulu." };
    }
    this.reasons.set(tool, line(args.reason, 200));
    return { ok: true };
  }

  needsInput(): AgentResult {
    return {
      status: "needs_input",
      question: this.question,
      steps: this.steps,
      plan: null,
      actions: [],
      warnings: [],
    };
  }

  finish(stoppedBecause = ""): AgentResult {
    const plan = this.best!;
    const warnings: string[] = [];
    if (stoppedBecause) {
      warnings.push(
        `${stoppedBecause} Ini rencana terbaik yang sudah dihitung.`,
      );
    }
    if (plan.overBudgetBy > 0) {
      warnings.push(
        `Belanja melebihi batas sebesar ${rupiah(plan.overBudgetBy)}.`,
      );
    }
    const expired = this.stock.filter((item) => !item.usable);
    if (expired.length > 0) {
      warnings.push(
        "Melewati estimasi masa simpan pada tanggal masak, periksa " +
          `kondisinya: ${joinNames(expired)}.`,
      );
    }
    if (plan.items.some((item) => item.priceSource === "estimate")) {
      warnings.push("Sebagian harga adalah perkiraan AI.");
    }
    return {
      status: "awaiting_approval",
      question: null,
      steps: this.steps,
      plan: {
        summary: plan.summary || `Rencana menu: ${joinNames(plan.menus)}.`,
        menus: plan.menus.map((menu) => ({
          ...menu,
          ingredients: menu.ingredients.map(
            ({ name, foodId, quantity, unit }) => ({
              name,
              foodId,
              quantity,
              unit,
            }),
          ),
        })),
        shopping: {
          items: plan.items,
          total: plan.total,
          overBudgetBy: plan.overBudgetBy,
        },
      },
      actions: this.actions(plan),
      warnings,
    };
  }

  /**
   * Isi aksi selalu berasal dari perhitungan kode; model hanya memberi alasan.
   * Pengurangan stok dan daftar belanja diusulkan walau model lupa memintanya,
   * karena pengguna tetap yang memutuskan.
   */
  private actions(plan: Candidate): AgentAction[] {
    const menuNames = joinNames(plan.menus);
    const reason = (tool: string, fallback: string) =>
      this.reasons.get(tool) || fallback;
    const actions: Array<Omit<AgentAction, "actionId" | "status">> = [];

    if (plan.items.length > 0) {
      actions.push({
        type: "save_shopping_list",
        title: "Simpan daftar belanja",
        reason: reason(
          "save_shopping_list",
          `Bahan yang kurang untuk ${menuNames}.`,
        ),
        payload: {
          title: `Belanja ${this.input.cookDate}`,
          items: plan.items,
        },
      });
    }
    if (plan.items.length > 0 && this.reasons.has("draft_supplier_order")) {
      actions.push({
        type: "draft_supplier_order",
        title: "Siapkan pesanan ke pemasok",
        reason: reason(
          "draft_supplier_order",
          `Memesan bahan yang kurang untuk ${menuNames}.`,
        ),
        payload: {
          items: plan.items.map(({ name, quantity, unit }) => ({
            name,
            quantity,
            unit,
          })),
        },
      });
    }
    if (plan.deductions.length > 0) {
      actions.push({
        type: "deduct_stock",
        title: "Kurangi stok setelah memasak",
        reason: reason("deduct_stock", `Bahan dipakai untuk ${menuNames}.`),
        payload: { items: plan.deductions },
      });
    }
    return actions.map((action, index) => ({
      actionId: `a_${index + 1}`,
      ...action,
      status: "pending",
    }));
  }

  private log(tool: string, summary: string, ok = true): void {
    this.steps.push({ order: this.steps.length + 1, tool, summary, ok });
  }

  private fail(tool: string, summary: string, error: string): ToolResponse {
    this.log(tool, summary, false);
    return { error };
  }
}

/** Menu tervalidasi, atau pesan kesalahan untuk diperbaiki model. */
function parseMenus(
  args: ToolResponse,
  stock: StockItem[],
  maxPortions: number,
): Menu[] | string {
  if (
    !Array.isArray(args.menus) ||
    args.menus.length < 1 ||
    args.menus.length > 3
  ) {
    return "menus harus berisi 1-3 menu.";
  }
  const byId = new Map(stock.map((item) => [item.foodId, item]));
  // Stok terurut dari yang paling mendesak, jadi nama kembar memakai itu dulu.
  const byName = new Map<string, StockItem>();
  for (const item of stock) {
    const key = item.name.toLowerCase();
    if (item.usable && !byName.has(key)) byName.set(key, item);
  }

  const menus: Menu[] = [];
  for (const raw of args.menus) {
    const name = isRecord(raw) ? line(raw.name, 80) : "";
    if (!isRecord(raw) || !name) return "Setiap menu wajib punya name.";
    const { portions } = raw;
    if (!isWhole(portions) || portions < 1 || portions > maxPortions) {
      return `portions ${name} harus 1-${maxPortions}.`;
    }
    if (
      !Array.isArray(raw.ingredients) ||
      raw.ingredients.length < 1 ||
      raw.ingredients.length > 20
    ) {
      return `${name} harus punya 1-20 bahan.`;
    }
    const ingredients: MenuIngredient[] = [];
    for (const entry of raw.ingredients) {
      if (!isRecord(entry)) return `Format bahan ${name} salah.`;
      const label = line(entry.name, 80);
      const unit = line(entry.unit, 20);
      const perPortion = entry.quantityPerPortion;
      if (!label || !unit || !isNumber(perPortion) || perPortion <= 0) {
        return `Bahan ${label || "?"} perlu name, unit, dan quantityPerPortion > 0.`;
      }
      const id = line(entry.foodId, 200);
      const item = id ? byId.get(id) : byName.get(label.toLowerCase());
      if (id && !item) return `foodId ${id} tidak ada di Pantry.`;
      if (item && !item.usable) {
        return `${item.name} melewati masa simpan pada tanggal masak. Jangan dipakai.`;
      }
      const quantity = round3(perPortion * portions);
      if (quantity <= 0) return `Jumlah ${label} terlalu kecil.`;
      const price = entry.estimatedUnitPrice;
      ingredients.push({
        name: item?.name ?? label,
        foodId: item?.foodId ?? null,
        quantity,
        unit,
        estimatedUnitPrice: isNumber(price) && price > 0 ? price : null,
      });
    }
    menus.push({ name, portions, ingredients });
  }
  return menus;
}

function forModel({ usable, ...item }: StockItem): ToolResponse {
  return { ...item, usableOnCookDate: usable };
}

function userPrompt(input: AgentInput): string {
  return JSON.stringify({
    tujuan: input.goal,
    porsi: input.portions,
    hariIni: input.today,
    tanggalMasak: input.cookDate,
    batasBelanjaRupiah: input.budget,
    jawabanPemilik: input.clarifications,
  });
}

// ---------------------------------------------------------------------------
// Pembantu
// ---------------------------------------------------------------------------

function joinNames(items: Array<{ name: string }>): string {
  return items.map((item) => item.name).join(", ");
}

function rupiah(value: number): string {
  return `Rp${String(Math.round(value)).replace(/\B(?=(\d{3})+(?!\d))/g, ".")}`;
}

function invalid(message: string): ApiError {
  return new ApiError(400, "INVALID_INPUT", message);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

function isWhole(value: unknown): value is number {
  return isNumber(value) && Number.isInteger(value);
}

function isCalendarDate(value: unknown): value is string {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }
  const parsed = new Date(`${value}T00:00:00Z`);
  return (
    !Number.isNaN(parsed.getTime()) &&
    parsed.toISOString().slice(0, 10) === value
  );
}

function line(value: unknown, max: number): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/[\u0000-\u001f\u007f]+/g, " ")
    .trim()
    .slice(0, max);
}
