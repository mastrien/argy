import type { Meta, StoryObj } from "@storybook/react";
import { PlaylistTrackPickerDialog } from "./PlaylistTrackPickerDialog";
import { buildPickerSampleTrack } from "./pickerSampleTracks";

const meta: Meta<typeof PlaylistTrackPickerDialog> = {
  title: "Library/PlaylistTrackPickerDialog",
  component: PlaylistTrackPickerDialog,
  // O transform contém o overlay fixed: cada tema mostra o próprio diálogo.
  decorators: [
    (Story) => (
      <div className="relative h-[32rem] transform-gpu">
        <Story />
      </div>
    ),
  ],
  args: {
    playlistName: "Foco Noturno",
    items: [
      buildPickerSampleTrack("m1", "Ambient Wave"),
      buildPickerSampleTrack("m2", "Night Drive"),
      buildPickerSampleTrack("p1", "Episódio 12", "podcast"),
    ],
    trackIdsInPlaylist: ["m1"],
    onClose: () => undefined,
    onAdd: () => Promise.resolve(),
  },
};

export default meta;
type Story = StoryObj<typeof PlaylistTrackPickerDialog>;

export const Picking: Story = {};

export const EmptyLibrary: Story = { args: { items: [], trackIdsInPlaylist: [] } };

export const Saving: Story = { args: { initialSaving: true } };

export const SaveError: Story = { args: { initialError: "Playlist não encontrada." } };
