import { fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it } from "vitest";
import {
  THEME_MODE_STORAGE_KEY,
  ThemeModeProvider,
  useDesktopThemeMode,
} from "./ThemeModeProvider";

function ThemeProbe() {
  const { themeMode, toggleThemeMode } = useDesktopThemeMode();
  return (
    <div>
      <span data-testid="theme-label">{themeMode}</span>
      <button onClick={toggleThemeMode} type="button">
        Alternar tema
      </button>
    </div>
  );
}

describe("ThemeModeProvider", () => {
  beforeEach(() => {
    window.localStorage.clear();
    document.documentElement.classList.remove("dark");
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
});
