// Comandos Tauri rejeitam com o `ArgyError` serializado (`{ code, message }`),
// não com uma instância de `Error`.
export function describeDesktopCommandError(error: unknown, fallback: string): string {
  if (typeof error === "string") {
    return error || fallback;
  }
  if (typeof error === "object" && error !== null && "message" in error) {
    return typeof error.message === "string" && error.message ? error.message : fallback;
  }
  return fallback;
}
