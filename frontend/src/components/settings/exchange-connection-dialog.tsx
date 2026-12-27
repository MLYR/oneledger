"use client";
// 币安只读 API 连接新增/编辑弹窗：支持凭证连通性与权限检测、代理覆盖及同步范围配置。

import { useEffect, useState } from "react";
import { AlertTriangle, CheckCircle2, ChevronDown, ChevronUp, Loader2, ShieldAlert } from "lucide-react";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { UiSelect } from "@/components/ui/ui-select";
import { ApiError, isNetworkError } from "@/lib/api/client";
import {
  type ExchangeAccountMode,
  type ExchangeConnectionOut,
  type ExchangeTestResponse,
  createExchangeConnection,
  testExchangeConnection,
  testExchangeCredentials,
  updateExchangeConnection,
} from "@/lib/api/exchanges";
import type { AccountOut } from "@/lib/api/ledger";

// 占位哨兵值：新建连接时若未指定已有账户，则由后端自动创建对应 USDT 交易所资金户
const AUTO_ACCOUNT_SENTINEL = "__AUTO_CREATE__";

interface ExchangeConnectionDialogProps {
  open: boolean;
  editing: ExchangeConnectionOut | null;
  accounts: AccountOut[];
  onClose: () => void;
  onSaved: (conn: ExchangeConnectionOut, synced: boolean) => void;
}

