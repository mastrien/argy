/// <reference types="vite/client" />
import { describe, expect, it } from "vitest";
import cargoManifest from "../../src-tauri/Cargo.toml?raw";
import tauriConfig from "../../src-tauri/tauri.conf.json";
import desktopPackage from "../../package.json";

describe("versão publicada do Desktop", () => {
  it("é a mesma no pacote, no instalador e no binário", () => {
    const cargoVersion = /^version = "(.+)"$/m.exec(cargoManifest)?.[1];

    expect(tauriConfig.version).toBe(desktopPackage.version);
    expect(cargoVersion).toBe(desktopPackage.version);
  });
});
