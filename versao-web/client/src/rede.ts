import { Client, type Room } from "@colyseus/sdk";
import { NOME_DA_SALA, type EstadoVisto, type InfoSala, type Mapa, type OpcoesEntrada } from "@uc/shared";
import { SERVIDOR } from "./config.ts";

export type Sala = Room<any, EstadoVisto>;
const cliente = new Client(SERVIDOR);
const CHAVE = "uc-volta";

async function pedir<T>(caminho: string): Promise<T> {
  const r = await fetch(SERVIDOR + caminho);
  if (!r.ok) throw new Error(`O servidor respondeu ${r.status}.`);
  return r.json();
}
/** Primeira conversa com o servidor: insiste um pouco, pois ele pode estar ligando. */
export async function buscarMapa(): Promise<Mapa> {
  for (let tentativa = 1; ; tentativa++) {
    try { return await pedir<Mapa>("/api/mapa"); }
    catch (e) { if (tentativa === 10) throw e; await new Promise((r) => setTimeout(r, 500)); }
  }
}
export const buscarSala = (codigo: string) => pedir<InfoSala>(`/api/sala/${encodeURIComponent(codigo)}`);
export const criarMundo = (o: OpcoesEntrada): Promise<Sala> => cliente.create<EstadoVisto>(NOME_DA_SALA, o);
export const entrarNoMundo = (codigo: string, o: OpcoesEntrada): Promise<Sala> => cliente.joinById<EstadoVisto>(codigo, o);

/** Guardado por aba: atualizar a página devolve o mesmo personagem. */
export const guardarVolta = (s: Sala) => sessionStorage.setItem(CHAVE, s.reconnectionToken);
export const esquecerVolta = () => sessionStorage.removeItem(CHAVE);
export async function tentarVoltar(): Promise<Sala | null> {
  const token = sessionStorage.getItem(CHAVE);
  if (!token) return null;
  try { return await cliente.reconnect<EstadoVisto>(token); } catch { esquecerVolta(); return null; }
}
