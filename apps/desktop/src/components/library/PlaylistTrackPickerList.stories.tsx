import type { Meta, StoryObj } from "@storybook/react";
import { PlaylistTrackPickerList } from "./PlaylistTrackPickerList";
import { buildPickerSampleTrack } from "./pickerSampleTracks";

const meta: Meta<typeof PlaylistTrackPickerList> = {
  title: "Library/PlaylistTrackPickerList",
  component: PlaylistTrackPickerList,
  args: {
    items: [
      buildPickerSampleTrack("m1", "Ambient Wave"),
      buildPickerSampleTrack("m2", "Night Drive"),
    ],
    idsInPlaylist: new Set(["m1"]),
    selectedIds: ["m2"],
    onToggle: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof PlaylistTrackPickerList>;

export const WithSelection: Story = {};

export const Saving: Story = { args: { disabled: true } };

export const NoMatches: Story = { args: { items: [] } };

export const EmptyLibrary: Story = {
  args: { items: [], emptyMessage: "Sua biblioteca está vazia." },
};
