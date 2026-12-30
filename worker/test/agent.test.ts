import assert from "node:assert/strict";
import { test } from "node:test";

import {
  type AgentInput,
  MAX_MODEL_CALLS,
  parseAgentInput,
  runAgent,
} from "../src/agent.ts";
import { ApiError } from "../src/errors.ts";
import type { Content, ToolModel } from "../src/gemini_tools.ts";
import type { StoredMenu } from "../src/menu.ts";
import type { StockItem } from "../src/shopping.ts";

const body = {
  goal: "Susun menu besok, habiskan stok yang hampir kedaluwarsa",
  portions: 40,
  today: "2026-12-20",
  cookDate: "2026-12-21",
  utcOffsetMinutes: 420,
  budget: 150000,
  clarifications: [],
};
const input: AgentInput = parseAgentInput(body);

const stock: StockItem[] = [
  item({ foodId: "f_bayam", name: "Bayam", quantity: 2.5, daysLeft: 1 }),
  item({ foodId: "f_tahu", name: "Tahu", quantity: 50, unit: "pcs", daysLeft: 4 }),
];

function item(over: Partial<StockItem>): StockItem {
  return {
    foodId: "f",
    name: "Bahan",
    category: "Vegetables",
    quantity: 1,
    unit: "kg",
    unitPrice: null,
    storageLocation: "fridge",
    daysLeft: 1,
    usable: true,
    ...over,
  };
}

type Call = [name: string, args?: Record<string, unknown>];

/** Model palsu: menjalankan naskah dan merekam riwayat yang diterimanya. */
function scripted(turns: Call[][]) {
  const seen: Content[][] = [];
  const model: ToolModel = async ({ contents }) => {
    seen.push(structuredClone(contents));
    const turn = turns[seen.length - 1];
    if (!turn) throw new ApiError(429, "RATE_LIMITED", "AI quota reached");
    return {
      role: "model",
      parts: turn.map(([name, args], i) => ({
        functionCall: { id: `c${seen.length}_${i}`, name, args },
        thoughtSignature: "sig",
      })),
    };
  };
  return { model, seen };
}

const run = (
  model: ToolModel,
  over: Partial<AgentInput> = {},
  items = stock,
  menus: StoredMenu[] = [],
) =>
  runAgent({ ...input, ...over }, items, model, Date.now() + 50_000, menus);

const read: Call[] = [["get_stock"], ["get_expiring_items", { withinDays: 2 }]];

function menu(price: number, name = "Bening Bayam"): Call {
  return [
    "propose_menu",
    {
      summary: "Memakai bayam lebih dulu.",
      menus: [
        {
          name,
          portions: 40,
          ingredients: [
            { name: "Bayam", foodId: "f_bayam", quantityPerPortion: 0.05, unit: "kg" },
            {
              name: "Jagung",
              quantityPerPortion: 0.075,
              unit: "kg",
              estimatedUnitPrice: price,
            },
          ],
        },
      ],
    },
  ];
}

const actions: Call[] = [
  ["save_shopping_list", { reason: "Jagung belum ada." }],
  ["deduct_stock", { reason: "Bayam dipakai." }],
];

test("alur penuh: baca, rencanakan, hitung, lalu usulkan aksi", async () => {
  const { model, seen } = scripted([
    read,
    [menu(14000), ["calculate_shopping"]],
    actions,
  ]);
  const result = await run(model);

  assert.equal(result.status, "awaiting_approval");
  assert.deepEqual(
    result.steps.map((s) => s.tool),
    ["get_stock", "get_expiring_items", "propose_menu", "calculate_shopping"],
  );
  assert.equal(result.plan?.shopping.total, 42000);
  assert.deepEqual(
    result.actions.map((a) => [a.type, a.status]),
    [
      ["save_shopping_list", "pending"],
      ["deduct_stock", "pending"],
    ],
  );
  const deducted = result.actions[1].payload.items as Array<{
    stockBefore: number;
    stockAfter: number;
  }>;
  assert.equal(deducted[0].stockBefore, 2.5);
  assert.equal(deducted[0].stockAfter, 0.5);
  // ID panggilan dan thoughtSignature harus kembali utuh ke Gemini.
  assert.equal(seen[1][1].parts[0].thoughtSignature, "sig");
  assert.equal(seen[1][2].parts[0].functionResponse?.id, "c1_0");
});

