"use client";
// 行情刷新策略选择器：在「仅开盘时段自动后台刷新」与「仅手动刷新（离线模式）」间切换。

import { Wifi, WifiOff } from "lucide-react";
import type { UiPreferences } from "@/lib/api/auth";

interface MarketRefreshModeControlProps {
  mode: UiPreferences["market_refresh_mode"];
  onChange: (mode: NonNullable<UiPreferences["market_refresh_mode"]>) => void;
}

export function MarketRefreshModeControl({ mode, onChange }: MarketRefreshModeControlProps) {
  const current = mode ?? "auto";
  const options: Array<{
    id: NonNullable<UiPreferences["market_refresh_mode"]>;
    label: string;
    desc: string;
    icon: typeof Wifi;
  }> = [
    {
      id: "auto",
      label: "自动后台刷新（仅开盘时段）",
      desc: "页面秒开直读本地缓存；交易时段每 2 分钟后台批量更新，休市与周末零外网请求。",
      icon: Wifi,
    },
    {
      id: "manual_only",
      label: "仅手动刷新（离线省流模式）",
      desc: "完全暂停全部自动联网与定时拉取，弱网/断网安心看盘记账，仅点击「刷新行情」时联网。",
      icon: WifiOff,
    },
  ];

  return (
    <div className="mt-4 space-y-2 border-t border-border pt-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <span className="text-xs font-medium text-muted-foreground">行情缓存与联网刷新策略</span>
        <span className="text-[11px] text-muted-foreground">也可随时在左上角状态胶囊一键切换</span>
      </div>
      <div className="grid gap-2.5 sm:grid-cols-2">
        {options.map((opt) => {
          const Icon = opt.icon;
          const active = current === opt.id;
          return (
            <button
              key={opt.id}
              type="button"
              aria-pressed={active}
              onClick={() => onChange(opt.id)}
              className={`rounded-[var(--radius-sm)] border p-3 text-left transition-colors ${
                active
                  ? "border-accent-border bg-accent-soft text-accent-ink"
                  : "border-border bg-surface-subtle text-foreground hover:border-accent-border"
              }`}
            >
              <div className="flex items-center gap-1.5 text-xs font-semibold">
                <Icon className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                <span>{opt.label}</span>
              </div>
              <p className="mt-1 text-[11px] leading-relaxed text-muted-foreground">{opt.desc}</p>
            </button>
          );
        })}
      </div>
    </div>
  );
}
