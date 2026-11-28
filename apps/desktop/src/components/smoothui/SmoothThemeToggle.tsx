import { Moon, Sun } from "lucide-react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { useDesktopThemeMode } from "@/components/theme/ThemeModeProvider";
import { mergeClassNames } from "@/lib/mergeClassNames";

export interface SmoothThemeToggleProps {
  className?: string;
  showLabel?: boolean;
}

export function SmoothThemeToggle({
  className,
  showLabel = true,
}: SmoothThemeToggleProps) {
  const { themeMode, toggleThemeMode } = useDesktopThemeMode();
  const shouldReduceMotion = useReducedMotion();
  const isDark = themeMode === "dark";

  return (
    <button
      aria-label={
        isDark ? "Alternar para tema claro" : "Alternar para tema escuro"
      }
      className={mergeClassNames(
        "inline-flex cursor-pointer items-center justify-center gap-2 rounded-lg border border-border bg-card px-3 py-1.5 text-xs font-medium text-foreground shadow-xs transition-colors hover:bg-secondary focus-visible:outline-2 focus-visible:outline-ring focus-visible:outline-offset-2 active:scale-[0.98] motion-reduce:active:scale-100",
        className,
      )}
      onClick={toggleThemeMode}
      type="button"
    >
      <span className="relative flex size-4 items-center justify-center overflow-hidden">
        <AnimatePresence initial={false} mode="wait">
          <motion.span
            animate={{ opacity: 1, rotate: 0, scale: 1 }}
            className="flex items-center justify-center"
            exit={
              shouldReduceMotion
                ? { opacity: 0 }
                : { opacity: 0, rotate: 45, scale: 0.7 }
            }
            initial={
              shouldReduceMotion
                ? { opacity: 1 }
                : { opacity: 0, rotate: -45, scale: 0.7 }
            }
            key={themeMode}
            transition={
              shouldReduceMotion ? { duration: 0 } : { duration: 0.16 }
            }
          >
            {isDark ? (
              <Sun className="size-3.5 text-amber" />
            ) : (
              <Moon className="size-3.5 text-blue" />
            )}
          </motion.span>
        </AnimatePresence>
      </span>
      {showLabel ? (
        <span>{isDark ? "Tema escuro" : "Tema claro"}</span>
      ) : null}
    </button>
  );
}
