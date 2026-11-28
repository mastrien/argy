import { describe, expect, it } from "vitest";
import {
  buildDownloadJobStepperSteps,
  countActiveDownloadJobs,
  type DownloadJobRecord,
  formatBytesCompact,
} from "./downloadJobModel";

function makeJob(overrides: Partial<DownloadJobRecord>): DownloadJobRecord {
  return {
    id: "dl-1",
    sourceUrl: "https://drive.google.com/file/d/abc/view",
    sourceProvider: "google-drive",
    title: "Aula",
    author: "Google Drive",
    audioFormat: "mp3",
    bitrateKbps: 320,
    manualCategory: null,
    stage: "completed",
    progressPercent: 100,
    tempVideoPath: "C:/tmp/drive_abc.mp4",
    tempVideoBytes: 10_485_760,
    tempVideoDeleted: true,
    statusMessage: "Áudio salvo e vídeo temporário removido.",
    cancellationReason: null,
    resultMediaId: "media-1",
    createdAtEpochMs: 100,
    updatedAtEpochMs: 200,
    ...overrides,
  };
}

describe("downloadJobModel", () => {
  it("counts only active in-flight stages", () => {
    const jobs = [
      makeJob({ id: "1", stage: "queued" }),
      makeJob({ id: "2", stage: "converting_audio" }),
      makeJob({ id: "3", stage: "completed" }),
      makeJob({ id: "4", stage: "cancelled" }),
      makeJob({ id: "5", stage: "failed" }),
    ];
    expect(countActiveDownloadJobs(jobs)).toBe(2);
  });

  it("formats byte sizes compactly and builds transparent stepper steps", () => {
    expect(formatBytesCompact(null)).toBe("0 B");
    expect(formatBytesCompact(5120)).toBe("5 KB");
    expect(formatBytesCompact(10_485_760)).toBe("10.0 MB");

    const cancelled = makeJob({
      stage: "cancelled",
      tempVideoPath: null,
      tempVideoBytes: null,
      tempVideoDeleted: false,
      cancellationReason: "Não é um vídeo",
    });
    const steps = buildDownloadJobStepperSteps(cancelled);
    expect(steps[0]?.status).toBe("cancelled");
    expect(steps[0]?.detail).toBe("Não é um vídeo");
    expect(steps[3]?.detail).toBe("Sem temporários");
  });
});
