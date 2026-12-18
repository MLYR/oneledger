"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import {
  BarChart3,
  Briefcase,
  Eye,
  LayoutDashboard,
  Moon,
  Palette,
  ReceiptText,
  Search,
  Settings,
  Sun,
  Wallet,
  X,
} from "lucide-react";
import { type AssetSearchItem, searchAssets } from "@/lib/api/market";
import { useThemePrefs } from "@/lib/theme";

interface CommandPaletteProps {
  open: boolean;
  onClose: () => void;
}

const NAV_COMMANDS = [
  { id: "nav-today", label: "前往总览", href: "/", keywords: "today home 首页 总览 概览", icon: LayoutDashboard },
  { id: "nav-trends", label: "前往统计", href: "/trends", keywords: "trends chart 统计 每日统计 趋势 净资产 日历", icon: BarChart3 },
  { id: "nav-investments", label: "前往投资", href: "/investments", keywords: "positions stock qdii 持仓 投资", icon: Briefcase },
  { id: "nav-accounts", label: "前往账户", href: "/accounts", keywords: "accounts wallet bank alipay wechat 账户 银行卡 支付宝 微信 券商", icon: Wallet },
  { id: "nav-ledger", label: "前往记账", href: "/ledger", keywords: "ledger expense 记账 账本 消费 预算 周期", icon: ReceiptText },
  { id: "nav-settings", label: "前往系统设置", href: "/settings", keywords: "settings theme 2fa category 设置 主题 分类", icon: Settings },
];

const GLOSSARY_ITEMS = [
  { term: "实际 vs 含估算", desc: "主数值只计已公布的官方净值与股票实时价；QDII 盘中估算单列，晚间官方净值公布后自动回补。" },
  { term: "净值指数", desc: "以区间起始日 1000 为基准复权计算，剔除出入金干扰，反映真实收益率与最大回撤。" },
  { term: "回本需涨", desc: "当前处于浮亏状态时，需要上涨多少百分比才能回到持仓成本线（亏损 20% 需涨 25%）。" },
  { term: "T+1 待公布", desc: "QDII 与场外公募基金当日官方净值通常在交易日晚间或次日公布，公布前不与股票盘中混算。" },
];

