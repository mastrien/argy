import { Disc3, Mic } from "lucide-react";
import { useState } from "react";
import { resolveMediaCoverSrc } from "@/adapters/tauriDesktopLibraryAdapter";
import type { MediaCategory } from "@/domain/mediaCategorization";
import { mergeClassNames } from "@/lib/mergeClassNames";

export type MediaCoverThumbnailSize = "xs" | "sm" | "md";

export interface MediaCoverThumbnailProps {
  title: string;
  category: MediaCategory;
  coverArtPath?: string | null;
  size?: MediaCoverThumbnailSize;
  className?: string;
}

const SIZE_CLASSES: Record<MediaCoverThumbnailSize, string> = {
  xs: "size-8 rounded-md",
  sm: "size-9 rounded-lg",
  md: "size-11 rounded-xl",
};

const ICON_CLASSES: Record<MediaCoverThumbnailSize, string> = {
  xs: "size-3.5",
  sm: "size-4",
  md: "size-5",
};

export function MediaCoverThumbnail({
  title,
  category,
  coverArtPath,
  size = "md",
  className,
}: MediaCoverThumbnailProps) {
  const [failedSrc, setFailedSrc] = useState<string | null>(null);
  const resolvedSrc = resolveMediaCoverSrc(coverArtPath);
  const showImage = resolvedSrc !== null && failedSrc !== resolvedSrc;

  return (
    <span
      className={mergeClassNames(
        "relative flex shrink-0 items-center justify-center overflow-hidden bg-brand/15 text-brand-ink",
        SIZE_CLASSES[size],
        className,
      )}
    >
      {showImage ? (
        <img
          alt={`Capa de ${title}`}
          className="size-full object-cover"
          onError={() => setFailedSrc(resolvedSrc)}
          src={resolvedSrc}
        />
      ) : category === "podcast" ? (
        <Mic aria-hidden="true" className={ICON_CLASSES[size]} />
      ) : (
        <Disc3 aria-hidden="true" className={ICON_CLASSES[size]} />
      )}
    </span>
  );
}