test("menyusun ulang saat melebihi batas dan menolak aksi terlalu dini", async () => {
  const { model, seen } = scripted([
    read,
    [menu(90000), ["calculate_shopping"]],
    actions,
    [menu(14000, "Bening Hemat"), ["calculate_shopping"]],
    actions,
  ]);
  const result = await run(model);
  assert.equal(result.plan?.menus[0].name, "Bening Hemat");
  assert.equal(result.plan?.shopping.overBudgetBy, 0);
  assert.ok(result.steps.some((s) => s.summary.startsWith("Menyusun ulang")));
  const refused = seen[3].at(-1)?.parts[0].functionResponse?.response;
  assert.match(JSON.stringify(refused), /melebihi batas/);
});

test("batas tidak tercapai: rencana termurah dengan selisih yang jujur", async () => {
  const { model } = scripted([
    read,
    [menu(60000, "Murah"), ["calculate_shopping"]],
    [menu(90000, "Mahal"), ["calculate_shopping"]],
    actions,
  ]);
  const result = await run(model);
  assert.equal(result.plan?.menus[0].name, "Murah");
  assert.equal(result.plan?.shopping.overBudgetBy, 30000);
  assert.ok(result.warnings.some((w) => w.includes("Rp30.000")));
});

test("get_menus mengembalikan menu tersimpan dengan status dari kode", async () => {
  const menus: StoredMenu[] = [
    {
      menuId: "m1",
      name: "Bening Bayam",
      dailyPortions: 40,
      ingredients: [
        { name: "Bayam", pantryName: "Bayam", quantityPerPortion: 0.05, unit: "kg" },
        { name: "Jagung", pantryName: "Jagung", quantityPerPortion: 0.075, unit: "kg" },
      ],
    },
  ];
  const { model, seen } = scripted([
    [...read, ["get_menus"]],
    [menu(14000), ["calculate_shopping"]],
    actions,
  ]);
  const result = await run(model, {}, stock, menus);

  assert.equal(result.status, "awaiting_approval");
  const steps = result.steps.filter((s) => s.tool === "get_menus");
  assert.equal(steps.length, 1);
  assert.equal(steps[0].summary, "Membaca 1 menu tersimpan");

  const response = seen[1]
    .at(-1)
    ?.parts.map((p) => p.functionResponse)
    .find((r) => r?.name === "get_menus")?.response as {
    menus: Array<{
      name: string;
      status: string;
      ingredients: Array<{ name: string; status: string; stock: number | null; need: number }>;
    }>;
    note: string;
  };
  assert.equal(response.menus[0].name, "Bening Bayam");
  assert.equal(response.menus[0].status, "Kurang");
  assert.deepEqual(
    response.menus[0].ingredients.map((i) => [i.name, i.status, i.stock, i.need]),
    [
      ["Bayam", "Cukup", 2.5, 2],
      ["Jagung", "Kurang", 0, 3],
    ],
  );
  assert.match(response.note, /Utamakan menu tersimpan/);
});

test("tanpa menu tersimpan, get_menus kosong dan alur lama tetap jalan", async () => {
  const { model, seen } = scripted([
    [...read, ["get_menus"]],
    [menu(14000), ["calculate_shopping"]],
    actions,
  ]);
  const result = await run(model);

  assert.equal(result.status, "awaiting_approval");
  assert.equal(result.plan?.menus[0].name, "Bening Bayam");
  const response = seen[1]
    .at(-1)
    ?.parts.map((p) => p.functionResponse)
    .find((r) => r?.name === "get_menus")?.response as {
    menus: unknown[];
    note: string;
  };
  assert.deepEqual(response.menus, []);
  assert.match(response.note, /Belum ada menu tersimpan/);
});

test("stok tanpa jumlah menghasilkan pertanyaan, bukan tebakan", async () => {
  const { model } = scripted([read, [menu(14000), ["calculate_shopping"]]]);
  const result = await run(model, {}, [
    item({ foodId: "f_bayam", name: "Bayam", quantity: null }),
  ]);
  assert.equal(result.status, "needs_input");
  assert.deepEqual(result.question, {
    kind: "stock_quantity",
    text: "Berapa stok Bayam saat ini?",
    foodId: "f_bayam",
  });
  assert.equal(result.plan, null);
  assert.deepEqual(result.actions, []);
});

