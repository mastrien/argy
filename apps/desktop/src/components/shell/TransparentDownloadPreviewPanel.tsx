import { Trash2 } from "lucide-react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothAnimatedStepper } from "@/components/smoothui/SmoothAnimatedStepper";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothProgressBar } from "@/components/smoothui/SmoothProgressBar";

export type TransparentPreviewState =
  | "empty"
  | "loading"
  | "progress"
  | "error"
  | "completed";

export interface TransparentDownloadPreviewPanelProps {
  previewState: TransparentPreviewState;
  sectionLabel: string;
}

export function TransparentDownloadPreviewPanel({
  previewState,
  sectionLabel,
}: TransparentDownloadPreviewPanelProps) {
  if (previewState === "error") {
    return (
      <SmoothAlert
        description="O link informado apontava para application/pdf e a operação foi cancelada antes de baixar."
        title="Download cancelado: o link do Google Drive não é um vídeo"
        variant="destructive"
      />
    );
  }

  if (previewState === "empty") {
    return (
      <section className="flex flex-1 items-center justify-center rounded-2xl border border-dashed border-border bg-card/50 p-10 text-center">
        <div className="max-w-md space-y-1.5">
          <p className="text-sm font-medium text-foreground">
            Nenhum item em {sectionLabel.toLowerCase()} ainda
          </p>
          <p className="text-xs text-muted-foreground">
            Cole um link do YouTube ou vídeo público do Google Drive acima para iniciar a extração transparente.
          </p>
        </div>
      </section>
    );
  }

  const isCompleted = previewState === "completed";

  return (
    <section className="flex flex-col gap-4 rounded-2xl border border-border bg-card p-5">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex items-center gap-2">
          <SmoothBadge variant={isCompleted ? "success" : "warning"}>
            {isCompleted ? "Concluído" : "Temporário visível"}
          </SmoothBadge>
          <span className="font-mono text-xs text-muted-foreground">
            tmp_video_drive_409.mp4 → MP3 320 kbps
          </span>
        </div>
        <span className="inline-flex items-center gap-1 text-xs text-muted-foreground">
          <Trash2 className="size-3.5" />
          {isCompleted
            ? "Temporário apagado"
            : "Será apagado após extração"}
        </span>
      </div>

      <SmoothProgressBar
        indeterminate={previewState === "loading"}
        label={
          isCompleted
            ? "Extração finalizada e arquivo temporário removido"
            : "Extraindo áudio com ffmpeg"
        }
        showPercentage
        tone={isCompleted ? "success" : "brand"}
        value={isCompleted ? 100 : 62}
      />

      <SmoothAnimatedStepper
        steps={[
          {
            id: "probe",
            label: "Validar vídeo",
            detail: "video/mp4 • 26m",
            status: "completed",
          },
          {
            id: "tmp",
            label: "Vídeo temporário",
            detail: "tmp_video_drive_409.mp4",
            status: "completed",
          },
          {
            id: "convert",
            label: "Converter áudio",
            detail: "MP3 320 kbps + capa",
            status: isCompleted ? "completed" : "active",
          },
          {
            id: "cleanup",
            label: "Apagar temporário",
            detail: isCompleted ? "Exclusão confirmada" : "Aguardando fim",
            status: isCompleted ? "completed" : "pending",
          },
        ]}
      />
    </section>
  );
}
