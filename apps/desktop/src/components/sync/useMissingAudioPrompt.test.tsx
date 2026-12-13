import { act, fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemorySyncAdapter } from "@/adapters/syncAdapters";
import { samplePeerRequest } from "./samplePeerOverview";
import { useMissingAudioPrompt } from "./useMissingAudioPrompt";

const track = { id: "b", title: "Longe", author: "Canal" };

function Harness({ syncPort }: { syncPort: InMemorySyncAdapter }) {
  const prompt = useMissingAudioPrompt(syncPort);
  return (
    <>
      <button onClick={() => prompt.open(track)} type="button">
        abrir
      </button>
      {prompt.dialog}
    </>
  );
}

const click = async (name: string) => {
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name }));
  });
};

function portWithTrack() {
  const syncPort = new InMemorySyncAdapter();
  syncPort.peerOverview = { onlyOnPhone: [track], onlyOnComputer: [], requests: [] };
  return syncPort;
}

describe("useMissingAudioPrompt", () => {
  it("warns and asks the phone only after confirmation", async () => {
    const syncPort = portWithTrack();
    render(<Harness syncPort={syncPort} />);

    await click("abrir");
    expect(screen.getByRole("alertdialog")).toHaveTextContent("não está neste computador");
    expect(syncPort.peerOverview.requests).toHaveLength(0);

    await click("Pedir ao celular");
    expect(syncPort.peerOverview.requests.map((request) => request.id)).toEqual(["b"]);
    expect(screen.getByRole("alertdialog")).toHaveTextContent("Pedido feito");

    await click("Fechar");
    expect(screen.queryByRole("alertdialog")).not.toBeInTheDocument();
  });

  it.each(["pending", "receiving"] as const)(
    "does not offer a track whose request is %s",
    async (status) => {
      const syncPort = portWithTrack();
      syncPort.peerOverview = {
        ...syncPort.peerOverview,
        requests: [samplePeerRequest({ id: "b", status })],
      };
      render(<Harness syncPort={syncPort} />);

      await click("abrir");

      expect(screen.getByRole("alertdialog")).toHaveTextContent("já foi pedida");
      expect(screen.queryByRole("button", { name: "Pedir ao celular" })).not.toBeInTheDocument();
    },
  );

  it("does not reopen when the answer arrives after closing", async () => {
    const syncPort = portWithTrack();
    let answer: () => void = () => undefined;
    syncPort.requestPeerTrack = () => new Promise<void>((resolve) => (answer = resolve));
    render(<Harness syncPort={syncPort} />);

    await click("abrir");
    await click("Pedir ao celular");
    await click("Cancelar");
    await act(async () => answer());

    expect(screen.queryByRole("alertdialog")).not.toBeInTheDocument();
  });

  it("shows why the request was refused and lets the user try again", async () => {
    const syncPort = portWithTrack();
    syncPort.requestFailure = "Esta faixa não pode ser pedida agora.";
    render(<Harness syncPort={syncPort} />);

    await click("abrir");
    await click("Pedir ao celular");
    expect(screen.getByRole("alertdialog")).toHaveTextContent("não pode ser pedida");

    syncPort.requestFailure = null;
    await click("Pedir ao celular");
    expect(screen.getByRole("alertdialog")).toHaveTextContent("Pedido feito");
  });
});
