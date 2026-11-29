import {
  createContext,
  type ReactNode,
  useCallback,
  useContext,
  useEffect,
  useState,
} from "react";
import {
  type DesktopAccentColor,
  isValidDesktopAccentColor,
} from "@/domain/mediaCategorization";

export type DesktopThemeMode = "dark" | "light";

export const THEME_MODE_STORAGE_KEY = "argy.desktop.themeMode";
export const ACCENT_COLOR_STORAGE_KEY = "argy.desktop.accentColor";

interface ThemeModeContextValue {
  themeMode: DesktopThemeMode;
  setThemeMode: (nextMode: DesktopThemeMode) => void;
  toggleThemeMode: () => void;
  accentColor: DesktopAccentColor;
  setAccentColor: (nextAccent: DesktopAccentColor) => void;
}

const ThemeModeContext = createContext<ThemeModeContextValue | null>(null);

function readInitialThemeMode(
  defaultMode: DesktopThemeMode,
  syncDocumentElement: boolean,
): DesktopThemeMode {
  if (!syncDocumentElement || typeof window === "undefined") {
    return defaultMode;
  }
  const storedValue = window.localStorage.getItem(THEME_MODE_STORAGE_KEY);
  if (storedValue === "dark" || storedValue === "light") {
    return storedValue;
  }
  return defaultMode;
}

function readInitialAccentColor(
  defaultAccent: DesktopAccentColor,
  syncDocumentElement: boolean,
): DesktopAccentColor {
  if (!syncDocumentElement || typeof window === "undefined") {
    return defaultAccent;
  }
  const storedValue = window.localStorage.getItem(ACCENT_COLOR_STORAGE_KEY);
  if (storedValue && isValidDesktopAccentColor(storedValue)) {
    return storedValue;
  }
  return defaultAccent;
}

export interface ThemeModeProviderProps {
  children: ReactNode;
  defaultMode?: DesktopThemeMode;
  defaultAccent?: DesktopAccentColor;
  syncDocumentElement?: boolean;
}

export function ThemeModeProvider({
  children,
  defaultMode = "dark",
  defaultAccent = "pink",
  syncDocumentElement = true,
}: ThemeModeProviderProps) {
  const [themeMode, setThemeModeState] = useState<DesktopThemeMode>(() =>
    readInitialThemeMode(defaultMode, syncDocumentElement),
  );
  const [accentColor, setAccentColorState] = useState<DesktopAccentColor>(() =>
    readInitialAccentColor(defaultAccent, syncDocumentElement),
  );

  useEffect(() => {
    if (!syncDocumentElement) {
      return;
    }
    document.documentElement.classList.toggle("dark", themeMode === "dark");
    window.localStorage.setItem(THEME_MODE_STORAGE_KEY, themeMode);
  }, [syncDocumentElement, themeMode]);

  useEffect(() => {
    if (!syncDocumentElement) {
      return;
    }
    document.documentElement.dataset.accent = accentColor;
    window.localStorage.setItem(ACCENT_COLOR_STORAGE_KEY, accentColor);
  }, [accentColor, syncDocumentElement]);

  useEffect(() => {
    if (!syncDocumentElement) {
      setThemeModeState(defaultMode);
    }
  }, [defaultMode, syncDocumentElement]);

  useEffect(() => {
    if (!syncDocumentElement) {
      setAccentColorState(defaultAccent);
    }
  }, [defaultAccent, syncDocumentElement]);

  const setThemeMode = useCallback((nextMode: DesktopThemeMode) => {
    setThemeModeState(nextMode);
  }, []);

  const toggleThemeMode = useCallback(() => {
    setThemeModeState((current) => (current === "dark" ? "light" : "dark"));
  }, []);

  const setAccentColor = useCallback((nextAccent: DesktopAccentColor) => {
    setAccentColorState(nextAccent);
  }, []);

  return (
    <ThemeModeContext.Provider
      value={{
        themeMode,
        setThemeMode,
        toggleThemeMode,
        accentColor,
        setAccentColor,
      }}
    >
      {syncDocumentElement ? (
        children
      ) : (
        <div className="contents" data-accent={accentColor}>
          {children}
        </div>
      )}
    </ThemeModeContext.Provider>
  );
}

export function useOptionalDesktopThemeMode(): ThemeModeContextValue | null {
  return useContext(ThemeModeContext);
}

export function useDesktopThemeMode(): ThemeModeContextValue {
  const context = useContext(ThemeModeContext);
  if (!context) {
    throw new Error(
      "useDesktopThemeMode must be used inside ThemeModeProvider.",
    );
  }
  return context;
}
