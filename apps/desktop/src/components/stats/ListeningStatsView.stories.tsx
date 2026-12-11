import type { Meta, StoryObj } from "@storybook/react";
import { summarizeListening } from "@/domain/listeningStats";
import { ListeningStatsView } from "./ListeningStatsView";
import { buildSampleListeningRecords } from "./sampleListeningRecords";

const NOW = new Date(2026, 11, 11);

const meta: Meta<typeof ListeningStatsView> = {
  title: "Stats/ListeningStatsView",
  component: ListeningStatsView,
  args: {
    range: "week",
    summary: summarizeListening(buildSampleListeningRecords(NOW), "week", NOW),
    onSelectRange: () => undefined,
    onClearHistory: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof ListeningStatsView>;

export const Filled: Story = {};
export const WholeHistory: Story = {
  args: {
    range: "all",
    summary: summarizeListening(buildSampleListeningRecords(NOW), "all", NOW),
  },
};
export const ConfirmingClear: Story = { args: { initialConfirmingClear: true } };
export const Loading: Story = { args: { summary: null, isLoading: true } };
export const Empty: Story = { args: { summary: summarizeListening([], "week", NOW) } };
export const LoadError: Story = {
  args: { summary: null, errorMessage: "Erro no banco de dados: arquivo ocupado." },
};
