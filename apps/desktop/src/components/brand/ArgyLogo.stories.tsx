import type { Meta, StoryObj } from "@storybook/react";
import { ArgyLogo } from "./ArgyLogo";

const meta: Meta<typeof ArgyLogo> = {
  title: "Brand/ArgyLogo",
  component: ArgyLogo,
};

export default meta;
type Story = StoryObj<typeof ArgyLogo>;

export const Default: Story = {
  args: {
    className: "size-9",
  },
};

export const Compact: Story = {
  args: {
    className: "size-6",
  },
};

export const Showcase: Story = {
  args: {
    className: "size-20 rounded-full ring-1 ring-border",
  },
};

export const Decorative: Story = {
  args: {
    className: "size-9",
    decorative: true,
  },
};
