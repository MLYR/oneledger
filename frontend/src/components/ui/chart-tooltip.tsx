"use client";

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from "react";
import { createPortal } from "react-dom";
import { usePathname } from "next/navigation";
import gsap from "gsap";
import { prefersReducedMotion } from "@/lib/motion";

export interface ChartTooltipRow {
  label: string;
  value: string;
  color?: string;
  emphasis?: boolean;
}

export interface ChartTooltipPayload {
  title: string;
  subtitle?: string;
  badge?: string;
  rows: ChartTooltipRow[];
  footer?: string;
}

interface ChartTooltipContextValue {
  showTooltip: (payload: ChartTooltipPayload, clientX: number, clientY: number) => void;
  moveTooltip: (clientX: number, clientY: number) => void;
  hideTooltip: () => void;
  isTooltipVisible: () => boolean;
}

const ChartTooltipContext = createContext<ChartTooltipContextValue>({
  showTooltip: () => {},
  moveTooltip: () => {},
  hideTooltip: () => {},
  isTooltipVisible: () => false,
});

const EDGE_MARGIN = 14;
const CURSOR_OFFSET = 14;

export function ChartTooltipProvider({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const [mounted, setMounted] = useState(false);
  const [visible, setVisible] = useState(false);
  const [payload, setPayload] = useState<ChartTooltipPayload | null>(null);
  const tooltipRef = useRef<HTMLDivElement | null>(null);
  const visibleRef = useRef(false);
  const hasAnimatedInRef = useRef(false);
  const quickXRef = useRef<((val: number, start?: number) => void) | null>(null);
  const quickYRef = useRef<((val: number, start?: number) => void) | null>(null);
  const lastCoordsRef = useRef<{ x: number; y: number }>({ x: 0, y: 0 });
  const lastPointerRef = useRef<{ clientX: number; clientY: number }>({
    clientX: 0,
    clientY: 0,
  });

  useEffect(() => {
    setMounted(true);
  }, []);

  const computeCoords = useCallback((clientX: number, clientY: number) => {
    const el = tooltipRef.current;
    const width = el?.offsetWidth || 220;
    const height = el?.offsetHeight || 110;
    const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
    const vh = typeof window !== "undefined" ? window.innerHeight : 800;

    let x = clientX + CURSOR_OFFSET;
    if (x + width + EDGE_MARGIN > vw) {
      x = Math.max(EDGE_MARGIN, clientX - width - CURSOR_OFFSET);
    }
    let y = clientY + CURSOR_OFFSET;
    if (y + height + EDGE_MARGIN > vh) {
      y = Math.max(EDGE_MARGIN, clientY - height - CURSOR_OFFSET);
    }
    return { x, y };
  }, []);

  useEffect(() => {
    const el = tooltipRef.current;
    if (!el || !mounted) return;
    if (prefersReducedMotion()) {
      quickXRef.current = (v: number) => {
        el.style.transform = `translate3d(${v}px, ${lastCoordsRef.current.y}px, 0)`;
      };
      quickYRef.current = (v: number) => {
        el.style.transform = `translate3d(${lastCoordsRef.current.x}px, ${v}px, 0)`;
      };
      return;
    }
    const qx = gsap.quickTo(el, "x", { duration: 0.14, ease: "power3.out" });
    const qy = gsap.quickTo(el, "y", { duration: 0.14, ease: "power3.out" });
    quickXRef.current = qx;
    quickYRef.current = qy;
    return () => {
      gsap.killTweensOf(el);
      quickXRef.current = null;
      quickYRef.current = null;
    };
  }, [mounted]);

  const positionTooltip = useCallback(
    (clientX: number, clientY: number, snap = false) => {
      lastPointerRef.current = { clientX, clientY };
      const { x, y } = computeCoords(clientX, clientY);
      lastCoordsRef.current = { x, y };
      const el = tooltipRef.current;
      if (!el) return;
      if (prefersReducedMotion() || !quickXRef.current || !quickYRef.current) {
        gsap.set(el, { x, y });
      } else if (snap) {
        quickXRef.current(x, x);
        quickYRef.current(y, y);
      } else {
        quickXRef.current(x);
        quickYRef.current(y);
      }
    },
    [computeCoords],
  );

  const showTooltip = useCallback(
    (nextPayload: ChartTooltipPayload, clientX: number, clientY: number) => {
      const wasVisible = visibleRef.current;
      visibleRef.current = true;
      lastPointerRef.current = { clientX, clientY };
      setPayload(nextPayload);
      setVisible(true);

      const el = tooltipRef.current;
      if (!el) return;
      positionTooltip(clientX, clientY, !wasVisible);
      const curOpacity = Number(gsap.getProperty(el, "opacity"));
      if (!wasVisible || (!gsap.isTweening(el) && (!Number.isFinite(curOpacity) || curOpacity < 0.99))) {
        hasAnimatedInRef.current = true;
        gsap.killTweensOf(el, "opacity,autoAlpha,scale");
        if (prefersReducedMotion()) {
          gsap.set(el, { autoAlpha: 1, scale: 1 });
        } else {
          gsap.fromTo(
            el,
            { autoAlpha: 0, scale: 0.96 },
            { autoAlpha: 1, scale: 1, duration: 0.14, ease: "power2.out" },
          );
        }
      }
    },
    [positionTooltip],
  );

  const moveTooltip = useCallback(
    (clientX: number, clientY: number) => {
      positionTooltip(clientX, clientY, false);
    },
    [positionTooltip],
  );

  const hideTooltip = useCallback(() => {
    if (!visibleRef.current) return;
    visibleRef.current = false;
    hasAnimatedInRef.current = false;
    setVisible(false);
    setPayload(null);
    const el = tooltipRef.current;
    if (el) {
      gsap.killTweensOf(el, "opacity,autoAlpha,scale");
      gsap.set(el, { autoAlpha: 0, scale: 0.96 });
    }
  }, []);

  const isTooltipVisible = useCallback(() => visibleRef.current, []);

  // Dismiss immediately whenever Next.js client route changes
  useEffect(() => {
    hideTooltip();
  }, [pathname, hideTooltip]);

  // Dismiss immediately on global scroll, pointerdown, Escape/keydown, blur, or tab switch
  useEffect(() => {
    if (!visible) return;
    const onGlobalDismiss = () => hideTooltip();
    window.addEventListener("scroll", onGlobalDismiss, true);
    window.addEventListener("pointerdown", onGlobalDismiss, true);
    window.addEventListener("keydown", onGlobalDismiss, true);
    window.addEventListener("blur", onGlobalDismiss);
    document.addEventListener("visibilitychange", onGlobalDismiss);
    return () => {
      window.removeEventListener("scroll", onGlobalDismiss, true);
      window.removeEventListener("pointerdown", onGlobalDismiss, true);
      window.removeEventListener("keydown", onGlobalDismiss, true);
      window.removeEventListener("blur", onGlobalDismiss);
      document.removeEventListener("visibilitychange", onGlobalDismiss);
    };
  }, [visible, hideTooltip]);

  // Re-align after new payload commits so dynamic tooltip dimensions respect viewport bounds
  useLayoutEffect(() => {
    const el = tooltipRef.current;
    if (!visible || !payload || !el) return;
    const { clientX, clientY } = lastPointerRef.current;
    const nextCoords = computeCoords(clientX, clientY);
    if (
      Math.abs(nextCoords.x - lastCoordsRef.current.x) > 1 ||
      Math.abs(nextCoords.y - lastCoordsRef.current.y) > 1
    ) {
      positionTooltip(clientX, clientY, true);
    }
    if (!hasAnimatedInRef.current) {
      hasAnimatedInRef.current = true;
      if (prefersReducedMotion()) {
        gsap.set(el, { autoAlpha: 1, scale: 1 });
      } else {
        gsap.fromTo(
          el,
          { autoAlpha: 0, scale: 0.96 },
          { autoAlpha: 1, scale: 1, duration: 0.14, ease: "power2.out" },
        );
      }
    }
  }, [payload, visible, computeCoords, positionTooltip]);

  const value = useMemo(
    () => ({ showTooltip, moveTooltip, hideTooltip, isTooltipVisible }),
    [showTooltip, moveTooltip, hideTooltip, isTooltipVisible],
  );

  return (
    <ChartTooltipContext.Provider value={value}>
      {children}
      {mounted && typeof document !== "undefined"
        ? createPortal(
            <div
              ref={tooltipRef}
              role="status"
              aria-hidden={!visible}
              className="ol-dialog-panel pointer-events-none fixed top-0 left-0 z-[95] min-w-[186px] max-w-[270px] px-3 py-2.5 text-xs opacity-0 tabular-nums"
              style={visible ? { willChange: "transform, opacity" } : undefined}
            >
              {payload ? (
                <div className="space-y-1.5">
                  <div className="flex items-start justify-between gap-2 border-b border-border pb-1.5">
                    <div className="min-w-0">
                      <div className="truncate font-semibold text-foreground">{payload.title}</div>
                      {payload.subtitle ? (
                        <div className="truncate text-[11px] text-muted-foreground">
                          {payload.subtitle}
                        </div>
                      ) : null}
                    </div>
                    {payload.badge ? (
                      <span className="ol-badge ol-badge-accent shrink-0 px-1.5 py-0 text-[11px]">
                        {payload.badge}
                      </span>
                    ) : null}
                  </div>
                  <div className="space-y-1">
                    {payload.rows.map((r) => (
                      <div key={r.label} className="flex items-center justify-between gap-3">
                        <span className="flex items-center gap-1.5 text-[11px] text-muted-foreground">
                          {r.color ? (
                            <span
                              className="inline-block h-2 w-2 shrink-0 rounded-full"
                              style={{ backgroundColor: r.color }}
                            />
                          ) : null}
                          <span className="truncate">{r.label}</span>
                        </span>
                        <span
                          className={`font-mono text-[11.5px] ${
                            r.emphasis ? "font-bold text-foreground" : "font-medium text-foreground"
                          }`}
                          style={r.color && r.emphasis ? { color: r.color } : undefined}
                        >
                          {r.value}
                        </span>
                      </div>
                    ))}
                  </div>
                  {payload.footer ? (
                    <div className="border-t border-border pt-1 text-[11px] text-muted-foreground">
                      {payload.footer}
                    </div>
                  ) : null}
                </div>
              ) : null}
            </div>,
            document.body,
          )
        : null}
    </ChartTooltipContext.Provider>
  );
}

/**
 * Provides floating chart tooltip triggers and automatically dismisses
 * any visible tooltip when the calling chart component unmounts.
 */
export function useChartTooltip(): ChartTooltipContextValue {
  const ctx = useContext(ChartTooltipContext);
  useEffect(() => {
    return () => {
      ctx.hideTooltip();
    };
  }, [ctx]);
  return ctx;
}
