import type { Meta, StoryObj } from "@storybook/react";
import { InMemorySyncAdapter } from "@/adapters/syncAdapters";
import { PeerTransfersPanel } from "./PeerTransfersPanel";
import { EMPTY_PEER_OVERVIEW, SAMPLE_PEER_OVERVIEW } from "./samplePeerOverview";

function portWith(overview: typeof SAMPLE_PEER_OVERVIEW): InMemorySyncAdapter {
  const port = new InMemorySyncAdapter();
  port.peerOverview = overview;
  return port;
}

const meta: Meta<typeof PeerTransfersPanel> = {
  title: "Sync/PeerTransfersPanel",
  component: PeerTransfersPanel,
};

export default meta;
type Story = StoryObj<typeof PeerTransfersPanel>;

export const NothingFromThePhone: Story = { args: { syncPort: portWith(EMPTY_PEER_OVERVIEW) } };
export const EveryState: Story = { args: { syncPort: portWith(SAMPLE_PEER_OVERVIEW) } };
