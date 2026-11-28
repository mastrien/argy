import type { ComponentProps, ReactNode } from "react";
import { mergeClassNames } from "@/lib/mergeClassNames";

export type SmoothBadgeVariant =
  | "default"
  | "secondary"
  | "outline"
  | "destructive"
  | "success"
  | "warning";

export type SmoothBadgeSize = "sm" | "md";

export interface SmoothBadgeProps
  extends Omit<ComponentProps<"span">, "children"> {
  children?: ReactNode;
  size?: SmoothBadgeSize;
  variant?: SmoothBadgeVariant;
}

const BADGE_VARIANT_CLASS: Record<SmoothBadgeVariant, string> = {
  default: "border-transparent bg-primary text-primary-foreground",
  destructive:
    "border-transparent bg-destructive/15 text-destructive-ink dark:bg-destructive/25",
  outline: "border-foreground/25 bg-transparent text-foreground",
  secondary: "border-transparent bg-secondary text-secondary-foreground",
  success:
    "border-transparent bg-emerald-500/15 text-emerald-700 dark:text-emerald-400",
  warning:
    "border-transparent bg-amber-500/15 text-amber-800 dark:text-amber-400",
};

const BADGE_SIZE_CLASS: Record<SmoothBadgeSize, string> = {
  md: "h-6 gap-1 px-2.5 text-xs",
  sm: "h-5 gap-1 px-2 text-[11px]",
};

export function SmoothBadge({
  children,
  className,
  size = "md",
  variant = "default",
  ...props
}: SmoothBadgeProps) {
  return (
    <span
      className={mergeClassNames(
        "inline-flex w-fit shrink-0 items-center justify-center whitespace-nowrap rounded-full border font-medium transition-colors duration-200 [&_svg]:pointer-events-none [&_svg]:size-3",
        BADGE_SIZE_CLASS[size],
        BADGE_VARIANT_CLASS[variant],
        className,
      )}
      data-slot="badge"
      data-variant={variant}
      {...props}
    >
      {children}
    </span>
  );
}
