"use client";
// Radix Dialog 侧边/底部抽屉封装：右侧抽屉使用 .ol-drawer-panel 毛玻璃面板与统一遮罩。

import * as React from "react";
import * as SheetPrimitive from "@radix-ui/react-dialog";
import { X } from "lucide-react";
import { cn } from "@/lib/utils";

const Sheet = SheetPrimitive.Root;
const SheetTrigger = SheetPrimitive.Trigger;
const SheetClose = SheetPrimitive.Close;
const SheetPortal = SheetPrimitive.Portal;

const SheetOverlay = React.forwardRef<
  React.ElementRef<typeof SheetPrimitive.Overlay>,
  React.ComponentPropsWithoutRef<typeof SheetPrimitive.Overlay>
>(({ className, ...props }, ref) => (
  <SheetPrimitive.Overlay
    ref={ref}
    className={cn("ol-overlay-backdrop fixed inset-0 z-50", className)}
    {...props}
  />
));
SheetOverlay.displayName = SheetPrimitive.Overlay.displayName;

interface SheetContentProps extends React.ComponentPropsWithoutRef<typeof SheetPrimitive.Content> {
  side?: "right" | "left" | "bottom";
}

const SIDE_CLASSES: Record<NonNullable<SheetContentProps["side"]>, string> = {
  right: "inset-y-0 right-0 h-full w-full max-w-xl border-l",
  left: "inset-y-0 left-0 h-full w-full max-w-xl border-r",
  bottom: "inset-x-0 bottom-0 max-h-[88vh] w-full border-t rounded-t-[var(--radius-lg)]",
};

const SheetContent = React.forwardRef<
  React.ElementRef<typeof SheetPrimitive.Content>,
  SheetContentProps
>(({ side = "right", className, children, ...props }, ref) => (
  <SheetPortal>
    <SheetOverlay />
    <SheetPrimitive.Content
      ref={ref}
      className={cn(
        side === "right"
          ? "ol-drawer-panel fixed z-50 flex flex-col border-border-strong p-5 text-foreground outline-none"
          : "ol-radix-pop fixed z-50 flex flex-col border-border-strong p-5 text-foreground outline-none",
        SIDE_CLASSES[side],
        className,
      )}
      style={
        side === "right"
          ? undefined
          : {
              background: "var(--dialog-glass-bg)",
              backdropFilter: "blur(var(--dialog-blur)) saturate(1.2)",
              WebkitBackdropFilter: "blur(var(--dialog-blur)) saturate(1.2)",
              boxShadow: "var(--float-shadow)",
            }
      }
      {...props}
    >
      {children}
      <SheetPrimitive.Close
        aria-label="关闭抽屉"
        className="absolute top-4 right-4 rounded-[var(--radius-sm)] p-1 text-muted-foreground transition-colors hover:bg-surface-subtle hover:text-foreground"
      >
        <X className="h-4 w-4" aria-hidden="true" />
      </SheetPrimitive.Close>
    </SheetPrimitive.Content>
  </SheetPortal>
));
SheetContent.displayName = SheetPrimitive.Content.displayName;

function SheetHeader({ className, ...props }: React.HTMLAttributes<HTMLDivElement>) {
  return <div className={cn("flex flex-col space-y-1 pr-7 text-left", className)} {...props} />;
}

const SheetTitle = React.forwardRef<
  React.ElementRef<typeof SheetPrimitive.Title>,
  React.ComponentPropsWithoutRef<typeof SheetPrimitive.Title>
>(({ className, ...props }, ref) => (
  <SheetPrimitive.Title
    ref={ref}
    className={cn("text-base font-bold tracking-[-0.015em] text-foreground", className)}
    {...props}
  />
));
SheetTitle.displayName = SheetPrimitive.Title.displayName;

const SheetDescription = React.forwardRef<
  React.ElementRef<typeof SheetPrimitive.Description>,
  React.ComponentPropsWithoutRef<typeof SheetPrimitive.Description>
>(({ className, ...props }, ref) => (
  <SheetPrimitive.Description
    ref={ref}
    className={cn("text-xs leading-relaxed text-muted-foreground", className)}
    {...props}
  />
));
SheetDescription.displayName = SheetPrimitive.Description.displayName;

export {
  Sheet,
  SheetPortal,
  SheetOverlay,
  SheetTrigger,
  SheetClose,
  SheetContent,
  SheetHeader,
  SheetTitle,
  SheetDescription,
};
