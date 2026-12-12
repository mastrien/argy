export interface SyncPairing {
  /** SVG do QR que o celular lê; carrega o token. */
  qrSvg: string;
  urls: readonly string[];
}

export interface SyncStatus {
  isEnabled: boolean;
  /** Ausente quando desligado ou quando a porta não abriu. */
  port: number | null;
  /** Ausente sem servidor no ar ou sem rede. */
  pairing: SyncPairing | null;
}
