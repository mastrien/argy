import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import type { DownloadJobRecord } from "@/domain/downloadJobModel";
import { TransparentDownloadsView } from "./TransparentDownloadsView";

const JOBS: readonly DownloadJobRecord[] = [
  {
    id: "dl-1",
    sourceUrl: "https://youtu.be/abc",
    sourceProvider: "youtube",
    title: "Faixa Teste",
    author: "Canal Teste",
    audioFormat: "mp3",
    bitrateKbps: 320,
    manualCategory: null,
    stage: "completed",
    progressPercent: 100,
    tempVideoPath: "tmp-downloads/dl-1/temp.mp4",
    tempVideoBytes: 2_097_152,
    tempVideoDeleted: true,
    statusMessage: "Áudio salvo e vídeo temporário removido.",
    cancellationReason: null,
    resultMediaId: "media-1",
    createdAtEpochMs: 100,
    updatedAtEpochMs: 200,
  },
  {
    id: "dl-2",
    sourceUrl: "https://drive.google.com/file/d/non-video/view",
    sourceProvider: "google-drive",
    title: "Arquivo Drive",
    author: "Google Drive",
    audioFormat: "mp3",
    bitrateKbps: 320,
    manualCategory: null,
    stage: "cancelled",
    progressPercent: 10,
    tempVideoPath: null,
    tempVideoBytes: null,
    tempVideoDeleted: false,
    statusMessage: "Cancelado: não é vídeo.",
    cancellationReason: "O link não aponta para um vídeo.",
    resultMediaId: null,
    createdAtEpochMs: 90,
    updatedAtEpochMs: 95,
  },
];

describe("TransparentDownloadsView", () => {
  it("renders temp video audit details, cancellation alert, and toggles event timeline", () => {
    const onLoadJobEvents = vi.fn();
    render(
      <TransparentDownloadsView
        eventsByJobId={{
          "dl-1": [
            {
              id: 1,
              jobId: "dl-1",
              stage: "cleaning_temp_video",
              message: "Temporário apagado com sucesso.",
              createdAtEpochMs: 180,
            },
          ],
        }}
        jobs={JOBS}
        onChangeBitrate={vi.fn()}
        onChangeCategoryOverride={vi.fn()}
        onChangeFormat={vi.fn()}
        onLoadJobEvents={onLoadJobEvents}
        onRetryJob={vi.fn()}
        onDiscardTempVideo={vi.fn()}
        selectedBitrate={320}
        selectedFormat="mp3"
      />,
    );

    expect(
      screen.getByText(/Temporário: tmp-downloads\/dl-1\/temp\.mp4 \(2\.0 MB\)/),
    ).toBeInTheDocument();
    expect(
      screen.getByText("Exclusão do temporário confirmada"),
    ).toBeInTheDocument();
    expect(
      screen.getByText("Download cancelado antes da conversão"),
    ).toBeInTheDocument();
    expect(
      screen.getAllByText("O link não aponta para um vídeo.").length,
    ).toBeGreaterThanOrEqual(1);

    const historyButtons = screen.getAllByRole("button", {
      name: "Histórico de etapas",
    });
    fireEvent.click(historyButtons[0]!);
    expect(onLoadJobEvents).toHaveBeenCalledWith("dl-1");
    expect(
      screen.getByText("[cleaning_temp_video] Temporário apagado com sucesso."),
    ).toBeInTheDocument();
  });

  it("disables bitrate selector when FLAC is selected", () => {
    render(
      <TransparentDownloadsView
        eventsByJobId={{}}
        jobs={[]}
        onChangeBitrate={vi.fn()}
        onChangeCategoryOverride={vi.fn()}
        onChangeFormat={vi.fn()}
        onLoadJobEvents={vi.fn()}
        onRetryJob={vi.fn()}
        onDiscardTempVideo={vi.fn()}
        selectedBitrate={320}
        selectedFormat="flac"
      />,
    );

    expect(screen.getByLabelText("Bitrate do próximo download")).toBeDisabled();
  });

  it("offers retry and discard only for a failed job that kept the video", () => {
    const onRetryJob = vi.fn();
    const onDiscardTempVideo = vi.fn();
    const failed: DownloadJobRecord = {
      ...JOBS[0]!,
      id: "dl-kept",
      stage: "failed",
      tempVideoDeleted: false,
      resultMediaId: null,
    };
    render(
      <TransparentDownloadsView
        eventsByJobId={{}}
        jobs={[
          failed,
          { ...failed, id: "dl-gone", tempVideoDeleted: true },
          { ...failed, id: "dl-running", stage: "converting_audio" },
        ]}
        onChangeBitrate={vi.fn()}
        onChangeCategoryOverride={vi.fn()}
        onChangeFormat={vi.fn()}
        onDiscardTempVideo={onDiscardTempVideo}
        onLoadJobEvents={vi.fn()}
        onRetryJob={onRetryJob}
        selectedBitrate={320}
        selectedFormat="mp3"
      />,
    );

    expect(screen.getByText("Vídeo mantido para nova tentativa")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Tentar novamente" }));
    fireEvent.click(screen.getByRole("button", { name: "Apagar vídeo" }));
    expect(onRetryJob).toHaveBeenCalledWith("dl-kept");
    expect(onDiscardTempVideo).toHaveBeenCalledWith("dl-kept");
  });
});
