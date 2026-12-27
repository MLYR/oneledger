"use client";
// 顶栏行情健康状态胶囊：展示缓存/在线/异常状态，支持一键 5s 强刷与切换仅手动离线模式。

import { useState } from "react";
import { RefreshCw, Wifi, WifiOff } from "lucide-react";
import { toast } from "sonner";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { formatLocalClockTime } from "@/lib/format";
import {
  reportMarketHealth,
  triggerGlobalRefresh,
  useMarketHealth,
} from "@/lib/market-status";
import { useThemePrefs } from "@/lib/theme";

export function MarketHealthPill() {
  const marketHealth = useMarketHealth();
  const { prefs, setPrefs } = useThemePrefs();
  const [open, setOpen] = useState(false);

  const isManualOnly =
    prefs.market_refresh_mode === "manual_only" || marketHealth.status === "manual_only";
  const effectiveStatus = isManualOnly ? "manual_only" : marketHealth.status;
  const healthTime = formatLocalClockTime(marketHealth.updatedAt);

  const label =
    effectiveStatus === "manual_only"
      ? `仅手动${healthTime ? ` · ${healthTime}` : ""}`
      : effectiveStatus === "offline"
        ? `离线缓存${healthTime ? ` · ${healthTime}` : ""}`
        : effectiveStatus === "error"
          ? "行情异常"
          : effectiveStatus === "stale"
            ? `缓存行情${healthTime ? ` · ${healthTime}` : ""}`
            : `行情在线${healthTime ? ` · ${healthTime}` : ""}`;

  const beaconClass =
    effectiveStatus === "error"
      ? "ol-pulse-beacon ol-pulse-beacon-danger"
      : effectiveStatus === "stale" || effectiveStatus === "offline"
        ? "ol-pulse-beacon ol-pulse-beacon-warn"
        : effectiveStatus === "manual_only"
          ? "inline-block h-2 w-2 rounded-full bg-muted-foreground"
          : "ol-pulse-beacon";

  const pillColorClass =
    effectiveStatus === "error"
      ? "border-danger-border bg-danger-soft text-danger"
      : effectiveStatus === "stale" || effectiveStatus === "offline"
        ? "border-border bg-surface-subtle text-warning"
        : effectiveStatus === "manual_only"
          ? "border-border bg-surface-subtle text-muted-foreground"
          : "border-border bg-surface-subtle text-secondary-foreground";

  async function handleToggleManualMode() {
    const nextMode = isManualOnly ? "auto" : "manual_only";
    await setPrefs({ ...prefs, market_refresh_mode: nextMode });
    if (nextMode === "manual_only") {
      reportMarketHealth({
        status: "manual_only",
        message: "已开启仅手动刷新（离线模式），暂停全部自动联网",
      });
      toast.info("已开启「仅手动刷新（离线模式）」，仅在手动刷新时联网");
    } else {
      reportMarketHealth({ status: "live", message: "已恢复自动刷新（仅开盘时段）" });
      toast.success("已恢复自动刷新（仅交易时段后台更新，休市零请求）");
      triggerGlobalRefresh();
    }
    setOpen(false);
  }

  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <button
          type="button"
          aria-label="行情缓存与离线刷新设置"
          className={`inline-flex cursor-pointer items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11.5px] font-medium transition-colors hover:border-accent-border ${pillColorClass}`}
          title={marketHealth.message ?? "查看行情缓存状态或切换仅手动刷新模式"}
        >
          <span className={beaconClass} aria-hidden="true" />
          <span className="tabular-nums">{label}</span>
        </button>
      </PopoverTrigger>
      <PopoverContent align="start" className="w-[272px] space-y-3 p-3.5 text-xs">
        <div className="space-y-1">
          <div className="flex items-center justify-between gap-2">
            <span className="font-semibold text-foreground">行情缓存与联网策略</span>
            <span className="font-mono text-[11px] text-muted-foreground tabular-nums">
              {healthTime ? `更新 ${healthTime}` : "本地缓存"}
            </span>
          </div>
          <p className="leading-relaxed text-muted-foreground">
            {isManualOnly
              ? "当前为仅手动刷新模式：所有页面毫秒级直读本地库，后台不自动联网。"
              : effectiveStatus === "offline"
                ? "外部行情源暂不可达，已自动降级为本地持久化缓存，页面可正常使用。"
                : effectiveStatus === "stale"
                  ? marketHealth.message ?? "部分标的使用本地持久化缓存，后台将按开盘时段自动补刷。"
                  : "所有读请求直读本地缓存秒开；仅开盘时段后台自动刷新，休市零外网请求。"}
          </p>
        </div>

        <div className="flex flex-col gap-1.5 border-t border-border pt-2.5">
          <button
            type="button"
            onClick={() => {
              setOpen(false);
              triggerGlobalRefresh();
            }}
            className="ol-tool-btn w-full justify-center"
          >
            <RefreshCw className="h-3.5 w-3.5" aria-hidden="true" />
            <span>立即刷新行情（限时 5 秒）</span>
          </button>

          <button
            type="button"
            onClick={() => void handleToggleManualMode()}
            className={`ol-tool-btn w-full justify-center ${
              isManualOnly ? "border-accent-border bg-accent-soft text-accent-ink" : ""
            }`}
          >
            {isManualOnly ? (
              <>
                <Wifi className="h-3.5 w-3.5" aria-hidden="true" />
                <span>恢复自动刷新（仅开盘时段）</span>
              </>
            ) : (
              <>
                <WifiOff className="h-3.5 w-3.5" aria-hidden="true" />
                <span>开启仅手动刷新（离线模式）</span>
              </>
            )}
          </button>
        </div>
      </PopoverContent>
    </Popover>
  );
}
