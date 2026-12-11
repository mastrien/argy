import type { Meta, StoryObj } from "@storybook/react";
import { summarizeListening } from "@/domain/listeningStats";
import { ListeningBarChart } from "./ListeningBarChart";
import { buildSampleListeningRecords } from "./sampleListeningRecords";

const NOW = new Date(2026, 11, 11);
const records = buildSampleListeningRecords(NOW);

const meta: Meta<typeof ListeningBarChart> = {
  title: "Stats/ListeningBarChart",
  component: ListeningBarChart,
};

export default meta;
type Story = StoryObj<typeof ListeningBarChart>;

export const Week: Story = { args: { buckets: summarizeListening(records, "week", NOW).buckets } };
export const Month: Story = {
  args: { buckets: summarizeListening(records, "month", NOW).buckets },
};
export const NothingYet: Story = {
  args: { buckets: summarizeListening([], "week", NOW).buckets },
};
