import type { Meta, StoryObj } from "@storybook/react";
import { AudioDeduplicationView } from "./AudioDeduplicationView";
import { buildSampleDuplicateGroups } from "./sampleDuplicateGroups";

const meta: Meta<typeof AudioDeduplicationView> = {
  title: "Dedup/AudioDeduplicationView",
  component: AudioDeduplicationView,
  args: {
    state: { phase: "idle" },
    keptBySourceKey: {},
    libraryCount: 12,
    onScan: () => undefined,
    onCancel: () => undefined,
    onKeep: () => undefined,
    onRemove: () => undefined,
    onClose: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof AudioDeduplicationView>;

export const Idle: Story = {};
export const EmptyLibrary: Story = { args: { libraryCount: 0 } };
export const ScanError: Story = {
  args: { state: { phase: "idle", errorMessage: "Falha ao consultar a biblioteca." } },
};
export const Scanning: Story = { args: { state: { phase: "scanning", done: 4, total: 12 } } };
export const Removing: Story = { args: { state: { phase: "removing", done: 1, total: 3 } } };
export const Review: Story = {
  args: { state: { phase: "review", groups: buildSampleDuplicateGroups(), unreadableCount: 1 } },
};
export const NothingDuplicated: Story = {
  args: { state: { phase: "review", groups: [], unreadableCount: 0 } },
};
export const Done: Story = {
  args: { state: { phase: "done", removedCount: 2, freedBytes: 14_680_064, failures: [] } },
};
export const DoneWithFailures: Story = {
  args: {
    state: {
      phase: "done",
      removedCount: 1,
      freedBytes: 7_340_032,
      failures: ["Ambient Wave: arquivo em uso"],
    },
  },
};
