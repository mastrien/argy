import { useMemo } from "react";
import { hasLocalAudio } from "@/domain/localAudio";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { MusicPackagesView } from "./MusicPackagesView";
import type { MusicPackagesController } from "./useMusicPackages";

export interface MusicPackagesSectionProps {
  packages: MusicPackagesController;
  items: readonly LibraryMediaItem[];
}

export function MusicPackagesSection({ packages, items }: MusicPackagesSectionProps) {
  // Não há o que exportar de uma faixa sem o arquivo aqui.
  const exportable = useMemo(() => items.filter(hasLocalAudio), [items]);
  return (
    <MusicPackagesView
      items={exportable}
      onCancel={packages.cancel}
      onChooseImport={packages.chooseImport}
      onClose={packages.close}
      onExport={packages.exportSelected}
      onImport={packages.importSelected}
      onStartExport={packages.startExport}
      state={packages.state}
    />
  );
}
