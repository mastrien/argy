import type { Preview } from "@storybook/react";
import { ThemeModeProvider } from "../src/components/theme/ThemeModeProvider";
import {
  type DesktopAccentColor,
  isValidDesktopAccentColor,
  SUPPORTED_ACCENT_COLORS,
} from "../src/domain/mediaCategorization";
import "../src/styles/smoothuiTheme.css";

const preview: Preview = {
  globalTypes: {
    theme: {
      description: "Tema visual do Argy Desktop",
      defaultValue: "side-by-side",
      toolbar: {
        title: "Tema",
        icon: "mirror",
        items: [
          { value: "dark", title: "Dark" },
          { value: "light", title: "Light" },
          { value: "side-by-side", title: "Dark + Light" },
        ],
      },
    },
    accent: {
      description: "Cor de destaque do Argy Desktop",
      defaultValue: "pink",
      toolbar: {
        title: "Destaque",
        icon: "paintbrush",
        items: SUPPORTED_ACCENT_COLORS.map((color) => ({
          value: color.id,
          title: color.label,
        })),
      },
    },
  },
  decorators: [
    (Story, context) => {
      const selectedTheme =
        (context.globals["theme"] as string | undefined) ?? "side-by-side";
      const rawAccent = context.globals["accent"] as string | undefined;
      const selectedAccent: DesktopAccentColor =
        rawAccent && isValidDesktopAccentColor(rawAccent) ? rawAccent : "pink";

      if (selectedTheme === "side-by-side") {
        return (
          <div className="grid gap-4 md:grid-cols-2">
            <ThemeModeProvider
              defaultAccent={selectedAccent}
              defaultMode="dark"
              key={`dark-${selectedAccent}`}
              syncDocumentElement={false}
            >
              <div className="dark rounded-xl border border-border bg-background p-4 text-foreground">
                <p className="mb-3 font-mono text-[11px] uppercase tracking-wider text-muted-foreground">
                  Dark
                </p>
                <Story />
              </div>
            </ThemeModeProvider>
            <ThemeModeProvider
              defaultAccent={selectedAccent}
              defaultMode="light"
              key={`light-${selectedAccent}`}
              syncDocumentElement={false}
            >
              <div className="light rounded-xl border border-border bg-background p-4 text-foreground">
                <p className="mb-3 font-mono text-[11px] uppercase tracking-wider text-muted-foreground">
                  Light
                </p>
                <Story />
              </div>
            </ThemeModeProvider>
          </div>
        );
      }

      const mode = selectedTheme === "dark" ? "dark" : "light";
      return (
        <ThemeModeProvider
          defaultAccent={selectedAccent}
          defaultMode={mode}
          key={`${mode}-${selectedAccent}`}
          syncDocumentElement={false}
        >
          <div
            className={`${mode} min-h-[120px] bg-background p-4 text-foreground`}
          >
            <Story />
          </div>
        </ThemeModeProvider>
      );
    },
  ],
};

export default preview;
