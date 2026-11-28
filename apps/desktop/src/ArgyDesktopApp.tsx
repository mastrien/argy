import { Moon, Radio, Sun } from "lucide-react";
import { SmoothBadge } from "./components/smoothui/SmoothBadge";
import { SmoothButton } from "./components/smoothui/SmoothButton";
import {
  ThemeModeProvider,
  useDesktopThemeMode,
} from "./components/theme/ThemeModeProvider";

export type FoundationStatus = "empty" | "loading" | "ready" | "error";

export interface ArgyDesktopAppProps {
  foundationStatus?: FoundationStatus;
  statusDetail?: string;
}

function DesktopFoundationSurface({
  foundationStatus = "ready",
  statusDetail,
}: ArgyDesktopAppProps) {
  const { themeMode, toggleThemeMode } = useDesktopThemeMode();

  const statusBadge = {
    empty: { label: "Biblioteca vazia", variant: "outline" as const },
    loading: { label: "Verificando sidecars", variant: "warning" as const },
    ready: { label: "Desktop pronto", variant: "success" as const },
    error: { label: "Falha de inicialização", variant: "destructive" as const },
  }[foundationStatus];

  return (
    <main className="min-h-screen bg-background px-6 py-8 text-foreground">
      <div className="mx-auto flex max-w-4xl flex-col gap-6 rounded-2xl border border-border bg-card p-6 shadow-sm">
        <header className="flex flex-wrap items-center justify-between gap-4 border-b border-border pb-4">
          <div className="flex items-center gap-3">
            <span className="flex size-10 items-center justify-center rounded-xl bg-brand/15 text-brand">
              <Radio className="size-5" />
            </span>
            <div>
              <h1 className="text-lg font-semibold tracking-tight">Argy</h1>
              <p className="text-xs text-muted-foreground">
                Biblioteca local de áudio e podcasts
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2">
            <SmoothBadge variant={statusBadge.variant}>
              {statusBadge.label}
            </SmoothBadge>
            <SmoothButton
              onClick={toggleThemeMode}
              prefix={themeMode === "dark" ? <Sun /> : <Moon />}
              size="sm"
              variant="outline"
            >
              {themeMode === "dark" ? "Tema claro" : "Tema escuro"}
            </SmoothButton>
          </div>
        </header>

        <section className="flex flex-col gap-2">
          <p className="text-sm text-muted-foreground">
            {statusDetail ??
              "Base Desktop configurada com Tauri v2, React, SmoothUI e Storybook."}
          </p>
          <div className="flex flex-wrap gap-2 pt-2">
            <SmoothButton
              color="accent"
              loading={foundationStatus === "loading"}
              variant="candy"
            >
              Novo download
            </SmoothButton>
            <SmoothButton variant="soft">Abrir biblioteca</SmoothButton>
          </div>
        </section>
      </div>
    </main>
  );
}

export function ArgyDesktopApp(props: ArgyDesktopAppProps) {
  return (
    <ThemeModeProvider>
      <DesktopFoundationSurface {...props} />
    </ThemeModeProvider>
  );
}
