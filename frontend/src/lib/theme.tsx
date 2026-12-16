"use client";

import { createContext, useCallback, useContext, useEffect, useState } from "react";
import type { UiPreferences } from "@/lib/api/auth";

const STORAGE_KEY = "oneledger_ui_prefs";
const PRIVACY_KEY = "oneledger_privacy_hidden";

const DEFAULT_PREFS: UiPreferences = {
  theme: "linear",
  color_mode: "dark",
  pnl_color_scheme: "cn",
};

interface ThemeContextValue {
  prefs: UiPreferences;
  setPrefs: (next: UiPreferences) => void;
  privacyHidden: boolean;
  togglePrivacy: () => void;
  setPrivacyHidden: (hidden: boolean) => void;
}

const ThemeContext = createContext<ThemeContextValue>({
  prefs: DEFAULT_PREFS,
  setPrefs: () => {},
  privacyHidden: false,
  togglePrivacy: () => {},
  setPrivacyHidden: () => {},
});

function applyToDom(prefs: UiPreferences): void {
  const root = document.documentElement;
  root.setAttribute("data-theme", prefs.theme ?? "linear");
  root.setAttribute("data-pnl-scheme", prefs.pnl_color_scheme ?? "cn");
  const mode = prefs.color_mode ?? "dark";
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
          theme: parsed.theme ?? "linear",
          color_mode: parsed.color_mode ?? "dark",
          pnl_color_scheme: parsed.pnl_color_scheme ?? "cn",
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

  const setPrefs = useCallback((next: UiPreferences) => {
    setPrefsState(next);
    applyToDom(next);
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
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
      value={{ prefs, setPrefs, privacyHidden, togglePrivacy, setPrivacyHidden }}
    >
      {children}
    </ThemeContext.Provider>
  );
}

export function useThemePrefs(): ThemeContextValue {
  return useContext(ThemeContext);
}
