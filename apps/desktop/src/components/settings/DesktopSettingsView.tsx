import { FolderOpen, RefreshCw, Save } from "lucide-react";
import { type FormEvent, useEffect, useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import {
  type AudioBitrateKbps,
  type AudioOutputFormat,
  type DesktopAppSettings,
  SUPPORTED_AUDIO_BITRATES,
  SUPPORTED_AUDIO_FORMATS,
} from "@/domain/mediaCategorization";

export interface DesktopSettingsViewProps {
  settings: DesktopAppSettings;
  isSaving?: boolean;
  saveStatus?: "idle" | "saved" | "error";
  errorMessage?: string | null;
  isCheckingUpdates?: boolean;
  onSaveSettings: (nextSettings: DesktopAppSettings) => void;
  onCheckForUpdates?: () => void;
}

export function DesktopSettingsView({
  settings,
  isSaving = false,
  saveStatus = "idle",
  errorMessage = null,
  isCheckingUpdates = false,
  onSaveSettings,
  onCheckForUpdates,
}: DesktopSettingsViewProps) {
  const [outputDirectory, setOutputDirectory] = useState(
    settings.outputDirectory,
  );
  const [defaultAudioFormat, setDefaultAudioFormat] =
    useState<AudioOutputFormat>(settings.defaultAudioFormat);
  const [defaultBitrateKbps, setDefaultBitrateKbps] =
    useState<AudioBitrateKbps>(settings.defaultBitrateKbps);

  useEffect(() => {
    setOutputDirectory(settings.outputDirectory);
    setDefaultAudioFormat(settings.defaultAudioFormat);
    setDefaultBitrateKbps(settings.defaultBitrateKbps);
  }, [settings]);

  const isLossless = defaultAudioFormat === "flac";
  const canSave = outputDirectory.trim().length > 0 && !isSaving;

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const trimmedDir = outputDirectory.trim();
    if (!trimmedDir) {
      return;
    }
    onSaveSettings({
      outputDirectory: trimmedDir,
      defaultAudioFormat,
      defaultBitrateKbps,
    });
  }

  return (
    <section className="flex flex-col gap-4">
      {saveStatus === "saved" ? (
        <SmoothAlert
          description={`Arquivos serão salvos em ${settings.outputDirectory}.`}
          title="Configurações salvas no banco local"
          variant="success"
        />
      ) : null}

      {saveStatus === "error" || errorMessage ? (
        <SmoothAlert
          description={errorMessage ?? "Verifique a pasta informada."}
          title="Não foi possível salvar as configurações"
          variant="destructive"
        />
      ) : null}

      <form
        className="flex flex-col gap-4 rounded-2xl border border-border bg-card p-5"
        onSubmit={handleSubmit}
      >
        <div className="flex flex-col gap-1.5">
          <label
            className="text-xs font-medium text-foreground"
            htmlFor="argy-output-dir"
          >
            Pasta padrão de saída dos áudios
          </label>
          <div className="flex items-center gap-2 rounded-xl border border-border bg-background px-3 py-2 focus-within:ring-2 focus-within:ring-ring">
            <FolderOpen className="size-4 shrink-0 text-muted-foreground" />
            <input
              className="w-full bg-transparent font-mono text-xs text-foreground outline-none"
              id="argy-output-dir"
              onChange={(event) => setOutputDirectory(event.target.value)}
              type="text"
              value={outputDirectory}
            />
          </div>
        </div>

        <div className="grid gap-4 sm:grid-cols-2">
          <div className="flex flex-col gap-1.5">
            <label
              className="text-xs font-medium text-foreground"
              htmlFor="argy-audio-format"
            >
              Formato padrão de extração
            </label>
            <select
              className="h-10 rounded-xl border border-border bg-background px-3 text-sm text-foreground"
              id="argy-audio-format"
              onChange={(event) =>
                setDefaultAudioFormat(event.target.value as AudioOutputFormat)
              }
              value={defaultAudioFormat}
            >
              {SUPPORTED_AUDIO_FORMATS.map((format) => (
                <option key={format} value={format}>
                  {format.toUpperCase()}
                </option>
              ))}
            </select>
          </div>

          <div className="flex flex-col gap-1.5">
            <label
              className="text-xs font-medium text-foreground"
              htmlFor="argy-audio-bitrate"
            >
              Bitrate padrão (kbps)
            </label>
            <select
              className="h-10 rounded-xl border border-border bg-background px-3 text-sm text-foreground disabled:opacity-50"
              disabled={isLossless}
              id="argy-audio-bitrate"
              onChange={(event) =>
                setDefaultBitrateKbps(
                  Number(event.target.value) as AudioBitrateKbps,
                )
              }
              value={defaultBitrateKbps}
            >
              {SUPPORTED_AUDIO_BITRATES.map((bitrate) => (
                <option key={bitrate} value={bitrate}>
                  {bitrate} kbps
                </option>
              ))}
            </select>
            {isLossless ? (
              <p className="text-[11px] text-muted-foreground">
                FLAC utiliza compressão sem perdas (lossless).
              </p>
            ) : null}
          </div>
        </div>

        <div className="flex flex-wrap items-center justify-between gap-2">
          {onCheckForUpdates ? (
            <SmoothButton
              loading={isCheckingUpdates}
              onClick={onCheckForUpdates}
              prefix={<RefreshCw />}
              size="sm"
              variant="outline"
            >
              Verificar atualizações
            </SmoothButton>
          ) : (
            <span />
          )}

          <SmoothButton
            color="accent"
            disabled={!canSave}
            loading={isSaving}
            prefix={<Save />}
            size="sm"
            type="submit"
            variant="candy"
          >
            Salvar configurações
          </SmoothButton>
        </div>
      </form>
    </section>
  );
}
