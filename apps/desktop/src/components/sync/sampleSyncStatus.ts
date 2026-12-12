import type { SyncStatus } from "@/domain/syncStatus";

const SAMPLE_QR =
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9"><path fill="#fff" d="M0 0h9v9H0z"/>' +
  '<path d="M1 1h3v3H1zM5 1h3v3H5zM1 5h3v3H1zM5 5h1v1H5zM7 7h1v1H7z"/></svg>';

export const SYNC_OFF: SyncStatus = { isEnabled: false, port: null, pairing: null };

export const SYNC_PAIRING: SyncStatus = {
  isEnabled: true,
  port: 7420,
  pairing: { qrSvg: SAMPLE_QR, urls: ["http://192.168.0.10:7420"] },
};

export const SYNC_WITHOUT_NETWORK: SyncStatus = { isEnabled: true, port: 7420, pairing: null };

export const SYNC_NOT_LISTENING: SyncStatus = { isEnabled: true, port: null, pairing: null };
