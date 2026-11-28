import type { Meta, StoryObj } from "@storybook/react";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { SmoothThemeToggle } from "./SmoothThemeToggle";

const meta: Meta<typeof SmoothThemeToggle> = {
  title: "SmoothUI/SmoothThemeToggle",
  component: SmoothThemeToggle,
  decorators: [
    (Story) => (
      <ThemeModeProvider>
        <Story />
      </ThemeModeProvider>
    ),
  ],
};

export default meta;
type Story = StoryObj<typeof SmoothThemeToggle>;

export const WithLabel: Story = {
  args: {
    showLabel: true,
  },
};

export const IconOnly: Story = {
  args: {
    showLabel: false,
  },
};
