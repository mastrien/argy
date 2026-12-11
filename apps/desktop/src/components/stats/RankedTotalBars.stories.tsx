import type { Meta, StoryObj } from "@storybook/react";
import { RankedTotalBars } from "./RankedTotalBars";

const meta: Meta<typeof RankedTotalBars> = {
  title: "Stats/RankedTotalBars",
  component: RankedTotalBars,
};

export default meta;
type Story = StoryObj<typeof RankedTotalBars>;

export const TopTracks: Story = {
  args: {
    title: "Mais ouvidas",
    totals: [
      { label: "Ambient Wave", detail: "Studio North", listenedMs: 3_600_000 },
      { label: "Episódio 12", detail: "Argy Cast", listenedMs: 900_000 },
    ],
  },
};
