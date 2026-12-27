"use client";
// 全局主题与隐私遮罩上下文：收敛为单一液态玻璃主题并串行同步偏好到后端。

import { createContext, useCallback, useContext, useEffect, useState } from "react";
import {
  getAccessToken,
  updateSettings,
  type SettingsResponse,
  type UiPreferences,
} from "@/lib/api/auth";

const STORAGE_KEY = "oneledger_ui_prefs";
const PRIVACY_KEY = "oneledger_privacy_hidden";

const DEFAULT_PREFS: UiPreferences = {
  theme: "linear",
  color_mode: "light",
  pnl_color_scheme: "cn",
  market_refresh_mode: "auto",
};

// 单调递增版本号，防止旧的 GET /settings 响应覆盖用户刚切换的本地偏好
let prefsVersion = 0;
// 串行化 PATCH 链，避免连续点击深浅色/涨跌色时乱序返回导致回滚
let pendingSyncPromise: Promise<unknown> | null = null;

export function getPrefsVersion(): number {
  return prefsVersion;
}

export async function waitForPendingPrefsSync(): Promise<void> {
  if (!pendingSyncPromise) return;
  try {
    await pendingSyncPromise;
  } catch {
    // 忽略同步失败，确保设置页仍可正常加载
  }
}

interface ThemeContextValue {
  prefs: UiPreferences;
  setPrefs: (
    next: UiPreferences,
    options?: { persist?: boolean },
  ) => Promise<SettingsResponse | null>;
  hydratePrefs: (serverPrefs: UiPreferences, expectedVersion?: number) => void;
  privacyHidden: boolean;
  togglePrivacy: () => void;
  setPrivacyHidden: (hidden: boolean) => void;
}

const ThemeContext = createContext<ThemeContextValue>({
  prefs: DEFAULT_PREFS,
  setPrefs: async () => null,
  hydratePrefs: () => {},
  privacyHidden: false,
  togglePrivacy: () => {},
  setPrivacyHidden: () => {},
});

function applyToDom(prefs: UiPreferences): void {
  const root = document.documentElement;
  // 统一液态玻璃主题在 DOM 层固定写入 data-theme="linear"，以兼容既有 CSS 选择器与后端偏好字段
  root.setAttribute("data-theme", "linear");
  root.setAttribute("data-pnl-scheme", prefs.pnl_color_scheme ?? "cn");
  const mode = prefs.color_mode ?? "light";
  const prefersDark = window.matchMedia("(prefers-color-scheme: dark)").matches;
  const isDark = mode === "dark" || (mode === "system" && prefersDark);
  root.classList.toggle("dark", isDark);
}

export function ThemeProvider({ children }: { children: React.ReactNode }) {
  const [prefs, setPrefsState] = useState<UiPreferences>(DEFAULT_PREFS);
  const [privacyHidden, setPrivacyState] = useState(false);

  useEffect(() => {
    try {
      const savedPrivacy = localStorage.getItem(PRIVACY_KEY);
      if (savedPrivacy === "1") {
        setPrivacyState(true);
      }
      const raw = localStorage.getItem(STORAGE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw) as Partial<UiPreferences>;
        const merged: UiPreferences = {
          theme: parsed.theme ?? "stripe",
          color_mode: parsed.color_mode ?? "light",
          pnl_color_scheme: parsed.pnl_color_scheme ?? "cn",
          market_refresh_mode: parsed.market_refresh_mode ?? "auto",
        };
        setPrefsState(merged);
        applyToDom(merged);
        return;
      }
    } catch {
      // localStorage 读取失败时回退默认主题偏好
    }
    applyToDom(DEFAULT_PREFS);
  }, []);

  const setPrefs = useCallback(
    (next: UiPreferences, options?: { persist?: boolean }): Promise<SettingsResponse | null> => {
      prefsVersion += 1;
      setPrefsState(next);
      applyToDom(next);
      try {
        localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
      } catch {
        // 忽略无痕模式或配额受限导致的 localStorage 写入失败
      }

      if (options?.persist === false || !getAccessToken()) {
        return Promise.resolve(null);
      }

      // 将本次 PATCH 挂载到上一条请求之后串行执行，避免并发回滚
      const prevChain = pendingSyncPromise ?? Promise.resolve();
      const task = prevChain
        .catch(() => undefined)
        .then(() => updateSettings({ ui_preferences: next }))
        .catch(() => null);

      pendingSyncPromise = task.finally(() => {
        if (pendingSyncPromise === task) {
          pendingSyncPromise = null;
        }
      });

      return task;
    },
    [],
  );

  const hydratePrefs = useCallback((serverPrefs: UiPreferences, expectedVersion?: number) => {
    // 若拉取期间用户已主动切换过偏好，丢弃过期服务端快照防止回弹
    if (expectedVersion !== undefined && expectedVersion !== prefsVersion) {
      return;
    }
    const normalized: UiPreferences = {
      theme: serverPrefs.theme ?? "stripe",
      color_mode: serverPrefs.color_mode ?? "light",
      pnl_color_scheme: serverPrefs.pnl_color_scheme ?? "cn",
      market_refresh_mode: serverPrefs.market_refresh_mode ?? "auto",
    };
    setPrefsState(normalized);
    applyToDom(normalized);
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(normalized));
    } catch {
      // 忽略 localStorage 写入异常
    }
  }, []);

  const setPrivacyHidden = useCallback((hidden: boolean) => {
    setPrivacyState(hidden);
    try {
      localStorage.setItem(PRIVACY_KEY, hidden ? "1" : "0");
    } catch {
      // 忽略 localStorage 写入异常
    }
  }, []);

  const togglePrivacy = useCallback(() => {
    setPrivacyState((prev) => {
      const next = !prev;
      try {
        localStorage.setItem(PRIVACY_KEY, next ? "1" : "0");
      } catch {
        // 忽略 localStorage 写入异常
      }
      return next;
    });
  }, []);

  return (
    <ThemeContext.Provider
      value={{ prefs, setPrefs, hydratePrefs, privacyHidden, togglePrivacy, setPrivacyHidden }}
    >
      {children}
    </ThemeContext.Provider>
  );
}

export function useThemePrefs(): ThemeContextValue {
  return useContext(ThemeContext);
}
