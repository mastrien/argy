import type { Meta, StoryObj } from "@storybook/react";
import { useState } from "react";
import { SmoothScrubber } from "./SmoothScrubber";

const meta: Meta<typeof SmoothScrubber> = {
  title: "SmoothUI/SmoothScrubber",
  component: SmoothScrubber,
};

export default meta;
type Story = StoryObj<typeof SmoothScrubber>;

function InteractivePodcastSeekPreview() {
  const [seconds, setSeconds] = useState(410);
  return (
    <div className="w-full max-w-lg">
      <SmoothScrubber
        currentSeconds={seconds}
        durationSeconds={1845}
        onSeek={setSeconds}
      />
    </div>
  );
}

export const InteractivePodcastSeek: Story = {
  render: () => <InteractivePodcastSeekPreview />,
};

export const EmptyDisabledTrack: Story = {
  args: {
    currentSeconds: 0,
    durationSeconds: 0,
    disabled: true,
    onSeek: () => undefined,
  },
};
