import { Disc3, ListMusic, Mic } from "lucide-react";
import { useState } from "react";
import { resolveMediaCoverSrc } from "@/adapters/tauriDesktopLibraryAdapter";
import type { PlaylistCoverTile } from "@/domain/mediaCategorization";
import { mergeClassNames } from "@/lib/mergeClassNames";

export interface PlaylistCoverMosaicProps {
  covers?: readonly PlaylistCoverTile[];
  size?: "sm" | "md";
}

// Decorativo: o nome da playlist já está ao lado.
export function PlaylistCoverMosaic({ covers = [], size = "md" }: PlaylistCoverMosaicProps) {
  const tiles = covers.slice(0, 4);
  return (
    <span
      aria-hidden="true"
      className={mergeClassNames(
        "grid shrink-0 gap-px overflow-hidden rounded-lg bg-brand/15 text-brand-ink",
        tiles.length > 1 && "grid-cols-2 grid-rows-2 bg-background",
        size === "sm" ? "size-8" : "size-11",
      )}
      data-testid="playlist-cover-mosaic"
    >
      {tiles.length === 0 ? <ListMusic className="size-4 place-self-center" /> : null}
      {tiles.map((tile, index) => (
        <MosaicTile key={`${index}-${tile.coverArtPath}`} tile={tile} />
      ))}
      {tiles.length > 1
        ? Array.from({ length: 4 - tiles.length }, (_, index) => (
            <span className="bg-brand/10" key={`empty-${index}`} />
          ))
        : null}
    </span>
  );
}

function MosaicTile({ tile }: { tile: PlaylistCoverTile }) {
  const [hasFailed, setHasFailed] = useState(false);
  const src = resolveMediaCoverSrc(tile.coverArtPath);
  const Icon = tile.category === "podcast" ? Mic : Disc3;
  return (
    <span className="flex min-h-0 min-w-0 items-center justify-center overflow-hidden bg-brand/15">
      {src && !hasFailed ? (
        <img alt="" className="size-full object-cover" onError={() => setHasFailed(true)} src={src} />
      ) : (
        <Icon className="size-1/2" />
      )}
    </span>
  );
}
