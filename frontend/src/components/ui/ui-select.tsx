"use client";
// 业务统一单选下拉组件：透明映射 "" ↔ "__OL_EMPTY__"，规避 Radix SelectItem 禁止空字符串的限制。

import * as React from "react";
import {
  Select,
  SelectContent,
  SelectGroup,
  SelectItem,
  SelectLabel,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { cn } from "@/lib/utils";

// Radix SelectItem 禁止传空字符串 value=""，通过占位符常量双向映射保证筛选“全部”可用
export const EMPTY_SELECT_VALUE = "__OL_EMPTY__";

export interface UiSelectOption {
  value: string;
  label: string;
  group?: string;
  disabled?: boolean;
}

interface UiSelectProps {
  value: string;
  onValueChange: (value: string) => void;
  options: UiSelectOption[];
  placeholder?: string;
  ariaLabel?: string;
  disabled?: boolean;
  className?: string;
  triggerClassName?: string;
  size?: "sm" | "md";
}

function encodeVal(v: string): string {
  return v === "" ? EMPTY_SELECT_VALUE : v;
}

function decodeVal(v: string): string {
  return v === EMPTY_SELECT_VALUE ? "" : v;
}

export function UiSelect({
  value,
  onValueChange,
  options,
  placeholder = "请选择",
  ariaLabel,
  disabled = false,
  className,
  triggerClassName,
  size = "md",
}: UiSelectProps) {
  const hasGroups = options.some((o) => Boolean(o.group));
  const grouped = React.useMemo(() => {
    if (!hasGroups) return null;
    const ungrouped: UiSelectOption[] = [];
    const groups = new Map<string, UiSelectOption[]>();
    for (const opt of options) {
      if (!opt.group) {
        ungrouped.push(opt);
      } else {
        const list = groups.get(opt.group) ?? [];
        list.push(opt);
        groups.set(opt.group, list);
      }
    }
    return { ungrouped, groups: Array.from(groups.entries()) };
  }, [options, hasGroups]);

  const encodedValue = encodeVal(value);
  const validValues = React.useMemo(
    () => new Set(options.map((o) => encodeVal(o.value))),
    [options],
  );
  const selectValue = validValues.has(encodedValue) ? encodedValue : undefined;

  return (
    <div className={cn("min-w-0", className)}>
      <Select
        value={selectValue}
        onValueChange={(next) => onValueChange(decodeVal(next))}
        disabled={disabled}
      >
        <SelectTrigger
          aria-label={ariaLabel}
          className={cn(size === "sm" ? "h-8 text-xs" : "h-9 text-xs", triggerClassName)}
        >
          <SelectValue placeholder={placeholder} />
        </SelectTrigger>
        <SelectContent>
          {grouped ? (
            <>
              {grouped.ungrouped.map((opt) => (
                <SelectItem
                  key={encodeVal(opt.value)}
                  value={encodeVal(opt.value)}
                  disabled={opt.disabled}
                >
                  {opt.label}
                </SelectItem>
              ))}
              {grouped.groups.map(([groupName, items]) => (
                <SelectGroup key={groupName}>
                  <SelectLabel>{groupName}</SelectLabel>
                  {items.map((opt) => (
                    <SelectItem
                      key={encodeVal(opt.value)}
                      value={encodeVal(opt.value)}
                      disabled={opt.disabled}
                    >
                      {opt.label}
                    </SelectItem>
                  ))}
                </SelectGroup>
              ))}
            </>
          ) : (
            options.map((opt) => (
              <SelectItem
                key={encodeVal(opt.value)}
                value={encodeVal(opt.value)}
                disabled={opt.disabled}
              >
                {opt.label}
              </SelectItem>
            ))
          )}
        </SelectContent>
      </Select>
    </div>
  );
}
