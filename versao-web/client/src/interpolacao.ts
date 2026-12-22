import { PASSO } from "@uc/shared";

export interface Pose { x: number; z: number; direcao: number; y?: number }
interface Amostra extends Pose { t: number; y: number }

/** Converte o relógio do servidor (passos) para o do navegador, absorvendo atrasos da rede. */
export class Relogio {
  private diferenca: number | null = null;
  receber(tick: number, agora: number) {
    const d = agora - tick * PASSO;
    this.diferenca = this.diferenca === null || Math.abs(d - this.diferenca) > 1 ? d : this.diferenca + (d - this.diferenca) * 0.05;
  }
  servidor(agora: number): number { return agora - (this.diferenca ?? agora); }
}

/** Atraso do desenho: dois passos do servidor, para sempre haver de onde e para onde ir. */
export const ATRASO = 2 * PASSO;

export class Trilha {
  private amostras: Amostra[] = [];
  receber(tick: number, p: Pose) {
    const t = tick * PASSO, u = this.amostras.at(-1);
    if (u && t <= u.t) return;
    this.amostras.push({ t, x: p.x, y: p.y ?? 0, z: p.z, direcao: p.direcao });
    if (this.amostras.length > 12) this.amostras.shift();
  }
  /** Última posição recebida. */
  get fim(): Pose { return this.amostras.at(-1) ?? { x: 0, z: 0, direcao: 0 }; }
  em(t: number): (Pose & { y: number }) | null {
    const a = this.amostras;
    if (!a.length) return null;
    if (t <= a[0].t) return a[0];
    for (let i = a.length - 1; i > 0; i--) {
      const p = a[i - 1], q = a[i];
      if (t >= q.t) return q;
      if (t >= p.t) {
        const k = (t - p.t) / (q.t - p.t);
        return { x: p.x + (q.x - p.x) * k, y: p.y + (q.y - p.y) * k, z: p.z + (q.z - p.z) * k, direcao: q.direcao };
      }
    }
    return a[a.length - 1];
  }
}
