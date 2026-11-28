import { AlertCircle, CheckCircle2, Info, TriangleAlert } from "lucide-react";
import { motion, useReducedMotion } from "motion/react";
import type { ReactNode } from "react";
import { mergeClassNames } from "@/lib/mergeClassNames";

export type SmoothAlertVariant = "info" | "success" | "warning" | "destructive";

export interface SmoothAlertProps {
  variant?: SmoothAlertVariant;
  title: string;
  description?: string;
  action?: ReactNode;
  className?: string;
}

const ALERT_CONTAINER_CLASS: Record<SmoothAlertVariant, string> = {
  info: "border-blue/30 bg-blue/10 text-foreground",
  success: "border-green/30 bg-green/10 text-foreground",
  warning: "border-amber/30 bg-amber/10 text-foreground",
  destructive: "border-destructive/35 bg-destructive/10 text-foreground",
};

const ALERT_ICON_CLASS: Record<SmoothAlertVariant, string> = {
  info: "text-blue-ink",
  success: "text-green-ink",
  warning: "text-amber-ink",
  destructive: "text-destructive-ink",
};

function AlertIcon({ variant }: { variant: SmoothAlertVariant }) {
  const iconClass = mergeClassNames("size-4 shrink-0", ALERT_ICON_CLASS[variant]);
  switch (variant) {
    case "success":
      return <CheckCircle2 className={iconClass} />;
    case "warning":
      return <TriangleAlert className={iconClass} />;
    case "destructive":
      return <AlertCircle className={iconClass} />;
    case "info":
      return <Info className={iconClass} />;
  }
}

export function SmoothAlert({
  variant = "info",
  title,
  description,
  action,
  className,
}: SmoothAlertProps) {
  const shouldReduceMotion = useReducedMotion();

  return (
    <motion.div
      animate={{ opacity: 1, y: 0 }}
      className={mergeClassNames(
        "flex flex-wrap items-center justify-between gap-3 rounded-xl border px-4 py-3 text-sm",
        ALERT_CONTAINER_CLASS[variant],
        className,
      )}
      initial={shouldReduceMotion ? false : { opacity: 0, y: -4 }}
      role="status"
      transition={shouldReduceMotion ? { duration: 0 } : { duration: 0.18 }}
    >
      <div className="flex min-w-0 flex-1 items-start gap-3">
        <span className="mt-0.5">
          <AlertIcon variant={variant} />
        </span>
        <div className="min-w-0 flex-1">
          <p className="font-medium leading-snug text-foreground">{title}</p>
          {description ? (
            <p className="mt-0.5 text-xs text-muted-foreground">
              {description}
            </p>
          ) : null}
        </div>
      </div>
      {action ? <div className="shrink-0">{action}</div> : null}
    </motion.div>
  );
}
