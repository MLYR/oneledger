"use client";

export interface SegmentedOption<T extends string> {
  value: T;
  label: string;
  count?: number;
}

interface SegmentedControlProps<T extends string> {
  options: Array<SegmentedOption<T>>;
  value: T;
  onChange: (value: T) => void;
  ariaLabel: string;
  className?: string;
}

export function SegmentedControl<T extends string>({
  options,
  value,
  onChange,
  ariaLabel,
  className = "",
}: SegmentedControlProps<T>) {
  return (
    <div role="tablist" aria-label={ariaLabel} className={`ol-segmented ${className}`}>
      {options.map((opt) => {
        const active = opt.value === value;
        return (
          <button
            key={opt.value}
            type="button"
            role="tab"
            aria-selected={active}
            data-active={active ? "true" : "false"}
            onClick={() => onChange(opt.value)}
            className="ol-segmented-item"
          >
            <span>{opt.label}</span>
            {opt.count !== undefined ? (
              <span className="font-mono text-[11px] opacity-75 tabular-nums">
                ({opt.count})
              </span>
            ) : null}
          </button>
        );
      })}
    </div>
  );
}
