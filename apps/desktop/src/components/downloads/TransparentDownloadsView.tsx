import {
  ChevronDown,
  ChevronUp,
  HardDrive,
  History,
  RotateCcw,
  Trash2,
  Youtube,
} from "lucide-react";
import { useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothAnimatedStepper } from "@/components/smoothui/SmoothAnimatedStepper";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { SmoothProgressBar } from "@/components/smoothui/SmoothProgressBar";
import {
  buildDownloadJobStepperSteps,
  type DownloadJobAuditEvent,
  type DownloadJobRecord,
  type DownloadJobStage,
  formatBytesCompact,
  hasRetainedTempVideo,
  isActiveDownloadStage,
} from "@/domain/downloadJobModel";
import {
  type AudioBitrateKbps,
  type AudioOutputFormat,
  type MediaCategory,
  SUPPORTED_AUDIO_BITRATES,
  SUPPORTED_AUDIO_FORMATS,
} from "@/domain/mediaCategorization";

export interface TransparentDownloadsViewProps {
  jobs: readonly DownloadJobRecord[];
  eventsByJobId: Record<string, readonly DownloadJobAuditEvent[]>;
  selectedFormat: AudioOutputFormat;
  selectedBitrate: AudioBitrateKbps;
  selectedCategoryOverride?: MediaCategory;
  errorMessage?: string | null;
  onChangeFormat: (format: AudioOutputFormat) => void;
  onChangeBitrate: (bitrate: AudioBitrateKbps) => void;
  onChangeCategoryOverride: (category?: MediaCategory) => void;
  onLoadJobEvents: (jobId: string) => void;
  onRetryJob: (jobId: string) => void;
  onDiscardTempVideo: (jobId: string) => void;
}

const STAGE_BADGE: Record<
  DownloadJobStage,
  { label: string; variant: "default" | "outline" | "warning" | "success" | "destructive" }
> = {
  queued: { label: "Na fila", variant: "outline" },
  validating_source: { label: "Validando", variant: "warning" },
  downloading_temp_video: { label: "Baixando temporário", variant: "warning" },
  converting_audio: { label: "Convertendo", variant: "default" },
  cleaning_temp_video: { label: "Apagando temporário", variant: "warning" },
  completed: { label: "Concluído", variant: "success" },
  cancelled: { label: "Cancelado", variant: "destructive" },
  failed: { label: "Falhou", variant: "destructive" },
};

