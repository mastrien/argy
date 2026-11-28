import type { Meta, StoryObj } from "@storybook/react";
import { TransparentDownloadPreviewPanel } from "./TransparentDownloadPreviewPanel";

const meta: Meta<typeof TransparentDownloadPreviewPanel> = {
  title: "Shell/TransparentDownloadPreviewPanel",
  component: TransparentDownloadPreviewPanel,
  args: {
    sectionLabel: "Downloads",
  },
};

export default meta;
type Story = StoryObj<typeof TransparentDownloadPreviewPanel>;

export const EmptyQueue: Story = {
  args: { previewState: "empty" },
};

export const LoadingProbe: Story = {
  args: { previewState: "loading" },
};

export const InProgressWithTempVideo: Story = {
  args: { previewState: "progress" },
};

export const CompletedWithTempDeleted: Story = {
  args: { previewState: "completed" },
};

export const CancelledNonVideoError: Story = {
  args: { previewState: "error" },
};
