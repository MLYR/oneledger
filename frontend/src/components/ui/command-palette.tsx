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
  { id: "nav-today", label: "前往今日总览", href: "/", keywords: "today home 首页 概览", icon: LayoutDashboard },
  { id: "nav-trends", label: "前往每日统计与趋势", href: "/trends", keywords: "trends chart 趋势 净资产 日历", icon: BarChart3 },
  { id: "nav-investments", label: "前往投资持仓", href: "/investments", keywords: "positions stock qdii 持仓 投资", icon: Briefcase },
  { id: "nav-accounts", label: "前往账户资产管理", href: "/accounts", keywords: "accounts wallet bank alipay wechat 账户 银行卡 支付宝 微信 券商", icon: Wallet },
  { id: "nav-ledger", label: "前往消费账本与极速记账", href: "/ledger", keywords: "ledger expense 记账 账本 预算", icon: ReceiptText },
  { id: "nav-settings", label: "前往系统设置", href: "/settings", keywords: "settings theme 2fa 设置 主题", icon: Settings },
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

  function go(href: string) {
    onClose();
    router.push(href);
  }

  return (
    <div
      className="fixed inset-0 z-50 flex items-start justify-center bg-foreground/30 px-3 pt-16 backdrop-blur-[2px] sm:pt-24"
      role="dialog"
      aria-modal="true"
      aria-label="全局命令搜索"
      onClick={onClose}
    >
      <div
        className="w-full max-w-lg overflow-hidden border border-border bg-surface text-foreground"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center gap-2 border-b border-border px-3.5 py-2.5">
          <Search className="h-4 w-4 shrink-0 text-muted-foreground" aria-hidden="true" />
          <input
            autoFocus
            type="text"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="跳转页面、切换主题，或输入代码/名称搜索跨市场标的..."
            className="min-w-0 flex-1 bg-transparent text-sm text-foreground focus:outline-none"
          />
          {searching ? <span className="ol-ring-arc text-primary" aria-label="搜索中" /> : null}
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭命令面板"
            className="p-1 text-muted-foreground hover:text-foreground"
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <div className="max-h-80 overflow-y-auto p-2 text-xs">
          {filteredNav.length > 0 ? (
            <div className="mb-2">
              <div className="px-2 py-1 text-[10px] font-medium text-muted-foreground uppercase">
                页面导航
              </div>
              {filteredNav.map((item) => {
                const Icon = item.icon;
                return (
                  <button
                    key={item.id}
                    type="button"
                    onClick={() => go(item.href)}
                    className="flex w-full items-center gap-2.5 px-2.5 py-2 text-left text-foreground hover:bg-primary/10 hover:text-primary"
                    style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                  >
                    <Icon className="h-4 w-4 shrink-0" aria-hidden="true" />
                    <span>{item.label}</span>
                  </button>
                );
              })}
            </div>
          ) : null}

          <div className="mb-2">
            <div className="px-2 py-1 text-[10px] font-medium text-muted-foreground uppercase">
              快捷偏好
            </div>
            <div className="grid grid-cols-2 gap-1.5 px-1">
              {(["linear", "stripe", "warm"] as const).map((t) => (
                <button
                  key={t}
                  type="button"
                  onClick={() => {
                    setPrefs({ ...prefs, theme: t });
                    onClose();
                  }}
                  className={`flex items-center gap-2 border px-2.5 py-1.5 text-left ${
                    prefs.theme === t
                      ? "border-primary bg-primary/10 text-primary"
                      : "border-border bg-background text-foreground hover:border-primary"
                  }`}
                  style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                >
                  <Palette className="h-3.5 w-3.5" aria-hidden="true" />
                  <span className="capitalize">主题：{t}</span>
                </button>
              ))}
              <button
                type="button"
                onClick={() => {
                  const nextMode = prefs.color_mode === "dark" ? "light" : "dark";
                  setPrefs({ ...prefs, color_mode: nextMode });
                  onClose();
                }}
                className="flex items-center gap-2 border border-border bg-background px-2.5 py-1.5 text-left text-foreground hover:border-primary"
                style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
              >
                {prefs.color_mode === "dark" ? (
                  <Sun className="h-3.5 w-3.5" aria-hidden="true" />
                ) : (
                  <Moon className="h-3.5 w-3.5" aria-hidden="true" />
                )}
                <span>切换{prefs.color_mode === "dark" ? "亮色" : "暗色"}模式</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  togglePrivacy();
                  onClose();
                }}
                className="flex items-center gap-2 border border-border bg-background px-2.5 py-1.5 text-left text-foreground hover:border-primary"
                style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
              >
                <Eye className="h-3.5 w-3.5" aria-hidden="true" />
                <span>{privacyHidden ? "关闭隐私打码" : "开启隐私打码"}</span>
              </button>
            </div>
          </div>

          {assetHits.length > 0 ? (
            <div>
              <div className="px-2 py-1 text-[10px] font-medium text-muted-foreground uppercase">
                跨市场标的搜索结果
              </div>
              {assetHits.map((a) => (
                <button
                  key={`${a.asset_class}:${a.symbol}`}
                  type="button"
                  onClick={() => go("/investments")}
                  className="flex w-full items-center justify-between gap-2 px-2.5 py-2 text-left hover:bg-primary/10"
                  style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                >
                  <span className="truncate">
                    <strong className="tabular-nums">{a.symbol}</strong>{" "}
                    <span className="text-muted-foreground">{a.name}</span>
                  </span>
                  <span className="shrink-0 text-[10px] text-muted-foreground">
                    {a.asset_class} · {a.currency}
                  </span>
                </button>
              ))}
            </div>
          ) : null}
        </div>
      </div>
    </div>
  );
}
