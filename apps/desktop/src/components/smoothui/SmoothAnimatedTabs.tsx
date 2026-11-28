import { motion, useReducedMotion } from "motion/react";
import { type KeyboardEvent, type ReactNode, useId, useRef } from "react";
import { mergeClassNames } from "@/lib/mergeClassNames";

export interface SmoothTabItem<T extends string = string> {
  id: T;
  label: string;
  icon?: ReactNode;
  badgeCount?: number;
  disabled?: boolean;
}

export interface SmoothAnimatedTabsProps<T extends string = string> {
  items: readonly SmoothTabItem<T>[];
  activeId: T;
  onChange: (nextId: T) => void;
  ariaLabel?: string;
  className?: string;
}

export function SmoothAnimatedTabs<T extends string>({
  items,
  activeId,
  onChange,
  ariaLabel = "Seções",
  className,
}: SmoothAnimatedTabsProps<T>) {
  const layoutGroupId = useId();
  const shouldReduceMotion = useReducedMotion();
  const tabRefs = useRef<Array<HTMLButtonElement | null>>([]);

  function focusAndSelectTab(targetIndex: number) {
    const item = items[targetIndex];
    if (!item || item.disabled) {
      return;
    }
    tabRefs.current[targetIndex]?.focus();
    onChange(item.id);
  }

  function handleKeyDown(event: KeyboardEvent<HTMLButtonElement>, index: number) {
    const enabledIndices = items
      .map((item, idx) => (item.disabled ? -1 : idx))
      .filter((idx) => idx >= 0);

    if (enabledIndices.length === 0) {
      return;
    }

    const currentPos = enabledIndices.indexOf(index);
    if (event.key === "ArrowRight") {
      event.preventDefault();
      const nextIdx = enabledIndices[(currentPos + 1) % enabledIndices.length];
      if (nextIdx !== undefined) {
        focusAndSelectTab(nextIdx);
      }
    } else if (event.key === "ArrowLeft") {
      event.preventDefault();
      const prevIdx =
        enabledIndices[
          (currentPos - 1 + enabledIndices.length) % enabledIndices.length
        ];
      if (prevIdx !== undefined) {
        focusAndSelectTab(prevIdx);
      }
    } else if (event.key === "Home") {
      event.preventDefault();
      if (enabledIndices[0] !== undefined) {
        focusAndSelectTab(enabledIndices[0]);
      }
    } else if (event.key === "End") {
      event.preventDefault();
      const lastIdx = enabledIndices[enabledIndices.length - 1];
      if (lastIdx !== undefined) {
        focusAndSelectTab(lastIdx);
      }
    }
  }

  return (
    <div
      aria-label={ariaLabel}
      className={mergeClassNames(
        "inline-flex flex-wrap items-center gap-1 rounded-xl border border-border bg-secondary/60 p-1",
        className,
      )}
      role="tablist"
    >
      {items.map((item, index) => {
        const isActive = item.id === activeId;
        return (
          <button
            aria-selected={isActive}
            className={mergeClassNames(
              "relative inline-flex cursor-pointer items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-medium transition-colors focus-visible:outline-2 focus-visible:outline-ring focus-visible:outline-offset-1 disabled:cursor-not-allowed disabled:opacity-45",
              isActive
                ? "text-foreground"
                : "text-muted-foreground hover:text-foreground",
            )}
            disabled={item.disabled}
            key={item.id}
            onClick={() => onChange(item.id)}
            onKeyDown={(event) => handleKeyDown(event, index)}
            ref={(el) => {
              tabRefs.current[index] = el;
            }}
            role="tab"
            tabIndex={isActive ? 0 : -1}
            type="button"
          >
            {isActive ? (
              <motion.span
                aria-hidden="true"
                className="absolute inset-0 rounded-lg border border-border bg-card shadow-xs"
                layoutId={`smooth-tab-pill-${layoutGroupId}`}
                transition={
                  shouldReduceMotion
                    ? { duration: 0 }
                    : { bounce: 0.15, duration: 0.25, type: "spring" }
                }
              />
            ) : null}
            <span className="relative z-10 inline-flex items-center gap-1.5">
              {item.icon}
              <span>{item.label}</span>
              {item.badgeCount !== undefined ? (
                <span className="rounded-full bg-muted px-1.5 py-0.5 font-mono text-[10px] leading-none text-muted-foreground">
                  {item.badgeCount}
                </span>
              ) : null}
            </span>
          </button>
        );
      })}
    </div>
  );
}
