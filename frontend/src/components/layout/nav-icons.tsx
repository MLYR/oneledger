"use client";
// 洞见账顶栏 5 枚主导航方向 C 图标（总览 / 统计 / 投资 / 账户 / 记账，与移动端底栏同源）。

interface NavGlyphProps {
  className?: string;
}

function makeNavGlyph(strokes: readonly string[], dots: readonly (readonly [number, number, number])[]) {
  return function NavGlyph({ className = "h-3.5 w-3.5" }: NavGlyphProps) {
    return (
      <svg
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.85}
        strokeLinecap="round"
        strokeLinejoin="round"
        className={className}
        aria-hidden="true"
      >
        {strokes.map((d, i) => (
          <path key={i} d={d} />
        ))}
        {dots.map(([cx, cy, r], i) => (
          <circle key={`d-${i}`} cx={cx} cy={cy} r={r} fill="currentColor" stroke="none" />
        ))}
      </svg>
    );
  };
}

export const NavOverviewIcon = makeNavGlyph(
  [
    "M7.7 3.5 H16.3 A4.2 4.2 0 0 1 20.5 7.7 V16.3 A4.2 4.2 0 0 1 16.3 20.5 H7.7 A4.2 4.2 0 0 1 3.5 16.3 V7.7 A4.2 4.2 0 0 1 7.7 3.5 Z",
    "M8 16.5V13.2",
    "M12 16.5V8.8",
    "M16 16.5V11",
  ],
  [[8, 9, 1.35]],
);

export const NavTrendsIcon = makeNavGlyph(
  [
    "M4.2 19.6H19.8",
    "M6.5 12.6 H7.3 A1.1 1.1 0 0 1 8.4 13.7 V18.5 A1.1 1.1 0 0 1 7.3 19.6 H6.5 A1.1 1.1 0 0 1 5.4 18.5 V13.7 A1.1 1.1 0 0 1 6.5 12.6 Z",
    "M11.6 6.2 H12.4 A1.1 1.1 0 0 1 13.5 7.3 V18.5 A1.1 1.1 0 0 1 12.4 19.6 H11.6 A1.1 1.1 0 0 1 10.5 18.5 V7.3 A1.1 1.1 0 0 1 11.6 6.2 Z",
    "M16.7 9.8 H17.5 A1.1 1.1 0 0 1 18.6 10.9 V18.5 A1.1 1.1 0 0 1 17.5 19.6 H16.7 A1.1 1.1 0 0 1 15.6 18.5 V10.9 A1.1 1.1 0 0 1 16.7 9.8 Z",
  ],
  [[6.9, 9.2, 1.35]],
);

export const NavInvestIcon = makeNavGlyph(
  ["M4 4.2V18A2 2 0 0 0 6 20H20", "M7.5 15.2L11.2 11.2L14.2 14L18.4 8.8"],
  [[19.4, 7.4, 1.5]],
);

export const NavAccountsIcon = makeNavGlyph(
  [
    "M6.2 5.2 H17.8 A3.2 3.2 0 0 1 21 8.4 V15.8 A3.2 3.2 0 0 1 17.8 19 H6.2 A3.2 3.2 0 0 1 3 15.8 V8.4 A3.2 3.2 0 0 1 6.2 5.2 Z",
    "M3.2 9.8H20.8",
  ],
  [[16.4, 14.4, 1.5]],
);

export const NavLedgerIcon = makeNavGlyph(
  [
    "M7.2 3 H16.8 A3 3 0 0 1 19.8 6 V18 A3 3 0 0 1 16.8 21 H7.2 A3 3 0 0 1 4.2 18 V6 A3 3 0 0 1 7.2 3 Z",
    "M8.2 3.2V20.8",
    "M11.4 8.5H16.8",
    "M11.4 12.2H16.8",
    "M11.4 15.8H14",
  ],
  [[16.4, 15.8, 1.15]],
);
