import type { PackageTrackPreview } from "@/domain/musicPackage";

/** Faixas fictícias de um pacote, para stories e testes. */
export const SAMPLE_PACKAGE_TRACKS: readonly PackageTrackPreview[] = [
  {
    id: "t1",
    title: "Ambient Wave",
    author: "Studio North",
    durationSeconds: 215,
    audioBytes: 7_340_032,
    alreadyInLibrary: false,
  },
  {
    id: "t2",
    title: "Night Drive",
    author: "Night Lab",
    durationSeconds: 180,
    audioBytes: 5_242_880,
    alreadyInLibrary: true,
  },
];
