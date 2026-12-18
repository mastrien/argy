import type { Meta, StoryObj } from "@storybook/react";
import { useState } from "react";
import {
  createPlayerVolumeState,
  resolveEffectiveAudioVolume,
  setPlayerVolumeLevel,
  togglePlayerMute,
} from "@/domain/playerVolume";
import { SmoothVolumeControl } from "./SmoothVolumeControl";

const meta: Meta<typeof SmoothVolumeControl> = {
  title: "SmoothUI/SmoothVolumeControl",
  component: SmoothVolumeControl,
};

export default meta;
type Story = StoryObj<typeof SmoothVolumeControl>;

function InteractiveVolumePreview() {
  const [state, setState] = useState(() => createPlayerVolumeState(0.75, false));

  return (
    <SmoothVolumeControl
      isMuted={state.isMuted}
      onChangeVolume={(next) =>
        setState((current) => setPlayerVolumeLevel(current, next))
      }
      onToggleMute={() => setState((current) => togglePlayerMute(current))}
      volume={resolveEffectiveAudioVolume(state)}
    />
  );
}

export const Interactive: Story = {
  render: () => <InteractiveVolumePreview />,
};

export const FullVolume: Story = {
  args: {
    volume: 1,
    isMuted: false,
    onChangeVolume: () => undefined,
    onToggleMute: () => undefined,
  },
};

export const LowVolume: Story = {
  args: {
    volume: 0.25,
    isMuted: false,
    onChangeVolume: () => undefined,
    onToggleMute: () => undefined,
  },
};

export const Muted: Story = {
  args: {
    volume: 0.75,
    isMuted: true,
    onChangeVolume: () => undefined,
    onToggleMute: () => undefined,
  },
};

export const Disabled: Story = {
  args: {
    volume: 0.5,
    isMuted: false,
    disabled: true,
    onChangeVolume: () => undefined,
    onToggleMute: () => undefined,
  },
};
