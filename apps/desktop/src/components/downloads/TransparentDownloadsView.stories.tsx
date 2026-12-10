import type { Meta, StoryObj } from "@storybook/react";
import type { DownloadJobAuditEvent, DownloadJobRecord } from "@/domain/downloadJobModel";
import { TransparentDownloadsView } from "./TransparentDownloadsView";

const SAMPLE_JOBS: readonly DownloadJobRecord[] = [
  {
    id: "dl-1",
    sourceUrl: "https://drive.google.com/file/d/aula01/view",
    sourceProvider: "google-drive",
    title: "Aula 01 — Arquitetura Tauri",
    author: "Google Drive",
    audioFormat: "mp3",
    bitrateKbps: 320,
    manualCategory: null,
    stage: "converting_audio",
    progressPercent: 68,
    tempVideoPath: "tmp-downloads/dl-1/drive_aula01.mp4",
    tempVideoBytes: 125_829_120,
    tempVideoDeleted: false,
    statusMessage: "Convertendo áudio e embutindo metadados...",
    cancellationReason: null,
    resultMediaId: null,
    createdAtEpochMs: 100,
    updatedAtEpochMs: 200,
  },
  {
    id: "dl-2",
    sourceUrl: "https://youtu.be/track2",
    sourceProvider: "youtube",
    title: "Synthwave Session",
    author: "Night Lab",
    audioFormat: "flac",
    bitrateKbps: 320,
    manualCategory: null,
    stage: "completed",
    progressPercent: 100,
    tempVideoPath: "tmp-downloads/dl-2/temp_media.webm",
    tempVideoBytes: 41_943_040,
    tempVideoDeleted: true,
    statusMessage: "Áudio salvo e vídeo temporário removido.",
    cancellationReason: null,
    resultMediaId: "media-2",
    createdAtEpochMs: 90,
    updatedAtEpochMs: 150,
  },
  {
    id: "dl-3",
    sourceUrl: "https://drive.google.com/file/d/apostila-pdf/view",
    sourceProvider: "google-drive",
    title: "Google Drive (apostila-pdf)",
    author: "Google Drive",
    audioFormat: "mp3",
    bitrateKbps: 320,
    manualCategory: null,
    stage: "cancelled",
    progressPercent: 10,
    tempVideoPath: null,
    tempVideoBytes: null,
    tempVideoDeleted: false,
    statusMessage: "Download cancelado: o link do Google Drive não é um vídeo (Content-Type: application/pdf).",
    cancellationReason: "Download cancelado: o link do Google Drive não é um vídeo (Content-Type: application/pdf).",
    resultMediaId: null,
    createdAtEpochMs: 80,
    updatedAtEpochMs: 85,
  },
];

const SAMPLE_EVENTS: Record<string, readonly DownloadJobAuditEvent[]> = {
  "dl-2": [
    { id: 1, jobId: "dl-2", stage: "queued", message: "Tarefa adicionada à fila.", createdAtEpochMs: 90 },
    { id: 2, jobId: "dl-2", stage: "downloading_temp_video", message: "Vídeo temporário salvo (40.0 MB).", createdAtEpochMs: 100 },
    { id: 3, jobId: "dl-2", stage: "cleaning_temp_video", message: "Vídeo temporário apagado do disco com confirmação.", createdAtEpochMs: 140 },
    { id: 4, jobId: "dl-2", stage: "completed", message: "Áudio indexado na biblioteca SQLite.", createdAtEpochMs: 150 },
  ],
};

const meta: Meta<typeof TransparentDownloadsView> = {
  title: "Downloads/TransparentDownloadsView",
  component: TransparentDownloadsView,
  args: {
    selectedFormat: "mp3",
    selectedBitrate: 320,
    onChangeFormat: () => undefined,
    onChangeBitrate: () => undefined,
    onChangeCategoryOverride: () => undefined,
    onLoadJobEvents: () => undefined,
    onRetryJob: () => undefined,
    onDiscardTempVideo: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof TransparentDownloadsView>;

export const EmptyQueue: Story = {
  args: {
    jobs: [],
    eventsByJobId: {},
  },
};

export const ActiveAndHistoricalJobs: Story = {
  args: {
    jobs: SAMPLE_JOBS,
    eventsByJobId: SAMPLE_EVENTS,
  },
};

export const FlacSelectedWithCompletedAndCancelled: Story = {
  args: {
    selectedFormat: "flac",
    jobs: [SAMPLE_JOBS[1]!, SAMPLE_JOBS[2]!],
    eventsByJobId: SAMPLE_EVENTS,
  },
};

export const ValidatingSourceLoading: Story = {
  args: {
    jobs: [
      {
        ...SAMPLE_JOBS[0]!,
        id: "dl-validating",
        stage: "validating_source",
        progressPercent: 10,
        tempVideoPath: null,
        tempVideoBytes: null,
        tempVideoDeleted: false,
        statusMessage: "Validando link público do Google Drive...",
      },
    ],
    eventsByJobId: {},
  },
};

export const FailedKeepingTempVideo: Story = {
  args: {
    jobs: [
      {
        ...SAMPLE_JOBS[0]!,
        id: "dl-retained",
        stage: "failed",
        progressPercent: 70,
        statusMessage: "ffmpeg falhou ao codificar faixa. O vídeo baixado foi mantido.",
      },
    ],
    eventsByJobId: {},
  },
};

export const ActionError: Story = {
  args: {
    jobs: [],
    eventsByJobId: {},
    errorMessage: "Não foi possível apagar o vídeo temporário: arquivo em uso.",
  },
};

export const FailedConversionTempCleaned: Story = {
  args: {
    jobs: [
      {
        ...SAMPLE_JOBS[1]!,
        id: "dl-failed",
        stage: "failed",
        progressPercent: 70,
        statusMessage: "ffmpeg falhou ao codificar faixa; vídeo temporário removido.",
      },
    ],
    eventsByJobId: {},
  },
};
