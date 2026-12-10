import {
  ClipboardPaste,
  Download,
  Eraser,
  HardDrive,
  Link2,
  Youtube,
} from "lucide-react";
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
  initialClipboardError?: boolean;
  readClipboardText?: () => Promise<string>;
}

// No WebView2 a primeira leitura pede permissão ao usuário; pode ser negada.
function readSystemClipboardText(): Promise<string> {
  return navigator.clipboard.readText();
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
  initialClipboardError = false,
  readClipboardText = readSystemClipboardText,
}: DesktopQuickCaptureBarProps) {
  const [urlInput, setUrlInput] = useState(initialUrl);
  const detectedKind = detectUrlSourceKind(urlInput);
  const canSubmit =
    !isSubmitting &&
    (detectedKind === "youtube" || detectedKind === "google-drive");

  const [hasClipboardError, setHasClipboardError] = useState(initialClipboardError);

  function changeUrl(nextUrl: string) {
    setUrlInput(nextUrl);
    setHasClipboardError(false);
  }

  async function handlePaste() {
    try {
      const pasted = (await readClipboardText()).trim();
      // Área de transferência vazia não apaga o que já foi digitado.
      if (pasted) {
        changeUrl(pasted);
      }
    } catch {
      setHasClipboardError(true);
    }
  }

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
          onChange={(event) => changeUrl(event.target.value)}
          placeholder="Cole um link do YouTube (vídeo/playlist) ou vídeo público do Google Drive..."
          type="url"
          value={urlInput}
        />
        <SourceKindBadge sourceKind={detectedKind} />
      </div>

      <SmoothButton
        disabled={isSubmitting}
        onClick={() => void handlePaste()}
        prefix={<ClipboardPaste />}
        size="sm"
        variant="outline"
      >
        Colar
      </SmoothButton>

      <SmoothButton
        disabled={isSubmitting || urlInput === ""}
        onClick={() => changeUrl("")}
        prefix={<Eraser />}
        size="sm"
        variant="outline"
      >
        Limpar
      </SmoothButton>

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

      {hasClipboardError ? (
        <p className="w-full text-xs text-destructive-ink" role="alert">
          Não foi possível ler a área de transferência. Cole com Ctrl+V no campo.
        </p>
      ) : null}
    </form>
  );
}
