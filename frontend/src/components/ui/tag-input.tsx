"use client";
// 流水标签输入组件：支持回车/逗号拆分录入、退格删标签与常用标签一键点选。

import { useMemo, useState } from "react";
import { Hash, Plus, X } from "lucide-react";

const DEFAULT_TAG_SUGGESTIONS = ["报销", "出差", "旅行", "人情", "固定"];

interface TagInputProps {
  value: string[];
  onChange: (next: string[]) => void;
  suggestions?: string[];
  placeholder?: string;
  maxTags?: number;
  compact?: boolean;
}

function normalizeTag(raw: string): string {
  return raw.replace(/^[#＃\s]+/, "").trim().slice(0, 24);
}

export function TagInput({
  value,
  onChange,
  suggestions = [],
  placeholder = "输入标签后回车（如 报销、旅行）",
  maxTags = 10,
  compact = false,
}: TagInputProps) {
  const [draft, setDraft] = useState("");

  const addTag = (raw: string) => {
    const cleaned = normalizeTag(raw);
    if (!cleaned) return;
    if (value.includes(cleaned) || value.length >= maxTags) {
      setDraft("");
      return;
    }
    onChange([...value, cleaned]);
    setDraft("");
  };

  const removeTag = (tag: string) => {
    onChange(value.filter((t) => t !== tag));
  };

  const quickSuggestions = useMemo(() => {
    const merged: string[] = [];
    for (const raw of [...suggestions, ...DEFAULT_TAG_SUGGESTIONS]) {
      const cleaned = normalizeTag(raw);
      if (!cleaned || cleaned === "transfer" || cleaned === "recurring") continue;
      if (value.includes(cleaned) || merged.includes(cleaned)) continue;
      merged.push(cleaned);
      if (merged.length >= 5) break;
    }
    return merged;
  }, [suggestions, value]);

  return (
    <div className={compact ? "space-y-1.5" : "space-y-2"}>
      <div className="ol-input flex min-h-9 flex-wrap items-center gap-1.5 px-2.5 py-1.5 focus-within:border-primary focus-within:shadow-[var(--input-focus-ring)]">
        <Hash className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
        {value.map((tag) => (
          <span
            key={tag}
            className="ol-badge ol-badge-accent inline-flex items-center gap-1 py-0.5 pr-1 pl-2 text-[11px]"
          >
            <span>{tag}</span>
            <button
              type="button"
              aria-label={`移除标签 ${tag}`}
              onClick={() => removeTag(tag)}
              className="rounded-full p-0.5 hover:bg-surface-hover"
            >
              <X className="h-2.5 w-2.5" aria-hidden="true" />
            </button>
          </span>
        ))}
        {value.length < maxTags ? (
          <input
            type="text"
            value={draft}
            onChange={(e) => {
              const nextVal = e.target.value;
              if (nextVal.includes(",") || nextVal.includes("，")) {
                const parts = nextVal.split(/[,，]/);
                const last = parts.pop() ?? "";
                const toAdd = parts.map(normalizeTag).filter(Boolean);
                if (toAdd.length > 0) {
                  const uniqueNext = [...value];
                  for (const t of toAdd) {
                    if (!uniqueNext.includes(t) && uniqueNext.length < maxTags) {
                      uniqueNext.push(t);
                    }
                  }
                  onChange(uniqueNext);
                }
                setDraft(last);
              } else {
                setDraft(nextVal);
              }
            }}
            onKeyDown={(e) => {
              if (e.key === "Enter") {
                e.preventDefault();
                addTag(draft);
              } else if (e.key === "Backspace" && !draft && value.length > 0) {
                onChange(value.slice(0, -1));
              }
            }}
            onBlur={() => {
              if (draft.trim()) addTag(draft);
            }}
            placeholder={value.length === 0 ? placeholder : "继续添加..."}
            aria-label="添加标签"
            className="min-w-[110px] flex-1 bg-transparent text-xs text-foreground outline-none placeholder:text-muted-foreground/70"
          />
        ) : null}
      </div>

      {quickSuggestions.length > 0 ? (
        <div className="flex flex-wrap items-center gap-1.5">
          {quickSuggestions.map((tag) => (
            <button
              key={tag}
              type="button"
              onClick={() => addTag(tag)}
              className="inline-flex items-center gap-0.5 rounded-full border border-border bg-surface-subtle px-2 py-0.5 text-[11px] text-muted-foreground transition-colors hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink"
            >
              <Plus className="h-2.5 w-2.5" aria-hidden="true" />
              <span>{tag}</span>
            </button>
          ))}
        </div>
      ) : null}
    </div>
  );
}
