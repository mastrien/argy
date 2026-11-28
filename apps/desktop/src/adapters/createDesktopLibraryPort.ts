import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";
import { InMemoryDesktopLibraryAdapter } from "./inMemoryDesktopLibraryAdapter";
import {
  isTauriRuntimeAvailable,
  TauriDesktopLibraryAdapter,
} from "./tauriDesktopLibraryAdapter";

export function createDefaultDesktopLibraryPort(): DesktopLibraryPort {
  if (isTauriRuntimeAvailable()) {
    return new TauriDesktopLibraryAdapter();
  }
  return new InMemoryDesktopLibraryAdapter();
}
