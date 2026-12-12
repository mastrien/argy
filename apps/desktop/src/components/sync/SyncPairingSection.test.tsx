import { act, fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemorySyncAdapter } from "@/adapters/syncAdapters";
import {
  SYNC_NOT_LISTENING,
  SYNC_PAIRING,
  SYNC_WITHOUT_NETWORK,
} from "./sampleSyncStatus";
import { SyncPairingSection } from "./SyncPairingSection";

async function renderSection(port: InMemorySyncAdapter) {
  await act(async () => {
    render(<SyncPairingSection syncPort={port} />);
  });
}

async function click(name: string) {
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name }));
  });
}

const qr = () => screen.queryByRole("img", { name: "Código QR para parear o celular" });

describe("SyncPairingSection", () => {
  it("shows the code only while the server is on", async () => {
    await renderSection(new InMemorySyncAdapter());
    expect(qr()).not.toBeInTheDocument();
    expect(screen.getByText(/nada fica exposto/)).toBeInTheDocument();

    await click("Ligar");

    expect(qr()?.getAttribute("src")).toContain("data:image/svg+xml");
    expect(screen.getByText("http://192.168.0.10:7420")).toBeInTheDocument();

    await click("Desligar");
    expect(qr()).not.toBeInTheDocument();
  });

  it("asks before replacing the pairing code", async () => {
    const port = new InMemorySyncAdapter(SYNC_PAIRING);
    await renderSection(port);

    await click("Gerar novo código");
    await click("Cancelar");
    expect(port.pairingResets).toBe(0);

    await click("Gerar novo código");
    await click("Trocar código");
    expect(port.pairingResets).toBe(1);
  });

  it("explains a missing network and a port that did not open", async () => {
    await renderSection(new InMemorySyncAdapter(SYNC_WITHOUT_NETWORK));
    expect(screen.getByText("Nenhuma rede local encontrada.")).toBeInTheDocument();
  });

  it("offers to try again when the port did not open", async () => {
    await renderSection(new InMemorySyncAdapter(SYNC_NOT_LISTENING));
    expect(screen.getByText(/não conseguiu abrir a rede/)).toBeInTheDocument();

    await click("Ligar");

    expect(qr()).toBeInTheDocument();
  });

  it("reports why it could not be turned on and stays off", async () => {
    const port = new InMemorySyncAdapter();
    port.setEnabled = () =>
      Promise.reject({ code: "NETWORK_ERROR", message: "Porta 7420 ocupada." });
    await renderSection(port);

    await click("Ligar");

    expect(screen.getByText(/Porta 7420 ocupada/)).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Ligar" })).toBeEnabled();
  });

  it("reports a status that cannot be read", async () => {
    const port = new InMemorySyncAdapter();
    port.getStatus = () => Promise.reject(new Error("sem banco"));
    await renderSection(port);

    expect(screen.queryByText("Carregando…")).not.toBeInTheDocument();
    expect(screen.queryByRole("button")).not.toBeInTheDocument();
    expect(screen.getByRole("status")).toBeInTheDocument();
  });
});
