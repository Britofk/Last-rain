import { blocoSolido, cabe, type Grade } from "./mapa.ts";

/** Passar por cima de cerca ou janela, apoiando as mãos. A animação é gerada com estes mesmos números. */
export const TRANSPOR = {
  /** Altura do topo da cerca e do parapeito, em metros. */
  altura: 0.8,
  /** Do ponto de partida ao de chegada, em metros. */
  distancia: 1.2,
  /** Segundos. Os Ocos são mais lentos e caem do outro lado. */
  duracao: 1.05, duracaoOco: 1.7, caido: 1.6,
  /** Fração do tempo em que o corpo já está em cima e começa a cair do outro lado. */
  solta: 0.48,
};

/** Quanto do caminho já foi feito (0 a 1) quando passou esta fração do tempo. */
export function avancoTranspor(k: number): number {
  const p = [[0, 0], [0.48, 0.8], [0.64, 0.98], [1, 1]];
  let i = 0;
  while (i < p.length - 2 && k > p[i + 1][0]) i++;
  const [a, x] = p[i], [b, y] = p[i + 1];
  return x + (y - x) * Math.max(0, Math.min(1, (k - a) / (b - a)));
}

/** Uma travessia em andamento, do ponto de partida ao de chegada. */
export interface Travessia { x0: number; z0: number; x1: number; z1: number; t: number; duracao: number; bloco: number;
  /** Quanto o corpo estava fora do ponto de partida. Some nos primeiros passos, para as mãos caírem no lugar certo. */ dx: number; dz: number }

/** Procura uma cerca ou janela aberta logo à frente. Só passa em linha reta, e se houver lugar do outro lado. */
export function acharTravessia(m: Grade, x: number, z: number, dx: number, dz: number, duracao = TRANSPOR.duracao): Travessia | null {
  const n = Math.hypot(dx, dz);
  if (!n) return null;
  const emX = Math.abs(dx) > Math.abs(dz);
  // Na diagonal, tenta os dois eixos, começando pelo mais forte.
  for (const eixoX of Math.min(Math.abs(dx), Math.abs(dz)) / n > 0.35 ? [emX, !emX] : [emX]) {
    const s = Math.sign(eixoX ? dx : dz);
    for (const d of [0.3, 0.6, 0.95]) {
      const bx = Math.floor(x + (eixoX ? s * d : 0)), bz = Math.floor(z + (eixoX ? 0 : s * d)), i = bz * m.largura + bx;
      if (!blocoSolido(m, bx, bz)) continue;
      const centro = (eixoX ? bx : bz) + 0.5, falta = (centro - (eixoX ? x : z)) * s;
      if (m.pulavel?.[i] !== 1 || falta < 0) break;
      const meia = m.fina?.[i] ? TRANSPOR.distancia / 2 : 0.9;
      // Alinha com o meio do vão nas janelas e desvia dos postes nas cercas.
      const lado = m.opaco?.[i] === 2 ? (eixoX ? bz : bx) + 0.5 : eixoX ? z : x;
      const fim = centro + s * meia, x1 = eixoX ? fim : lado, z1 = eixoX ? lado : fim;
      if (falta > meia + 0.7 || !cabe(m, x1, z1)) break;
      return { x0: eixoX ? centro - s * meia : lado, z0: eixoX ? lado : centro - s * meia, x1, z1, t: 0, duracao, bloco: i, dx: x - (eixoX ? centro - s * meia : lado), dz: z - (eixoX ? lado : centro - s * meia) };
    }
  }
  return null;
}

/** Avança a travessia; o corpo olha para a frente. Devolve true no fim. */
export function passoTravessia(c: { x: number; z: number; direcao: number }, v: Travessia, dt: number): boolean {
  v.t += dt;
  const k = avancoTranspor(Math.min(1, v.t / v.duracao)), sobra = Math.max(0, 1 - v.t / v.duracao / 0.2);
  c.x = v.x0 + (v.x1 - v.x0) * k + v.dx * sobra; c.z = v.z0 + (v.z1 - v.z0) * k + v.dz * sobra;
  c.direcao = Math.atan2(v.x1 - v.x0, v.z1 - v.z0);
  return v.t >= v.duracao;
}
