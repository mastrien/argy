import type { Meta, StoryObj } from "@storybook/react";
import {
  EMPTY_PEER_OVERVIEW,
  SAMPLE_PEER_OVERVIEW,
  samplePeerRequest,
} from "./samplePeerOverview";
import { SyncPeerTracksView } from "./SyncPeerTracksView";

const meta: Meta<typeof SyncPeerTracksView> = {
  title: "Sync/SyncPeerTracksView",
  component: SyncPeerTracksView,
  args: { onRequest: () => undefined, onForget: () => undefined },
};

export default meta;
type Story = StoryObj<typeof SyncPeerTracksView>;

export const Loading: Story = { args: { overview: null } };
export const NothingMissing: Story = { args: { overview: EMPTY_PEER_OVERVIEW } };
export const MissingOnBothSides: Story = { args: { overview: SAMPLE_PEER_OVERVIEW } };
export const Receiving: Story = {
  args: {
    overview: {
      ...EMPTY_PEER_OVERVIEW,
      requests: [samplePeerRequest({ status: "receiving", percent: 70 })],
    },
  },
};
export const FailedToLoad: Story = {
  args: { overview: null, errorMessage: "Falha ao ler os pedidos." },
};
