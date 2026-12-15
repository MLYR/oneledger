"use client";

import { useMemo, useRef, useState } from "react";
import { AlertTriangle, CheckCircle2, FileSpreadsheet, Upload } from "lucide-react";
import { ApiError } from "@/lib/api/client";
import {
  type AccountOut,
  type CategoryTreeOut,
  type CsvImportConfirmItem,
  type CsvImportPreviewItem,
  type CsvImportPreviewResponse,
  confirmCsvImport,
  previewCsvImport,
} from "@/lib/api/ledger";

interface CsvImportWizardProps {
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  onImported: () => void;
}

interface RowSelection {
  selected: boolean;
  accountId: string;
  categoryId: string;
}

export function CsvImportWizard({ accounts, categories, onImported }: CsvImportWizardProps) {
  const activeAccounts = useMemo(() => accounts.filter((a) => !a.is_archived), [accounts]);
  const [preview, setPreview] = useState<CsvImportPreviewResponse | null>(null);
  const [selections, setSelections] = useState<Record<string, RowSelection>>({});
  const [loading, setLoading] = useState(false);
  const [importing, setImporting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [resultMsg, setResultMsg] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement | null>(null);

  const flatCategories = useMemo(() => {
    const list: { id: string; flow_type: string; label: string }[] = [];
    for (const p of categories) {
      list.push({ id: p.id, flow_type: p.flow_type, label: p.name });
      for (const c of p.children ?? []) {
        list.push({ id: c.id, flow_type: c.flow_type, label: `${p.name} / ${c.name}` });
      }
    }
    return list;
  }, [categories]);

  async function handleFileChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    setError(null);
    setResultMsg(null);
    setLoading(true);
    try {
      const res = await previewCsvImport(file);
      setPreview(res);
      const nextSel: Record<string, RowSelection> = {};
      for (const item of res.items) {
        const key = `${item.row_index}_${item.dedup_hash}`;
        nextSel[key] = {
          selected: !item.is_duplicate,
          accountId: item.suggested_account_id ?? activeAccounts[0]?.id ?? "",
          categoryId: item.suggested_category_id ?? "",
        };
      }
      setSelections(nextSel);
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "CSV 解析失败，请检查文件格式");
    } finally {
      setLoading(false);
      e.target.value = "";
    }
  }

  function rowKey(item: CsvImportPreviewItem): string {
    return `${item.row_index}_${item.dedup_hash}`;
  }

  const selectedCount = useMemo(() => {
    if (!preview) return 0;
    return preview.items.filter((it) => selections[rowKey(it)]?.selected).length;
  }, [preview, selections]);

  async function handleConfirmImport() {
    if (!preview) return;
    setError(null);
    const payloadItems: CsvImportConfirmItem[] = [];
    for (const item of preview.items) {
      const sel = selections[rowKey(item)];
      if (!sel?.selected) continue;
      if (!sel.accountId) {
        setError(`第 ${item.row_index} 行尚未指定入账账户`);
        return;
      }
      payloadItems.push({
        tx_type: item.tx_type,
        account_id: sel.accountId,
        category_id: item.tx_type !== "transfer" && sel.categoryId ? sel.categoryId : null,
        amount: item.amount,
        currency: item.currency ?? "CNY",
        occurred_at: item.occurred_at,
        note: item.note,
        tags: item.tags ?? [],
        dedup_hash: item.dedup_hash,
        source: preview.provider === "wechat" ? "csv_wechat" : "csv_alipay",
      });
    }
    if (payloadItems.length === 0) {
      setError("请至少勾选 1 条待导入记录");
      return;
    }

    setImporting(true);
    try {
      const res = await confirmCsvImport({ items: payloadItems });
      setResultMsg(
        `已成功导入 ${res.imported_count} 条流水，自动跳过 ${res.skipped_duplicate_count} 条重复项。`,
      );
      setPreview(null);
      setSelections({});
      onImported();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "批量导入失败，请稍后重试");
    } finally {
      setImporting(false);
    }
  }

  return (
    <section
      className="border border-border bg-surface p-4 sm:p-5"
      style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
    >
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex items-center gap-2">
          <FileSpreadsheet className="h-4 w-4 text-primary" />
          <h2 className="text-base font-semibold text-foreground">支付宝 / 微信 CSV 账单导入</h2>
        </div>
        <div>
          <input
            ref={fileRef}
            type="file"
            accept=".csv,text/csv"
            onChange={handleFileChange}
            className="hidden"
          />
          <button
            type="button"
            disabled={loading}
            onClick={() => fileRef.current?.click()}
            className="inline-flex items-center gap-1.5 border border-border bg-background px-3 py-1.5 text-sm text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Upload className="h-4 w-4" />
            {loading ? "解析中..." : "选择 CSV 账单"}
          </button>
        </div>
      </div>

      <p className="mt-2 text-xs text-muted-foreground">
        自动识别 GBK / UTF-8 BOM 编码、跳过说明表头、过滤不计收支并按 SHA-256 去重哈希高亮重复项。
      </p>

      {error && (
        <p className="mt-3 text-xs text-pnl-up" role="alert">
          {error}
        </p>
      )}

      {resultMsg && (
        <div
          className="mt-3 flex items-center gap-2 border border-border bg-background px-3 py-2 text-xs text-foreground"
          style={{ borderRadius: "var(--radius)" }}
        >
          <CheckCircle2 className="h-4 w-4 text-primary" />
          <span>{resultMsg}</span>
        </div>
      )}

      {preview && (
        <div className="mt-4 space-y-3">
          <div className="grid grid-cols-2 gap-2 text-xs sm:grid-cols-4">
            <div
              className="border border-border bg-background p-2.5"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-muted-foreground">识别平台 / 编码</div>
              <div className="mt-0.5 font-medium text-foreground">
                {preview.provider === "alipay" ? "支付宝" : "微信支付"} · {preview.encoding}
              </div>
            </div>
            <div
              className="border border-border bg-background p-2.5"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-muted-foreground">有效解析</div>
              <div className="tabular-nums mt-0.5 font-medium text-foreground">
                {preview.parsed_count} / {preview.total_rows} 条
              </div>
            </div>
            <div
              className="border border-border bg-background p-2.5"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-muted-foreground">自动过滤</div>
              <div className="tabular-nums mt-0.5 font-medium text-foreground">
                {preview.skipped_count} 条
              </div>
            </div>
            <div
              className="border border-border bg-background p-2.5"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-muted-foreground">重复高亮</div>
              <div className="tabular-nums mt-0.5 font-medium text-pnl-up">
                {preview.duplicate_count} 条
              </div>
            </div>
          </div>

          {(preview.skipped_reasons ?? []).length > 0 && (
            <p className="text-xs text-muted-foreground">
              过滤说明：{(preview.skipped_reasons ?? []).join("；")}
            </p>
          )}

          <div className="max-h-80 space-y-2 overflow-y-auto pr-1">
            {preview.items.map((item) => {
              const key = rowKey(item);
              const sel = selections[key];
              const scopedCats = flatCategories.filter(
                (c) => c.flow_type === (item.tx_type === "income" ? "income" : "expense"),
              );
              return (
                <div
                  key={key}
                  className="border border-border p-3 text-xs"
                  style={{
                    borderRadius: "var(--radius)",
                    backgroundColor: item.is_duplicate
                      ? "var(--pnl-up-soft)"
                      : "var(--background)",
                  }}
                >
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <label className="flex items-center gap-2 font-medium text-foreground">
                      <input
                        type="checkbox"
                        checked={Boolean(sel?.selected)}
                        onChange={(e) =>
                          setSelections((prev) => ({
                            ...prev,
                            [key]: { ...prev[key], selected: e.target.checked },
                          }))
                        }
                      />
                      <span>{item.note}</span>
                      {item.is_refund && (
                        <span className="border border-border bg-surface px-1.5 py-0.5 text-[10px]">
                          退款
                        </span>
                      )}
                      {item.is_duplicate && (
                        <span className="inline-flex items-center gap-1 text-[11px] font-medium text-pnl-up">
                          <AlertTriangle className="h-3 w-3" />
                          重复项
                        </span>
                      )}
                    </label>
                    <span
                      className={`tabular-nums font-semibold ${
                        item.tx_type === "income" ? "text-pnl-up" : "text-foreground"
                      }`}
                    >
                      {item.tx_type === "income" ? "+" : "-"}
                      {item.amount} {item.currency}
                    </span>
                  </div>

                  <div className="mt-2 grid grid-cols-1 gap-2 sm:grid-cols-3">
                    <div className="tabular-nums text-muted-foreground">
                      {new Date(item.occurred_at).toLocaleString("zh-CN")} · {item.payment_method || "默认"}
                    </div>
                    <select
                      value={sel?.accountId ?? ""}
                      onChange={(e) =>
                        setSelections((prev) => ({
                          ...prev,
                          [key]: { ...prev[key], accountId: e.target.value },
                        }))
                      }
                      className="border border-border bg-surface px-2 py-1 text-foreground"
                      style={{ borderRadius: "var(--radius)" }}
                    >
                      <option value="">选择账户</option>
                      {activeAccounts.map((a) => (
                        <option key={a.id} value={a.id}>
                          {a.name}
                        </option>
                      ))}
                    </select>
                    <select
                      value={sel?.categoryId ?? ""}
                      onChange={(e) =>
                        setSelections((prev) => ({
                          ...prev,
                          [key]: { ...prev[key], categoryId: e.target.value },
                        }))
                      }
                      className="border border-border bg-surface px-2 py-1 text-foreground"
                      style={{ borderRadius: "var(--radius)" }}
                    >
                      <option value="">未分类</option>
                      {scopedCats.map((c) => (
                        <option key={c.id} value={c.id}>
                          {c.label}
                        </option>
                      ))}
                    </select>
                  </div>
                </div>
              );
            })}
          </div>

          <div className="flex flex-wrap items-center justify-between gap-2 pt-2">
            <span className="tabular-nums text-xs text-muted-foreground">
              已勾选 {selectedCount} / {preview.items.length} 条准备入库
            </span>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setPreview(null)}
                className="border border-border bg-background px-3 py-1.5 text-sm text-foreground hover:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              >
                取消
              </button>
              <button
                type="button"
                disabled={importing || selectedCount === 0}
                onClick={handleConfirmImport}
                className="bg-primary px-4 py-1.5 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
                style={{ borderRadius: "var(--radius)" }}
              >
                {importing ? "入库中..." : `确认导入 (${selectedCount})`}
              </button>
            </div>
          </div>
        </div>
      )}
    </section>
  );
}
