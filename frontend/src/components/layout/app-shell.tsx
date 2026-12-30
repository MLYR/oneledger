"use client";
// 全局应用壳层：负责鉴权守卫、离线快照降级、三段式液态玻璃胶囊导航、全局快捷键与极速记一笔入口。

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type ReactNode } from "react";
import gsap from "gsap";
import {
  Eye,
  EyeOff,
  Moon,
  Plus,
  Search,
  Settings,
  Sun,
  Terminal,
} from "lucide-react";
import { BrandMark } from "@/components/brand/brand-mark";
import { MarketHealthPill } from "@/components/layout/market-health-pill";
import {
  NavAccountsIcon,
  NavInvestIcon,
  NavLedgerIcon,
  NavOverviewIcon,
  NavTrendsIcon,
} from "@/components/layout/nav-icons";
import { RefreshProgressBar } from "@/components/layout/refresh-progress-bar";
import { useSystemLogsBadge } from "@/components/layout/use-system-logs-badge";
import { QuickEntryDialog } from "@/components/quick-entry/quick-entry-dialog";
import { CommandPalette } from "@/components/ui/command-palette";
import { NoticeBanner } from "@/components/ui/notice-banner";
import {
  AUTH_UNAUTHORIZED_EVENT,
  BACKEND_OFFLINE_EVENT,
  BACKEND_ONLINE_EVENT,
  getAccessToken,
  getAuthStatus,
  refreshSession,
} from "@/lib/api/auth";
import {
  clearApiCache,
  hasPersistedSnapshots,
  hydrateMemoryCacheFromStorage,
} from "@/lib/api/cache";
import { isNetworkError } from "@/lib/api/client";
import { triggerGlobalRefresh } from "@/lib/market-status";
import { animatePageEnter } from "@/lib/motion";
import {
  type AccountOut,
  type CategoryTreeOut,
  listAccounts,
  listCategories,
} from "@/lib/api/ledger";
import { useThemePrefs } from "@/lib/theme";

export const DATA_CHANGED_EVENT = "oneledger:data-changed";
export const OPEN_QUICK_ENTRY_EVENT = "oneledger:open-quick-entry";

export interface OpenQuickEntryDetail {
  mode?: "ledger" | "investment";
  txType?: "expense" | "income" | "transfer";
  accountId?: string | null;
  toAccountId?: string | null;
  categoryId?: string | null;
  amount?: string | null;
  note?: string | null;
  tags?: string[] | null;
}

export function openQuickEntryModal(detail?: OpenQuickEntryDetail): void {
  if (typeof window === "undefined") return;
  window.dispatchEvent(new CustomEvent<OpenQuickEntryDetail>(OPEN_QUICK_ENTRY_EVENT, { detail }));
}

const NAV_ITEMS = [
  { href: "/", label: "总览", fullLabel: "资产总览", shortcut: "Alt+1", icon: NavOverviewIcon },
  { href: "/trends", label: "统计", fullLabel: "每日统计与趋势", shortcut: "Alt+2", icon: NavTrendsIcon },
  { href: "/investments", label: "投资", fullLabel: "多市场投资持仓", shortcut: "Alt+3", icon: NavInvestIcon },
  { href: "/accounts", label: "账户", fullLabel: "多账户资产管理", shortcut: "Alt+4", icon: NavAccountsIcon },
  { href: "/ledger", label: "记账", fullLabel: "日常记账与预算", shortcut: "Alt+5", icon: NavLedgerIcon },
];

const SHELL_EXCLUDED_PREFIXES = ["/login", "/setup"];

