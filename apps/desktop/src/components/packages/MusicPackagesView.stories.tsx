import type { Meta, StoryObj } from "@storybook/react";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { MusicPackagesView } from "./MusicPackagesView";
import { SAMPLE_PACKAGE_TRACKS } from "./samplePackageTracks";

const meta: Meta<typeof MusicPackagesView> = {
  title: "Packages/MusicPackagesView",
  component: MusicPackagesView,
  args: {
    state: { phase: "idle" },
    items: [buildPickerSampleTrack("m1", "Ambient Wave")],
    onStartExport: () => undefined,
    onChooseImport: () => undefined,
    onExport: () => undefined,
    onImport: () => undefined,
    onCancel: () => undefined,
    onClose: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof MusicPackagesView>;

export const Idle: Story = {};
export const EmptyLibrary: Story = { args: { items: [] } };
export const Failed: Story = {
  args: { state: { phase: "idle", errorMessage: "O arquivo não é um pacote do Argy." } },
};
export const ChoosingExport: Story = { args: { state: { phase: "choosingExport" } } };
export const ChoosingImport: Story = {
  args: {
    state: { phase: "choosingImport", path: "p.zip", tracks: SAMPLE_PACKAGE_TRACKS },
  },
};
export const Reading: Story = { args: { state: { phase: "reading" } } };
export const ImportCancelled: Story = {
  args: {
    state: {
      phase: "done",
      summary: "Importação cancelada: nada foi adicionado.",
      notes: [],
    },
  },
};
export const Working: Story = {
  args: { state: { phase: "working", label: "Importando", done: 1, total: 4 } },
};
export const Done: Story = {
  args: {
    state: {
      phase: "done",
      summary: "1 faixa importada.",
      notes: ['Night Drive: já existe como "Night Drive"'],
    },
  },
};
