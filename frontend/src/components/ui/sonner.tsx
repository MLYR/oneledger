"use client";

import { Toaster as Sonner, type ToasterProps } from "sonner";
import { useThemePrefs } from "@/lib/theme";

export function Toaster(props: ToasterProps) {
  const { prefs } = useThemePrefs();
  const resolvedTheme: ToasterProps["theme"] =
    prefs.color_mode === "dark" ? "dark" : prefs.color_mode === "light" ? "light" : "system";

  return (
    <Sonner
      theme={resolvedTheme}
      richColors
      closeButton
      style={
        {
          "--normal-bg": "var(--surface)",
          "--normal-text": "var(--foreground)",
          "--normal-border": "var(--border-strong)",
          "--border-radius": "var(--radius)",
        } as React.CSSProperties
      }
      toastOptions={{
        classNames: {
          toast: "ol-dialog-panel text-xs font-sans",
          description: "text-muted-foreground text-[11px]",
        },
      }}
      {...props}
    />
  );
}
