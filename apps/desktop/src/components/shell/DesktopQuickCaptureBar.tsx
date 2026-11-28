import { Download, HardDrive, Link2, Youtube } from "lucide-react";
import { type FormEvent, useState } from "react";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import {
  detectUrlSourceKind,
  type UrlSourceKind,
} from "@/domain/formatDurationTimestamp";

export interface DesktopQuickCaptureBarProps {
  onSubmitUrl?: (url: string, sourceKind: "youtube" | "google-drive") => void;
  isSubmitting?: boolean;
  initialUrl?: string;
}

function SourceKindBadge({ sourceKind }: { sourceKind: UrlSourceKind }) {
  switch (sourceKind) {
    case "youtube":
      return (
        <SmoothBadge variant="success">
          <Youtube />
          YouTube
        </SmoothBadge>
      );
    case "google-drive":
      return (
        <SmoothBadge variant="default">
          <HardDrive />
          Google Drive
        </SmoothBadge>
      );
    case "unsupported":
      return (
        <SmoothBadge variant="destructive">Fonte não suportada</SmoothBadge>
      );
    case "empty":
      return <SmoothBadge variant="outline">YouTube / Drive</SmoothBadge>;
  }
}

export function DesktopQuickCaptureBar({
  onSubmitUrl,
  isSubmitting = false,
  initialUrl = "",
}: DesktopQuickCaptureBarProps) {
  const [urlInput, setUrlInput] = useState(initialUrl);
  const detectedKind = detectUrlSourceKind(urlInput);
  const canSubmit =
    !isSubmitting &&
    (detectedKind === "youtube" || detectedKind === "google-drive");

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (detectedKind !== "youtube" && detectedKind !== "google-drive") {
      return;
    }
    const cleaned = urlInput.trim();
    onSubmitUrl?.(cleaned, detectedKind);
    setUrlInput("");
  }

  return (
    <form
      aria-label="Captura rápida de URL"
      className="flex flex-wrap items-center gap-2.5 rounded-2xl border border-border bg-card p-3 shadow-xs"
      onSubmit={handleSubmit}
    >
      <div className="flex min-w-60 flex-1 items-center gap-2 rounded-xl border border-border bg-background px-3 py-2 focus-within:ring-2 focus-within:ring-ring">
        <Link2 className="size-4 shrink-0 text-muted-foreground" />
        <input
          aria-label="URL do YouTube ou Google Drive"
          className="w-full bg-transparent text-sm text-foreground outline-none placeholder:text-muted-foreground"
          onChange={(event) => setUrlInput(event.target.value)}
          placeholder="Cole um link do YouTube (vídeo/playlist) ou vídeo público do Google Drive..."
          type="url"
          value={urlInput}
        />
        <SourceKindBadge sourceKind={detectedKind} />
      </div>

      <SmoothButton
        color="accent"
        disabled={!canSubmit}
        loading={isSubmitting}
        prefix={<Download />}
        size="sm"
        type="submit"
        variant="candy"
      >
        Adicionar download
      </SmoothButton>
    </form>
  );
}
