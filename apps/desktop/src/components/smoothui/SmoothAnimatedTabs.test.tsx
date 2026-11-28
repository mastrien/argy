import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { SmoothAnimatedTabs } from "./SmoothAnimatedTabs";

describe("SmoothAnimatedTabs", () => {
  const items = [
    { id: "all", label: "Tudo", badgeCount: 12 },
    { id: "music", label: "Músicas", badgeCount: 8 },
    { id: "podcast", label: "Podcasts", badgeCount: 4 },
    { id: "locked", label: "Arquivados", disabled: true },
  ] as const;

  it("marks active tab with aria-selected and fires onChange on click", () => {
    const onChange = vi.fn();
    render(
      <SmoothAnimatedTabs
        activeId="all"
        items={items}
        onChange={onChange}
      />,
    );

    expect(screen.getByRole("tab", { name: /Tudo/ })).toHaveAttribute(
      "aria-selected",
      "true",
    );
    fireEvent.click(screen.getByRole("tab", { name: /Podcasts/ }));
    expect(onChange).toHaveBeenCalledWith("podcast");
  });

  it("supports ArrowRight/ArrowLeft/Home/End navigation skipping disabled tabs", () => {
    const onChange = vi.fn();
    render(
      <SmoothAnimatedTabs
        activeId="podcast"
        items={items}
        onChange={onChange}
      />,
    );

    const podcastTab = screen.getByRole("tab", { name: /Podcasts/ });
    fireEvent.keyDown(podcastTab, { key: "ArrowRight" });
    expect(onChange).toHaveBeenLastCalledWith("all");

    fireEvent.keyDown(podcastTab, { key: "ArrowLeft" });
    expect(onChange).toHaveBeenLastCalledWith("music");

    fireEvent.keyDown(podcastTab, { key: "End" });
    expect(onChange).toHaveBeenLastCalledWith("podcast");

    fireEvent.keyDown(podcastTab, { key: "Home" });
    expect(onChange).toHaveBeenLastCalledWith("all");
  });
});
