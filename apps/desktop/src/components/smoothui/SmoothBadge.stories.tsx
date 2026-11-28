import type { Meta, StoryObj } from "@storybook/react";
import { CheckCircle2, Disc3, LoaderCircle, Mic, TriangleAlert } from "lucide-react";
import { SmoothBadge } from "./SmoothBadge";

const meta: Meta<typeof SmoothBadge> = {
  title: "SmoothUI/SmoothBadge",
  component: SmoothBadge,
};

export default meta;
type Story = StoryObj<typeof SmoothBadge>;

export const AllStates: Story = {
  render: () => (
    <div className="flex flex-wrap items-center gap-2">
      <SmoothBadge variant="default">
        <Disc3 />
        Música
      </SmoothBadge>
      <SmoothBadge variant="secondary">
        <Mic />
        Podcast
      </SmoothBadge>
      <SmoothBadge variant="outline">
        <LoaderCircle />
        Extraindo
      </SmoothBadge>
      <SmoothBadge variant="warning">
        <TriangleAlert />
        Temp pendente
      </SmoothBadge>
      <SmoothBadge variant="success">
        <CheckCircle2 />
        Concluído
      </SmoothBadge>
      <SmoothBadge variant="destructive">Erro de origem</SmoothBadge>
    </div>
  ),
};
