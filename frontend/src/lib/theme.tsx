"use client";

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
  theme: "stripe",
  color_mode: "light",
  pnl_color_scheme: "cn",
  market_refresh_mode: "auto",
};

let prefsVersion = 0;
let pendingSyncPromise: Promise<unknown> | null = null;

export function getPrefsVersion(): number {
  return prefsVersion;
}

export async function waitForPendingPrefsSync(): Promise<void> {
  if (!pendingSyncPromise) return;
  try {
    await pendingSyncPromise;
  } catch {
    // ignore sync errors so settings page still loads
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
  root.setAttribute("data-theme", prefs.theme ?? "stripe");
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
      // fallback to defaults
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
        // ignore storage errors
      }

      if (options?.persist === false || !getAccessToken()) {
        return Promise.resolve(null);
      }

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
      // ignore storage errors
    }
  }, []);

  const setPrivacyHidden = useCallback((hidden: boolean) => {
    setPrivacyState(hidden);
    try {
      localStorage.setItem(PRIVACY_KEY, hidden ? "1" : "0");
    } catch {
      // ignore storage errors
    }
  }, []);

  const togglePrivacy = useCallback(() => {
    setPrivacyState((prev) => {
      const next = !prev;
      try {
        localStorage.setItem(PRIVACY_KEY, next ? "1" : "0");
      } catch {
        // ignore storage errors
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
