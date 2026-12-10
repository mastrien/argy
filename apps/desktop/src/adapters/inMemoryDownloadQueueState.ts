import {
  type DownloadJobAuditEvent,
  type DownloadJobRecord,
  type EnqueueDownloadInput,
  hasRetainedTempVideo,
} from "@/domain/downloadJobModel";
import { detectUrlSourceKind } from "@/domain/formatDurationTimestamp";
import {
  classifyMediaCategoryByDuration,
  type DesktopAppSettings,
  type LibraryMediaItem,
} from "@/domain/mediaCategorization";

export class InMemoryDownloadQueueState {
  private jobs: DownloadJobRecord[];
  private eventsByJob = new Map<string, DownloadJobAuditEvent[]>();
  private nextJobSeq = 1;
  private nextEventSeq = 1;

  constructor(initialJobs?: readonly DownloadJobRecord[]) {
    this.jobs = [...(initialJobs ?? [])];
  }

  enqueue(
    input: EnqueueDownloadInput,
    settings: DesktopAppSettings,
    onMediaCreated: (item: LibraryMediaItem) => void,
  ): DownloadJobRecord[] {
    const sourceKind = detectUrlSourceKind(input.url);
    if (sourceKind !== "youtube" && sourceKind !== "google-drive") {
      throw new Error("Origem não suportada para download.");
    }

    const now = Date.now();
    const format = input.audioFormat ?? settings.defaultAudioFormat;
    const bitrate = input.bitrateKbps ?? settings.defaultBitrateKbps;
    const jobId = `dl-mem-${this.nextJobSeq}`;
    this.nextJobSeq += 1;

    const isNonVideoDrive =
      sourceKind === "google-drive" &&
      /(non-video|\.pdf|\.zip)/i.test(input.url);

    if (isNonVideoDrive) {
      const reason =
        "Download cancelado: o link do Google Drive não é um vídeo (Content-Type: application/pdf).";
      const cancelled: DownloadJobRecord = {
        id: jobId,
        sourceUrl: input.url,
        sourceProvider: "google-drive",
        title: "Arquivo Google Drive",
        author: "Google Drive",
        audioFormat: format,
        bitrateKbps: bitrate,
        manualCategory: input.manualCategory ?? null,
        stage: "cancelled",
        progressPercent: 10,
        tempVideoPath: null,
        tempVideoBytes: null,
        tempVideoDeleted: false,
        statusMessage: reason,
        cancellationReason: reason,
        resultMediaId: null,
        createdAtEpochMs: now,
        updatedAtEpochMs: now,
      };
      this.jobs.unshift(cancelled);
      this.pushEvent(jobId, "queued", "Tarefa adicionada à fila.", now);
      this.pushEvent(jobId, "cancelled", reason, now + 1);
      return [cancelled];
    }

    const mediaId = `media-mem-${this.nextJobSeq}`;
    const durationSeconds = input.url.includes("podcast") ? 1850 : 240;
    const category =
      input.manualCategory ?? classifyMediaCategoryByDuration(durationSeconds);
    const title =
      sourceKind === "youtube" ? "Áudio YouTube Baixado" : "Vídeo Drive Convertido";
    const author = sourceKind === "youtube" ? "YouTube" : "Google Drive";
    const tempPath = `tmp-downloads/${jobId}/temp_video.mp4`;

    onMediaCreated({
      id: mediaId,
      title,
      author,
      sourceUrl: input.url,
      sourceProvider: sourceKind,
      durationSeconds,
      category,
      isCategoryManual: input.manualCategory !== undefined,
      audioFormat: format,
      bitrateKbps: bitrate,
      filePath: `${settings.outputDirectory}/${mediaId}.${format}`,
      coverArtPath: null,
      lastPositionSeconds: 0,
      createdAtEpochMs: now,
    });

    const completed: DownloadJobRecord = {
      id: jobId,
      sourceUrl: input.url,
      sourceProvider: sourceKind,
      title,
      author,
      audioFormat: format,
      bitrateKbps: bitrate,
      manualCategory: input.manualCategory ?? null,
      stage: "completed",
      progressPercent: 100,
      tempVideoPath: tempPath,
      tempVideoBytes: 24_576_000,
      tempVideoDeleted: true,
      statusMessage: "Áudio salvo e vídeo temporário removido.",
      cancellationReason: null,
      resultMediaId: mediaId,
      createdAtEpochMs: now,
      updatedAtEpochMs: now,
    };
    this.jobs.unshift(completed);
    this.pushEvent(jobId, "queued", "Tarefa adicionada à fila.", now);
    this.pushEvent(jobId, "downloading_temp_video", "Vídeo temporário salvo (23.4 MB).", now + 1);
    this.pushEvent(jobId, "converting_audio", `Convertido para ${format.toUpperCase()}.`, now + 2);
    this.pushEvent(jobId, "cleaning_temp_video", "Vídeo temporário apagado do disco.", now + 3);
    this.pushEvent(jobId, "completed", "Áudio indexado na biblioteca SQLite.", now + 4);
    return [completed];
  }

  // Simula uma nova tentativa bem-sucedida; não cria a mídia na biblioteca.
  retry(jobId: string): void {
    this.updateRetained(jobId, {
      stage: "completed",
      progressPercent: 100,
      tempVideoDeleted: true,
      statusMessage: "Áudio salvo e vídeo temporário removido.",
    });
  }

  discardTempVideo(jobId: string): void {
    this.updateRetained(jobId, { tempVideoDeleted: true });
  }

  private updateRetained(jobId: string, changes: Partial<DownloadJobRecord>) {
    this.jobs = this.jobs.map((job) =>
      job.id === jobId && hasRetainedTempVideo(job) ? { ...job, ...changes } : job,
    );
  }

  listJobs(): DownloadJobRecord[] {
    return this.jobs.map((job) => ({ ...job }));
  }

  listEvents(jobId: string): DownloadJobAuditEvent[] {
    return [...(this.eventsByJob.get(jobId) ?? [])];
  }

  private pushEvent(
    jobId: string,
    stage: DownloadJobRecord["stage"],
    message: string,
    createdAtEpochMs: number,
  ) {
    const current = this.eventsByJob.get(jobId) ?? [];
    current.push({
      id: this.nextEventSeq,
      jobId,
      stage,
      message,
      createdAtEpochMs,
    });
    this.nextEventSeq += 1;
    this.eventsByJob.set(jobId, current);
  }
}
