// 认证与会话请求层：封装内存 Access Token、单飞 refreshSession 锁、401 无感续期与 2FA 闲置锁状态同步。
import {
  clearApiCache,
  clearApiCacheUserScope,
  setApiCacheUserScope,
} from "./cache";
// 认证与会话请求层：封装内存 Access Token、单飞 refreshSession 锁、401 无感续期与 2FA 闲置锁状态同步。
import { ApiError, apiFetch, isNetworkError } from "./client";
import type { components } from "./schema";

export type AuthStatusResponse = components["schemas"]["AuthStatusResponse"];
export type SetupRequest = components["schemas"]["SetupRequest"];
export type LoginRequest = components["schemas"]["LoginRequest"];
export type AuthTokenResponse = components["schemas"]["AuthTokenResponse"];
export type TotpVerifyRequest = components["schemas"]["TotpVerifyRequest"];
export type TotpSetupResponse = components["schemas"]["TotpSetupResponse"];
export type SettingsResponse = components["schemas"]["SettingsResponse"];
export type SettingsUpdateRequest = components["schemas"]["SettingsUpdateRequest"];
export type UiPreferences = components["schemas"]["UiPreferences"];
export type ShortcutTokenResponse = components["schemas"]["ShortcutTokenResponse"];

// Access Token 仅驻留内存，降低 XSS 窃取面；刷新会话依赖 HttpOnly Cookie
let accessTokenMemory: string | null = null;
// 单飞续期锁：并发触发 401 时共享同一次 /auth/refresh，避免刷新令牌轮转竞争失效
let refreshInFlight: Promise<AuthTokenResponse> | null = null;

export const TOTP_GUARD_STORAGE_KEY = "oneledger_2fa_guard";
export const LAST_ACTIVE_STORAGE_KEY = "oneledger_last_active_at";
export const TOTP_GUARD_EVENT = "oneledger:2fa-guard-updated";
export const AUTH_UNAUTHORIZED_EVENT = "oneledger:unauthorized";
export const BACKEND_OFFLINE_EVENT = "oneledger:backend-offline";
export const BACKEND_ONLINE_EVENT = "oneledger:backend-online";

function notifyUnauthorized(): void {
  if (typeof window === "undefined") return;
  window.dispatchEvent(new CustomEvent(AUTH_UNAUTHORIZED_EVENT));
}

function notifyBackendStatus(online: boolean): void {
  if (typeof window === "undefined") return;
  window.dispatchEvent(new CustomEvent(online ? BACKEND_ONLINE_EVENT : BACKEND_OFFLINE_EVENT));
}

export interface TotpGuardConfig {
  enabled: boolean;
  timeoutMinutes: number;
}

export function touchUserActivity(now = Date.now()): void {
  if (typeof window === "undefined") return;
  try {
    localStorage.setItem(LAST_ACTIVE_STORAGE_KEY, String(now));
  } catch {
    // 忽略 localStorage 不可用或配额异常
  }
}

export function syncTotpGuardConfig(
  enabled: boolean,
  timeoutMinutes: number,
  resetActivity = false,
): void {
  if (typeof window === "undefined") return;
  try {
    const cfg: TotpGuardConfig = {
      enabled,
      timeoutMinutes: Math.max(0, Math.min(10080, Math.floor(timeoutMinutes))),
    };
    localStorage.setItem(TOTP_GUARD_STORAGE_KEY, JSON.stringify(cfg));
    if (resetActivity || !localStorage.getItem(LAST_ACTIVE_STORAGE_KEY)) {
      touchUserActivity();
    }
    window.dispatchEvent(new CustomEvent(TOTP_GUARD_EVENT));
  } catch {
    // 忽略 localStorage 不可用或配额异常
  }
}

