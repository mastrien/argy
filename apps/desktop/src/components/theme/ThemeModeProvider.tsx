import {
  createContext,
  type ReactNode,
  useCallback,
  useContext,
  useEffect,
  useState,
} from "react";

export type DesktopThemeMode = "dark" | "light";

export const THEME_MODE_STORAGE_KEY = "argy.desktop.themeMode";

interface ThemeModeContextValue {
  themeMode: DesktopThemeMode;
  setThemeMode: (nextMode: DesktopThemeMode) => void;
  toggleThemeMode: () => void;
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

export interface ThemeModeProviderProps {
  children: ReactNode;
  defaultMode?: DesktopThemeMode;
  syncDocumentElement?: boolean;
}

export function ThemeModeProvider({
  children,
  defaultMode = "dark",
  syncDocumentElement = true,
}: ThemeModeProviderProps) {
  const [themeMode, setThemeModeState] = useState<DesktopThemeMode>(() =>
    readInitialThemeMode(defaultMode, syncDocumentElement),
  );

  useEffect(() => {
    if (!syncDocumentElement) {
      return;
    }
    document.documentElement.classList.toggle("dark", themeMode === "dark");
    window.localStorage.setItem(THEME_MODE_STORAGE_KEY, themeMode);
  }, [syncDocumentElement, themeMode]);

  const setThemeMode = useCallback((nextMode: DesktopThemeMode) => {
    setThemeModeState(nextMode);
  }, []);

  const toggleThemeMode = useCallback(() => {
    setThemeModeState((current) => (current === "dark" ? "light" : "dark"));
  }, []);

  return (
    <ThemeModeContext.Provider
      value={{ themeMode, setThemeMode, toggleThemeMode }}
    >
      {children}
    </ThemeModeContext.Provider>
  );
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
