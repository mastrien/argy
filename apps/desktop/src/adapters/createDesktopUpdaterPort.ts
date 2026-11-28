import { InMemoryDesktopUpdaterAdapter } from "@/adapters/inMemoryDesktopUpdaterAdapter";
import { isTauriRuntimeAvailable } from "@/adapters/tauriDesktopLibraryAdapter";
import { TauriDesktopUpdaterAdapter } from "@/adapters/tauriDesktopUpdaterAdapter";
import type { DesktopUpdaterPort } from "@/services/desktopUpdaterPort";

export function createDefaultDesktopUpdaterPort(): DesktopUpdaterPort {
  if (isTauriRuntimeAvailable()) {
    return new TauriDesktopUpdaterAdapter();
  }
  return new InMemoryDesktopUpdaterAdapter();
}
