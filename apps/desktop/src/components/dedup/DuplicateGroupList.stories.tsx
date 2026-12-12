import type { Meta, StoryObj } from "@storybook/react";
import { DuplicateGroupList } from "./DuplicateGroupList";
import { buildSampleDuplicateGroups } from "./sampleDuplicateGroups";

const meta: Meta<typeof DuplicateGroupList> = {
  title: "Dedup/DuplicateGroupList",
  component: DuplicateGroupList,
  args: { groups: buildSampleDuplicateGroups(), keptByHash: {}, onKeep: () => undefined },
};

export default meta;
type Story = StoryObj<typeof DuplicateGroupList>;

export const SuggestedCopy: Story = {};
export const ChosenByUser: Story = { args: { keptByHash: { x: "m2" } } };
export const Empty: Story = { args: { groups: [] } };
