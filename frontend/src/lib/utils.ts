// Tailwind CSS 类名条件拼接与冲突合并工具（clsx + tailwind-merge）。
import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}
