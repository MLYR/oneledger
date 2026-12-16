"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useState, type ReactNode } from "react";
import {
  BarChart3,
  Briefcase,
  Eye,
  EyeOff,
  LayoutDashboard,
  Moon,
  Plus,
  ReceiptText,
  Search,
  Settings,
  Sun,
  Wallet,
} from "lucide-react";
import { CommandPalette } from "@/components/ui/command-palette";
import {
  AUTH_UNAUTHORIZED_EVENT,
  getAccessToken,
  getAuthStatus,
  refreshSession,
} from "@/lib/api/auth";
import { useThemePrefs } from "@/lib/theme";

const DESKTOP_NAV_ITEMS = [
  { href: "/", label: "今日总览", shortLabel: "总览", icon: LayoutDashboard },
  { href: "/trends", label: "每日统计", shortLabel: "趋势", icon: BarChart3 },
  { href: "/investments", label: "投资持仓", shortLabel: "持仓", icon: Briefcase },
  { href: "/accounts", label: "账户资产", shortLabel: "账户", icon: Wallet },
  { href: "/ledger", label: "消费账本", shortLabel: "账本", icon: ReceiptText },
];

const MOBILE_TAB_ITEMS = [
  { href: "/", label: "今日总览", shortLabel: "总览", icon: LayoutDashboard },
  { href: "/trends", label: "每日统计", shortLabel: "趋势", icon: BarChart3 },
  { href: "/investments", label: "投资持仓", shortLabel: "持仓", icon: Briefcase },
  { href: "/ledger", label: "消费账本", shortLabel: "账本", icon: ReceiptText },
];

const SHELL_EXCLUDED_PREFIXES = ["/login", "/setup"];

