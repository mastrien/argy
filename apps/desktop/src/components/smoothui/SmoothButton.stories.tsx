import type { Meta, StoryObj } from "@storybook/react";
import { Download, RefreshCw } from "lucide-react";
import { SmoothButton } from "./SmoothButton";

const meta: Meta<typeof SmoothButton> = {
  title: "SmoothUI/SmoothButton",
  component: SmoothButton,
  args: {
    children: "Adicionar download",
    variant: "candy",
    color: "accent",
    size: "default",
    loading: false,
    disabled: false,
  },
};

export default meta;
type Story = StoryObj<typeof SmoothButton>;

export const CandyAccent: Story = {
  args: {
    prefix: <Download />,
  },
};

export const LoadingState: Story = {
  args: {
    loading: true,
    children: "Extraindo áudio",
  },
};

export const DisabledState: Story = {
  args: {
    disabled: true,
    variant: "outline",
    children: "Indisponível",
  },
};

export const DestructiveErrorAction: Story = {
  args: {
    variant: "destructive",
    children: "Cancelar tarefa",
  },
};

export const SoftCompletedAction: Story = {
  args: {
    variant: "soft",
    color: "green",
    prefix: <RefreshCw />,
    children: "Atualizar agora",
  },
};
