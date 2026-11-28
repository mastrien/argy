import type { Preview } from "@storybook/react";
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
            <div className="dark rounded-xl border border-border bg-background p-4 text-foreground">
              <p className="mb-3 font-mono text-[11px] uppercase tracking-wider text-muted-foreground">
                Dark
              </p>
              <Story />
            </div>
            <div className="rounded-xl border border-border bg-background p-4 text-foreground">
              <p className="mb-3 font-mono text-[11px] uppercase tracking-wider text-muted-foreground">
                Light
              </p>
              <Story />
            </div>
          </div>
        );
      }

      return (
        <div
          className={
            selectedTheme === "dark"
              ? "dark min-h-[120px] bg-background p-4 text-foreground"
              : "min-h-[120px] bg-background p-4 text-foreground"
          }
        >
          <Story />
        </div>
      );
    },
  ],
};

export default preview;