export function CommandPalette({ open, onClose }: CommandPaletteProps) {
  const router = useRouter();
  const { prefs, setPrefs, privacyHidden, togglePrivacy } = useThemePrefs();
  const [query, setQuery] = useState("");
  const [assetHits, setAssetHits] = useState<AssetSearchItem[]>([]);
  const [searching, setSearching] = useState(false);

  useEffect(() => {
    if (!open) {
      setQuery("");
      setAssetHits([]);
      return;
    }
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, onClose]);

  useEffect(() => {
    const q = query.trim();
    if (!open || q.length < 2) {
      setAssetHits([]);
      return;
    }
    let cancelled = false;
    const timer = window.setTimeout(() => {
      setSearching(true);
      searchAssets(q)
        .then((res) => {
          if (!cancelled) setAssetHits((res.items ?? []).slice(0, 6));
        })
        .catch(() => {
          if (!cancelled) setAssetHits([]);
        })
        .finally(() => {
          if (!cancelled) setSearching(false);
        });
    }, 280);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [query, open]);

  if (!open) return null;

  const qLower = query.trim().toLowerCase();
  const filteredNav = NAV_COMMANDS.filter(
    (c) =>
      !qLower ||
      c.label.toLowerCase().includes(qLower) ||
      c.keywords.toLowerCase().includes(qLower),
  );
  const filteredGlossary = GLOSSARY_ITEMS.filter(
    (g) =>
      qLower &&
      (g.term.toLowerCase().includes(qLower) ||
        g.desc.toLowerCase().includes(qLower) ||
        "口径 说明 帮助 术语 glossary help".includes(qLower)),
  );

  function go(href: string) {
    onClose();
    router.push(href);
  }

  return (
    <div
      className="ol-overlay-backdrop fixed inset-0 z-50 flex items-start justify-center px-3 pt-16 sm:pt-24"
      role="dialog"
      aria-modal="true"
      aria-label="全局命令搜索"
      onClick={onClose}
    >
      <div
        className="ol-dialog-panel w-full max-w-lg overflow-hidden text-foreground"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center gap-2 border-b border-border px-3.5 py-3">
          <Search className="h-4 w-4 shrink-0 text-muted-foreground" aria-hidden="true" />
          <input
            autoFocus
            type="text"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="跳转页面、切换主题、查口径说明（输入「口径」），或搜索标的..."
            className="min-w-0 flex-1 bg-transparent text-sm text-foreground focus:outline-none"
          />
          {searching ? <span className="ol-ring-arc text-primary" aria-label="搜索中" /> : null}
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭命令面板"
            className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-surface-subtle hover:text-foreground"
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <div className="max-h-80 overflow-y-auto p-2 text-xs">
          {filteredNav.length > 0 ? (
            <div className="mb-2">
              <div className="px-2 py-1 text-[11px] font-semibold text-muted-foreground">
                页面导航
              </div>
              {filteredNav.map((item) => {
                const Icon = item.icon;
                return (
                  <button
                    key={item.id}
                    type="button"
                    onClick={() => go(item.href)}
                    className="flex w-full items-center gap-2.5 rounded-[var(--radius-sm)] px-2.5 py-2 text-left text-foreground hover:bg-accent-soft hover:text-accent-ink"
                  >
                    <Icon className="h-4 w-4 shrink-0" aria-hidden="true" />
                    <span>{item.label}</span>
                  </button>
                );
              })}
            </div>
          ) : null}

          <div className="mb-2">
            <div className="px-2 py-1 text-[11px] font-semibold text-muted-foreground">
              外观与涨跌色偏好
            </div>
            <div className="grid grid-cols-2 gap-1.5 px-1">
              {(
                [
                  { id: "stripe", label: "Stripe 现代浮起" },
                  { id: "linear", label: "Linear 精密线框" },
                  { id: "warm", label: "Warm 温润手账" },
                ] as const
              ).map((t) => (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => {
                    setPrefs({ ...prefs, theme: t.id });
                    onClose();
                  }}
                  className={`flex items-center gap-2 rounded-[var(--radius-sm)] border px-2.5 py-1.5 text-left ${
                    prefs.theme === t.id
                      ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                      : "border-border bg-surface-subtle text-foreground hover:border-accent-border"
                  }`}
                >
                  <Palette className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                  <span>{t.label}</span>
                </button>
              ))}
              <button
                type="button"
                onClick={() => {
                  const nextScheme = prefs.pnl_color_scheme === "cn" ? "global" : "cn";
                  setPrefs({ ...prefs, pnl_color_scheme: nextScheme });
                  onClose();
                }}
                className="flex items-center gap-2 rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2.5 py-1.5 text-left text-foreground hover:border-accent-border"
              >
                <span>
                  涨跌色：{prefs.pnl_color_scheme === "cn" ? "红涨绿跌 → 绿涨" : "绿涨红跌 → 红涨"}
                </span>
              </button>
              <button
                type="button"
                onClick={() => {
                  const nextMode = prefs.color_mode === "dark" ? "light" : "dark";
                  setPrefs({ ...prefs, color_mode: nextMode });
                  onClose();
                }}
                className="flex items-center gap-2 rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2.5 py-1.5 text-left text-foreground hover:border-accent-border"
              >
                {prefs.color_mode === "dark" ? (
                  <Sun className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                ) : (
                  <Moon className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                )}
                <span>切换{prefs.color_mode === "dark" ? "亮色" : "暗色"}模式</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  togglePrivacy();
                  onClose();
                }}
                className="flex items-center gap-2 rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2.5 py-1.5 text-left text-foreground hover:border-accent-border"
              >
                <Eye className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                <span>{privacyHidden ? "关闭隐私打码" : "开启隐私打码"}</span>
              </button>
            </div>
          </div>

          {filteredGlossary.length > 0 ? (
            <div className="mb-2">
              <div className="px-2 py-1 text-[11px] font-semibold text-muted-foreground">
                金融指标口径说明
              </div>
              <div className="space-y-1.5 px-1">
                {filteredGlossary.map((g) => (
                  <div key={g.term} className="ol-metric-well px-2.5 py-2">
                    <div className="font-semibold text-foreground">{g.term}</div>
                    <p className="mt-0.5 leading-relaxed text-muted-foreground">{g.desc}</p>
                  </div>
                ))}
              </div>
            </div>
          ) : null}

          {assetHits.length > 0 ? (
            <div>
              <div className="px-2 py-1 text-[11px] font-semibold text-muted-foreground">
                跨市场标的搜索结果
              </div>
              {assetHits.map((a) => (
                <button
                  key={`${a.asset_class}:${a.symbol}`}
                  type="button"
                  onClick={() => go("/investments")}
                  className="flex w-full items-center justify-between gap-2 rounded-[var(--radius-sm)] px-2.5 py-2 text-left hover:bg-accent-soft"
                >
                  <span className="truncate">
                    <strong className="font-mono tabular-nums">{a.symbol}</strong>{" "}
                    <span className="text-muted-foreground">{a.name}</span>
                  </span>
                  <span className="shrink-0 text-[11px] text-muted-foreground">
                    {a.asset_class} · {a.currency}
                  </span>
                </button>
              ))}
            </div>
          ) : null}
        </div>
        <div className="flex flex-wrap items-center justify-between gap-2 border-t border-border bg-surface-subtle/60 px-3.5 py-2 text-[11px] text-muted-foreground">
          <span>快捷键：Alt+1~5 切换视图 · ⌘J 极速记账</span>
          <span className="font-mono">Esc 关闭</span>
        </div>
      </div>
    </div>
  );
}
