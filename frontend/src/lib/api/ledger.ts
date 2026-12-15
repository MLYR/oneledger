import { authedFetch } from "./auth";
import type { components } from "./schema";

export type AccountOut = components["schemas"]["AccountOut"];
export type AccountCreate = components["schemas"]["AccountCreate"];
export type CategoryOut = components["schemas"]["CategoryOut"];
export type CategoryTreeOut = components["schemas"]["CategoryTreeOut"];
export type TransactionCreate = components["schemas"]["TransactionCreate"];
export type TransactionOut = components["schemas"]["TransactionOut"];
export type TransactionPageOut = components["schemas"]["TransactionPageOut"];
export type CsvImportPreviewItem = components["schemas"]["CsvImportPreviewItem"];
export type CsvImportPreviewResponse = components["schemas"]["CsvImportPreviewResponse"];
export type CsvImportConfirmItem = components["schemas"]["CsvImportConfirmItem"];
export type CsvImportConfirmRequest = components["schemas"]["CsvImportConfirmRequest"];
export type CsvImportConfirmResponse = components["schemas"]["CsvImportConfirmResponse"];
export type AiParseTextRequest = components["schemas"]["AiParseTextRequest"];
export type AiTransactionDraft = components["schemas"]["AiTransactionDraft"];
export type AiParseResponse = components["schemas"]["AiParseResponse"];

export function generateIdempotencyKey(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }
  return `ol_${Date.now()}_${Math.random().toString(36).slice(2, 10)}`;
}

export function listAccounts(): Promise<AccountOut[]> {
  return authedFetch<AccountOut[]>("/accounts");
}

export function createAccount(payload: AccountCreate): Promise<AccountOut> {
  return authedFetch<AccountOut>("/accounts", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function listCategories(flowType?: "expense" | "income"): Promise<CategoryTreeOut[]> {
  const q = flowType ? `?flow_type=${flowType}` : "";
  return authedFetch<CategoryTreeOut[]>(`/categories${q}`);
}

export function listTransactions(params?: {
  page?: number;
  page_size?: number;
  q?: string;
}): Promise<TransactionPageOut> {
  const sp = new URLSearchParams();
  if (params?.page) sp.set("page", String(params.page));
  if (params?.page_size) sp.set("page_size", String(params.page_size));
  if (params?.q) sp.set("q", params.q);
  const qs = sp.toString();
  return authedFetch<TransactionPageOut>(`/transactions${qs ? `?${qs}` : ""}`);
}

export function createTransaction(
  payload: TransactionCreate,
  idempotencyKey = generateIdempotencyKey(),
): Promise<TransactionOut> {
  return authedFetch<TransactionOut>("/transactions", {
    method: "POST",
    body: JSON.stringify(payload),
    idempotencyKey,
  });
}

export function deleteTransaction(txId: string): Promise<void> {
  return authedFetch<void>(`/transactions/${txId}`, { method: "DELETE" });
}

export function previewCsvImport(file: File): Promise<CsvImportPreviewResponse> {
  const form = new FormData();
  form.append("file", file);
  return authedFetch<CsvImportPreviewResponse>("/transactions/import/preview", {
    method: "POST",
    body: form,
  });
}

export function confirmCsvImport(
  payload: CsvImportConfirmRequest,
): Promise<CsvImportConfirmResponse> {
  return authedFetch<CsvImportConfirmResponse>("/transactions/import/confirm", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function aiParseText(payload: AiParseTextRequest): Promise<AiParseResponse> {
  return authedFetch<AiParseResponse>("/ai/parse-text", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function aiParseImage(file: File, hint?: string): Promise<AiParseResponse> {
  const form = new FormData();
  form.append("file", file);
  if (hint && hint.trim()) {
    form.append("hint", hint.trim());
  }
  return authedFetch<AiParseResponse>("/ai/parse-image", {
    method: "POST",
    body: form,
  });
}
