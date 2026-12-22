import { visaoLivre, type Mapa } from "./mapa.ts";

/** Portas e janelas mudam durante o jogo. Cada mundo tem o próprio terreno, copiado do mapa. */
export const PORTA = { fechada: 0, aberta: 1, arrombada: 2 } as const;
export const JANELA = { fechada: 0, aberta: 1, /** Cacos presos na moldura: passar corta. */ quebrada: 2, limpa: 3 } as const;
export const VIDA_OBJETO = { porta: 100, janela: 20 };

export type Terreno = Mapa;
export interface Movel { bloco: number; x: number; z: number; tipo: "porta" | "janela"; /** A parede corre no eixo x? */ emX: boolean }

export function novoTerreno(m: Mapa): Terreno {
  const t = { ...m, solido: [...m.solido], opaco: [...m.opaco], pulavel: [...m.pulavel] };
  for (const o of listarObjetos(m)) aplicarEstado(t, o, 0);
  return t;
}

export function listarObjetos(m: Mapa): Movel[] {
  const l: Movel[] = [];
  m.camadas.paredes.forEach((id, bloco) => {
    const tipo = m.pecas[id]?.tipo;
    if (tipo !== "porta" && tipo !== "janela") return;
    const x = bloco % m.largura;
    l.push({ bloco, x, z: (bloco - x) / m.largura, tipo, emX: m.fina[bloco - 1] === 1 && m.fina[bloco + 1] === 1 });
  });
  return l;
}

/** Ajusta passagem e visão de um bloco conforme a porta ou janela. */
export function aplicarEstado(t: Terreno, o: Pick<Movel, "bloco" | "tipo">, estado: number) {
  const { bloco: i } = o;
  if (o.tipo === "porta") { t.solido[i] = t.opaco[i] = estado === PORTA.fechada ? 1 : 0; t.pulavel[i] = 0; }
  // Janela: 2 em "opaco" não tapa a visão; só avisa que a travessia é pelo meio do vão.
  else { t.solido[i] = 1; t.opaco[i] = 2; t.pulavel[i] = estado === JANELA.fechada ? 0 : 1; }
}

/** Metros a que se alcança uma porta: dá para entrar, dar um passo e fechar atrás de si. */
const ALCANCE_PORTA = 2.1;
/** Ponto logo antes da folha, do lado de quem está em (x, z). */
const diante = (o: Movel, x: number, z: number) => (o.emX ? { x: o.x + 0.5, z: o.z + (z < o.z + 0.5 ? -0.05 : 1.05) } : { x: o.x + (x < o.x + 0.5 ? -0.05 : 1.05), z: o.z + 0.5 });

/** Lugar para onde vai quem está no vão quando a porta fecha: o lado em que já está ou, bem no meio, o lado para onde olha. Null se não está no vão. */
export function sairDoVao(o: Movel, x: number, z: number, direcao: number): { x: number; z: number } | null {
  const fora = o.emX ? z - o.z - 0.5 : x - o.x - 0.5, ao = o.emX ? x - o.x - 0.5 : z - o.z - 0.5;
  if (Math.abs(fora) >= 0.42 || Math.abs(ao) >= 0.8) return null;
  const lado = Math.sign(Math.abs(fora) > 0.12 ? fora : o.emX ? Math.cos(direcao) : Math.sin(direcao)) || 1;
  return o.emX ? { x, z: o.z + 0.5 + lado * 0.43 } : { x: o.x + 0.5 + lado * 0.43, z };
}

/** A mão chega neste objeto? Portas alcançam mais longe, mas nunca através da parede. */
export function alcanca(t: Terreno, o: Movel, x: number, z: number, alcance = 1.35): boolean {
  const d = Math.hypot(o.x + 0.5 - x, o.z + 0.5 - z);
  if (d <= alcance) return true;
  if (o.tipo !== "porta" || alcance < 1.35 || d > ALCANCE_PORTA) return false;
  const p = diante(o, x, z);
  return visaoLivre(t, x, z, p.x, p.z);
}

/** Porta ou janela ao alcance da mão, de preferência a que está à frente. */
export function objetoPerto(t: Terreno, objetos: Movel[], x: number, z: number, direcao: number, alcance = 1.35): Movel | null {
  let melhor: Movel | null = null, nota = Infinity;
  for (const o of objetos) {
    const dx = o.x + 0.5 - x, dz = o.z + 0.5 - z, d = Math.hypot(dx, dz);
    if (d > ALCANCE_PORTA || !alcanca(t, o, x, z, alcance)) continue;
    const n = d + (d > 0.3 ? (1 - (dx * Math.sin(direcao) + dz * Math.cos(direcao)) / d) * 0.6 : 0);
    if (n < nota) { nota = n; melhor = o; }
  }
  return melhor;
}
