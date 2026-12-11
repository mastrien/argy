import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { InMemoryListeningStatsAdapter } from "@/adapters/inMemoryListeningStatsAdapter";
import { ListeningStatsSection } from "./ListeningStatsSection";
import { buildSampleListeningRecords } from "./sampleListeningRecords";

const button = (name: string) => screen.getByRole("button", { name });

describe("ListeningStatsSection", () => {
  it("flushes, shows the period and reloads when it changes", async () => {
    const port = new InMemoryListeningStatsAdapter(buildSampleListeningRecords(new Date()));
    const list = vi.spyOn(port, "listListening");
    const flush = vi.fn(() => Promise.resolve());
    render(<ListeningStatsSection flushListening={flush} statsPort={port} />);

    expect(await screen.findByText("3 h 11 min")).toBeInTheDocument();
    expect(screen.getByText("em 6 dias com reprodução")).toBeInTheDocument();
    expect(screen.getAllByTestId("listening-bar")).toHaveLength(7);
    expect(flush).toHaveBeenCalled();
    fireEvent.mouseEnter(screen.getAllByTestId("listening-bar")[6]!);
    expect(screen.getByText(/: 34 min$/)).toBeInTheDocument();

    fireEvent.click(screen.getByRole("tab", { name: "Tudo" }));
    await waitFor(() => expect(list).toHaveBeenLastCalledWith(null));
    await waitFor(() => expect(screen.getAllByTestId("listening-bar")).toHaveLength(12));
  });

  it("clears the history only after confirming", async () => {
    const port = new InMemoryListeningStatsAdapter(buildSampleListeningRecords(new Date()));
    const clear = vi.spyOn(port, "clearListening");
    render(<ListeningStatsSection statsPort={port} />);
    await screen.findByText("3 h 11 min");

    fireEvent.click(button("Apagar histórico"));
    fireEvent.click(button("Cancelar"));
    fireEvent.click(button("Apagar histórico"));
    fireEvent.click(button("Apagar"), { detail: 2 });
    expect(clear).not.toHaveBeenCalled();
    fireEvent.click(button("Apagar"));

    expect(await screen.findByText("Nada ouvido neste período ainda.")).toBeInTheDocument();
    expect(clear).toHaveBeenCalledTimes(1);
  });

  it("shows why the history could not be read", async () => {
    const port = new InMemoryListeningStatsAdapter();
    vi.spyOn(port, "listListening").mockRejectedValue({ code: "DB", message: "banco ocupado" });

    render(<ListeningStatsSection statsPort={port} />);

    expect(await screen.findByText("banco ocupado")).toBeInTheDocument();
    expect(screen.queryByText("Nada ouvido neste período ainda.")).not.toBeInTheDocument();
  });
});
