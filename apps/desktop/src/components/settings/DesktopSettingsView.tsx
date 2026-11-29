import { Check, FolderOpen, Palette, RefreshCw, Save } from "lucide-react";
import { type FormEvent, useEffect, useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { useOptionalDesktopThemeMode } from "@/components/theme/ThemeModeProvider";
import {
  type AudioBitrateKbps,
  type AudioOutputFormat,
  type DesktopAccentColor,
  type DesktopAppSettings,
  SUPPORTED_ACCENT_COLORS,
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
  const optionalTheme = useOptionalDesktopThemeMode();
  const [outputDirectory, setOutputDirectory] = useState(
    settings.outputDirectory,
  );
  const [defaultAudioFormat, setDefaultAudioFormat] =
    useState<AudioOutputFormat>(settings.defaultAudioFormat);
  const [defaultBitrateKbps, setDefaultBitrateKbps] =
    useState<AudioBitrateKbps>(settings.defaultBitrateKbps);
  const [accentColor, setAccentColor] = useState<DesktopAccentColor>(
    settings.accentColor ?? optionalTheme?.accentColor ?? "pink",
  );

  useEffect(() => {
    setOutputDirectory(settings.outputDirectory);
    setDefaultAudioFormat(settings.defaultAudioFormat);
    setDefaultBitrateKbps(settings.defaultBitrateKbps);
    if (settings.accentColor) {
      setAccentColor(settings.accentColor);
    }
  }, [settings]);

  const isLossless = defaultAudioFormat === "flac";
  const canSave = outputDirectory.trim().length > 0 && !isSaving;

  function handleSelectAccentColor(nextAccent: DesktopAccentColor) {
    setAccentColor(nextAccent);
    optionalTheme?.setAccentColor(nextAccent);
  }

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
      accentColor,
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

        <div className="flex flex-col gap-2">
          <div className="flex items-center gap-1.5 text-xs font-medium text-foreground">
            <Palette className="size-3.5 text-brand-ink" />
            <span>Cor de destaque da interface</span>
          </div>
          <div className="flex flex-wrap items-center gap-2" role="group" aria-label="Cor de destaque da interface">
            {SUPPORTED_ACCENT_COLORS.map((option) => {
              const isSelected = accentColor === option.id;
              return (
                <button
                  aria-label={`Cor de destaque ${option.label}`}
                  aria-pressed={isSelected}
                  className={`inline-flex cursor-pointer items-center gap-2 rounded-xl border px-3 py-1.5 text-xs font-medium transition-colors focus-visible:outline-2 focus-visible:outline-ring ${
                    isSelected
                      ? "border-brand bg-brand/15 text-foreground"
                      : "border-border bg-background text-muted-foreground hover:bg-secondary hover:text-foreground"
                  }`}
                  key={option.id}
                  onClick={() => handleSelectAccentColor(option.id)}
                  type="button"
                >
                  <span
                    className="flex size-4 items-center justify-center rounded-full border border-black/15"
                    style={{ backgroundColor: option.swatchHex }}
                  >
                    {isSelected ? (
                      <Check className="size-2.5 text-white drop-shadow" />
                    ) : null}
                  </span>
                  <span>{option.label}</span>
                </button>
              );
            })}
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