export function ExchangeConnectionDialog({
  open,
  editing,
  accounts,
  onClose,
  onSaved,
}: ExchangeConnectionDialogProps) {
  const [label, setLabel] = useState("币安主账户");
  const [accountMode, setAccountMode] = useState<ExchangeAccountMode>("portfolio_margin");
  const [apiKey, setApiKey] = useState("");
  const [apiSecret, setApiSecret] = useState("");
  const [spotAccountId, setSpotAccountId] = useState<string>(AUTO_ACCOUNT_SENTINEL);
  const [proxyUrl, setProxyUrl] = useState("");
  const [dustThreshold, setDustThreshold] = useState("1.00");
  const [syncSpot, setSyncSpot] = useState(true);
  const [syncEarn, setSyncEarn] = useState(true);
  const [syncFunding, setSyncFunding] = useState(true);
  const [syncUm, setSyncUm] = useState(true);
  const [syncCm, setSyncCm] = useState(true);
  const [autoSync, setAutoSync] = useState(true);
  const [showGuide, setShowGuide] = useState(false);

  const [testing, setTesting] = useState(false);
  const [saving, setSaving] = useState(false);
  const [testResult, setTestResult] = useState<ExchangeTestResponse | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (!open) return;
    setError(null);
    setTestResult(null);
    if (editing) {
      setLabel(editing.label);
      setAccountMode(editing.account_mode);
      setApiKey("");
      setApiSecret("");
      setSpotAccountId(editing.spot_account_id);
      setProxyUrl(editing.proxy_url ?? "");
      setDustThreshold(editing.dust_threshold_usd);
      setSyncSpot(editing.sync_spot);
      setSyncEarn(editing.sync_earn);
      setSyncFunding(editing.sync_funding);
      setSyncUm(editing.sync_futures_um);
      setSyncCm(editing.sync_futures_cm);
      setAutoSync(editing.auto_sync_enabled);
      setShowGuide(false);
    } else {
      setLabel("币安主账户");
      setAccountMode("portfolio_margin");
      setApiKey("");
      setApiSecret("");
      setSpotAccountId(AUTO_ACCOUNT_SENTINEL);
      setProxyUrl("");
      setDustThreshold("1.00");
      setSyncSpot(true);
      setSyncEarn(true);
      setSyncFunding(true);
      setSyncUm(true);
      setSyncCm(true);
      setAutoSync(true);
      setShowGuide(true);
    }
  }, [open, editing]);

  const exchangeAccounts = accounts.filter((a) => !a.is_archived);
  const accountOptions = [
    ...(!editing ? [{ value: AUTO_ACCOUNT_SENTINEL, label: "自动创建币安资金户 (USDT)" }] : []),
    ...exchangeAccounts.map((a) => ({
      value: a.id,
      label: `${a.name} (${a.currency}${a.account_type === "exchange_cash" ? " · 交易所" : ""})`,
    })),
  ];

  async function handleTest() {
    setError(null);
    setTestResult(null);
    setTesting(true);
    try {
      if (editing && !apiKey.trim() && !apiSecret.trim()) {
        setTestResult(await testExchangeConnection(editing.id));
      } else {
        if (!apiKey.trim() || !apiSecret.trim()) {
          setError("请填写完整的 API Key 和 API Secret 后再测试。");
          return;
        }
        setTestResult(
          await testExchangeCredentials({
            account_mode: accountMode,
            api_key: apiKey.trim(),
            api_secret: apiSecret.trim(),
            proxy_url: proxyUrl.trim() || undefined,
          }),
        );
      }
    } catch (err) {
      setError(err instanceof ApiError || isNetworkError(err) ? err.message : "测试连通性失败");
    } finally {
      setTesting(false);
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    if (!label.trim()) {
      setError("请填写连接名称。");
      return;
    }
    if (!editing && (!apiKey.trim() || !apiSecret.trim())) {
      setError("新建连接必须填写 API Key 和 API Secret。");
      return;
    }
    setSaving(true);
    try {
      if (editing) {
        const updated = await updateExchangeConnection(editing.id, {
          label: label.trim(),
          account_mode: accountMode,
          api_key: apiKey.trim() || undefined,
          api_secret: apiSecret.trim() || undefined,
          spot_account_id:
            spotAccountId !== AUTO_ACCOUNT_SENTINEL ? spotAccountId : undefined,
          proxy_url: proxyUrl.trim(),
          dust_threshold_usd: dustThreshold.trim() || "1.00",
          sync_spot: syncSpot,
          sync_earn: syncEarn,
          sync_funding: syncFunding,
          sync_futures_um: syncUm,
          sync_futures_cm: syncCm,
          auto_sync_enabled: autoSync,
        });
        onSaved(updated, false);
      } else {
        const created = await createExchangeConnection({
          exchange: "binance",
          label: label.trim(),
          account_mode: accountMode,
          api_key: apiKey.trim(),
          api_secret: apiSecret.trim(),
          spot_account_id:
            spotAccountId !== AUTO_ACCOUNT_SENTINEL ? spotAccountId : undefined,
          proxy_url: proxyUrl.trim() || undefined,
          dust_threshold_usd: dustThreshold.trim() || "1.00",
          sync_spot: syncSpot,
          sync_earn: syncEarn,
          sync_funding: syncFunding,
          sync_futures_um: syncUm,
          sync_futures_cm: syncCm,
          auto_sync_enabled: autoSync,
          sync_now: true,
        });
        onSaved(created, true);
      }
      onClose();
    } catch (err) {
      setError(err instanceof ApiError || isNetworkError(err) ? err.message : "保存币安连接失败");
    } finally {
      setSaving(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={(next) => { if (!next && !saving) onClose(); }}>
      <DialogContent
        className="max-w-xl"
        onWheel={(e) => e.stopPropagation()}
      >
        <DialogHeader>
          <DialogTitle>{editing ? "编辑币安只读连接" : "添加币安只读连接"}</DialogTitle>
          <DialogDescription>
            密钥仅经服务端 AES-GCM 加密保存；请仅开启只读权限，严禁开启提现权限。
          </DialogDescription>
        </DialogHeader>

        <form onSubmit={handleSubmit} className="mt-3 space-y-3.5 text-sm">
          <div className="grid gap-3 sm:grid-cols-2">
            <label className="space-y-1">
              <span className="text-xs font-medium text-muted-foreground">连接名称</span>
              <input
                type="text"
                value={label}
                onChange={(e) => setLabel(e.target.value)}
                placeholder="币安主账户"
                className="ol-input w-full px-3 py-2 text-sm"
              />
            </label>
            <div className="space-y-1">
              <span className="block text-xs font-medium text-muted-foreground">账户模式</span>
              <UiSelect
                ariaLabel="账户模式"
                value={accountMode}
                onValueChange={(v) => setAccountMode(v as ExchangeAccountMode)}
                options={[
                  { value: "portfolio_margin", label: "统一账户 (Portfolio Margin)" },
                  { value: "classic", label: "经典账户 (Classic UM/CM)" },
                ]}
              />
            </div>
          </div>

          <div className="grid gap-3 sm:grid-cols-2">
            <label className="space-y-1">
              <span className="text-xs font-medium text-muted-foreground">
                API Key{editing ? `（当前：${editing.api_key_masked}）` : ""}
              </span>
              <input
                type="text"
                autoComplete="off"
                value={apiKey}
                onChange={(e) => setApiKey(e.target.value)}
                placeholder={editing ? "留空保持原 Key 不变" : "输入只读 API Key"}
                className="ol-input w-full px-3 py-2 font-mono text-xs"
              />
            </label>
            <label className="space-y-1">
              <span className="text-xs font-medium text-muted-foreground">
                API Secret{editing ? "（已加密保存）" : ""}
              </span>
              <input
                type="password"
                autoComplete="new-password"
                value={apiSecret}
                onChange={(e) => setApiSecret(e.target.value)}
                placeholder={editing ? "留空保持原 Secret 不变" : "输入只读 API Secret"}
                className="ol-input w-full px-3 py-2 font-mono text-xs"
              />
            </label>
          </div>

          <div className="grid gap-3 sm:grid-cols-2">
            <div className="space-y-1">
              <span className="block text-xs font-medium text-muted-foreground">绑定资金账户</span>
              <UiSelect
                ariaLabel="绑定资金账户"
                value={spotAccountId}
                onValueChange={setSpotAccountId}
                options={accountOptions}
              />
            </div>
            <label className="space-y-1">
              <span className="text-xs font-medium text-muted-foreground">粉尘过滤阈值 (USD)</span>
              <input
                type="text"
                inputMode="decimal"
                value={dustThreshold}
                onChange={(e) => setDustThreshold(e.target.value)}
                className="ol-input w-full px-3 py-2 text-sm tabular-nums"
              />
            </label>
          </div>

          <label className="block space-y-1">
            <span className="text-xs font-medium text-muted-foreground">
              单连接代理 URL（可选，留空复用 MARKET_PROXY_URL）
            </span>
            <input
              type="text"
              autoComplete="off"
              value={proxyUrl}
              onChange={(e) => setProxyUrl(e.target.value)}
              placeholder="http://host.docker.internal:7897"
              className="ol-input w-full px-3 py-2 font-mono text-xs"
            />
          </label>

          <div className="ol-metric-well space-y-2 p-3">
            <span className="block text-xs font-semibold text-foreground">同步范围与调度</span>
            <div className="grid grid-cols-2 gap-2 text-xs text-secondary-foreground sm:grid-cols-3">
              {[
                { label: "现货钱包", checked: syncSpot, set: setSyncSpot },
                { label: "理财活/定期", checked: syncEarn, set: setSyncEarn },
                { label: "资金账户", checked: syncFunding, set: setSyncFunding },
                { label: "U 本位合约", checked: syncUm, set: setSyncUm },
                { label: "币本位合约", checked: syncCm, set: setSyncCm },
                { label: "每 5 分钟自动", checked: autoSync, set: setAutoSync },
              ].map((it) => (
                <label key={it.label} className="inline-flex cursor-pointer items-center gap-1.5">
                  <input
                    type="checkbox"
                    checked={it.checked}
                    onChange={(e) => it.set(e.target.checked)}
                  />
                  <span>{it.label}</span>
                </label>
              ))}
            </div>
          </div>

          <div className="rounded-[var(--radius-sm)] border border-border-strong bg-surface-subtle">
            <button
              type="button"
              onClick={() => setShowGuide((v) => !v)}
              className="flex w-full items-center justify-between px-3 py-2 text-left text-xs font-medium text-foreground"
            >
              <span>币安只读 API 权限配置指引</span>
              {showGuide ? <ChevronUp className="h-3.5 w-3.5" /> : <ChevronDown className="h-3.5 w-3.5" />}
            </button>
            {showGuide ? (
              <ul className="space-y-1 border-t border-border-strong px-3 py-2 text-[11.5px] leading-relaxed text-muted-foreground">
                <li>1. 务必勾选「Enable Reading / 允许读取」，严禁开启提现与内部划转。</li>
                <li>2. 若为统一账户且测试报 <code className="font-mono">-2015</code>，请检查统一账户读取权限与 IP 白名单。</li>
                <li>3. 代理节点请避开美国等受限地区，否则币安会返回 HTTP 451。</li>
              </ul>
            ) : null}
          </div>

          {testResult ? (
            <div
              className={`space-y-1.5 rounded-[var(--radius-sm)] border p-3 text-xs ${
                testResult.ok
                  ? "border-success-border bg-success-soft text-foreground"
                  : "border-danger-border bg-danger-soft text-danger"
              }`}
            >
              <div className="flex items-center gap-1.5 font-semibold">
                {testResult.ok ? (
                  <CheckCircle2 className="h-3.5 w-3.5 text-success" />
                ) : (
                  <AlertTriangle className="h-3.5 w-3.5 text-danger" />
                )}
                <span>{testResult.message}</span>
                {testResult.actual_equity_usd ? (
                  <span className="ml-auto font-mono tabular-nums">
                    净权益 ${testResult.actual_equity_usd}
                  </span>
                ) : null}
              </div>
              {testResult.security_warnings?.length ? (
                <ul className="space-y-1 pt-1 text-[11.5px] text-danger">
                  {testResult.security_warnings.map((w) => (
                    <li key={w} className="flex items-start gap-1">
                      <ShieldAlert className="mt-0.5 h-3 w-3 shrink-0" />
                      <span>{w}</span>
                    </li>
                  ))}
                </ul>
              ) : null}
            </div>
          ) : null}

          {error ? (
            <div className="rounded-[var(--radius-sm)] border border-danger-border bg-danger-soft px-3 py-2 text-xs text-danger">
              {error}
            </div>
          ) : null}

          <DialogFooter className="gap-2 pt-1 sm:justify-between">
            <button
              type="button"
              disabled={testing || saving}
              onClick={() => void handleTest()}
              className="ol-tool-btn"
            >
              {testing ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : null}
              <span>测试连通性与权限</span>
            </button>
            <div className="flex items-center gap-2">
              <button
                type="button"
                disabled={saving}
                onClick={onClose}
                className="ol-tool-btn"
              >
                取消
              </button>
              <button
                type="submit"
                disabled={saving}
                className="ol-tool-btn-primary"
              >
                {saving ? (
                  <>
                    <Loader2 className="h-3.5 w-3.5 animate-spin" />
                    <span>{editing ? "保存中..." : "保存并同步..."}</span>
                  </>
                ) : editing ? "保存修改" : "保存并同步"}
              </button>
            </div>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
