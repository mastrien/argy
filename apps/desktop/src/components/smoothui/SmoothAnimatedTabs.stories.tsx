import type { Meta, StoryObj } from "@storybook/react";
import { Disc3, Layers, Mic } from "lucide-react";
import { useState } from "react";
import { SmoothAnimatedTabs } from "./SmoothAnimatedTabs";

const meta: Meta<typeof SmoothAnimatedTabs> = {
  title: "SmoothUI/SmoothAnimatedTabs",
  component: SmoothAnimatedTabs,
};

export default meta;
type Story = StoryObj<typeof SmoothAnimatedTabs>;

function InteractiveCategoriesPreview() {
  const [activeId, setActiveId] = useState<"all" | "music" | "podcast" | "archived">("all");
  return (
    <SmoothAnimatedTabs
      activeId={activeId}
      items={[
        { id: "all", label: "Todos", icon: <Layers className="size-3.5" />, badgeCount: 18 },
        { id: "music", label: "Músicas", icon: <Disc3 className="size-3.5" />, badgeCount: 11 },
        { id: "podcast", label: "Podcasts", icon: <Mic className="size-3.5" />, badgeCount: 7 },
        { id: "archived", label: "Arquivados", disabled: true },
      ]}
      onChange={setActiveId}
    />
  );
}

export const InteractiveCategories: Story = {
  render: () => <InteractiveCategoriesPreview />,
};
