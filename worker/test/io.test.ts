import assert from "node:assert/strict";
import { test } from "node:test";

import { createGeminiToolModel } from "../src/gemini_tools.ts";
import { readPantry, toStockItem } from "../src/pantry.ts";

const dates = {
  today: "2026-12-20",
  cookDate: "2026-12-21",
  utcOffsetMinutes: 420,
};

function doc(id: string, over: Record<string, object> = {}) {
  return {
    name: `projects/p/databases/(default)/documents/users/u/pantry/${id}`,
    fields: {
      name: { stringValue: "Bayam" },
      category: { stringValue: "Vegetables" },
      quantity: { integerValue: "2" },
      unit: { stringValue: "kg" },
      unitPrice: { doubleValue: 12500.5 },
      storageLocation: { stringValue: "fridge" },
      // 21 Desember pukul 00:00 WIB.
      estimatedEndDate: { timestampValue: "2026-12-20T17:00:00Z" },
      ...over,
    },
  };
}

const reply = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status });

test("dokumen Firestore dibaca memakai tanggal lokal pengguna", () => {
  const item = toStockItem(doc("f1"), dates);
  assert.equal(item?.foodId, "f1");
  assert.equal(item?.quantity, 2);
  assert.equal(item?.unitPrice, 12500.5);
  assert.equal(item?.daysLeft, 1);
  assert.equal(item?.usable, true);
  // Pada UTC tanggalnya masih 20 Desember: sudah lewat untuk dimasak 21.
  const utc = toStockItem(doc("f1"), { ...dates, utcOffsetMinutes: 0 });
  assert.equal(utc?.usable, false);
});

test("satuan kosong menggugurkan jumlah dan harga; dokumen rusak dilewati", () => {
  const item = toStockItem(doc("f1", { unit: {} }), dates);
  assert.equal(item?.quantity, null);
  assert.equal(item?.unitPrice, null);
  assert.equal(toStockItem(doc("f1", { name: {} }), dates), null);
  assert.equal(toStockItem(doc("f1", { estimatedEndDate: {} }), dates), null);
});

const query = { ...dates, projectId: "p", uid: "u", idToken: "token-user" };

test("Pantry dibaca semua halaman memakai token pengguna, hanya GET", async () => {
  const requests: Array<{ url: string; init?: RequestInit }> = [];
  const items = await readPantry(query, async (url, init) => {
    requests.push({ url: String(url), init });
    return requests.length === 1
      ? reply({ documents: [doc("f1")], nextPageToken: "next" })
      : reply({ documents: [doc("f2")] });
  });
  assert.deepEqual(items.map((i) => i.foodId), ["f1", "f2"]);
  assert.match(requests[1].url, /pageToken=next/);
  for (const { url, init } of requests) {
    assert.match(url, /\/users\/u\/pantry\?/);
    assert.equal(init?.method, undefined);
    assert.equal(
      new Headers(init?.headers).get("Authorization"),
      "Bearer token-user",
    );
  }
});

test("bahan kedaluwarsa tidak menggeser bahan layak pakai", async () => {
  const old = { estimatedEndDate: { timestampValue: "2026-12-01T17:00:00Z" } };
  const documents = [
    ...Array.from({ length: 80 }, (_, i) => doc(`old${i}`, old)),
    ...Array.from({ length: 80 }, (_, i) => doc(`ok${i}`)),
  ];
  const items = await readPantry(query, async () => reply({ documents }));
  assert.equal(items.filter((i) => i.usable).length, 60);
  assert.equal(items.filter((i) => !i.usable).length, 10);
});

test("kegagalan Firestore dipetakan ke kode error kontrak", async () => {
  await assert.rejects(readPantry(query, async () => reply({}, 403)), {
    status: 401,
  });
  await assert.rejects(readPantry(query, async () => reply({}, 500)), {
    status: 500,
  });
  await assert.rejects(
    readPantry(query, async () => {
      throw new Error("offline");
    }),
    { status: 504 },
  );
});

const turn = () => ({
  system: "s",
  contents: [
    {
      role: "model" as const,
      parts: [{ functionCall: { name: "x" }, thoughtSignature: "sig-a" }],
    },
  ],
  tools: [],
  deadline: Date.now() + 30_000,
});
const called = {
  candidates: [
    { content: { role: "model", parts: [{ functionCall: { name: "get_stock" } }] } },
  ],
};

test("kuota habis: pindah ke model cadangan dan tetap di sana", async () => {
  const calls: Array<{ url: string; body: string }> = [];
  const model = createGeminiToolModel("key", ["a", "b"], async (url, init) => {
    calls.push({ url: String(url), body: String(init?.body) });
    // Giliran pertama dijawab "a", setelah itu kuota "a" habis.
    if (calls.length === 1) return reply(called);
    return String(url).includes("/a:") ? reply({}, 429) : reply(called);
  });
  await model(turn());
  await model(turn());
  await model(turn());
  assert.deepEqual(
    calls.map((c) => c.url.match(/models\/(\w+):/)?.[1]),
    ["a", "a", "b", "b"],
  );
  assert.match(calls[1].body, /sig-a/);
  assert.match(calls[2].body, /skip_thought_signature_validator/);
});

test("semua model habis kuota menjadi 429", async () => {
  const model = createGeminiToolModel("key", ["a", "b"], async () =>
    reply({}, 429),
  );
  await assert.rejects(model(turn()), { status: 429 });
});

test("batas waktu habis menjadi 504 tanpa memanggil AI", async () => {
  let calls = 0;
  const model = createGeminiToolModel("key", ["a"], async () => {
    calls++;
    return reply(called);
  });
  await assert.rejects(model({ ...turn(), deadline: Date.now() }), {
    status: 504,
  });
  assert.equal(calls, 0);
});