export function clearTotpGuardState(): void {
  if (typeof window === "undefined") return;
  try {
    localStorage.removeItem(TOTP_GUARD_STORAGE_KEY);
    localStorage.removeItem(LAST_ACTIVE_STORAGE_KEY);
    window.dispatchEvent(new CustomEvent(TOTP_GUARD_EVENT));
  } catch {
    // 忽略 localStorage 不可用或配额异常
  }
}

export function getAccessToken(): string | null {
  return accessTokenMemory;
}

export function setAccessToken(token: string | null): void {
  accessTokenMemory = token;
}

function authHeaders(): HeadersInit {
  return accessTokenMemory ? { Authorization: `Bearer ${accessTokenMemory}` } : {};
}

async function callWithAuth<T>(
  path: string,
  init: RequestInit & { idempotencyKey?: string; timeoutMs?: number },
): Promise<T> {
  const res = await apiFetch<T>(path, {
    ...init,
    headers: {
      ...authHeaders(),
      ...(init.headers ?? {}),
    },
  });
  notifyBackendStatus(true);
  return res;
}

function expireSession(): void {
  setAccessToken(null);
  clearApiCache({ includeStorage: true });
  clearApiCacheUserScope();
  notifyUnauthorized();
}

export async function authedFetch<T>(
  path: string,
  init: RequestInit & { idempotencyKey?: string; timeoutMs?: number } = {},
): Promise<T> {
  if (!accessTokenMemory) {
    try {
      const refreshed = await refreshSession();
      if (refreshed.access_token) {
        accessTokenMemory = refreshed.access_token;
      }
    } catch (refreshErr) {
      // 断网/超时仅切换离线状态并保留会话与本地只读快照，不强制退出登录
      if (isNetworkError(refreshErr)) {
        notifyBackendStatus(false);
        throw refreshErr;
      }
      expireSession();
      throw new ApiError(401, "UNAUTHORIZED", "未登录或登录已过期");
    }
  }

  const tokenUsed = accessTokenMemory;
  try {
    return await callWithAuth<T>(path, init);
  } catch (err) {
    if (isNetworkError(err)) {
      notifyBackendStatus(false);
      throw err;
    }
    if (!(err instanceof ApiError) || err.status !== 401) {
      throw err;
    }
    // 2FA 解锁弹窗输错 6 位验证码返回的业务 401 不能触发会话登出
    if (err.code === "INVALID_TOTP_CODE") {
      throw err;
    }

    try {
      if (!accessTokenMemory || accessTokenMemory === tokenUsed) {
        await refreshSession();
      }
      if (!accessTokenMemory) {
        throw new ApiError(401, "UNAUTHORIZED", "未登录或登录已过期");
      }
    } catch (refreshErr) {
      // 断网/超时仅切换离线状态并保留会话与本地只读快照，不强制退出登录
      if (isNetworkError(refreshErr)) {
        notifyBackendStatus(false);
        throw refreshErr;
      }
      expireSession();
      throw refreshErr instanceof ApiError
        ? refreshErr
        : new ApiError(401, "UNAUTHORIZED", "未登录或登录已过期");
    }

    try {
      return await callWithAuth<T>(path, init);
    } catch (retryErr) {
      if (isNetworkError(retryErr)) {
        notifyBackendStatus(false);
        throw retryErr;
      }
      if (
        retryErr instanceof ApiError &&
        retryErr.status === 401 &&
        retryErr.code !== "INVALID_TOTP_CODE"
      ) {
        expireSession();
      }
      throw retryErr;
    }
  }
}

export function getAuthStatus(): Promise<AuthStatusResponse> {
  return apiFetch<AuthStatusResponse>("/auth/status");
}

export async function setupAdmin(payload: SetupRequest): Promise<AuthTokenResponse> {
  const res = await apiFetch<AuthTokenResponse>("/auth/setup", {
    method: "POST",
    body: JSON.stringify(payload),
  });
  if (res.access_token) setAccessToken(res.access_token);
  return res;
}

