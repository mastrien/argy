import type { Meta, StoryObj } from "@storybook/react";
import { DesktopSettingsView } from "./DesktopSettingsView";

const meta: Meta<typeof DesktopSettingsView> = {
  title: "Settings/DesktopSettingsView",
  component: DesktopSettingsView,
  args: {
    onSaveSettings: () => undefined,
    onCheckForUpdates: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof DesktopSettingsView>;

export const DefaultMp3Settings: Story = {
  args: {
    settings: {
      outputDirectory: "C:/Users/Argy/Music/Argy",
      defaultAudioFormat: "mp3",
      defaultBitrateKbps: 320,
    },
    saveStatus: "idle",
  },
};

export const FlacLosslessSelected: Story = {
  args: {
    settings: {
      outputDirectory: "D:/Biblioteca/FLAC",
      defaultAudioFormat: "flac",
      defaultBitrateKbps: 320,
    },
    saveStatus: "idle",
  },
};

export const SavedSuccessState: Story = {
  args: {
    settings: {
      outputDirectory: "C:/Users/Argy/Music/Argy",
      defaultAudioFormat: "opus",
      defaultBitrateKbps: 192,
    },
    saveStatus: "saved",
  },
};

export const SaveErrorState: Story = {
  args: {
    settings: {
      outputDirectory: "",
      defaultAudioFormat: "mp3",
      defaultBitrateKbps: 320,
    },
    saveStatus: "error",
    errorMessage: "A pasta de saída não pode estar vazia.",
  },
};

export const CheckingUpdatesState: Story = {
  args: {
    settings: {
      outputDirectory: "C:/Users/Argy/Music/Argy",
      defaultAudioFormat: "mp3",
      defaultBitrateKbps: 320,
      accentColor: "pink",
    },
    isCheckingUpdates: true,
  },
};

export const PurpleAccentSelected: Story = {
  args: {
    settings: {
      outputDirectory: "C:/Users/Argy/Music/Argy",
      defaultAudioFormat: "mp3",
      defaultBitrateKbps: 320,
      accentColor: "purple",
    },
  },
};