export function AppShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const { prefs, setPrefs, privacyHidden, togglePrivacy } = useThemePrefs();
  const [cmdOpen, setCmdOpen] = useState(false);
  const [quickEntryOpen, setQuickEntryOpen] = useState(false);
  const [quickEntryMode, setQuickEntryMode] = useState<"ledger" | "investment">("ledger");
  const [quickPrefill, setQuickPrefill] = useState<OpenQuickEntryDetail | null>(null);
  const [quickAccounts, setQuickAccounts] = useState<AccountOut[]>([]);
  const [quickCategories, setQuickCategories] = useState<CategoryTreeOut[]>([]);
  const [authState, setAuthState] = useState<"checking" | "authenticated" | "redirecting">(
    "checking",
  );
  const [backendOffline, setBackendOffline] = useState(false);

  const navRef = useRef<HTMLElement | null>(null);
  const indicatorRef = useRef<HTMLDivElement | null>(null);
  const pageStageRef = useRef<HTMLDivElement | null>(null);
  const hasPositionedRef = useRef(false);

  const isExcluded = SHELL_EXCLUDED_PREFIXES.some((p) => pathname.startsWith(p));
  const unreadLogErrors = useSystemLogsBadge(
    !isExcluded && authState === "authenticated" && !backendOffline,
  );

  const isItemActive = useCallback(
    (href: string) => (href === "/" ? pathname === "/" : pathname.startsWith(href)),
    [pathname],
  );

  const openGlobalQuickEntry = useCallback(
    (detail?: OpenQuickEntryDetail) => {
      const nextMode = detail?.mode ?? (pathname.startsWith("/investments") ? "investment" : "ledger");
      setQuickEntryMode(nextMode);
      setQuickPrefill(detail ?? null);
      setQuickEntryOpen(true);
      void Promise.all([listAccounts(), listCategories()])
        .then(([accs, cats]) => {
          setQuickAccounts(accs);
          setQuickCategories(cats);
        })
        .catch(() => {
          // 弹窗内部在账户为空时会显示引导提示，这里不阻断弹窗打开
        });
    },
    [pathname],
  );

  useEffect(() => {
    const onOpenEvent = (e: Event) => {
      const custom = e as CustomEvent<OpenQuickEntryDetail | undefined>;
      openGlobalQuickEntry(custom.detail);
    };
    window.addEventListener(OPEN_QUICK_ENTRY_EVENT, onOpenEvent);
    return () => window.removeEventListener(OPEN_QUICK_ENTRY_EVENT, onOpenEvent);
  }, [openGlobalQuickEntry]);

  useEffect(() => {
    if (isExcluded) return;
    let cancelled = false;

    const redirectToLoginOrSetup = async () => {
      if (cancelled) return;
      setAuthState("redirecting");
      try {
        const status = await getAuthStatus();
        if (cancelled) return;
        if (!status.initialized) {
          router.replace("/setup");
          return;
        }
      } catch {
        // 状态检查失败时兜底跳回登录页
      }
      if (cancelled) return;
      const nextParam =
        pathname && pathname !== "/" ? `?next=${encodeURIComponent(pathname)}` : "";
      router.replace(`/login${nextParam}`);
    };

    const verifyAuth = async () => {
      hydrateMemoryCacheFromStorage();
      if (getAccessToken()) {
        if (!cancelled) setAuthState("authenticated");
        return;
      }
      setAuthState("checking");
      try {
        const res = await refreshSession();
        if (cancelled) return;
        if (res.access_token) {
          hydrateMemoryCacheFromStorage();
          setBackendOffline(false);
          setAuthState("authenticated");
          return;
        }
      } catch (err: unknown) {
        if (cancelled) return;
        // 断网但浏览器已有 7 天内本地持久化快照时，允许进入只读离线模式避免白屏踢回登录页
        if (isNetworkError(err) && hasPersistedSnapshots()) {
          setBackendOffline(true);
          setAuthState("authenticated");
          return;
        }
      }
      await redirectToLoginOrSetup();
    };

    void verifyAuth();

    const onUnauthorized = () => {
      setBackendOffline(false);
      void redirectToLoginOrSetup();
    };
    const onOffline = () => setBackendOffline(true);
    const onOnline = () => setBackendOffline(false);
    window.addEventListener(AUTH_UNAUTHORIZED_EVENT, onUnauthorized);
    window.addEventListener(BACKEND_OFFLINE_EVENT, onOffline);
    window.addEventListener(BACKEND_ONLINE_EVENT, onOnline);
    return () => {
      cancelled = true;
      window.removeEventListener(AUTH_UNAUTHORIZED_EVENT, onUnauthorized);
      window.removeEventListener(BACKEND_OFFLINE_EVENT, onOffline);
      window.removeEventListener(BACKEND_ONLINE_EVENT, onOnline);
    };
  }, [isExcluded, pathname, router]);

  // 全局快捷键：Cmd/Ctrl+K 命令搜索、Cmd/Ctrl+J 极速记一笔、Alt+1~5 切换顶栏主视图
  useEffect(() => {
    if (isExcluded || authState !== "authenticated") return;
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        setCmdOpen((prev) => !prev);
        return;
      }
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "j") {
        e.preventDefault();
        openGlobalQuickEntry();
        return;
      }
      if (e.altKey && !e.metaKey && !e.ctrlKey && !e.shiftKey) {
        const idx = Number(e.key) - 1;
        if (idx >= 0 && idx < NAV_ITEMS.length) {
          e.preventDefault();
          router.push(NAV_ITEMS[idx].href);
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [isExcluded, authState, router, openGlobalQuickEntry]);

  // GSAP 弹性滑动胶囊指示器（跟随当前激活导航项）
  const positionIndicator = useCallback((animate: boolean) => {
    const nav = navRef.current;
    const ind = indicatorRef.current;
    if (!nav || !ind) return;
    const active = nav.querySelector<HTMLElement>('[data-active="true"]');
    if (!active) {
      gsap.set(ind, { opacity: 0, width: 0 });
      return;
    }
    const nr = nav.getBoundingClientRect();
    const ar = active.getBoundingClientRect();
    const x = ar.left - nr.left + nav.scrollLeft - 4;
    const w = ar.width;
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

    gsap.killTweensOf(ind);
    if (animate && !reduced) {
      gsap.to(ind, { x, width: w, opacity: 1, duration: 0.34, ease: "back.out(1.25)" });
    } else {
      gsap.set(ind, { x, width: w, opacity: 1 });
    }
  }, []);

  useLayoutEffect(() => {
    if (isExcluded || authState !== "authenticated") return;
    const raf = window.requestAnimationFrame(() => {
      positionIndicator(hasPositionedRef.current);
      hasPositionedRef.current = true;
    });
    const onResize = () => positionIndicator(false);
    window.addEventListener("resize", onResize);
    return () => {
      window.cancelAnimationFrame(raf);
      window.removeEventListener("resize", onResize);
    };
  }, [pathname, authState, isExcluded, prefs.theme, positionIndicator]);

  // 全局事件委托更新鼠标坐标 CSS 变量，驱动液态玻璃卡片与横幅的局部高光折射
  useEffect(() => {
    if (isExcluded || authState !== "authenticated") return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const onPointerMove = (e: PointerEvent) => {
      const target = e.target;
      if (!(target instanceof Element)) return;
      const card = target.closest<HTMLElement>(".ol-surface-card, .ol-hero-banner");
      if (!card) return;
      const rect = card.getBoundingClientRect();
      card.style.setProperty("--spot-x", `${e.clientX - rect.left}px`);
      card.style.setProperty("--spot-y", `${e.clientY - rect.top}px`);
    };
    document.addEventListener("pointermove", onPointerMove, { passive: true });
    return () => document.removeEventListener("pointermove", onPointerMove);
  }, [isExcluded, authState]);

  // 首次载入及路由切换时的平滑入场过渡
  useEffect(() => {
    if (isExcluded || authState !== "authenticated") return;
    animatePageEnter(pageStageRef.current);
  }, [pathname, authState, isExcluded]);

  if (isExcluded) {
    return <>{children}</>;
  }

  if (authState !== "authenticated") {
    return (
      <div className="flex min-h-screen items-center justify-center bg-transparent p-4 text-foreground">
        <div className="ol-surface-card flex items-center gap-3.5 px-6 py-4">
          <BrandMark size="sm" />
          <div className="flex items-center gap-2.5 text-sm font-medium text-secondary-foreground">
            <span className="uif-loader-glow" aria-hidden="true" />
            <span>{authState === "redirecting" ? "正在跳转登录页..." : "正在载入 OneLedger..."}</span>
          </div>
        </div>
      </div>
    );
  }

  const toggleColorMode = () => {
    setPrefs({ ...prefs, color_mode: prefs.color_mode === "dark" ? "light" : "dark" });
  };

  return (
    <div className="flex min-h-screen flex-col bg-transparent text-foreground">
      {/* 顶部三段式液态玻璃胶囊导航栏 */}
      <header className="ol-hub-bar">
        {/* 左侧：品牌标识 + 行情健康状态胶囊 */}
        <div className="flex min-w-0 items-center gap-2.5">
          <Link
            href="/"
            title="回到 洞见账 · OneLedger 总览"
            className="inline-flex items-center gap-2.5 rounded-[var(--radius-sm)] px-1 py-0.5 transition-opacity hover:opacity-90"
          >
            <BrandMark size="sm" />
            <span className="truncate text-[15px] font-bold tracking-[-0.015em] text-foreground">
              洞见账
            </span>
          </Link>

          <MarketHealthPill />
        </div>

        {/* 中间：带 GSAP 弹性指示器的主导航胶囊 */}
        <nav
          ref={navRef}
          className="ol-pill-nav"
          aria-label="洞见账主导航"
        >
          <div ref={indicatorRef} className="ol-nav-indicator" aria-hidden="true" />
          {NAV_ITEMS.map((item) => {
            const Icon = item.icon;
            const active = isItemActive(item.href);
            return (
              <Link
                key={item.href}
                href={item.href}
                aria-current={active ? "page" : undefined}
                data-active={active ? "true" : "false"}
                title={`${item.fullLabel} (${item.shortcut})`}
                className="ol-pill-tab"
              >
                <Icon className="hidden h-3.5 w-3.5 shrink-0 md:inline" aria-hidden="true" />
                <span>{item.label}</span>
              </Link>
            );
          })}
        </nav>

        {/* 右侧：高频工具按钮与「记一笔」主操作 */}
        <div className="flex min-w-0 items-center justify-end gap-1.5 sm:gap-2">
          <button
            type="button"
            onClick={() => setCmdOpen(true)}
            aria-label="全局命令搜索"
            title="搜索页面、切换主题或跨市场标的 (⌘K)"
            className="ol-tool-btn"
          >
            <Search className="h-3.5 w-3.5" aria-hidden="true" />
            <kbd className="hidden font-mono text-[11px] text-muted-foreground lg:inline">
              ⌘K
            </kbd>
          </button>

          <button
            type="button"
            onClick={togglePrivacy}
            aria-label={privacyHidden ? "关闭隐私打码" : "开启隐私打码"}
            aria-pressed={privacyHidden}
            title={privacyHidden ? "隐私模式已开启（点击恢复金额）" : "一键隐藏金额为 ****"}
            className="ol-tool-btn w-[34px] px-0"
            style={
              privacyHidden
                ? {
                    backgroundColor: "var(--accent-soft)",
                    borderColor: "var(--accent-border)",
                    color: "var(--accent-ink)",
                  }
                : undefined
            }
          >
            {privacyHidden ? (
              <EyeOff className="h-3.5 w-3.5" aria-hidden="true" />
            ) : (
              <Eye className="h-3.5 w-3.5" aria-hidden="true" />
            )}
          </button>

          <button
            type="button"
            onClick={toggleColorMode}
            aria-label="切换深浅色主题"
            title="切换亮色 / 暗色模式"
            className="ol-tool-btn w-[34px] px-0"
          >
            {prefs.color_mode === "dark" ? (
              <Sun className="h-3.5 w-3.5" aria-hidden="true" />
            ) : (
              <Moon className="h-3.5 w-3.5" aria-hidden="true" />
            )}
          </button>

          <Link
            href="/logs"
            aria-label={
              unreadLogErrors > 0
                ? `系统日志控制台（近 24 小时有 ${unreadLogErrors} 条未读错误）`
                : "系统日志控制台"
            }
            title={
              unreadLogErrors > 0
                ? `系统日志控制台 · 近 24 小时有 ${unreadLogErrors} 条未读错误`
                : "系统日志控制台（API / Web / 移动端 / SQL 追踪）"
            }
            className="ol-tool-btn relative w-[34px] px-0"
            style={
              pathname.startsWith("/logs")
                ? {
                    backgroundColor: "var(--accent-soft)",
                    borderColor: "var(--accent-border)",
                    color: "var(--accent-ink)",
                  }
                : undefined
            }
          >
            <Terminal className="h-3.5 w-3.5" aria-hidden="true" />
            {unreadLogErrors > 0 ? (
              <span
                aria-hidden="true"
                className="absolute -right-0.5 -top-0.5 h-2.5 w-2.5 rounded-full border border-surface bg-danger"
              />
            ) : null}
          </Link>

          <Link
            href="/settings"
            aria-label="系统设置"
            title="系统设置（外观、涨跌色、2FA、AI 配置）"
            className="ol-tool-btn w-[34px] px-0"
            style={
              pathname.startsWith("/settings")
                ? {
                    backgroundColor: "var(--accent-soft)",
                    borderColor: "var(--accent-border)",
                    color: "var(--accent-ink)",
                  }
                : undefined
            }
          >
            <Settings className="h-3.5 w-3.5" aria-hidden="true" />
          </Link>

          <button
            type="button"
            onClick={() => openGlobalQuickEntry()}
            aria-label="极速记一笔（记账或录持仓）"
            title="任意页面直接呼出记一笔（记账 / 录持仓）(⌘J)"
            className="ol-tool-btn-primary"
          >
            <Plus className="h-3.5 w-3.5" aria-hidden="true" />
            <span>记一笔</span>
          </button>
        </div>
        <RefreshProgressBar />
      </header>

      <div ref={pageStageRef} className="flex-1 pb-6">
        {backendOffline ? (
          <div className="mx-auto max-w-[1220px] px-4 pt-4 sm:px-6">
            <NoticeBanner
              variant="warning"
              message="本地后端服务暂不可达，当前展示浏览器本地缓存快照（只读）。"
              action={
                <button
                  type="button"
                  onClick={() => {
                    void refreshSession()
                      .then(() => {
                        setBackendOffline(false);
                        triggerGlobalRefresh();
                      })
                      .catch(() => {
                        setBackendOffline(true);
                      });
                  }}
                  className="ol-tool-btn h-7 px-2.5 text-[11px]"
                >
                  重试连接
                </button>
              }
            />
          </div>
        ) : null}
        {children}
      </div>

      <CommandPalette open={cmdOpen} onClose={() => setCmdOpen(false)} />

      <QuickEntryDialog
        open={quickEntryOpen}
        onClose={() => setQuickEntryOpen(false)}
        accounts={quickAccounts}
        categories={quickCategories}
        defaultMode={quickEntryMode}
        prefill={quickPrefill}
        onCreated={() => {
          clearApiCache();
          window.dispatchEvent(new CustomEvent(DATA_CHANGED_EVENT));
        }}
      />
    </div>
  );
}