test("bahan kedaluwarsa ditolak dan tampil sebagai peringatan", async () => {
  const { model, seen } = scripted([
    read,
    [menu(14000)],
    [
      [
        "propose_menu",
        {
          summary: "",
          menus: [
            {
              name: "Tahu Goreng",
              portions: 40,
              ingredients: [
                { name: "Tahu", foodId: "f_tahu", quantityPerPortion: 1, unit: "pcs" },
              ],
            },
          ],
        },
      ],
      ["calculate_shopping"],
    ],
    [["deduct_stock", { reason: "" }]],
  ]);
  const result = await run(model, {}, [
    { ...stock[0], usable: false, daysLeft: 0 },
    stock[1],
  ]);
  const rejected = seen[2].at(-1)?.parts[0].functionResponse?.response;
  assert.match(JSON.stringify(rejected), /Jangan dipakai/);
  assert.ok(result.warnings.some((w) => w.includes("Bayam")));
  assert.equal(result.actions.length, 1);
  assert.ok(result.plan?.summary.includes("Tahu Goreng"));
});

test("foodId karangan ditolak", async () => {
  const bad = structuredClone(menu(14000));
  const menus = bad[1]!.menus as Array<{ ingredients: Array<{ foodId?: string }> }>;
  menus[0].ingredients[0].foodId = "f_palsu";
  const { model, seen } = scripted([read, [bad], [menu(14000), ["calculate_shopping"]], actions]);
  await run(model);
  assert.match(
    JSON.stringify(seen[2].at(-1)?.parts[0].functionResponse?.response),
    /f_palsu tidak ada/,
  );
});

test("AI berhenti setelah rencana dihitung: rencana tetap dikembalikan", async () => {
  const { model } = scripted([read, [menu(14000), ["calculate_shopping"]]]);
  const result = await run(model);
  assert.equal(result.actions.length, 2);
  assert.match(result.warnings[0], /AI berhenti/);
});

test("AI gagal sebelum ada rencana: error diteruskan", async () => {
  await assert.rejects(run(scripted([read]).model), { code: "RATE_LIMITED" });
});

test("loop berhenti pada batas panggilan model", async () => {
  const { model, seen } = scripted(Array(20).fill([["get_stock"]]));
  await assert.rejects(run(model), { code: "AI_FAILURE" });
  assert.equal(seen.length, MAX_MODEL_CALLS);
});

test("pesanan pemasok hanya muncul bila diminta, tanpa harga", async () => {
  const { model } = scripted([
    read,
    [menu(14000), ["calculate_shopping"]],
    [["draft_supplier_order", { reason: "Pesan jagung." }]],
  ]);
  const result = await run(model);
  const order = result.actions.find((a) => a.type === "draft_supplier_order");
  assert.deepEqual(order?.payload.items, [
    { name: "Jagung", quantity: 3, unit: "kg" },
  ]);
});

test("pertanyaan bebas dibatasi tiga kali", async () => {
  const ask: Call = ["ask_user", { text: "Menu pedas atau tidak?" }];
  const first = await run(scripted([[ask]]).model);
  assert.equal(first.question?.kind, "free_text");

  const answered = Array(3).fill({ question: "q", answer: "a" });
  const { model } = scripted([
    [ask, ...read],
    [menu(14000), ["calculate_shopping"]],
    actions,
  ]);
  const result = await run(model, { clarifications: answered });
  assert.equal(result.status, "awaiting_approval");
});

test("Pantry kosong ditolak sebelum memakai kuota AI", async () => {
  const { model, seen } = scripted([]);
  await assert.rejects(run(model, {}, []), { status: 422 });
  assert.equal(seen.length, 0);
});

test("validasi input", () => {
  const bad: Array<Record<string, unknown>> = [
    { goal: "  " },
    { portions: 0 },
    { portions: 2.5 },
    { cookDate: "2026-12-19" },
    { today: "2026-02-30" },
    { utcOffsetMinutes: undefined },
    { budget: -1 },
    { clarifications: [{ question: "q" }] },
    { clarifications: Array(4).fill({ question: "q", answer: "a" }) },
  ];
  for (const over of bad) {
    assert.throws(
      () => parseAgentInput({ ...body, ...over }),
      { status: 400 },
      JSON.stringify(over),
    );
  }
  assert.throws(() => parseAgentInput(null), { status: 400 });
  assert.equal(parseAgentInput({ ...body, budget: undefined }).budget, null);
});
