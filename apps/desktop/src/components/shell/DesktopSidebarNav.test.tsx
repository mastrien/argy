import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { DesktopSidebarNav } from "./DesktopSidebarNav";

describe("DesktopSidebarNav", () => {
  it("renders Argy brand title, version, and decorative SVG logo", () => {
    const { container } = render(
      <ThemeModeProvider>
        <DesktopSidebarNav
          activeDownloadsCount={2}
          activeSection="downloads"
          appVersion="0.1.0"
          onSelectSection={vi.fn()}
        />
      </ThemeModeProvider>,
    );

    expect(screen.getByText("Argy")).toBeInTheDocument();
    expect(screen.getByText("v0.1.0")).toBeInTheDocument();

    const brandLogo = container.querySelector('svg[aria-hidden="true"]');
    expect(brandLogo).toBeInTheDocument();
    const fills = Array.from(brandLogo?.querySelectorAll("path") ?? []).map(
      (node) => node.getAttribute("fill"),
    );
    expect(fills).toEqual(["#0d0d0d", "#f75aa7"]);

    expect(screen.getByRole("button", { name: /Downloads/ })).toHaveAttribute(
      "aria-current",
      "page",
    );
    expect(screen.getByText("2")).toBeInTheDocument();
  });

  it("invokes onSelectSection when a navigation item is clicked", () => {
    const onSelectSection = vi.fn();
    render(
      <ThemeModeProvider>
        <DesktopSidebarNav
          activeSection="downloads"
          onSelectSection={onSelectSection}
        />
      </ThemeModeProvider>,
    );

    fireEvent.click(screen.getByRole("button", { name: "Músicas" }));
    expect(onSelectSection).toHaveBeenCalledWith("music");
  });
});
