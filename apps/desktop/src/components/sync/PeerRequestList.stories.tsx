import type { Meta, StoryObj } from "@storybook/react";
import { PeerRequestList } from "./PeerRequestList";
import { SAMPLE_PEER_OVERVIEW, samplePeerRequest } from "./samplePeerOverview";

const meta: Meta<typeof PeerRequestList> = {
  title: "Sync/PeerRequestList",
  component: PeerRequestList,
  args: { onForget: () => undefined },
};

export default meta;
type Story = StoryObj<typeof PeerRequestList>;

export const Empty: Story = { args: { requests: [] } };
export const Waiting: Story = { args: { requests: [samplePeerRequest()] } };
export const EveryState: Story = { args: { requests: SAMPLE_PEER_OVERVIEW.requests } };