export async function login(payload: LoginRequest): Promise<AuthTokenResponse> {
  const res = await apiFetch<AuthTokenResponse>("/auth/login", {
    method: "POST",
    body: JSON.stringify(payload),
  });
  if (res.access_token) setAccessToken(res.access_token);
  if (res.user) {
    setApiCacheUserScope(res.user.email);
    syncTotpGuardConfig(res.user.totp_enabled, res.user.totp_idle_timeout_minutes ?? 30, true);
  }
  notifyBackendStatus(true);
  return res;
}

export async function verifyTotpLogin(payload: TotpVerifyRequest): Promise<AuthTokenResponse> {
  const res = await apiFetch<AuthTokenResponse>("/auth/totp/verify", {
    method: "POST",
    body: JSON.stringify(payload),
  });
  if (res.access_token) setAccessToken(res.access_token);
  if (res.user) {
    setApiCacheUserScope(res.user.email);
    syncTotpGuardConfig(res.user.totp_enabled, res.user.totp_idle_timeout_minutes ?? 30, true);
  }
  notifyBackendStatus(true);
  return res;
}

export async function refreshSession(): Promise<AuthTokenResponse> {
  // 复用进行中的续期 Promise，避免多请求同时旋转同一枚 Refresh Token
  if (!refreshInFlight) {
    refreshInFlight = apiFetch<AuthTokenResponse>("/auth/refresh", {
      method: "POST",
      timeoutMs: 5_000, // 续期快速超时（5s），便于断网时尽快降级只读快照
    })
      .then((res) => {
        if (res.access_token) setAccessToken(res.access_token);
        if (res.user) {
          setApiCacheUserScope(res.user.email);
          syncTotpGuardConfig(
            res.user.totp_enabled,
            res.user.totp_idle_timeout_minutes ?? 30,
            false,
          );
        }
        notifyBackendStatus(true);
        return res;
      })
      .finally(() => {
        refreshInFlight = null;
      });
  }
  return refreshInFlight;
}

export async function logout(): Promise<void> {
  try {
    await apiFetch("/auth/logout", { method: "POST", timeoutMs: 4_000 });
  } finally {
    setAccessToken(null);
    clearApiCache({ includeStorage: true });
    clearApiCacheUserScope();
    clearTotpGuardState();
  }
}

export function setupTotp(): Promise<TotpSetupResponse> {
  return authedFetch<TotpSetupResponse>("/auth/totp/setup", { method: "POST" });
}

export function confirmTotp(code: string): Promise<{ message: string }> {
  return authedFetch<{ message: string }>("/auth/totp/confirm", {
    method: "POST",
    body: JSON.stringify({ code }),
  });
}

export function disableTotp(code: string): Promise<{ message: string }> {
  return authedFetch<{ message: string }>("/auth/totp/disable", {
    method: "POST",
    body: JSON.stringify({ code }),
  });
}

export async function unlockTotp(code: string): Promise<{ message: string }> {
  const res = await authedFetch<{ message: string }>("/auth/totp/unlock", {
    method: "POST",
    body: JSON.stringify({ code }),
  });
  touchUserActivity();
  return res;
}

export async function getSettings(): Promise<SettingsResponse> {
  const res = await authedFetch<SettingsResponse>("/settings");
  syncTotpGuardConfig(res.totp_enabled, res.totp_idle_timeout_minutes ?? 30, false);
  return res;
}

export async function updateSettings(payload: SettingsUpdateRequest): Promise<SettingsResponse> {
  const res = await authedFetch<SettingsResponse>("/settings", {
    method: "PATCH",
    body: JSON.stringify(payload),
  });
  syncTotpGuardConfig(res.totp_enabled, res.totp_idle_timeout_minutes ?? 30, true);
  return res;
}

export function rotateShortcutToken(): Promise<ShortcutTokenResponse> {
  return authedFetch<ShortcutTokenResponse>("/settings/shortcut-token", {
    method: "POST",
  });
}
