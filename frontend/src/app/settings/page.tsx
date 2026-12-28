"use client";
// 系统设置页：管理外观与涨跌色、行情刷新模式、账本基准与 AI 配置、交易所连接、2FA 及分类树。

import { useCallback, useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { useGsapStagger } from "@/lib/motion";
import { LogOut } from "lucide-react";
import { CategoryManagerSection } from "@/components/settings/category-manager-section";
import { ExchangeSyncSection } from "@/components/settings/exchange-sync-section";
import { MarketRefreshModeControl } from "@/components/settings/market-refresh-section";
import { SecuritySection } from "@/components/settings/security-section";
import { SystemLogsSection } from "@/components/settings/system-logs-section";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { UiSelect } from "@/components/ui/ui-select";
import {
  type SettingsResponse,
  type UiPreferences,
  getSettings,
  logout,
  updateSettings,
} from "@/lib/api/auth";
import { ApiError, formatApiError } from "@/lib/api/client";
import {
  getPrefsVersion,
  useThemePrefs,
  waitForPendingPrefsSync,
} from "@/lib/theme";



export default function SettingsPage() {
  const router = useRouter();
  const { prefs, setPrefs, hydratePrefs } = useThemePrefs();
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
  const mainRef = useRef<HTMLElement | null>(null);

  useGsapStagger(mainRef, "[data-settings-card]", [!loading], {
    y: 14,
    duration: 0.42,
    stagger: 0.055,
  });

  const loadSettings = useCallback(async () => {
    setError(null);
    try {
      // 先等待进行中的偏好 PATCH 落库，再携带版本号拉取服务端设置，防止覆盖本地刚切换的偏好
      await waitForPendingPrefsSync();
      const versionBeforeFetch = getPrefsVersion();
      const res = await getSettings();
      setData(res);
      setBaseCurrency(res.base_currency);
      setTimezone(res.timezone);
      setAiBaseUrl(res.ai_config.base_url);
      setAiTextModel(res.ai_config.text_model);
      setAiVisionModel(res.ai_config.vision_model);
      hydratePrefs(res.ui_preferences, versionBeforeFetch);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        router.replace("/login");
        return;
      }
      setError(formatApiError(err, "加载设置失败"));
    } finally {
      setLoading(false);
    }
  }, [router, hydratePrefs]);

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
      setError(formatApiError(err, "保存失败"));
    } finally {
      setSaving(false);
    }
  }

  async function handleThemeChange(next: UiPreferences) {
    const updated = await setPrefs(next);
    if (updated) {
      setData(updated);
    }
  }

  async function handleLogout() {
    await logout();
    router.replace("/login");
  }

  if (loading) {
    return (
      <main className="mx-auto max-w-[1220px] px-4 py-10 text-sm text-muted-foreground sm:px-6">
        正在加载系统设置...
      </main>
    );
  }

  return (
    <main ref={mainRef} className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <PageBanner
        title="系统设置"
        description={`当前账号：${data?.email ?? "--"}`}
        actions={
          <button
            type="button"
            onClick={handleLogout}
            className="ol-tool-btn text-danger hover:border-danger-border hover:bg-danger-soft"
          >
            <LogOut className="h-3.5 w-3.5" aria-hidden="true" />
            <span>退出登录</span>
          </button>
        }
      />

      <nav aria-label="设置分区快速跳转" className="sticky top-[58px] z-20 flex flex-wrap items-center gap-2 rounded-[var(--radius)] border border-border bg-surface/92 px-3 py-2 backdrop-blur-md">
        {[
          { href: "#sec-appearance", label: "外观与显示" },
          { href: "#sec-general", label: "账本与 AI 配置" },
          { href: "#sec-exchanges", label: "交易所同步" },
          { href: "#sec-security", label: "安全与快捷指令" },
          { href: "#sec-categories", label: "记账分类管理" },
          { href: "#sec-logs", label: "系统日志与诊断" },
        ].map((item) => (
          <a key={item.href} href={item.href} className="rounded-[var(--radius-sm)] px-2.5 py-1 text-xs font-medium text-secondary-foreground transition-colors hover:bg-accent-soft hover:text-accent-ink">
            {item.label}
          </a>
        ))}
      </nav>

      <section id="sec-appearance" data-settings-card className="ol-surface-card scroll-mt-28 p-5 sm:p-6">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 className="text-[15.5px] font-bold text-foreground">外观与显示</h2>
          <span className="ol-badge ol-badge-accent">Liquid Glass · Happy Hues #1</span>
        </div>

        <div className="mt-4 grid gap-4 sm:grid-cols-2">
          <div className="space-y-1.5 text-sm">
            <span className="text-xs font-medium text-muted-foreground">明暗模式</span>
            <div className="flex gap-2">
              {(["light", "dark", "system"] as const).map((mode) => {
                const active = prefs.color_mode === mode;
                return (
                  <button
                    key={mode}
                    type="button"
                    aria-pressed={active}
                    onClick={() => void handleThemeChange({ ...prefs, color_mode: mode })}
                    className={`flex-1 rounded-[var(--radius-sm)] border px-3 py-2 text-xs font-medium transition-colors ${
                      active
                        ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                        : "border-border bg-surface-subtle text-foreground hover:border-accent-border"
                    }`}
                  >
                    {mode === "dark" ? "暗色" : mode === "light" ? "亮色" : "跟随系统"}
                  </button>
                );
              })}
            </div>
          </div>

          <div className="space-y-1.5 text-sm">
            <span className="text-xs font-medium text-muted-foreground">涨跌配色习惯（仅影响投资盈亏）</span>
            <div className="flex gap-2">
              {(["cn", "global"] as const).map((scheme) => {
                const active = prefs.pnl_color_scheme === scheme;
                return (
                  <button
                    key={scheme}
                    type="button"
                    aria-pressed={active}
                    onClick={() => void handleThemeChange({ ...prefs, pnl_color_scheme: scheme })}
                    className={`flex-1 rounded-[var(--radius-sm)] border px-3 py-2 text-xs font-medium transition-colors ${
                      active
                        ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                        : "border-border bg-surface-subtle text-foreground hover:border-accent-border"
                    }`}
                  >
                    {scheme === "cn" ? "红涨绿跌 (CN)" : "绿涨红跌 (Global)"}
                  </button>
                );
              })}
            </div>
          </div>
        </div>

        <MarketRefreshModeControl
          mode={prefs.market_refresh_mode}
          onChange={(mode) => void handleThemeChange({ ...prefs, market_refresh_mode: mode })}
        />
      </section>

      <form
        id="sec-general"
        data-settings-card
        onSubmit={handleSaveGeneralAndAi}
        className="ol-surface-card scroll-mt-28 space-y-4 p-5 sm:p-6"
      >
        <h2 className="text-[15.5px] font-bold text-foreground">账本基准与 AI 记账配置</h2>

        <div className="grid gap-3 sm:grid-cols-2">
          <div className="space-y-1 text-sm">
            <span className="block text-xs font-medium text-muted-foreground">默认主币种</span>
            <UiSelect
              ariaLabel="默认主币种"
              value={baseCurrency}
              onValueChange={setBaseCurrency}
              options={[
                { value: "CNY", label: "CNY" },
                { value: "USD", label: "USD" },
                { value: "HKD", label: "HKD" },
                { value: "JPY", label: "JPY" },
              ]}
            />
          </div>

          <div className="space-y-1 text-sm">
            <span className="block text-xs font-medium text-muted-foreground">日切主时区</span>
            <UiSelect
              ariaLabel="日切主时区"
              value={timezone}
              onValueChange={setTimezone}
              options={[
                { value: "Asia/Shanghai", label: "Asia/Shanghai (UTC+8)" },
                { value: "Asia/Tokyo", label: "Asia/Tokyo (UTC+9)" },
                { value: "America/New_York", label: "America/New_York" },
                { value: "UTC", label: "UTC" },
              ]}
            />
          </div>
        </div>

        <label className="block space-y-1 text-sm">
          <span className="text-xs font-medium text-muted-foreground">OpenAI 兼容 API Base URL</span>
          <input
            type="url"
            name="ai_base_url"
            autoComplete="off"
            value={aiBaseUrl}
            onChange={(e) => setAiBaseUrl(e.target.value)}
            placeholder="https://api.deepseek.com/v1"
            className="ol-input w-full px-3 py-2 text-sm"
          />
        </label>

        <label className="block space-y-1 text-sm">
          <span className="text-xs font-medium text-muted-foreground">
            API Key（当前：{data?.ai_config.has_api_key ? data.ai_config.api_key_masked : "未设置"}）
          </span>
          <input
            type="password"
            name="ai_api_key"
            autoComplete="new-password"
            value={aiApiKey}
            onChange={(e) => setAiApiKey(e.target.value)}
            placeholder="留空则保持原密钥不变"
            className="ol-input w-full px-3 py-2 text-sm"
          />
        </label>

        <div className="grid gap-3 sm:grid-cols-2">
          <label className="block space-y-1 text-sm">
            <span className="text-xs font-medium text-muted-foreground">文本解析模型</span>
            <input
              type="text"
              value={aiTextModel}
              onChange={(e) => setAiTextModel(e.target.value)}
              placeholder="deepseek-chat"
              className="ol-input w-full px-3 py-2 text-sm"
            />
          </label>

          <label className="block space-y-1 text-sm">
            <span className="text-xs font-medium text-muted-foreground">截图识别视觉模型</span>
            <input
              type="text"
              value={aiVisionModel}
              onChange={(e) => setAiVisionModel(e.target.value)}
              placeholder="gpt-4o-mini / gemini-2.5-flash"
              className="ol-input w-full px-3 py-2 text-sm"
            />
          </label>
        </div>

        <NoticeBanner
          message={notice}
          variant="success"
          autoHideMs={4000}
          onDismiss={() => setNotice(null)}
        />
        <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

        <button
          type="submit"
          disabled={saving}
          className="ol-tool-btn-primary h-9 px-4"
        >
          {saving ? "保存中..." : "保存配置"}
        </button>
      </form>

      <div data-settings-card>
        <ExchangeSyncSection />
      </div>

      {data && (
        <div id="sec-security" data-settings-card className="scroll-mt-28">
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
        </div>
      )}

      <div id="sec-categories" data-settings-card className="scroll-mt-28">
        <CategoryManagerSection />
      </div>

      <div id="sec-logs" data-settings-card className="scroll-mt-28">
        <SystemLogsSection />
      </div>
    </main>
  );
}
