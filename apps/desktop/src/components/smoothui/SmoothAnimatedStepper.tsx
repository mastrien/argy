import { AlertCircle, Ban, CheckCircle2, Clock, Loader2 } from "lucide-react";
import { mergeClassNames } from "@/lib/mergeClassNames";

export type StepperStepStatus =
  | "pending"
  | "active"
  | "completed"
  | "cancelled"
  | "error";

export interface SmoothStepperStep {
  id: string;
  label: string;
  detail?: string;
  status: StepperStepStatus;
}

export interface SmoothAnimatedStepperProps {
  steps: readonly SmoothStepperStep[];
  orientation?: "horizontal" | "vertical";
  className?: string;
}

const STATUS_BADGE_CLASS: Record<StepperStepStatus, string> = {
  pending: "border-border bg-secondary text-muted-foreground",
  active: "border-brand/50 bg-brand/15 text-brand",
  completed: "border-green/40 bg-green/15 text-green-ink",
  cancelled: "border-amber/40 bg-amber/15 text-amber-ink",
  error: "border-destructive/40 bg-destructive/15 text-destructive-ink",
};

function StepStatusIcon({ status }: { status: StepperStepStatus }) {
  switch (status) {
    case "pending":
      return <Clock className="size-3.5" />;
    case "active":
      return <Loader2 className="size-3.5 animate-spin" />;
    case "completed":
      return <CheckCircle2 className="size-3.5" />;
    case "cancelled":
      return <Ban className="size-3.5" />;
    case "error":
      return <AlertCircle className="size-3.5" />;
  }
}

export function SmoothAnimatedStepper({
  steps,
  orientation = "horizontal",
  className,
}: SmoothAnimatedStepperProps) {
  return (
    <ol
      className={mergeClassNames(
        orientation === "horizontal"
          ? "grid gap-2 sm:grid-cols-2 lg:grid-cols-4"
          : "flex flex-col gap-2.5",
        className,
      )}
    >
      {steps.map((step) => (
        <li
          className="flex items-start gap-2.5 rounded-xl border border-border bg-card/80 p-3"
          data-step-status={step.status}
          key={step.id}
        >
          <span
            className={mergeClassNames(
              "mt-0.5 flex size-6 shrink-0 items-center justify-center rounded-full border",
              STATUS_BADGE_CLASS[step.status],
            )}
          >
            <StepStatusIcon status={step.status} />
          </span>
          <div className="min-w-0 flex-1">
            <p className="text-xs font-medium text-foreground">{step.label}</p>
            {step.detail ? (
              <p className="mt-0.5 truncate text-[11px] text-muted-foreground">
                {step.detail}
              </p>
            ) : null}
          </div>
        </li>
      ))}
    </ol>
  );
}
