import type { Meta, StoryObj } from "@storybook/react";
import { DesktopQuickCaptureBar } from "./DesktopQuickCaptureBar";

const meta: Meta<typeof DesktopQuickCaptureBar> = {
  title: "Shell/DesktopQuickCaptureBar",
  component: DesktopQuickCaptureBar,
  args: {
    onSubmitUrl: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof DesktopQuickCaptureBar>;

export const EmptyIdle: Story = {
  args: {
    isSubmitting: false,
  },
};

export const SubmittingState: Story = {
  args: {
    isSubmitting: true,
  },
};
