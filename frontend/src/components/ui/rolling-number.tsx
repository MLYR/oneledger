"use client";

import { useEffect, useRef, useState } from "react";
import gsap from "gsap";
import { formatGroupedDecimal } from "@/lib/format";

interface RollingNumberProps {
  value: string;
  hidden?: boolean;
  prefix?: string;
  suffix?: string;
  className?: string;
}

/**
 * GSAP-powered rolling number (PaceUI gsap-rolling-number adapted).
 * Always settles on the exact backend decimal string with thousands grouping.
 */
export function RollingNumber({
  value,
  hidden = false,
  prefix = "",
  suffix = "",
  className = "",
}: RollingNumberProps) {
  const [display, setDisplay] = useState(() => formatGroupedDecimal(value));
  const prevNumericRef = useRef<number | null>(null);

  useEffect(() => {
    if (hidden) return;
    const cleaned = value.replace(/[^0-9.-]/g, "");
    const target = Number(cleaned);
    const reduced =
      typeof window !== "undefined" &&
      window.matchMedia("(prefers-reduced-motion: reduce)").matches;

    if (!Number.isFinite(target) || reduced || prevNumericRef.current === null) {
      prevNumericRef.current = Number.isFinite(target) ? target : 0;
      setDisplay(formatGroupedDecimal(value));
      return;
    }

    const fromVal = prevNumericRef.current;
    if (fromVal === target) {
      setDisplay(formatGroupedDecimal(value));
      return;
    }

    const decimals = cleaned.includes(".") ? cleaned.split(".")[1].length : 0;
    const hasPlus = value.trim().startsWith("+");
    const proxy = { val: fromVal };
    const tween = gsap.to(proxy, {
      val: target,
      duration: 0.55,
      ease: "power2.out",
      onUpdate: () => {
        const formatted = proxy.val.toFixed(decimals);
        const signed = hasPlus && proxy.val > 0 ? `+${formatted}` : formatted;
        setDisplay(formatGroupedDecimal(signed));
      },
      onComplete: () => {
        prevNumericRef.current = target;
        setDisplay(formatGroupedDecimal(value));
      },
    });

    return () => {
      tween.kill();
    };
  }, [value, hidden]);

  return (
    <span className={`tabular-nums ${className}`}>
      {hidden ? "****" : `${prefix}${display}${suffix}`}
    </span>
  );
}
