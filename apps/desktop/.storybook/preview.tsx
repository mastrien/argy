import type { Preview } from "@storybook/react";
import { ThemeModeProvider } from "../src/components/theme/ThemeModeProvider";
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
  },
  decorators: [
    (Story, context) => {
      const selectedTheme =
        (context.globals["theme"] as string | undefined) ?? "side-by-side";

      if (selectedTheme === "side-by-side") {
        return (
          <div className="grid gap-4 md:grid-cols-2">
            <ThemeModeProvider defaultMode="dark" syncDocumentElement={false}>
              <div className="dark rounded-xl border border-border bg-background p-4 text-foreground">
                <p className="mb-3 font-mono text-[11px] uppercase tracking-wider text-muted-foreground">
                  Dark
                </p>
                <Story />
              </div>
            </ThemeModeProvider>
            <ThemeModeProvider defaultMode="light" syncDocumentElement={false}>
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
        <ThemeModeProvider defaultMode={mode} syncDocumentElement={false}>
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
