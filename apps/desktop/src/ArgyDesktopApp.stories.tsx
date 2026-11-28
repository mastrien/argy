import type { Meta, StoryObj } from "@storybook/react";
import { ArgyDesktopApp } from "./ArgyDesktopApp";

const meta: Meta<typeof ArgyDesktopApp> = {
  title: "Foundation/ArgyDesktopApp",
  component: ArgyDesktopApp,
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

export const EmptyLibraryState: Story = {
  args: {
    foundationStatus: "empty",
    statusDetail: "Nenhum áudio indexado ainda.",
  },
};

export const LoadingSidecarsState: Story = {
  args: {
    foundationStatus: "loading",
    statusDetail: "Validando yt-dlp, ffmpeg e ffprobe locais.",
  },
};

export const ErrorState: Story = {
  args: {
    foundationStatus: "error",
    statusDetail: "Não foi possível localizar o sidecar ffmpeg.",
  },
};