export function AppShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const { prefs, setPrefs, privacyHidden, togglePrivacy } = useThemePrefs();
  const [cmdOpen, setCmdOpen] = useState(false);
  const [authState, setAuthState] = useState<"checking" | "authenticated" | "redirecting">(
    "checking",
  );

  const isExcluded = SHELL_EXCLUDED_PREFIXES.some((p) => pathname.startsWith(p));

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
        // fallback to /login if status check fails
      }
      if (cancelled) return;
      const nextParam =
        pathname && pathname !== "/" ? `?next=${encodeURIComponent(pathname)}` : "";
      router.replace(`/login${nextParam}`);
    };

    const verifyAuth = async () => {
      if (getAccessToken()) {
        if (!cancelled) setAuthState("authenticated");
        return;
      }
      setAuthState("checking");
      try {
        const res = await refreshSession();
        if (cancelled) return;
        if (res.access_token) {
          setAuthState("authenticated");
          return;
        }
      } catch {
        // unauthenticated
      }
      await redirectToLoginOrSetup();
    };

    void verifyAuth();

    const onUnauthorized = () => {
      void redirectToLoginOrSetup();
    };
    window.addEventListener(AUTH_UNAUTHORIZED_EVENT, onUnauthorized);
    return () => {
      cancelled = true;
      window.removeEventListener(AUTH_UNAUTHORIZED_EVENT, onUnauthorized);
    };
  }, [isExcluded, pathname, router]);

  useEffect(() => {
    if (isExcluded || authState !== "authenticated") return;
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        setCmdOpen((prev) => !prev);
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [isExcluded, authState]);

  if (isExcluded) {
    return <>{children}</>;
  }

  if (authState !== "authenticated") {
    return (
      <div className="flex min-h-screen items-center justify-center bg-background text-foreground">
        <div className="flex items-center gap-2.5 text-sm text-muted-foreground">
          <span className="ol-ring-arc text-primary" aria-hidden="true" />
          <span>{authState === "redirecting" ? "正在跳转登录页..." : "正在校验登录状态..."}</span>
        </div>
      </div>
    );
  }

  const cycleTheme = () => {
    const order = ["linear", "stripe", "warm"] as const;
    const idx = order.indexOf(prefs.theme as (typeof order)[number]);
    const next = order[(idx + 1) % order.length];
    setPrefs({ ...prefs, theme: next });
  };

  const toggleColorMode = () => {
    setPrefs({ ...prefs, color_mode: prefs.color_mode === "dark" ? "light" : "dark" });
  };

  const togglePnlScheme = () => {
    setPrefs({
      ...prefs,
      pnl_color_scheme: prefs.pnl_color_scheme === "cn" ? "global" : "cn",
    });
  };

  return (
    <div className="min-h-screen bg-background text-foreground lg:pl-[220px]">
      {/* Desktop Fixed Sidebar (>= 1024px) */}
      <aside className="fixed inset-y-0 left-0 z-30 hidden w-[220px] flex-col border-r border-border bg-surface lg:flex">
        <div className="flex h-14 items-center gap-2 border-b border-border px-4">
          <span
            className="inline-flex h-7 w-7 items-center justify-center bg-primary text-xs font-bold text-primary-foreground"
            style={{ borderRadius: "calc(var(--radius) * 0.8)" }}
          >
            OL
          </span>
          <div className="min-w-0">
            <div className="truncate text-sm font-semibold tracking-tight text-foreground">
              OneLedger
            </div>
            <div className="truncate text-[10px] text-muted-foreground">Personal Wealth</div>
          </div>
        </div>

        <nav className="flex-1 space-y-1 p-3" aria-label="主导航">
          {DESKTOP_NAV_ITEMS.map((item) => {
            const Icon = item.icon;
            const active =
              item.href === "/" ? pathname === "/" : pathname.startsWith(item.href);
            return (
              <Link
                key={item.href}
                href={item.href}
                className={`flex items-center gap-2.5 px-3 py-2 text-sm font-medium transition-colors ${
                  active
                    ? "bg-primary/10 text-primary"
                    : "text-muted-foreground hover:bg-background hover:text-foreground"
                }`}
                style={{ borderRadius: "var(--radius)" }}
              >
                <Icon className="h-4 w-4 shrink-0" aria-hidden="true" />
                <span>{item.label}</span>
              </Link>
            );
          })}
        </nav>

        <div className="space-y-2 border-t border-border p-3 text-xs">
          <div className="grid grid-cols-3 gap-1">
            <button
              type="button"
              onClick={cycleTheme}
              title="切换主题风格 (linear / stripe / warm)"
              className="border border-border bg-background px-2 py-1.5 text-[11px] font-medium capitalize text-foreground hover:border-primary"
              style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
            >
              {prefs.theme}
            </button>
            <button
              type="button"
              onClick={toggleColorMode}
              aria-label="切换亮暗模式"
              className="flex items-center justify-center border border-border bg-background py-1.5 text-foreground hover:border-primary"
              style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
            >
              {prefs.color_mode === "dark" ? (
                <Sun className="h-3.5 w-3.5" aria-hidden="true" />
              ) : (
                <Moon className="h-3.5 w-3.5" aria-hidden="true" />
              )}
            </button>
            <button
              type="button"
              onClick={togglePnlScheme}
              title="切换涨跌色 (CN红涨绿跌 / Global绿涨红跌)"
              className="border border-border bg-background px-1.5 py-1.5 text-[11px] font-medium text-foreground hover:border-primary"
              style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
            >
              {prefs.pnl_color_scheme === "cn" ? "红涨" : "绿涨"}
            </button>
          </div>

          <Link
            href="/settings"
            className={`flex items-center gap-2 px-3 py-2 text-xs font-medium transition-colors ${
              pathname.startsWith("/settings")
                ? "bg-primary/10 text-primary"
                : "text-muted-foreground hover:bg-background hover:text-foreground"
            }`}
            style={{ borderRadius: "var(--radius)" }}
          >
            <Settings className="h-4 w-4" aria-hidden="true" />
            <span>系统设置</span>
          </Link>
        </div>
      </aside>

      {/* Top Utility Header */}
      <div className="sticky top-0 z-20 flex h-14 items-center justify-between gap-2 border-b border-border bg-surface/90 px-3 backdrop-blur sm:px-6">
        <div className="flex items-center gap-2">
          <Link href="/" className="text-sm font-semibold text-foreground lg:hidden">
            OneLedger
          </Link>
          <button
            type="button"
            onClick={() => setCmdOpen(true)}
            className="inline-flex items-center gap-2 border border-border bg-background px-2.5 py-1.5 text-xs text-muted-foreground hover:border-primary hover:text-foreground"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Search className="h-3.5 w-3.5" aria-hidden="true" />
            <span className="hidden sm:inline">搜索页面或标的...</span>
            <kbd className="hidden border border-border px-1 text-[10px] sm:inline">⌘K</kbd>
          </button>
          <Link
            href="/accounts"
            aria-label="前往账户资产管理"
            className={`inline-flex items-center gap-1 border px-2 py-1.5 text-xs font-medium lg:hidden ${
              pathname.startsWith("/accounts")
                ? "border-primary bg-primary/10 text-primary"
                : "border-border bg-background text-foreground hover:border-primary"
            }`}
            style={{ borderRadius: "var(--radius)" }}
          >
            <Wallet className="h-3.5 w-3.5" aria-hidden="true" />
            <span>账户</span>
          </Link>
        </div>

        <div className="flex items-center gap-2">
          <span
            className="hidden items-center gap-1.5 border border-border bg-background px-2.5 py-1 text-[11px] text-muted-foreground sm:inline-flex"
            style={{ borderRadius: "var(--radius)" }}
            title="实时行情聚合与自动刷新就绪"
          >
            <span className="ol-pulse-beacon text-primary" aria-hidden="true" />
            <span>行情在线</span>
          </span>

          <button
            type="button"
            onClick={togglePrivacy}
            aria-label={privacyHidden ? "关闭隐私隐藏模式" : "开启隐私隐藏模式"}
            className={`inline-flex items-center gap-1 border px-2.5 py-1.5 text-xs font-medium ${
              privacyHidden
                ? "border-primary bg-primary/10 text-primary"
                : "border-border bg-background text-foreground hover:border-primary"
            }`}
            style={{ borderRadius: "var(--radius)" }}
          >
            {privacyHidden ? (
              <EyeOff className="h-3.5 w-3.5" aria-hidden="true" />
            ) : (
              <Eye className="h-3.5 w-3.5" aria-hidden="true" />
            )}
            <span className="hidden sm:inline">{privacyHidden ? "隐私开" : "隐私"}</span>
          </button>

          <button
            type="button"
            onClick={() => router.push("/ledger")}
            className="hidden items-center gap-1 bg-primary px-3 py-1.5 text-xs font-medium text-primary-foreground hover:opacity-90 sm:inline-flex"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Plus className="h-3.5 w-3.5" aria-hidden="true" />
            <span>记一笔</span>
          </button>
        </div>
      </div>

      {/* Main Content Area (extra bottom padding on mobile for 4-Tab bar) */}
      <div className="pb-20 lg:pb-6">{children}</div>

      {/* Mobile Bottom 4-Tab Navigation + Center Floating "+" Button (< 1024px) */}
      <nav
        aria-label="移动端底部导航"
        className="fixed inset-x-0 bottom-0 z-30 grid h-16 grid-cols-5 items-center border-t border-border bg-surface/95 px-1 backdrop-blur lg:hidden"
      >
        {MOBILE_TAB_ITEMS.slice(0, 2).map((item) => {
          const Icon = item.icon;
          const active =
            item.href === "/" ? pathname === "/" : pathname.startsWith(item.href);
          return (
            <Link
              key={item.href}
              href={item.href}
              className={`flex flex-col items-center justify-center gap-0.5 py-1 text-[10px] font-medium ${
                active ? "text-primary" : "text-muted-foreground"
              }`}
            >
              <Icon className="h-4 w-4" aria-hidden="true" />
              <span>{item.shortLabel}</span>
            </Link>
          );
        })}

        <div className="flex justify-center">
          <button
            type="button"
            onClick={() => router.push("/ledger")}
            aria-label="极速记一笔"
            className="-mt-5 inline-flex h-12 w-12 items-center justify-center rounded-full bg-primary text-primary-foreground shadow-md transition-transform active:scale-95"
          >
            <Plus className="h-5 w-5" aria-hidden="true" />
          </button>
        </div>

        {MOBILE_TAB_ITEMS.slice(2, 4).map((item) => {
          const Icon = item.icon;
          const active = pathname.startsWith(item.href);
          return (
            <Link
              key={item.href}
              href={item.href}
              className={`flex flex-col items-center justify-center gap-0.5 py-1 text-[10px] font-medium ${
                active ? "text-primary" : "text-muted-foreground"
              }`}
            >
              <Icon className="h-4 w-4" aria-hidden="true" />
              <span>{item.shortLabel}</span>
            </Link>
          );
        })}
      </nav>

      <CommandPalette open={cmdOpen} onClose={() => setCmdOpen(false)} />
    </div>
  );
}
