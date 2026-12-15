import { apiFetch } from "./client";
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

let accessTokenMemory: string | null = null;

export function getAccessToken(): string | null {
  return accessTokenMemory;
}

export function setAccessToken(token: string | null): void {
  accessTokenMemory = token;
}

function authHeaders(): HeadersInit {
  return accessTokenMemory ? { Authorization: `Bearer ${accessTokenMemory}` } : {};
}

export async function authedFetch<T>(
  path: string,
  init: RequestInit & { idempotencyKey?: string } = {},
): Promise<T> {
  if (!accessTokenMemory) {
    try {
      const refreshed = await refreshSession();
      if (refreshed.access_token) {
        accessTokenMemory = refreshed.access_token;
      }
    } catch {
      // let caller handle 401
    }
  }
  return apiFetch<T>(path, {
    ...init,
    headers: {
      ...authHeaders(),
      ...(init.headers ?? {}),
    },
  });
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
  return res;
}

export async function verifyTotpLogin(payload: TotpVerifyRequest): Promise<AuthTokenResponse> {
  const res = await apiFetch<AuthTokenResponse>("/auth/totp/verify", {
    method: "POST",
    body: JSON.stringify(payload),
  });
  if (res.access_token) setAccessToken(res.access_token);
  return res;
}

export async function refreshSession(): Promise<AuthTokenResponse> {
  const res = await apiFetch<AuthTokenResponse>("/auth/refresh", { method: "POST" });
  if (res.access_token) setAccessToken(res.access_token);
  return res;
}

export async function logout(): Promise<void> {
  try {
    await apiFetch("/auth/logout", { method: "POST" });
  } finally {
    setAccessToken(null);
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

export function getSettings(): Promise<SettingsResponse> {
  return authedFetch<SettingsResponse>("/settings");
}

export function updateSettings(payload: SettingsUpdateRequest): Promise<SettingsResponse> {
  return authedFetch<SettingsResponse>("/settings", {
    method: "PATCH",
    body: JSON.stringify(payload),
  });
}

export function rotateShortcutToken(): Promise<ShortcutTokenResponse> {
  return authedFetch<ShortcutTokenResponse>("/settings/shortcut-token", {
    method: "POST",
  });
}
