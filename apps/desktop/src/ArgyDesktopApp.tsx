import {
  ArgyDesktopShell,
  type ShellPreviewState,
} from "./components/shell/ArgyDesktopShell";
import { ThemeModeProvider } from "./components/theme/ThemeModeProvider";

export interface ArgyDesktopAppProps {
  foundationStatus?: "empty" | "loading" | "ready" | "error";
  syncDocumentTheme?: boolean;
}

function mapStatusToShellPreview(
  status: NonNullable<ArgyDesktopAppProps["foundationStatus"]>,
): ShellPreviewState {
  switch (status) {
    case "empty":
      return "empty";
    case "loading":
      return "loading";
    case "error":
      return "error";
    case "ready":
      return "completed";
  }
}

export function ArgyDesktopApp({
  foundationStatus = "ready",
  syncDocumentTheme = true,
}: ArgyDesktopAppProps) {
  return (
    <ThemeModeProvider syncDocumentElement={syncDocumentTheme}>
      <ArgyDesktopShell
        activeDownloadsCount={foundationStatus === "loading" ? 1 : 0}
        initialSection="downloads"
        previewState={mapStatusToShellPreview(foundationStatus)}
      />
    </ThemeModeProvider>
  );
}
