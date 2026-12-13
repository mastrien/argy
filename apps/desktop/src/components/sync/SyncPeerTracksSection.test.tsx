import { act, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { InMemorySyncAdapter } from "@/adapters/syncAdapters";
import { PeerTransfersPanel } from "./PeerTransfersPanel";
import { SAMPLE_PEER_OVERVIEW, samplePeerRequest } from "./samplePeerOverview";
import { SyncPeerTracksSection } from "./SyncPeerTracksSection";
import { PEER_REFRESH_MS } from "./usePeerOverview";

async function click(name: string) {
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name }));
  });
}

async function mount(node: React.ReactElement) {
  await act(async () => {
    render(node);
  });
}

async function tick() {
  await act(async () => {
    await vi.advanceTimersByTimeAsync(PEER_REFRESH_MS);
  });
}

describe("SyncPeerTracksSection", () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it("lists both sides and asks the phone for a track", async () => {
    const port = new InMemorySyncAdapter();
    port.peerOverview = { ...SAMPLE_PEER_OVERVIEW, requests: [] };
    await mount(<SyncPeerTracksSection syncPort={port} />);
    expect(screen.getByText("Só no celular (1)")).toBeInTheDocument();
    expect(screen.getByText("Show completo")).toBeInTheDocument();

    await click("Pedir ao celular: Podcast da viagem");

    expect(screen.getByText(/Esperando o celular/)).toBeInTheDocument();
    expect(screen.getByText("Só no celular (0)")).toBeInTheDocument();

    await click("Cancelar: Podcast da viagem");
    expect(screen.queryByText(/Esperando o celular/)).not.toBeInTheDocument();
  });

  it("follows the progress while a request is open and then stops", async () => {
    const port = new InMemorySyncAdapter();
    port.peerOverview = { ...SAMPLE_PEER_OVERVIEW, requests: [samplePeerRequest()] };
    const reads = vi.spyOn(port, "getPeerOverview");
    await mount(<PeerTransfersPanel syncPort={port} />);

    port.peerOverview = {
      ...SAMPLE_PEER_OVERVIEW,
      requests: [samplePeerRequest({ status: "receiving", percent: 40 })],
    };
    await tick();
    expect(screen.getByText("40%")).toBeInTheDocument();
    expect(screen.queryByRole("button")).not.toBeInTheDocument();

    port.peerOverview = {
      ...SAMPLE_PEER_OVERVIEW,
      requests: [samplePeerRequest({ status: "done", percent: 100 })],
    };
    await tick();
    expect(screen.getByText("Recebida do celular")).toBeInTheDocument();
    const settled = reads.mock.calls.length;
    await tick();
    expect(reads.mock.calls.length).toBe(settled);
  });

  it("stays out of the downloads screen with nothing from the phone", async () => {
    await mount(<PeerTransfersPanel syncPort={new InMemorySyncAdapter()} />);
    expect(screen.queryByRole("region")).not.toBeInTheDocument();
  });

  it("shows why a request was refused", async () => {
    const port = new InMemorySyncAdapter();
    port.peerOverview = { ...SAMPLE_PEER_OVERVIEW, requests: [] };
    port.requestFailure = "Esta faixa não pode ser pedida agora.";
    await mount(<SyncPeerTracksSection syncPort={port} />);

    await click("Pedir ao celular: Podcast da viagem");

    expect(screen.getByRole("status")).toHaveTextContent(/não pode ser pedida|Falha ao mudar/);
  });

  it("drops a read error once the next read works", async () => {
    const port = new InMemorySyncAdapter();
    const reads = vi.spyOn(port, "getPeerOverview").mockRejectedValueOnce(new Error("x"));
    await mount(<SyncPeerTracksSection syncPort={port} />);
    expect(screen.getByRole("status")).toBeInTheDocument();

    await act(async () => port.emitLibraryChanged());

    expect(reads).toHaveBeenCalledTimes(2);
    expect(screen.getByText("Só no celular (0)")).toBeInTheDocument();
    expect(screen.queryByText(/Falha ao ler os pedidos/)).not.toBeInTheDocument();
  });
});