export function TransparentDownloadsView({
  jobs,
  eventsByJobId,
  selectedFormat,
  selectedBitrate,
  selectedCategoryOverride,
  errorMessage = null,
  onChangeFormat,
  onChangeBitrate,
  onChangeCategoryOverride,
  onLoadJobEvents,
  onRetryJob,
  onDiscardTempVideo,
}: TransparentDownloadsViewProps) {
  const [expandedJobIds, setExpandedJobIds] = useState<Record<string, boolean>>({});
  const isFlac = selectedFormat === "flac";

  function toggleHistory(jobId: string) {
    const nextOpen = !expandedJobIds[jobId];
    setExpandedJobIds((prev) => ({ ...prev, [jobId]: nextOpen }));
    if (nextOpen) {
      onLoadJobEvents(jobId);
    }
  }

  return (
    <section className="flex flex-col gap-4">
      {errorMessage ? (
        <SmoothAlert
          description={errorMessage}
          title="Algo deu errado"
          variant="destructive"
        />
      ) : null}

      <div className="grid gap-3 rounded-2xl border border-border bg-card p-4 sm:grid-cols-3">
        <label className="flex flex-col gap-1 text-xs font-medium text-foreground">
          Formato de saída
          <select
            aria-label="Formato do próximo download"
            className="h-9 rounded-xl border border-border bg-background px-2.5 text-sm"
            onChange={(event) => onChangeFormat(event.target.value as AudioOutputFormat)}
            value={selectedFormat}
          >
            {SUPPORTED_AUDIO_FORMATS.map((fmt) => (
              <option key={fmt} value={fmt}>
                {fmt.toUpperCase()}
              </option>
            ))}
          </select>
        </label>

        <label className="flex flex-col gap-1 text-xs font-medium text-foreground">
          Bitrate (kbps)
          <select
            aria-label="Bitrate do próximo download"
            className="h-9 rounded-xl border border-border bg-background px-2.5 text-sm disabled:opacity-50"
            disabled={isFlac}
            onChange={(event) => onChangeBitrate(Number(event.target.value) as AudioBitrateKbps)}
            value={selectedBitrate}
          >
            {SUPPORTED_AUDIO_BITRATES.map((kbps) => (
              <option key={kbps} value={kbps}>
                {kbps} kbps
              </option>
            ))}
          </select>
        </label>

        <label className="flex flex-col gap-1 text-xs font-medium text-foreground">
          Categoria inicial
          <select
            aria-label="Categoria do próximo download"
            className="h-9 rounded-xl border border-border bg-background px-2.5 text-sm"
            onChange={(event) => {
              const value = event.target.value;
              onChangeCategoryOverride(
                value === "auto" ? undefined : (value as MediaCategory),
              );
            }}
            value={selectedCategoryOverride ?? "auto"}
          >
            <option value="auto">Automático (&gt;20 min = Podcast)</option>
            <option value="music">Música</option>
            <option value="podcast">Podcast</option>
          </select>
        </label>
      </div>

      {jobs.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-border bg-card/60 p-10 text-center">
          <p className="text-sm font-medium text-foreground">
            Nenhum download por link na fila ou no histórico
          </p>
          <p className="mt-1 text-xs text-muted-foreground">
            Cole um link do YouTube ou vídeo público do Google Drive acima. Todos os temporários e etapas ficarão visíveis aqui.
          </p>
        </div>
      ) : (
        <ul className="flex flex-col gap-3">
          {jobs.map((job) => {
            const badge = STAGE_BADGE[job.stage];
            const isExpanded = Boolean(expandedJobIds[job.id]);
            const jobEvents = eventsByJobId[job.id] ?? [];

            return (
              <li
                className="flex flex-col gap-3 rounded-2xl border border-border bg-card p-4"
                key={job.id}
              >
                <div className="flex flex-wrap items-start justify-between gap-2">
                  <div className="min-w-0 flex-1 space-y-1">
                    <div className="flex flex-wrap items-center gap-2">
                      <SmoothBadge variant={badge.variant}>{badge.label}</SmoothBadge>
                      <SmoothBadge size="sm" variant="outline">
                        {job.sourceProvider === "youtube" ? <Youtube /> : <HardDrive />}
                        {job.sourceProvider === "youtube" ? "YouTube" : "Google Drive"}
                      </SmoothBadge>
                      <span className="font-mono text-xs text-muted-foreground">
                        {job.audioFormat.toUpperCase()}
                        {job.audioFormat === "flac" ? " Lossless" : ` • ${job.bitrateKbps} kbps`}
                      </span>
                    </div>
                    <p className="truncate text-sm font-semibold text-foreground">{job.title}</p>
                    <p className="truncate text-xs text-muted-foreground">{job.statusMessage}</p>
                  </div>

                  <SmoothButton
                    onClick={() => toggleHistory(job.id)}
                    prefix={<History />}
                    size="xs"
                    suffix={isExpanded ? <ChevronUp /> : <ChevronDown />}
                    variant="outline"
                  >
                    Histórico de etapas
                  </SmoothButton>
                </div>

                {job.stage === "cancelled" || job.stage === "failed" ? (
                  <SmoothAlert
                    description={job.cancellationReason ?? job.statusMessage}
                    title={
                      job.stage === "cancelled"
                        ? "Download cancelado antes da conversão"
                        : "Falha no processamento"
                    }
                    variant="destructive"
                  />
                ) : null}

                <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-background/60 px-3 py-2 text-xs">
                  <span className="inline-flex items-center gap-1.5 font-mono text-muted-foreground">
                    <Trash2 className="size-3.5 shrink-0" />
                    {job.tempVideoPath
                      ? `Temporário: ${job.tempVideoPath} (${formatBytesCompact(job.tempVideoBytes)})`
                      : "Nenhum vídeo temporário gravado"}
                  </span>
                  <span className="font-medium text-foreground">
                    {job.tempVideoDeleted
                      ? "Exclusão do temporário confirmada"
                      : hasRetainedTempVideo(job)
                        ? "Vídeo mantido para nova tentativa"
                        : job.tempVideoPath
                          ? "Temporário ativo no disco"
                        : "Sem resíduos"}
                  </span>
                </div>

                {hasRetainedTempVideo(job) ? (
                  <div className="flex flex-wrap gap-2">
                    <SmoothButton
                      color="accent"
                      onClick={() => onRetryJob(job.id)}
                      prefix={<RotateCcw />}
                      size="xs"
                      variant="candy"
                    >
                      Tentar novamente
                    </SmoothButton>
                    <SmoothButton
                      color="destructive"
                      onClick={() => onDiscardTempVideo(job.id)}
                      prefix={<Trash2 />}
                      size="xs"
                      variant="soft"
                    >
                      Apagar vídeo
                    </SmoothButton>
                  </div>
                ) : null}

                <SmoothProgressBar
                  indeterminate={job.stage === "validating_source"}
                  label={job.statusMessage}
                  showPercentage
                  tone={
                    job.stage === "completed"
                      ? "success"
                      : job.stage === "cancelled" || job.stage === "failed"
                        ? "destructive"
                        : "brand"
                  }
                  value={job.progressPercent}
                />

                <SmoothAnimatedStepper steps={buildDownloadJobStepperSteps(job)} />

                {isExpanded ? (
                  <div className="rounded-xl border border-border bg-background/50 p-3">
                    <p className="mb-2 text-xs font-medium text-foreground">
                      Registro transparente de etapas ({isActiveDownloadStage(job.stage) ? "ao vivo" : "finalizado"})
                    </p>
                    {jobEvents.length === 0 ? (
                      <p className="text-xs text-muted-foreground">Carregando eventos...</p>
                    ) : (
                      <ul className="space-y-1 font-mono text-[11px] text-muted-foreground">
                        {jobEvents.map((ev) => (
                          <li className="break-words whitespace-pre-wrap" key={ev.id}>
                            [{ev.stage}] {ev.message}
                          </li>
                        ))}
                      </ul>
                    )}
                  </div>
                ) : null}
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}
