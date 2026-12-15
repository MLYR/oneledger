"use client";

import { useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { ApiError } from "@/lib/api/client";
import {
  getSettings,
  logout,
  updateSettings,
  type SettingsResponse,
  type UiPreferences,
} from "@/lib/api/auth";
import { useThemePrefs } from "@/lib/theme";
import { SecuritySection } from "@/components/settings/security-section";

const THEMES: Array<{ id: UiPreferences["theme"]; label: string; desc: string }> = [
  { id: "linear", label: "Linear 精密控制台", desc: "冷静高信噪比、紧凑圆角" },
  { id: "stripe", label: "Stripe 金融科技", desc: "层次细腻、清爽现代感" },
  { id: "warm", label: "Warm 温润账本", desc: "奶油暖调、舒缓手账感" },
];

export default function SettingsPage() {
  const router = useRouter();
  const { prefs, setPrefs } = useThemePrefs();
  const [data, setData] = useState<SettingsResponse | null>(null);
  const [baseCurrency, setBaseCurrency] = useState("CNY");
  const [timezone, setTimezone] = useState("Asia/Shanghai");
  const [aiBaseUrl, setAiBaseUrl] = useState("");
  const [aiApiKey, setAiApiKey] = useState("");
  const [aiTextModel, setAiTextModel] = useState("");
  const [aiVisionModel, setAiVisionModel] = useState("");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadSettings = useCallback(async () => {
    setError(null);
    try {
      const res = await getSettings();
      setData(res);
      setBaseCurrency(res.base_currency);
      setTimezone(res.timezone);
      setAiBaseUrl(res.ai_config.base_url);
      setAiTextModel(res.ai_config.text_model);
      setAiVisionModel(res.ai_config.vision_model);
      setPrefs(res.ui_preferences);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        router.replace("/login");
        return;
      }
      setError(err instanceof ApiError ? err.message : "加载设置失败");
    } finally {
      setLoading(false);
    }
  }, [router, setPrefs]);

  useEffect(() => {
    void loadSettings();
  }, [loadSettings]);

  async function handleSaveGeneralAndAi(e: React.FormEvent) {
    e.preventDefault();
    setSaving(true);
    setNotice(null);
    setError(null);
    try {
      const updated = await updateSettings({
        base_currency: baseCurrency,
        timezone,
        ui_preferences: prefs,
        ai_config: {
          base_url: aiBaseUrl,
          api_key: aiApiKey.trim() ? aiApiKey.trim() : undefined,
          text_model: aiTextModel,
          vision_model: aiVisionModel,
          clear_api_key: false,
        },
      });
      setData(updated);
      setAiApiKey("");
      setNotice("设置已保存");
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "保存失败");
    } finally {
      setSaving(false);
    }
  }

  async function handleThemeChange(next: UiPreferences) {
    setPrefs(next);
    try {
      const updated = await updateSettings({ ui_preferences: next });
      setData(updated);
    } catch {
      // local preview already updated
    }
  }

  async function handleLogout() {
    await logout();
    router.replace("/login");
  }

  if (loading) {
    return (
      <main className="mx-auto max-w-3xl px-4 py-10 text-sm text-muted-foreground">
        正在加载系统设置...
      </main>
    );
  }

  return (
    <main className="mx-auto max-w-3xl space-y-6 px-4 py-8 sm:py-10">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-xl font-semibold text-foreground">系统设置</h1>
          <p className="mt-1 text-xs text-muted-foreground">{data?.email}</p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <Link
            href="/ledger"
            className="bg-primary px-3 py-1.5 text-xs font-medium text-primary-foreground hover:opacity-90"
            style={{ borderRadius: "var(--radius)" }}
          >
            进入消费账本
          </Link>
          <Link
            href="/"
            className="border border-border bg-surface px-3 py-1.5 text-xs text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            首页
          </Link>
          <button
            type="button"
            onClick={handleLogout}
            className="border border-border bg-surface px-3 py-1.5 text-xs text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            退出登录
          </button>
        </div>
      </header>

      <section
        className="border border-border bg-surface p-5 sm:p-6"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <h2 className="text-base font-semibold text-foreground">外观与三主题切换</h2>
        <div className="mt-4 grid gap-3 sm:grid-cols-3">
          {THEMES.map((item) => {
            const active = prefs.theme === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => void handleThemeChange({ ...prefs, theme: item.id })}
                className="border p-3 text-left transition-colors"
                style={{
                  borderRadius: "var(--radius)",
                  borderColor: active ? "var(--primary)" : "var(--border)",
                }}
              >
                <p className="text-sm font-medium text-foreground">{item.label}</p>
                <p className="mt-1 text-xs text-muted-foreground">{item.desc}</p>
              </button>
            );
          })}
        </div>

        <div className="mt-4 grid gap-3 sm:grid-cols-2">
          <div className="space-y-1.5 text-sm">
            <span className="text-xs text-muted-foreground">明暗模式</span>
            <div className="flex gap-2">
              {(["dark", "light", "system"] as const).map((mode) => (
                <button
                  key={mode}
                  type="button"
                  onClick={() => void handleThemeChange({ ...prefs, color_mode: mode })}
                  className="flex-1 border px-3 py-1.5 text-xs text-foreground"
                  style={{
                    borderRadius: "var(--radius)",
                    borderColor: prefs.color_mode === mode ? "var(--primary)" : "var(--border)",
                  }}
                >
                  {mode === "dark" ? "暗色" : mode === "light" ? "亮色" : "跟随系统"}
                </button>
              ))}
            </div>
          </div>

          <div className="space-y-1.5 text-sm">
            <span className="text-xs text-muted-foreground">涨跌配色习惯</span>
            <div className="flex gap-2">
              {(["cn", "global"] as const).map((scheme) => (
                <button
                  key={scheme}
                  type="button"
                  onClick={() => void handleThemeChange({ ...prefs, pnl_color_scheme: scheme })}
                  className="flex-1 border px-3 py-1.5 text-xs text-foreground"
                  style={{
                    borderRadius: "var(--radius)",
                    borderColor:
                      prefs.pnl_color_scheme === scheme ? "var(--primary)" : "var(--border)",
                  }}
                >
                  {scheme === "cn" ? "红涨绿跌" : "绿涨红跌"}
                </button>
              ))}
            </div>
          </div>
        </div>
      </section>

      <form
        onSubmit={handleSaveGeneralAndAi}
        className="space-y-4 border border-border bg-surface p-5 sm:p-6"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <h2 className="text-base font-semibold text-foreground">账本基准与 AI 记账配置</h2>

        <div className="grid gap-3 sm:grid-cols-2">
          <label className="block space-y-1 text-sm">
            <span className="text-xs text-muted-foreground">默认主币种</span>
            <select
              value={baseCurrency}
              onChange={(e) => setBaseCurrency(e.target.value)}
              className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              <option value="CNY">CNY</option>
              <option value="USD">USD</option>
              <option value="HKD">HKD</option>
              <option value="JPY">JPY</option>
            </select>
          </label>

          <label className="block space-y-1 text-sm">
            <span className="text-xs text-muted-foreground">日切主时区</span>
            <select
              value={timezone}
              onChange={(e) => setTimezone(e.target.value)}
              className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              <option value="Asia/Shanghai">Asia/Shanghai (UTC+8)</option>
              <option value="Asia/Tokyo">Asia/Tokyo (UTC+9)</option>
              <option value="America/New_York">America/New_York</option>
              <option value="UTC">UTC</option>
            </select>
          </label>
        </div>

        <label className="block space-y-1 text-sm">
          <span className="text-xs text-muted-foreground">OpenAI 兼容 API Base URL</span>
          <input
            type="url"
            name="ai_base_url"
            autoComplete="off"
            value={aiBaseUrl}
            onChange={(e) => setAiBaseUrl(e.target.value)}
            placeholder="https://api.deepseek.com/v1"
            className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          />
        </label>

        <label className="block space-y-1 text-sm">
          <span className="text-xs text-muted-foreground">
            API Key（当前：{data?.ai_config.has_api_key ? data.ai_config.api_key_masked : "未设置"}）
          </span>
          <input
            type="password"
            name="ai_api_key"
            autoComplete="new-password"
            value={aiApiKey}
            onChange={(e) => setAiApiKey(e.target.value)}
            placeholder="留空则保持原密钥不变"
            className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          />
        </label>

        <div className="grid gap-3 sm:grid-cols-2">
          <label className="block space-y-1 text-sm">
            <span className="text-xs text-muted-foreground">文本解析模型</span>
            <input
              type="text"
              value={aiTextModel}
              onChange={(e) => setAiTextModel(e.target.value)}
              placeholder="deepseek-chat"
              className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            />
          </label>

          <label className="block space-y-1 text-sm">
            <span className="text-xs text-muted-foreground">截图识别视觉模型</span>
            <input
              type="text"
              value={aiVisionModel}
              onChange={(e) => setAiVisionModel(e.target.value)}
              placeholder="gpt-4o-mini / gemini-2.5-flash"
              className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            />
          </label>
        </div>

        {notice && (
          <p className="text-sm" style={{ color: "var(--pnl-up)" }}>
            {notice}
          </p>
        )}
        {error && (
          <p className="text-sm" style={{ color: "var(--pnl-down)" }}>
            {error}
          </p>
        )}

        <button
          type="submit"
          disabled={saving}
          className="bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
          style={{ borderRadius: "var(--radius)" }}
        >
          {saving ? "保存中..." : "保存配置"}
        </button>
      </form>

      {data && (
        <SecuritySection
          totpEnabled={data.totp_enabled}
          totpIdleTimeoutMinutes={data.totp_idle_timeout_minutes ?? 30}
          hasShortcutToken={data.has_shortcut_token}
          onUpdateTotpIdleTimeout={async (minutes) => {
            const updated = await updateSettings({ totp_idle_timeout_minutes: minutes });
            setData(updated);
          }}
          onRefresh={loadSettings}
        />
      )}
    </main>
  );
}
