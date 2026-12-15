/** Satu giliran percakapan function calling dengan Gemini. */
import { ApiError } from "./errors.ts";

export interface Part {
  text?: string;
  functionCall?: { id?: string; name: string; args?: Record<string, unknown> };
  functionResponse?: { id?: string; name: string; response: unknown };
  thoughtSignature?: string;
}

export interface Content {
  role: "user" | "model";
  parts: Part[];
}

export interface ToolTurn {
  system: string;
  contents: Content[];
  tools: unknown[];
  /** Batas waktu seluruh run (epoch ms). */
  deadline: number;
}

export type ToolModel = (turn: ToolTurn) => Promise<Content>;

/** Waktu yang disisakan untuk tiap model berikutnya dalam daftar. */
export const RESERVE_PER_MODEL_MS = 10_000;

/**
 * Batas satu permintaan ke Gemini. Model yang menggantung tidak boleh memakai
 * seluruh sisa waktu, supaya model cadangan masih sempat dicoba.
 */
export function attemptTimeout(remaining: number, modelsLeft: number): number {
  return Math.max(
    remaining - RESERVE_PER_MODEL_MS * (modelsLeft - 1),
    Math.min(remaining, RESERVE_PER_MODEL_MS),
  );
}

/**
 * Model cadangan dipakai bila yang utama sibuk atau kuotanya habis. Model yang
 * berhasil dipertahankan sepanjang run, karena `thoughtSignature` hanya
 * berlaku untuk model yang membuatnya.
 */
export function createGeminiToolModel(
  apiKey: string,
  models: string[],
  fetcher: typeof fetch = (input, init) => fetch(input, init),
): ToolModel {
  let current = 0;
  /** Model pembuat tiap giliran; riwayat bisa campuran setelah pindah model. */
  const author = new WeakMap<Content, number>();

  return async ({ system, contents, tools, deadline }) => {
    let sawRateLimit = false;
    let sawTimeout = false;

    for (; current < models.length; current++) {
      for (let attempt = 0; attempt < 2; attempt++) {
        const remaining = deadline - Date.now();
        if (remaining < 2_000) {
          throw new ApiError(504, "TIMEOUT", "AI request timed out");
        }
        const history = contents.map((content) =>
          content.role === "model" && author.get(content) !== current
            ? withoutForeignSignature(content)
            : content,
        );
        const started = Date.now();
        let response: Response;
        try {
          response = await fetcher(
            `https://generativelanguage.googleapis.com/v1beta/models/${models[current]}:generateContent`,
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                "x-goog-api-key": apiKey,
              },
              body: JSON.stringify({
                systemInstruction: { parts: [{ text: system }] },
                contents: history,
                tools: [{ functionDeclarations: tools }],
                toolConfig: { functionCallingConfig: { mode: "ANY" } },
                generationConfig: {
                  // Disarankan Google untuk rangkaian tool. Dengan "low",
                  // flash-lite menaksir minyak goreng Rp1.000 per liter.
                  thinkingConfig: { thinkingLevel: "medium" },
                },
              }),
              signal: AbortSignal.timeout(
                attemptTimeout(remaining, models.length - current),
              ),
            },
          );
        } catch (error) {
          if (error instanceof Error && error.name === "TimeoutError") {
            console.error("Gemini timeout", models[current], remaining);
            sawTimeout = true;
            break;
          }
          console.error("Gemini network error", models[current], String(error));
          continue;
        }

        console.log(
          "Gemini",
          models[current],
          response.status,
          `${Date.now() - started} ms`,
        );
        if (response.ok) {
          const data = (await response.json()) as {
            candidates?: Array<{ content?: Partial<Content> }>;
          };
          const parts = data.candidates?.[0]?.content?.parts ?? [];
          if (parts.some((part) => part.functionCall)) {
            // Dikembalikan utuh: thoughtSignature wajib ikut di giliran berikut.
            const turn: Content = { role: "model", parts };
            author.set(turn, current);
            return turn;
          }
          console.error("Gemini returned no tool call", models[current]);
          continue;
        }

        // Detail hanya masuk log Worker, tidak pernah dikirim ke client.
        const detail = await response.text().catch(() => "");
        console.error(
          "Gemini failure",
          models[current],
          response.status,
          detail.slice(0, 300),
        );
        if (response.status === 429) {
          sawRateLimit = true;
          break;
        }
        if (response.status === 503 || response.status === 500) {
          if (attempt === 0) {
            await new Promise((resolve) => setTimeout(resolve, 1_000));
          }
          continue;
        }
        break;
      }
    }

    if (sawRateLimit) {
      throw new ApiError(429, "RATE_LIMITED", "AI quota reached");
    }
    if (sawTimeout) {
      throw new ApiError(504, "TIMEOUT", "AI request timed out");
    }
    throw new ApiError(500, "AI_FAILURE", "AI is busy, please try again");
  };
}

/**
 * Giliran dari model lain: tanda tangannya tidak berlaku di model ini. Nilai
 * pengganti resmi dipasang pada functionCall pertama, satu-satunya part yang
 * wajib bertanda tangan.
 * https://docs.cloud.google.com/gemini-enterprise-agent-platform/models/thinking/thought-signatures
 */
function withoutForeignSignature(content: Content): Content {
  const first = content.parts.findIndex((part) => part.functionCall);
  return {
    ...content,
    parts: content.parts.map(({ thoughtSignature: _, ...part }, index) =>
      index === first
        ? { ...part, thoughtSignature: "skip_thought_signature_validator" }
        : part,
    ),
  };
}
