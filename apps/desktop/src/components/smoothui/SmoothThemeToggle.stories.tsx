import type { Meta, StoryObj } from "@storybook/react";
import { SmoothThemeToggle } from "./SmoothThemeToggle";

const meta: Meta<typeof SmoothThemeToggle> = {
  title: "SmoothUI/SmoothThemeToggle",
  component: SmoothThemeToggle,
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
