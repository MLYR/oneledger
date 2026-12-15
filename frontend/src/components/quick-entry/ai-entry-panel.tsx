"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import gsap from "gsap";
import { Check, ImagePlus, Sparkles, Trash2 } from "lucide-react";
import { ApiError } from "@/lib/api/client";
import {
  type AccountOut,
  type AiTransactionDraft,
  type CategoryTreeOut,
  type TransactionOut,
  aiParseImage,
  aiParseText,
  createTransaction,
  generateIdempotencyKey,
} from "@/lib/api/ledger";

const AI_SUGGESTIONS = [
  "支付宝买了杯瑞幸生椰拿铁 19.9",
  "昨晚滴滴打车回家花了 42.5 微信支付",
  "招商银行收到本月工资 25000",
  "从招商银行转 3000 到支付宝",
  "超市买菜和日用品 128.60 刷信用卡",
];

interface AiEntryPanelProps {
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  onCommitted: (tx: TransactionOut) => void;
}

interface EditableDraft extends AiTransactionDraft {
  _key: string;
  _saving?: boolean;
  _saved?: boolean;
  _error?: string;
}

export function AiEntryPanel({ accounts, categories, onCommitted }: AiEntryPanelProps) {
  const activeAccounts = useMemo(() => accounts.filter((a) => !a.is_archived), [accounts]);
  const [text, setText] = useState("");
  const [imageHint, setImageHint] = useState("");
  const [parsing, setParsing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [modelUsed, setModelUsed] = useState<string | null>(null);
  const [summary, setSummary] = useState<string | null>(null);
  const [drafts, setDrafts] = useState<EditableDraft[]>([]);
  const [suggestionIdx, setSuggestionIdx] = useState(0);
  const suggestionRef = useRef<HTMLButtonElement | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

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

  // GSAP AI suggestions ticker (respects prefers-reduced-motion)
  useEffect(() => {
    const reduced =
      typeof window !== "undefined" &&
      window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const timer = window.setInterval(() => {
      if (reduced || !suggestionRef.current) {
        setSuggestionIdx((i) => (i + 1) % AI_SUGGESTIONS.length);
        return;
      }
      gsap.to(suggestionRef.current, {
        opacity: 0,
        y: -6,
        duration: 0.2,
        onComplete: () => {
          setSuggestionIdx((i) => (i + 1) % AI_SUGGESTIONS.length);
          if (suggestionRef.current) {
            gsap.fromTo(
              suggestionRef.current,
              { opacity: 0, y: 6 },
              { opacity: 1, y: 0, duration: 0.25, ease: "power2.out" },
            );
          }
        },
      });
    }, 4000);
    return () => window.clearInterval(timer);
  }, []);

  async function handleParseText(e: React.FormEvent) {
    e.preventDefault();
    if (!text.trim()) return;
    setError(null);
    setParsing(true);
    try {
      const res = await aiParseText({ text: text.trim() });
      setModelUsed(res.model_used);
      setSummary(res.raw_summary ?? null);
      setDrafts(
        res.drafts.map((d, idx) => ({
          ...d,
          account_id: d.account_id ?? activeAccounts[0]?.id ?? null,
          _key: `${Date.now()}_${idx}`,
        })),
      );
      if (res.drafts.length === 0) {
        setError("AI 未提取到有效交易草稿，请补充金额或更清晰的描述。");
      }
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "AI 解析失败，请检查系统设置中的 AI 配置");
    } finally {
      setParsing(false);
    }
  }

  async function handleImageSelected(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    setError(null);
    setParsing(true);
    try {
      const res = await aiParseImage(file, imageHint);
      setModelUsed(res.model_used);
      setSummary(res.raw_summary ?? null);
      setDrafts(
        res.drafts.map((d, idx) => ({
          ...d,
          account_id: d.account_id ?? activeAccounts[0]?.id ?? null,
          _key: `${Date.now()}_${idx}`,
        })),
      );
      if (res.drafts.length === 0) {
        setError("未能从截图中识别到有效交易，请尝试更清晰的账单截图。");
      }
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "截图识别失败，请检查 Vision 模型配置");
    } finally {
      setParsing(false);
      e.target.value = "";
    }
  }

  function updateDraft(key: string, patch: Partial<EditableDraft>) {
    setDrafts((prev) => prev.map((d) => (d._key === key ? { ...d, ...patch } : d)));
  }

  async function commitDraft(draft: EditableDraft) {
    if (!draft.account_id) {
      updateDraft(draft._key, { _error: "请选择入账账户" });
      return;
    }
    if (!draft.amount || !/^\d+(\.\d{1,2})?$/.test(draft.amount) || /^0+(\.0+)?$/.test(draft.amount)) {
      updateDraft(draft._key, { _error: "请输入大于 0 的有效金额" });
      return;
    }
    updateDraft(draft._key, { _saving: true, _error: undefined });
    try {
      const tx = await createTransaction(
        {
          tx_type: draft.tx_type ?? "expense",
          account_id: draft.account_id,
          to_account_id: draft.tx_type === "transfer" ? (draft.to_account_id ?? null) : null,
          category_id: draft.tx_type !== "transfer" ? (draft.category_id ?? null) : null,
          amount: draft.amount,
          currency: draft.currency || "CNY",
          occurred_at: draft.occurred_at,
          note: draft.note || null,
          tags: draft.tags ?? [],
          source: "ai",
        },
        generateIdempotencyKey(),
      );
      updateDraft(draft._key, { _saving: false, _saved: true });
      onCommitted(tx);
    } catch (err) {
      updateDraft(draft._key, {
        _saving: false,
        _error: err instanceof ApiError ? err.message : "入账失败",
      });
    }
  }

  return (
    <section
      className="border border-border bg-surface p-4 sm:p-5"
      style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
    >
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex items-center gap-2">
          <Sparkles className="h-4 w-4 text-primary" />
          <h2 className="text-base font-semibold text-foreground">AI 一句话 / 截图记账</h2>
        </div>
        <span className="text-xs text-muted-foreground">
          仅解析草稿不自动写库，核对后一键确认入账
        </span>
      </div>

      <div className="mt-3 flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
        <span>试试这样说：</span>
        <button
          ref={suggestionRef}
          type="button"
          onClick={() => setText(AI_SUGGESTIONS[suggestionIdx])}
          className="border border-border bg-background px-2.5 py-1 text-foreground hover:border-primary"
          style={{ borderRadius: "var(--radius)" }}
        >
          “{AI_SUGGESTIONS[suggestionIdx]}”
        </button>
      </div>

      <form onSubmit={handleParseText} className="mt-3 flex flex-col gap-2 sm:flex-row">
        <input
          type="text"
          value={text}
          onChange={(e) => setText(e.target.value)}
          placeholder="输入一句话，如：支付宝买了杯咖啡 28，或上传账单截图..."
          className="min-w-0 flex-1 border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
          style={{ borderRadius: "var(--radius)" }}
        />
        <div className="flex gap-2">
          <button
            type="submit"
            disabled={parsing || !text.trim()}
            className="bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            {parsing ? "解析中..." : "AI 解析"}
          </button>
          <input
            ref={fileInputRef}
            type="file"
            accept="image/png,image/jpeg,image/webp"
            onChange={handleImageSelected}
            className="hidden"
          />
          <button
            type="button"
            disabled={parsing}
            onClick={() => fileInputRef.current?.click()}
            aria-label="上传账单截图识别"
            className="inline-flex items-center gap-1.5 border border-border bg-background px-3 py-2 text-sm text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            <ImagePlus className="h-4 w-4" />
            <span>传截图</span>
          </button>
        </div>
      </form>

      <div className="mt-2">
        <input
          type="text"
          value={imageHint}
          onChange={(e) => setImageHint(e.target.value)}
          placeholder="可选：截图补充说明（例如：这是上周五招行信用卡消费）"
          className="w-full border border-border bg-background px-3 py-1.5 text-xs text-foreground outline-none focus:border-primary"
          style={{ borderRadius: "var(--radius)" }}
        />
      </div>

      {error && (
        <p className="mt-3 text-xs text-pnl-up" role="alert">
          {error}
        </p>
      )}

      {drafts.length > 0 && (
        <div className="mt-4 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-muted-foreground">
            <span>{summary ? `识别摘要：${summary}` : `共识别 ${drafts.length} 条草稿`}</span>
            {modelUsed && <span>模型：{modelUsed}</span>}
          </div>

          {drafts.map((draft) => {
            const scopedCats = flatCategories.filter(
              (c) => c.flow_type === (draft.tx_type === "income" ? "income" : "expense"),
            );
            return (
              <div
                key={draft._key}
                className="border border-border bg-background p-3.5"
                style={{ borderRadius: "var(--radius)" }}
              >
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="tabular-nums text-xs text-muted-foreground">
                    置信度：{draft.confidence ?? "0.80"}
                    {draft.reasoning ? ` · ${draft.reasoning}` : ""}
                  </span>
                  <button
                    type="button"
                    aria-label="移除该草稿"
                    onClick={() => setDrafts((prev) => prev.filter((d) => d._key !== draft._key))}
                    className="text-muted-foreground hover:text-foreground"
                  >
                    <Trash2 className="h-4 w-4" />
                  </button>
                </div>

                <div className="mt-3 grid grid-cols-1 gap-2.5 sm:grid-cols-4">
                  <select
                    value={draft.tx_type ?? "expense"}
                    disabled={draft._saved}
                    onChange={(e) =>
                      updateDraft(draft._key, {
                        tx_type: e.target.value as EditableDraft["tx_type"],
                      })
                    }
                    className="border border-border bg-surface px-2.5 py-1.5 text-sm text-foreground"
                    style={{ borderRadius: "var(--radius)" }}
                  >
                    <option value="expense">支出</option>
                    <option value="income">收入</option>
                    <option value="transfer">转账</option>
                  </select>

                  <input
                    type="text"
                    inputMode="decimal"
                    disabled={draft._saved}
                    value={draft.amount ?? ""}
                    onChange={(e) => updateDraft(draft._key, { amount: e.target.value })}
                    placeholder="金额"
                    className="tabular-nums border border-border bg-surface px-2.5 py-1.5 text-sm font-semibold text-foreground"
                    style={{ borderRadius: "var(--radius)" }}
                  />

                  <select
                    value={draft.account_id ?? ""}
                    disabled={draft._saved}
                    onChange={(e) => updateDraft(draft._key, { account_id: e.target.value || null })}
                    className="border border-border bg-surface px-2.5 py-1.5 text-sm text-foreground"
                    style={{ borderRadius: "var(--radius)" }}
                  >
                    <option value="">选择账户</option>
                    {activeAccounts.map((a) => (
                      <option key={a.id} value={a.id}>
                        {a.name}
                      </option>
                    ))}
                  </select>

                  {draft.tx_type === "transfer" ? (
                    <select
                      value={draft.to_account_id ?? ""}
                      disabled={draft._saved}
                      onChange={(e) =>
                        updateDraft(draft._key, { to_account_id: e.target.value || null })
                      }
                      className="border border-border bg-surface px-2.5 py-1.5 text-sm text-foreground"
                      style={{ borderRadius: "var(--radius)" }}
                    >
                      <option value="">选择转入账户</option>
                      {activeAccounts.map((a) => (
                        <option key={a.id} value={a.id}>
                          {a.name}
                        </option>
                      ))}
                    </select>
                  ) : (
                    <select
                      value={draft.category_id ?? ""}
                      disabled={draft._saved}
                      onChange={(e) =>
                        updateDraft(draft._key, { category_id: e.target.value || null })
                      }
                      className="border border-border bg-surface px-2.5 py-1.5 text-sm text-foreground"
                      style={{ borderRadius: "var(--radius)" }}
                    >
                      <option value="">未分类</option>
                      {scopedCats.map((c) => (
                        <option key={c.id} value={c.id}>
                          {c.label}
                        </option>
                      ))}
                    </select>
                  )}
                </div>

                <div className="mt-2.5 flex flex-col gap-2 sm:flex-row sm:items-center">
                  <input
                    type="text"
                    disabled={draft._saved}
                    value={draft.note ?? ""}
                    onChange={(e) => updateDraft(draft._key, { note: e.target.value })}
                    placeholder="备注"
                    className="min-w-0 flex-1 border border-border bg-surface px-2.5 py-1.5 text-sm text-foreground"
                    style={{ borderRadius: "var(--radius)" }}
                  />
                  <button
                    type="button"
                    disabled={draft._saving || draft._saved}
                    onClick={() => commitDraft(draft)}
                    className="inline-flex items-center justify-center gap-1.5 bg-primary px-3.5 py-1.5 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
                    style={{ borderRadius: "var(--radius)" }}
                  >
                    <Check className="h-4 w-4" />
                    {draft._saved ? "已入账" : draft._saving ? "入账中..." : "确认入账"}
                  </button>
                </div>

                {draft._error && (
                  <p className="mt-2 text-xs text-pnl-up" role="alert">
                    {draft._error}
                  </p>
                )}
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
