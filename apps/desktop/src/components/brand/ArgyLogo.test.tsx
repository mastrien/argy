import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { ArgyLogo } from "./ArgyLogo";

describe("ArgyLogo", () => {
  it("renders accessible img role with default label and official brand paths", () => {
    render(<ArgyLogo />);

    const svg = screen.getByRole("img", { name: "Logo do Argy" });
    expect(svg).toBeInTheDocument();

    const fills = Array.from(svg.querySelectorAll("path")).map((node) =>
      node.getAttribute("fill"),
    );
    expect(fills).toEqual(["#0d0d0d", "#f75aa7"]);
  });

  it("supports custom label and className", () => {
    render(<ArgyLogo className="size-16 rounded-full" label="Marca Argy" />);

    const svg = screen.getByRole("img", { name: "Marca Argy" });
    expect(svg).toHaveClass("size-16", "rounded-full");
  });

  it("hides logo from accessibility tree when decorative is true", () => {
    const { container } = render(<ArgyLogo decorative />);

    expect(screen.queryByRole("img")).not.toBeInTheDocument();
    const svg = container.querySelector("svg");
    expect(svg).toHaveAttribute("aria-hidden", "true");
  });

  it("keeps desktop public SVG identical to canonical asset without Inkscape leftovers", () => {
    const canonicalPath = resolve(process.cwd(), "../../assets/argy-logo.svg");
    const publicPath = resolve(process.cwd(), "public/argy-logo.svg");
    const canonicalSvg = readFileSync(canonicalPath, "utf8");
    const publicSvg = readFileSync(publicPath, "utf8");

    expect(publicSvg).toBe(canonicalSvg);
    expect(canonicalSvg).not.toContain("#ff0000");
    expect(canonicalSvg).not.toContain("inkscape:");
    expect(canonicalSvg).toContain("#0d0d0d");
    expect(canonicalSvg).toContain("#f75aa7");
  });
});
