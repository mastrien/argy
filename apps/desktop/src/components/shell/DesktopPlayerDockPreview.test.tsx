import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { DesktopPlayerDockPreview } from "./DesktopPlayerDockPreview";

describe("DesktopPlayerDockPreview", () => {
  it("renders music controls with shuffle, queue button, and track stepping", () => {
    const onToggleShuffle = vi.fn();
    const onNext = vi.fn();
    const onPrevious = vi.fn();
    const onToggleQueueDrawer = vi.fn();

    render(
      <DesktopPlayerDockPreview
        isQueueOpen={false}
        onNext={onNext}
        onPrevious={onPrevious}
        onSeek={vi.fn()}
        onTogglePlay={vi.fn()}
        onToggleQueueDrawer={onToggleQueueDrawer}
        onToggleShuffle={onToggleShuffle}
        track={{
          mediaId: "m1",
          title: "Midnight Focus",
          author: "Synth Lab",
          category: "music",
          currentSeconds: 30,
          durationSeconds: 200,
          isPlaying: true,
          shuffleEnabled: true,
          canPrevious: true,
          canNext: true,
          queueCount: 4,
          activePlaylistName: "Trabalho",
        }}
      />,
    );

    expect(screen.getByText("Trabalho")).toBeInTheDocument();
    const shuffleBtn = screen.getByRole("button", {
      name: "Alternar modo aleatório",
    });
    expect(shuffleBtn).toHaveAttribute("aria-pressed", "true");

    fireEvent.click(shuffleBtn);
    fireEvent.click(screen.getByRole("button", { name: "Próxima faixa" }));
    fireEvent.click(screen.getByRole("button", { name: "Faixa anterior" }));
    fireEvent.click(
      screen.getByRole("button", { name: "Abrir fila de reprodução" }),
    );

    expect(onToggleShuffle).toHaveBeenCalledTimes(1);
    expect(onNext).toHaveBeenCalledTimes(1);
    expect(onPrevious).toHaveBeenCalledTimes(1);
    expect(onToggleQueueDrawer).toHaveBeenCalledTimes(1);
  });

  it("renders podcast skip buttons (-30/-15/+15/+30), resume badge, and 1x-2x rates", () => {
    const onSkipSeconds = vi.fn();
    const onChangePlaybackRate = vi.fn();

    render(
      <DesktopPlayerDockPreview
        onChangePlaybackRate={onChangePlaybackRate}
        onSeek={vi.fn()}
        onSkipSeconds={onSkipSeconds}
        onTogglePlay={vi.fn()}
        track={{
          mediaId: "p1",
          title: "Episódio 19",
          author: "Argy Cast",
          category: "podcast",
          currentSeconds: 750,
          durationSeconds: 2400,
          isPlaying: false,
          playbackRate: 1.5,
          queueCount: 1,
        }}
      />,
    );

    expect(screen.getByText("Em 12:30")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Velocidade 1.5x" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );

    fireEvent.click(screen.getByRole("button", { name: "Voltar 30 segundos" }));
    fireEvent.click(screen.getByRole("button", { name: "Voltar 15 segundos" }));
    fireEvent.click(screen.getByRole("button", { name: "Avançar 15 segundos" }));
    fireEvent.click(screen.getByRole("button", { name: "Avançar 30 segundos" }));
    fireEvent.click(screen.getByRole("button", { name: "Velocidade 2x" }));

    expect(onSkipSeconds.mock.calls.map((c) => c[0])).toEqual([-30, -15, 15, 30]);
    expect(onChangePlaybackRate).toHaveBeenCalledWith(2);
  });

  it("re-applies podcast speed and initial resume position when audio metadata loads", () => {
    const onAudioLoadedMetadata = vi.fn();

    render(
      <DesktopPlayerDockPreview
        onAudioLoadedMetadata={onAudioLoadedMetadata}
        onSeek={vi.fn()}
        onTogglePlay={vi.fn()}
        track={{
          mediaId: "p1",
          title: "Episódio 22",
          author: "Argy Cast",
          category: "podcast",
          currentSeconds: 420,
          durationSeconds: 2400,
          isPlaying: false,
          playbackRate: 1.75,
          playableSrc: "asset://localhost/p1.opus",
          queueCount: 1,
        }}
      />,
    );

    const audio = document.querySelector("audio");
    expect(audio).not.toBeNull();
    if (!audio) {
      throw new Error("Audio element not rendered");
    }

    fireEvent(audio, new Event("loadedmetadata"));

    expect(audio.playbackRate).toBe(1.75);
    expect(audio.currentTime).toBe(420);
    expect(onAudioLoadedMetadata).toHaveBeenCalledTimes(1);
  });

  it("reloads the audio element only when the file tags change", () => {
    const play = vi
      .spyOn(window.HTMLMediaElement.prototype, "play")
      .mockResolvedValue(undefined);
    const track = {
      mediaId: "m1",
      title: "Antes",
      author: "Autor",
      category: "music" as const,
      playableSrc: "asset://song.mp3",
      currentSeconds: 10,
      durationSeconds: 200,
      isPlaying: true,
    };
    const dock = (next: typeof track) => (
      <DesktopPlayerDockPreview onSeek={vi.fn()} onTogglePlay={vi.fn()} track={next} />
    );
    const { container, rerender } = render(dock(track));
    const first = container.querySelector("audio");

    rerender(dock({ ...track, currentSeconds: 11 }));
    expect(container.querySelector("audio")).toBe(first);

    play.mockClear();
    rerender(dock({ ...track, title: "Depois" }));
    expect(container.querySelector("audio")).not.toBe(first);
    expect(play).toHaveBeenCalledTimes(1);

    const second = container.querySelector("audio");
    rerender(dock({ ...track, title: "Depois", author: "Outro" }));
    expect(container.querySelector("audio")).not.toBe(second);
    play.mockRestore();
  });

  it("never lets the audio element play before the defined start", () => {
    const { container } = render(
      <DesktopPlayerDockPreview
        onSeek={vi.fn()}
        onTogglePlay={vi.fn()}
        track={{
          title: "Cortada",
          author: "Autor",
          category: "music",
          playableSrc: "asset://song.mp3",
          currentSeconds: 1,
          startSeconds: 1,
          durationSeconds: 200,
          isPlaying: false,
        }}
      />,
    );
    const audio = container.querySelector("audio")!;

    audio.currentTime = 0.4;
    fireEvent.loadedMetadata(audio);
    expect(audio.currentTime).toBe(1);

    audio.currentTime = 0;
    fireEvent.timeUpdate(audio);
    expect(audio.currentTime).toBe(1);
  });

  it("syncs volume and muted state to the audio element across updates, metadata load, and remounts", () => {
    const onChangeVolume = vi.fn();
    const onToggleMute = vi.fn();
    const baseTrack = {
      mediaId: "m1",
      title: "Faixa",
      author: "Autor",
      category: "music" as const,
      playableSrc: "asset://song.mp3",
      currentSeconds: 10,
      durationSeconds: 200,
      isPlaying: false,
    };

    const { container, rerender } = render(
      <DesktopPlayerDockPreview
        isMuted={false}
        onChangeVolume={onChangeVolume}
        onSeek={vi.fn()}
        onToggleMute={onToggleMute}
        onTogglePlay={vi.fn()}
        track={baseTrack}
        volume={0.4}
      />,
    );

    const audio = container.querySelector("audio")!;
    expect(audio.volume).toBe(0.4);
    expect(audio.muted).toBe(false);

    fireEvent.change(screen.getByRole("slider", { name: "Volume" }), {
      target: { value: "65" },
    });
    expect(onChangeVolume).toHaveBeenCalledWith(0.65);

    fireEvent.click(screen.getByRole("button", { name: "Silenciar" }));
    expect(onToggleMute).toHaveBeenCalledTimes(1);

    rerender(
      <DesktopPlayerDockPreview
        isMuted
        onChangeVolume={onChangeVolume}
        onSeek={vi.fn()}
        onToggleMute={onToggleMute}
        onTogglePlay={vi.fn()}
        track={baseTrack}
        volume={0.4}
      />,
    );
    expect(audio.volume).toBe(0);
    expect(audio.muted).toBe(true);

    audio.volume = 1;
    audio.muted = false;
    fireEvent.loadedMetadata(audio);
    expect(audio.volume).toBe(0);
    expect(audio.muted).toBe(true);

    rerender(
      <DesktopPlayerDockPreview
        isMuted={false}
        onChangeVolume={onChangeVolume}
        onSeek={vi.fn()}
        onToggleMute={onToggleMute}
        onTogglePlay={vi.fn()}
        track={baseTrack}
        volume={0.35}
      />,
    );
    expect(audio.volume).toBe(0.35);
    expect(audio.muted).toBe(false);

    // Recria o <audio> mudando apenas os metadados, com volume e mute inalterados.
    rerender(
      <DesktopPlayerDockPreview
        isMuted={false}
        onChangeVolume={onChangeVolume}
        onSeek={vi.fn()}
        onToggleMute={onToggleMute}
        onTogglePlay={vi.fn()}
        track={{ ...baseTrack, title: "Faixa Editada" }}
        volume={0.35}
      />,
    );
    const remounted = container.querySelector("audio")!;
    expect(remounted).not.toBe(audio);
    expect(remounted.volume).toBe(0.35);
    expect(remounted.muted).toBe(false);
  });
});
