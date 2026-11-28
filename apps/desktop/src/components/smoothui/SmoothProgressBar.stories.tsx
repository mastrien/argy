import type { Meta, StoryObj } from "@storybook/react";
import { SmoothProgressBar } from "./SmoothProgressBar";

const meta: Meta<typeof SmoothProgressBar> = {
  title: "SmoothUI/SmoothProgressBar",
  component: SmoothProgressBar,
};

export default meta;
type Story = StoryObj<typeof SmoothProgressBar>;

export const AllStates: Story = {
  render: () => (
    <div className="flex w-full max-w-md flex-col gap-4">
      <SmoothProgressBar label="Fila aguardando" showPercentage value={0} />
      <SmoothProgressBar
        indeterminate
        label="Validando link público do Google Drive"
        tone="warning"
      />
      <SmoothProgressBar
        label="Extraindo áudio MP3 (320 kbps)"
        showPercentage
        tone="brand"
        value={64}
      />
      <SmoothProgressBar
        label="Conversão concluída e vídeo temporário removido"
        showPercentage
        tone="success"
        value={100}
      />
      <SmoothProgressBar
        label="Operação cancelada: arquivo não é vídeo"
        showPercentage
        tone="destructive"
        value={25}
      />
    </div>
  ),
};
