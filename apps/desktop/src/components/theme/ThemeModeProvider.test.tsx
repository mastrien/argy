import { fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it } from "vitest";
import {
  ACCENT_COLOR_STORAGE_KEY,
  THEME_MODE_STORAGE_KEY,
  ThemeModeProvider,
  useDesktopThemeMode,
} from "./ThemeModeProvider";

function ThemeProbe() {
  const { themeMode, toggleThemeMode, accentColor, setAccentColor } =
    useDesktopThemeMode();
  return (
    <div>
      <span data-testid="theme-label">{themeMode}</span>
      <span data-testid="accent-label">{accentColor}</span>
      <button onClick={toggleThemeMode} type="button">
        Alternar tema
      </button>
      <button onClick={() => setAccentColor("purple")} type="button">
        Aplicar roxo
      </button>
    </div>
  );
}

describe("ThemeModeProvider", () => {
  beforeEach(() => {
    window.localStorage.clear();
    document.documentElement.classList.remove("dark");
    delete document.documentElement.dataset.accent;
  });

  it("defaults to dark mode and syncs root class", () => {
    render(
      <ThemeModeProvider>
        <ThemeProbe />
      </ThemeModeProvider>,
    );

    expect(screen.getByTestId("theme-label")).toHaveTextContent("dark");
    expect(document.documentElement.classList.contains("dark")).toBe(true);
  });

  it("toggles between dark and light and persists choice", () => {
    render(
      <ThemeModeProvider>
        <ThemeProbe />
      </ThemeModeProvider>,
    );

    fireEvent.click(screen.getByRole("button", { name: "Alternar tema" }));
    expect(screen.getByTestId("theme-label")).toHaveTextContent("light");
    expect(document.documentElement.classList.contains("dark")).toBe(false);
    expect(window.localStorage.getItem(THEME_MODE_STORAGE_KEY)).toBe("light");
  });

  it("falls back to defaultMode when localStorage contains an invalid value", () => {
    window.localStorage.setItem(THEME_MODE_STORAGE_KEY, "invalid-theme");

    render(
      <ThemeModeProvider defaultMode="dark">
        <ThemeProbe />
      </ThemeModeProvider>,
    );

    expect(screen.getByTestId("theme-label")).toHaveTextContent("dark");
  });

  it("does not touch documentElement or localStorage when syncDocumentElement is false", () => {
    window.localStorage.setItem(THEME_MODE_STORAGE_KEY, "dark");

    render(
      <ThemeModeProvider defaultMode="light" syncDocumentElement={false}>
        <ThemeProbe />
      </ThemeModeProvider>,
    );

    expect(screen.getByTestId("theme-label")).toHaveTextContent("light");
    expect(document.documentElement.classList.contains("dark")).toBe(false);
    expect(window.localStorage.getItem(THEME_MODE_STORAGE_KEY)).toBe("dark");

    fireEvent.click(screen.getByRole("button", { name: "Alternar tema" }));
    expect(screen.getByTestId("theme-label")).toHaveTextContent("dark");
    expect(document.documentElement.classList.contains("dark")).toBe(false);
    expect(window.localStorage.getItem(THEME_MODE_STORAGE_KEY)).toBe("dark");
  });

  it("syncs data-accent attribute and persists chosen accentColor to localStorage", () => {
    render(
      <ThemeModeProvider>
        <ThemeProbe />
      </ThemeModeProvider>,
    );

    expect(screen.getByTestId("accent-label")).toHaveTextContent("pink");
    expect(document.documentElement.dataset.accent).toBe("pink");

    fireEvent.click(screen.getByRole("button", { name: "Aplicar roxo" }));
    expect(screen.getByTestId("accent-label")).toHaveTextContent("purple");
    expect(document.documentElement.dataset.accent).toBe("purple");
    expect(window.localStorage.getItem(ACCENT_COLOR_STORAGE_KEY)).toBe(
      "purple",
    );
  });

  it("updates controlled defaultAccent and defaultMode props when syncDocumentElement is false", () => {
    const { rerender } = render(
      <ThemeModeProvider
        defaultAccent="pink"
        defaultMode="dark"
        syncDocumentElement={false}
      >
        <ThemeProbe />
      </ThemeModeProvider>,
    );

    expect(screen.getByTestId("theme-label")).toHaveTextContent("dark");
    expect(screen.getByTestId("accent-label")).toHaveTextContent("pink");

    rerender(
      <ThemeModeProvider
        defaultAccent="green"
        defaultMode="light"
        syncDocumentElement={false}
      >
        <ThemeProbe />
      </ThemeModeProvider>,
    );

    expect(screen.getByTestId("theme-label")).toHaveTextContent("light");
    expect(screen.getByTestId("accent-label")).toHaveTextContent("green");
  });
});
