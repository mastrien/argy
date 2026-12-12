import type { Meta, StoryObj } from "@storybook/react";
import {
  SYNC_NOT_LISTENING,
  SYNC_OFF,
  SYNC_PAIRING,
  SYNC_WITHOUT_NETWORK,
} from "./sampleSyncStatus";
import { SyncPairingView } from "./SyncPairingView";

const meta: Meta<typeof SyncPairingView> = {
  title: "Sync/SyncPairingView",
  component: SyncPairingView,
  args: { onToggle: () => undefined, onResetPairing: () => undefined },
};

export default meta;
type Story = StoryObj<typeof SyncPairingView>;

export const Loading: Story = { args: { status: null } };
export const Off: Story = { args: { status: SYNC_OFF } };
export const Starting: Story = { args: { status: SYNC_OFF, isBusy: true } };
export const ReadyToPair: Story = { args: { status: SYNC_PAIRING } };
export const ConfirmingNewCode: Story = {
  args: { status: SYNC_PAIRING, defaultIsConfirming: true },
};
export const WithoutNetwork: Story = { args: { status: SYNC_WITHOUT_NETWORK } };
export const PortUnavailable: Story = { args: { status: SYNC_NOT_LISTENING } };
export const FailedToStart: Story = {
  args: {
    status: SYNC_OFF,
    errorMessage: "Falha de rede: não foi possível escutar na porta 7420.",
  },
};
export const FailedToLoad: Story = {
  args: { status: null, errorMessage: "Falha ao ler a sincronização." },
};
