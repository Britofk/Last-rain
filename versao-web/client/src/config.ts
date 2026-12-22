/** Endereço do servidor. VITE_SERVIDOR troca o padrão (túnel, VPS ou versão de baixar). */
export const SERVIDOR: string =
  import.meta.env.VITE_SERVIDOR ?? (import.meta.env.DEV ? `http://${location.hostname}:2567` : location.origin);
