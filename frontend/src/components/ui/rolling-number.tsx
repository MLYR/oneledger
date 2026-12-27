"use client";
// GSAP 数字滚动动画组件：过渡期使用代理浮点插值，落定后还原后端精确十进制字符串。

import { useEffect, useRef, useState } from "react";
import gsap from "gsap";
import { formatGroupedDecimal } from "@/lib/format";
import { prefersReducedMotion } from "@/lib/motion";

interface RollingNumberProps {
  value: string;
  hidden?: boolean;
  prefix?: string;
  suffix?: string;
  className?: string;
  animateOnMount?: boolean;
  signed?: boolean;
}

function formatFinal(raw: string, signed: boolean): string {
  const cleaned = raw.trim();
  const base = formatGroupedDecimal(cleaned);
  if (!signed || !cleaned || cleaned.startsWith("+") || cleaned.startsWith("-")) {
    return base;
  }
  const n = Number(cleaned.replace(/[^0-9.-]/g, ""));
  if (Number.isFinite(n) && n > 0) return `+${base}`;
  return base;
}

/**
 * GSAP 驱动的滚动数字组件。
 * 开启 animateOnMount 时挂载从 0 滚动至目标值，动画结束始终落回后端精确十进制字符串（带千分位）。
 */
export function RollingNumber({
  value,
  hidden = false,
  prefix = "",
  suffix = "",
  className = "",
  animateOnMount = false,
  signed = false,
}: RollingNumberProps) {
  const [display, setDisplay] = useState(() => {
    if (animateOnMount && !hidden && !prefersReducedMotion()) {
      const cleaned = value.replace(/[^0-9.-]/g, "");
      const decimals = cleaned.includes(".") ? cleaned.split(".")[1].length : 0;
      const target = Number(cleaned);
      if (Number.isFinite(target) && target !== 0) {
        return decimals > 0 ? `0.${"0".repeat(decimals)}` : "0";
      }
    }
    return formatFinal(value, signed);
  });
  const prevNumericRef = useRef<number | null>(animateOnMount ? null : null);

  useEffect(() => {
    if (hidden) return;
    const cleaned = value.replace(/[^0-9.-]/g, "");
    const target = Number(cleaned);
    const reduced = prefersReducedMotion();

    if (!Number.isFinite(target) || reduced) {
      prevNumericRef.current = Number.isFinite(target) ? target : 0;
      setDisplay(formatFinal(value, signed));
      return;
    }

    if (prevNumericRef.current === null && !animateOnMount) {
      prevNumericRef.current = target;
      setDisplay(formatFinal(value, signed));
      return;
    }

    const fromVal = prevNumericRef.current ?? 0;
    if (fromVal === target && prevNumericRef.current !== null) {
      setDisplay(formatFinal(value, signed));
      return;
    }
    if (fromVal === target && prevNumericRef.current === null) {
      prevNumericRef.current = target;
      setDisplay(formatFinal(value, signed));
      return;
    }

    const decimals = cleaned.includes(".") ? cleaned.split(".")[1].length : 0;
    const showPlus = signed || value.trim().startsWith("+");
    const proxy = { val: fromVal };
    const tween = gsap.to(proxy, {
      val: target,
      duration: prevNumericRef.current === null ? 0.72 : 0.52,
      ease: "power3.out",
      onUpdate: () => {
        const safeNum = Math.abs(proxy.val) < 1e-9 ? 0 : proxy.val;
        const formatted = safeNum.toFixed(decimals);
        const withSign = showPlus && safeNum > 0 ? `+${formatted}` : formatted;
        setDisplay(formatGroupedDecimal(withSign));
      },
      onComplete: () => {
        prevNumericRef.current = target;
        setDisplay(formatFinal(value, signed));
      },
    });

    return () => {
      tween.kill();
    };
  }, [value, hidden, animateOnMount, signed]);

  return (
    <span className={`tabular-nums ${className}`}>
      {hidden ? "****" : `${prefix}${display}${suffix}`}
    </span>
  );
}
