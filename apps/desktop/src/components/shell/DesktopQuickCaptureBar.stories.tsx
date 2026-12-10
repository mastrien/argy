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

export const YoutubeDetected: Story = {
  args: {
    initialUrl: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
  },
};

export const GoogleDriveDetected: Story = {
  args: {
    initialUrl: "https://drive.google.com/file/d/1AbCDefGhIjkLmNoPqRsTuVwXyZ/view",
  },
};

export const UnsupportedUrlDetected: Story = {
  args: {
    initialUrl: "https://example.com/documento.pdf",
  },
};

export const ClipboardUnavailable: Story = {
  args: {
    initialClipboardError: true,
  },
};

export const SubmittingState: Story = {
  args: {
    initialUrl: "https://www.youtube.com/playlist?list=PLArgyDemo",
    isSubmitting: true,
  },
};
