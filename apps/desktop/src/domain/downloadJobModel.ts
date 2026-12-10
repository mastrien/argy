import type { SmoothStepperStep } from "@/components/smoothui/SmoothAnimatedStepper";
import type {
  AudioBitrateKbps,
  AudioOutputFormat,
  MediaCategory,
  MediaSourceProvider,
} from "./mediaCategorization";

export type DownloadJobStage =
  | "queued"
  | "validating_source"
  | "downloading_temp_video"
  | "converting_audio"
  | "cleaning_temp_video"
  | "completed"
  | "cancelled"
  | "failed";

export interface DownloadJobRecord {
  id: string;
  sourceUrl: string;
  sourceProvider: MediaSourceProvider;
  title: string;
  author: string;
  audioFormat: AudioOutputFormat;
  bitrateKbps: number;
  manualCategory: MediaCategory | null;
  stage: DownloadJobStage;
  progressPercent: number;
  tempVideoPath: string | null;
  tempVideoBytes: number | null;
  tempVideoDeleted: boolean;
  statusMessage: string;
  cancellationReason: string | null;
  resultMediaId: string | null;
  createdAtEpochMs: number;
  updatedAtEpochMs: number;
}

export interface DownloadJobAuditEvent {
  id: number;
  jobId: string;
  stage: DownloadJobStage;
  message: string;
  createdAtEpochMs: number;
}

export interface EnqueueDownloadInput {
  url: string;
  audioFormat?: AudioOutputFormat;
  bitrateKbps?: AudioBitrateKbps;
  manualCategory?: MediaCategory;
}

export function isActiveDownloadStage(stage: DownloadJobStage): boolean {
  return (
    stage === "queued" ||
    stage === "validating_source" ||
    stage === "downloading_temp_video" ||
    stage === "converting_audio" ||
    stage === "cleaning_temp_video"
  );
}

export function hasRetainedTempVideo(job: DownloadJobRecord): boolean {
  return job.stage === "failed" && Boolean(job.tempVideoPath) && !job.tempVideoDeleted;
}

export function countActiveDownloadJobs(
  jobs: readonly DownloadJobRecord[],
): number {
  return jobs.filter((job) => isActiveDownloadStage(job.stage)).length;
}

export function formatBytesCompact(bytes: number | null): string {
  if (bytes === null || !Number.isFinite(bytes) || bytes <= 0) {
    return "0 B";
  }
  const megabytes = bytes / (1024 * 1024);
  if (megabytes >= 1) {
    return `${megabytes.toFixed(1)} MB`;
  }
  const kilobytes = bytes / 1024;
  if (kilobytes >= 1) {
    return `${Math.round(kilobytes)} KB`;
  }
  return `${Math.round(bytes)} B`;
}

export function buildDownloadJobStepperSteps(
  job: DownloadJobRecord,
): SmoothStepperStep[] {
  const isCancelled = job.stage === "cancelled";
  const isFailed = job.stage === "failed";
  const isCompleted = job.stage === "completed";
  const hasTemp = Boolean(job.tempVideoPath);

  return [
    {
      id: "validate",
      label: "Validar origem",
      detail: isCancelled
        ? (job.cancellationReason ?? "Cancelado")
        : job.sourceProvider === "youtube"
          ? "YouTube verificado"
          : "Drive público verificado",
      status: isCancelled
        ? "cancelled"
        : job.stage === "validating_source"
          ? "active"
          : job.stage === "queued"
            ? "pending"
            : "completed",
    },
    {
      id: "temp-video",
      label: "Vídeo temporário",
      detail: hasTemp
        ? formatBytesCompact(job.tempVideoBytes)
        : isCancelled
          ? "Não baixado"
          : "Aguardando",
      status:
        job.stage === "downloading_temp_video"
          ? "active"
          : hasTemp
            ? "completed"
            : isCancelled
              ? "cancelled"
              : "pending",
    },
    {
      id: "convert",
      label: `Extrair ${job.audioFormat.toUpperCase()}`,
      detail:
        job.audioFormat === "flac" ? "Lossless" : `${job.bitrateKbps} kbps`,
      status:
        job.stage === "converting_audio"
          ? "active"
          : isCompleted
            ? "completed"
            : isFailed
              ? "error"
              : isCancelled
                ? "cancelled"
                : "pending",
    },
    {
      id: "cleanup",
      label: "Apagar temporário",
      detail: job.tempVideoDeleted
        ? "Exclusão confirmada"
        : hasTemp
          ? "Em disco"
          : "Sem temporários",
      status: job.tempVideoDeleted
        ? "completed"
        : job.stage === "cleaning_temp_video"
          ? "active"
          : isCompleted || isCancelled
            ? "completed"
            : "pending",
    },
  ];
}
