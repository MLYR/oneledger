"use client";

import { useEffect, type DependencyList, type RefObject } from "react";
import gsap from "gsap";
import { Flip } from "gsap/Flip";

let flipRegistered = false;

function ensureFlip(): void {
  if (typeof window !== "undefined" && !flipRegistered) {
    gsap.registerPlugin(Flip);
    flipRegistered = true;
  }
}

export function prefersReducedMotion(): boolean {
  if (typeof window === "undefined") return false;
  return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

interface StaggerOptions {
  y?: number;
  scale?: number;
  duration?: number;
  stagger?: number;
  ease?: string;
  delay?: number;
}

/**
 * GSAP staggered reveal animation using gsap.context() and fromTo()
 * so React StrictMode re-mounts never leave nodes trapped at opacity: 0.
 */
export function useGsapStagger(
  containerRef: RefObject<HTMLElement | null>,
  selector: string,
  deps: DependencyList,
  options?: StaggerOptions,
): void {
  const y = options?.y ?? 16;
  const scale = options?.scale ?? 0.985;
  const duration = options?.duration ?? 0.46;
  const stagger = options?.stagger ?? 0.045;
  const ease = options?.ease ?? "power3.out";
  const delay = options?.delay ?? 0;

  useEffect(() => {
    const root = containerRef.current;
    if (!root || prefersReducedMotion()) return;
    const ctx = gsap.context(() => {
      const targets = root.querySelectorAll<HTMLElement>(selector);
      if (!targets.length) return;
      gsap.fromTo(
        targets,
        { opacity: 0, y, scale },
        {
          opacity: 1,
          y: 0,
          scale: 1,
          duration,
          stagger,
          delay,
          ease,
          clearProps: "transform,opacity",
        },
      );
    }, root);
    return () => ctx.revert();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
}

/**
 * Smoothly draws an SVG <path> via strokeDashoffset and fades an optional area path.
 */
export function animateSvgLineDraw(
  pathEl: SVGPathElement | null,
  areaEl?: SVGPathElement | null,
  duration = 0.85,
): gsap.core.Tween | null {
  if (!pathEl || prefersReducedMotion()) return null;
  let total = 0;
  try {
    total = pathEl.getTotalLength();
  } catch {
    return null;
  }
  if (!Number.isFinite(total) || total <= 0) return null;

  gsap.killTweensOf(pathEl);
  gsap.set(pathEl, { strokeDasharray: total, strokeDashoffset: total });
  const tween = gsap.to(pathEl, {
    strokeDashoffset: 0,
    duration,
    ease: "power2.out",
    onComplete: () => {
      gsap.set(pathEl, { clearProps: "strokeDasharray,strokeDashoffset" });
    },
  });

  if (areaEl) {
    gsap.killTweensOf(areaEl);
    gsap.fromTo(
      areaEl,
      { opacity: 0 },
      { opacity: 1, duration: Math.min(0.65, duration), ease: "power2.out" },
    );
  }
  return tween;
}

/**
 * Grows SVG chart bars (<rect>) from zero baseline using scaleY or scaleX.
 */
export function animateSvgBars(
  containerEl: Element | null,
  selector: string,
  axis: "y" | "x" = "y",
): gsap.core.Tween | null {
  if (!containerEl || prefersReducedMotion()) return null;
  const bars = containerEl.querySelectorAll<SVGElement>(selector);
  if (!bars.length) return null;
  gsap.killTweensOf(bars);
  if (axis === "x") {
    return gsap.fromTo(
      bars,
      { scaleX: 0, opacity: 0.4 },
      {
        scaleX: 1,
        opacity: 1,
        duration: 0.48,
        stagger: { each: 0.016, from: "start" },
        ease: "power3.out",
        clearProps: "transform,opacity",
      },
    );
  }
  return gsap.fromTo(
    bars,
    { scaleY: 0, opacity: 0.4 },
    {
      scaleY: 1,
      opacity: 1,
      duration: 0.5,
      stagger: { each: 0.014, from: "start" },
      ease: "power3.out",
      clearProps: "transform,opacity",
    },
  );
}

/**
 * Sweeps donut SVG <circle> arcs radially with stagger.
 */
export function animateDonutSweep(
  containerEl: Element | null,
  selector = "[data-donut-arc]",
): gsap.core.Tween | null {
  if (!containerEl || prefersReducedMotion()) return null;
  const arcs = containerEl.querySelectorAll<SVGCircleElement>(selector);
  if (!arcs.length) return null;
  gsap.killTweensOf(arcs);
  return gsap.fromTo(
    arcs,
    { opacity: 0, scale: 0.92, transformOrigin: "center center" },
    {
      opacity: 1,
      scale: 1,
      duration: 0.56,
      stagger: 0.045,
      ease: "power3.out",
      clearProps: "transform,opacity",
    },
  );
}

/**
 * Animates horizontal HTML fill bars cleanly from 0 width to 100% scaleX.
 */
export function animateProgressBars(
  containerEl: Element | null,
  selector = "[data-progress-fill]",
): gsap.core.Tween | null {
  if (!containerEl || prefersReducedMotion()) return null;
  const els = containerEl.querySelectorAll<HTMLElement>(selector);
  if (!els.length) return null;
  gsap.killTweensOf(els);
  return gsap.fromTo(
    els,
    { scaleX: 0, transformOrigin: "left center" },
    {
      scaleX: 1,
      duration: 0.55,
      stagger: 0.035,
      ease: "power3.out",
      clearProps: "transform",
    },
  );
}

/**
 * Executes a state mutation wrapped in GSAP Flip so reordered or filtered rows glide smoothly.
 */
export function runFlipReorder(
  containerEl: HTMLElement | null,
  selector: string,
  mutateFn: () => void,
): void {
  if (!containerEl || prefersReducedMotion()) {
    mutateFn();
    return;
  }
  ensureFlip();
  const els = containerEl.querySelectorAll<HTMLElement>(selector);
  if (!els.length) {
    mutateFn();
    return;
  }
  const state = Flip.getState(els);
  mutateFn();
  window.requestAnimationFrame(() => {
    const nextEls = containerEl.querySelectorAll<HTMLElement>(selector);
    if (!nextEls.length) return;
    Flip.from(state, {
      targets: nextEls,
      duration: 0.36,
      ease: "power3.out",
      stagger: 0.018,
      simple: true,
      onEnter: (entered) =>
        gsap.fromTo(
          entered,
          { opacity: 0, scale: 0.96 },
          { opacity: 1, scale: 1, duration: 0.24, ease: "power2.out" },
        ),
    });
  });
}

/**
 * Subtle reveal for switched panels or tabs.
 */
export function animatePanelReveal(el: HTMLElement | null): gsap.core.Tween | null {
  if (!el || prefersReducedMotion()) return null;
  gsap.killTweensOf(el);
  return gsap.fromTo(
    el,
    { opacity: 0, y: 10 },
    {
      opacity: 1,
      y: 0,
      duration: 0.32,
      ease: "power3.out",
      clearProps: "transform,opacity",
    },
  );
}

/**
 * Smooth entrance for page load and route transitions.
 */
export function animatePageEnter(el: HTMLElement | null): gsap.core.Tween | null {
  if (!el || prefersReducedMotion()) return null;
  gsap.killTweensOf(el);
  return gsap.fromTo(
    el,
    { opacity: 0, y: 10 },
    {
      opacity: 1,
      y: 0,
      duration: 0.34,
      ease: "power3.out",
      clearProps: "transform,opacity",
    },
  );
}

/**
 * Gentle settle motion after an in-page refresh completes.
 */
export function animateRefreshSettle(el: HTMLElement | null): gsap.core.Tween | null {
  if (!el || prefersReducedMotion()) return null;
  gsap.killTweensOf(el);
  return gsap.fromTo(
    el,
    { opacity: 0.72, y: 4 },
    {
      opacity: 1,
      y: 0,
      duration: 0.28,
      ease: "power2.out",
      clearProps: "transform,opacity",
    },
  );
}
