interface CacheEntry<T> {
  data: T;
  updatedAt: number;
}

const memoryCache = new Map<string, CacheEntry<unknown>>();
const STORAGE_PREFIX = "ol_api_cache_v1:";
const USER_SCOPE_KEY = "oneledger_cache_user_scope";
const DEFAULT_MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000; // 7 days read-only snapshot fallback

function getActiveUserScope(): string {
  if (typeof window === "undefined") return "default";
  try {
    return localStorage.getItem(USER_SCOPE_KEY) || "default";
  } catch {
    return "default";
  }
}

export function setApiCacheUserScope(scope: string | null | undefined): void {
  if (typeof window === "undefined") return;
  const cleaned = (scope ?? "").trim().toLowerCase();
  if (!cleaned) return;
  try {
    localStorage.setItem(USER_SCOPE_KEY, cleaned);
  } catch {
    // ignore storage quota / privacy errors
  }
}

export function clearApiCacheUserScope(): void {
  if (typeof window === "undefined") return;
  try {
    localStorage.removeItem(USER_SCOPE_KEY);
  } catch {
    // ignore storage errors
  }
}

function storageKeyFor(key: string): string {
  return `${STORAGE_PREFIX}${getActiveUserScope()}:${key}`;
}

export function hydrateMemoryCacheFromStorage(maxAgeMs = DEFAULT_MAX_AGE_MS): number {
  if (typeof window === "undefined") return 0;
  const prefix = `${STORAGE_PREFIX}${getActiveUserScope()}:`;
  const now = Date.now();
  let loaded = 0;
  try {
    const expiredKeys: string[] = [];
    for (let i = 0; i < localStorage.length; i += 1) {
      const fullKey = localStorage.key(i);
      if (!fullKey || !fullKey.startsWith(prefix)) continue;
      const raw = localStorage.getItem(fullKey);
      if (!raw) continue;
      try {
        const parsed = JSON.parse(raw) as CacheEntry<unknown>;
        if (!parsed || typeof parsed.updatedAt !== "number") {
          expiredKeys.push(fullKey);
          continue;
        }
        if (now - parsed.updatedAt > maxAgeMs) {
          expiredKeys.push(fullKey);
          continue;
        }
        const logicalKey = fullKey.slice(prefix.length);
        const existing = memoryCache.get(logicalKey);
        if (!existing || parsed.updatedAt > existing.updatedAt) {
          memoryCache.set(logicalKey, parsed);
        }
        loaded += 1;
      } catch {
        expiredKeys.push(fullKey);
      }
    }
    for (const k of expiredKeys) {
      localStorage.removeItem(k);
    }
  } catch {
    // ignore storage access errors
  }
  return loaded;
}

export function hasPersistedSnapshots(maxAgeMs = DEFAULT_MAX_AGE_MS): boolean {
  if (memoryCache.size > 0) return true;
  return hydrateMemoryCacheFromStorage(maxAgeMs) > 0;
}

export function getCachedWithMeta<T>(
  key: string,
  maxAgeMs = DEFAULT_MAX_AGE_MS,
): CacheEntry<T> | null {
  const entry = memoryCache.get(key);
  if (!entry) return null;
  if (Date.now() - entry.updatedAt > maxAgeMs) {
    memoryCache.delete(key);
    return null;
  }
  return entry as CacheEntry<T>;
}

export function getCached<T>(key: string, maxAgeMs = DEFAULT_MAX_AGE_MS): T | null {
  return getCachedWithMeta<T>(key, maxAgeMs)?.data ?? null;
}

export function setCached<T>(key: string, data: T): void {
  const entry: CacheEntry<T> = { data, updatedAt: Date.now() };
  memoryCache.set(key, entry);
  if (typeof window === "undefined") return;
  try {
    localStorage.setItem(storageKeyFor(key), JSON.stringify(entry));
  } catch {
    // ignore storage quota errors; memory cache still holds the entry
  }
}

export function clearApiCache(options?: { includeStorage?: boolean }): void {
  memoryCache.clear();
  if (options?.includeStorage === false || typeof window === "undefined") return;
  try {
    const toRemove: string[] = [];
    for (let i = 0; i < localStorage.length; i += 1) {
      const k = localStorage.key(i);
      if (k && k.startsWith(STORAGE_PREFIX)) {
        toRemove.push(k);
      }
    }
    for (const k of toRemove) {
      localStorage.removeItem(k);
    }
  } catch {
    // ignore storage errors
  }
}
