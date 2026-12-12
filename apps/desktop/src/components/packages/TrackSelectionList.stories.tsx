import type { Meta, StoryObj } from "@storybook/react";
import { TrackSelectionList } from "./TrackSelectionList";

const meta: Meta<typeof TrackSelectionList> = {
  title: "Packages/TrackSelectionList",
  component: TrackSelectionList,
  args: {
    tracks: [
      { id: "a", title: "Ambient Wave", detail: "Studio North • 03:35" },
      { id: "b", title: "Night Drive", detail: "Night Lab • 03:00" },
    ],
    confirmLabel: "Exportar",
    onConfirm: () => undefined,
    onCancel: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof TrackSelectionList>;

export const AllSelected: Story = {};
export const Empty: Story = { args: { tracks: [] } };
