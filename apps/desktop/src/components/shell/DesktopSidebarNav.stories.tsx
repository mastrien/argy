import type { Meta, StoryObj } from "@storybook/react";
import { DesktopSidebarNav } from "./DesktopSidebarNav";

const meta: Meta<typeof DesktopSidebarNav> = {
  title: "Shell/DesktopSidebarNav",
  component: DesktopSidebarNav,
  args: {
    appVersion: "0.1.0",
    onSelectSection: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof DesktopSidebarNav>;

export const ActiveDownloadsWithBadge: Story = {
  args: {
    activeSection: "downloads",
    activeDownloadsCount: 3,
  },
};

export const MusicIdleNoDownloads: Story = {
  args: {
    activeSection: "music",
    activeDownloadsCount: 0,
  },
};

export const PodcastsSection: Story = {
  args: {
    activeSection: "podcasts",
    activeDownloadsCount: 1,
  },
};
