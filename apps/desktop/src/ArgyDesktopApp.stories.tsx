import type { Meta, StoryObj } from "@storybook/react";
import { ArgyDesktopApp } from "./ArgyDesktopApp";

const meta: Meta<typeof ArgyDesktopApp> = {
  title: "Foundation/ArgyDesktopApp",
  component: ArgyDesktopApp,
  args: {
    syncDocumentTheme: false,
  },
  parameters: {
    layout: "fullscreen",
  },
};

export default meta;
type Story = StoryObj<typeof ArgyDesktopApp>;

export const ReadyState: Story = {
  args: {
    foundationStatus: "ready",
  },
};

export const EmptyState: Story = {
  args: {
    foundationStatus: "empty",
  },
};

export const LoadingState: Story = {
  args: {
    foundationStatus: "loading",
  },
};

export const ErrorState: Story = {
  args: {
    foundationStatus: "error",
  },
};
