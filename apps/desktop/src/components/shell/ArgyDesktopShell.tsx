import { Disc3, Mic, Trash2 } from "lucide-react";
import { type ReactNode, useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothAnimatedStepper } from "@/components/smoothui/SmoothAnimatedStepper";
import { SmoothAnimatedTabs } from "@/components/smoothui/SmoothAnimatedTabs";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothProgressBar } from "@/components/smoothui/SmoothProgressBar";
import {
  DESKTOP_NAVIGATION_ITEMS,
  type DesktopNavigationSection,
} from "@/domain/formatDurationTimestamp";
import {
  DesktopPlayerDockPreview,
  type PreviewPlayerTrack,
} from "./DesktopPlayerDockPreview";
import { DesktopQuickCaptureBar } from "./DesktopQuickCaptureBar";
import { DesktopSidebarNav } from "./DesktopSidebarNav";

export type ShellPreviewState = "empty" | "loading" | "progress" | "error" | "completed";

export interface ArgyDesktopShellProps {
  initialSection?: DesktopNavigationSection;
  previewState?: ShellPreviewState;
  bannerAlert?: ReactNode;
  activeDownloadsCount?: number;
  previewTrack?: PreviewPlayerTrack;
  onSubmitUrl?: (url: string, sourceKind: "youtube" | "google-drive") => void;
  onTogglePlay?: () => void;
  onSeekTrack?: (nextSeconds: number) => void;
}

export function ArgyDesktopShell({
  initialSection = "downloads",
  previewState = "progress",
  bannerAlert,
  activeDownloadsCount = 1,
  previewTrack,
  onSubmitUrl,
  onTogglePlay,
  onSeekTrack,
}: ArgyDesktopShellProps) {
  const [activeSection, setActiveSection] =
    useState<DesktopNavigationSection>(initialSection);
  const [libraryFilter, setLibraryFilter] = useState<"all" | "music" | "podcast">("all");
  const currentNav =
    DESKTOP_NAVIGATION_ITEMS.find((item) => item.id === activeSection) ??
    DESKTOP_NAVIGATION_ITEMS[0];

  return (
    <div className="flex min-h-screen flex-col bg-background text-foreground">
      <div className="flex flex-1 overflow-hidden">
        <DesktopSidebarNav
          activeDownloadsCount={activeDownloadsCount}
          activeSection={activeSection}
          onSelectSection={setActiveSection}
        />

        <main className="flex flex-1 flex-col gap-5 overflow-y-auto p-6">
          {bannerAlert}

          <DesktopQuickCaptureBar
            isSubmitting={previewState === "loading"}
            onSubmitUrl={onSubmitUrl}
          />

          <header className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h1 className="text-xl font-semibold tracking-tight">
                {currentNav?.label}
              </h1>
              <p className="text-xs text-muted-foreground">
                {currentNav?.description}
              </p>
            </div>
            <SmoothAnimatedTabs
              activeId={libraryFilter}
              ariaLabel="Filtro de categoria"
              items={[
                { id: "all", label: "Tudo" },
                { id: "music", label: "Músicas", icon: <Disc3 className="size-3.5" /> },
                { id: "podcast", label: "Podcasts", icon: <Mic className="size-3.5" /> },
              ]}
              onChange={setLibraryFilter}
            />
          </header>

          {previewState === "error" ? (
            <SmoothAlert
              description="O link informado apontava para application/pdf e a operação foi cancelada antes de baixar."
              title="Download cancelado: o link do Google Drive não é um vídeo"
              variant="destructive"
            />
          ) : null}

          {previewState === "empty" ? (
            <section className="flex flex-1 items-center justify-center rounded-2xl border border-dashed border-border bg-card/50 p-10 text-center">
              <div className="max-w-md space-y-1.5">
                <p className="text-sm font-medium text-foreground">
                  Nenhum item em {currentNav?.label.toLowerCase()} ainda
                </p>
                <p className="text-xs text-muted-foreground">
                  Cole um link do YouTube ou vídeo público do Google Drive acima para iniciar a extração transparente.
                </p>
              </div>
            </section>
          ) : (
            <section className="flex flex-col gap-4 rounded-2xl border border-border bg-card p-5">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div className="flex items-center gap-2">
                  <SmoothBadge variant={previewState === "completed" ? "success" : "warning"}>
                    {previewState === "completed" ? "Concluído" : "Temporário visível"}
                  </SmoothBadge>
                  <span className="font-mono text-xs text-muted-foreground">
                    tmp_video_drive_409.mp4 → MP3 320 kbps
                  </span>
                </div>
                <span className="inline-flex items-center gap-1 text-xs text-muted-foreground">
                  <Trash2 className="size-3.5" />
                  {previewState === "completed"
                    ? "Temporário apagado"
                    : "Será apagado após extração"}
                </span>
              </div>

              <SmoothProgressBar
                indeterminate={previewState === "loading"}
                label={
                  previewState === "completed"
                    ? "Extração finalizada e arquivo temporário removido"
                    : "Extraindo áudio com ffmpeg"
                }
                showPercentage
                tone={previewState === "completed" ? "success" : "brand"}
                value={previewState === "completed" ? 100 : 62}
              />

              <SmoothAnimatedStepper
                steps={[
                  { id: "probe", label: "Validar vídeo", detail: "video/mp4 • 26m", status: "completed" },
                  { id: "tmp", label: "Vídeo temporário", detail: "tmp_video_drive_409.mp4", status: "completed" },
                  {
                    id: "convert",
                    label: "Converter áudio",
                    detail: "MP3 320 kbps + capa",
                    status: previewState === "completed" ? "completed" : "active",
                  },
                  {
                    id: "cleanup",
                    label: "Apagar temporário",
                    detail: previewState === "completed" ? "Exclusão confirmada" : "Aguardando fim",
                    status: previewState === "completed" ? "completed" : "pending",
                  },
                ]}
              />
            </section>
          )}
        </main>
      </div>

      <DesktopPlayerDockPreview
        onSeek={onSeekTrack}
        onTogglePlay={onTogglePlay}
        track={previewTrack}
      />
    </div>
  );
}
