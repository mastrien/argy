import type { Meta, StoryObj } from "@storybook/react";
import { MissingAudioDialog } from "./MissingAudioDialog";

const meta: Meta<typeof MissingAudioDialog> = {
  title: "Sync/MissingAudioDialog",
  component: MissingAudioDialog,

  // O transform contém o overlay fixed: cada tema mostra o próprio diálogo.
  decorators: [
    (Story) => (
      <div className="relative h-72 transform-gpu">
        <Story />
      </div>
    ),
  ],
  args: {
    title: "Só no Celular",
    step: "ask",
    onRequest: () => undefined,
    onClose: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof MissingAudioDialog>;

export const Checking: Story = { args: { step: "checking" } };
export const Ask: Story = {};
export const AlreadyRequested: Story = { args: { step: "requested" } };
export const Sending: Story = { args: { step: "sending" } };
export const Sent: Story = { args: { step: "sent" } };
export const Failed: Story = {
  args: { step: "failed", errorMessage: "Esta faixa não pode ser pedida agora." },
};
