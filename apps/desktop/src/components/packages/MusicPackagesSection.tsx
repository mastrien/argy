import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type { MusicPackagePort } from "@/services/musicPackagePort";
import { MusicPackagesView } from "./MusicPackagesView";
import { useMusicPackages } from "./useMusicPackages";

export interface MusicPackagesSectionProps {
  port: MusicPackagePort;
  items: readonly LibraryMediaItem[];
  onLibraryChanged: () => void;
}

export function MusicPackagesSection({
  port,
  items,
  onLibraryChanged,
}: MusicPackagesSectionProps) {
  const packages = useMusicPackages({ port, items, onLibraryChanged });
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
