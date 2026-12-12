import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { MusicPackagesView } from "./MusicPackagesView";
import type { MusicPackagesController } from "./useMusicPackages";

export interface MusicPackagesSectionProps {
  packages: MusicPackagesController;
  items: readonly LibraryMediaItem[];
}

export function MusicPackagesSection({ packages, items }: MusicPackagesSectionProps) {
  return (
    <MusicPackagesView
      items={items}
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
