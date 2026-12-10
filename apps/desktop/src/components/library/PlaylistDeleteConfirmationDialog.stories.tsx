import type { Meta, StoryObj } from "@storybook/react";
import { PlaylistDeleteConfirmationDialog } from "./PlaylistDeleteConfirmationDialog";

const meta: Meta<typeof PlaylistDeleteConfirmationDialog> = {
  title: "Library/PlaylistDeleteConfirmationDialog",
  component: PlaylistDeleteConfirmationDialog,

  // O transform contém o overlay fixed: cada tema mostra o próprio diálogo.
  decorators: [
    (Story) => (
      <div className="relative h-72 transform-gpu">
        <Story />
      </div>
    ),
  ],
  args: {
    playlist: { id: "pl-1", name: "Foco Noturno", trackCount: 2, createdAtEpochMs: 100 },
    onCancel: () => undefined,
    onConfirm: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof PlaylistDeleteConfirmationDialog>;

export const FirstStep: Story = {};

export const FinalStep: Story = { args: { initialStep: "confirm" } };
