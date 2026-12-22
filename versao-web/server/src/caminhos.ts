import { blocoLivre, blocoSolido, type Terreno } from "@uc/shared";

const LONGE = 0xffff, ALCANCE = 70, GUARDADOS = 24;
/** Peso de passar por cima de uma cerca e de arrombar uma porta: só vale quando a volta é longa. */
const PESO_CERCA = 7, PESO_FECHADO = 12;

/**
 * Mapas de distância até um bloco. Todos os Ocos que vão ao mesmo lugar usam o mesmo mapa,
 * então 30 perseguidores custam uma única busca.
 */
export class Caminhos {
  private guardados = new Map<number, Uint16Array>();
  /** "quebraveis": blocos de portas e janelas, que se pode derrubar. */
  constructor(private t: Terreno, private quebraveis: ReadonlySet<number>) {}

  /** Chamar quando uma porta ou janela muda. */
  limpar() { this.guardados.clear(); }

  private custo(x: number, z: number): number {
    if (!blocoSolido(this.t, x, z)) return 1;
    if (x < 0 || z < 0 || x >= this.t.largura || z >= this.t.fundo) return 0;
    const i = z * this.t.largura + x;
    return this.t.pulavel[i] ? PESO_CERCA : this.quebraveis.has(i) ? PESO_FECHADO : 0;
  }

  /** Centro do próximo bloco no caminho, ou null se não há passagem. "obstaculo" é o bloco a transpor ou derrubar, ou -1. */
  proximo(x: number, z: number, destinoX: number, destinoZ: number): { x: number; z: number; obstaculo: number } | null {
    const { largura } = this.t, fim = blocoLivre(this.t, destinoX, destinoZ), campo = this.campo(fim.x, fim.z), { x: bx, z: bz } = blocoLivre(this.t, x, z);
    let melhor = campo[bz * largura + bx], r: { x: number; z: number; obstaculo: number } | null = null;
    for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
      const a = bx + i, b = bz + j;
      if ((!i && !j) || !this.custo(a, b)) continue;
      const solido = blocoSolido(this.t, a, b);
      if (i && j && (solido || blocoSolido(this.t, a, bz) || blocoSolido(this.t, bx, b))) continue;
      const d = campo[b * largura + a];
      if (d < melhor) { melhor = d; r = { x: a + 0.5, z: b + 0.5, obstaculo: solido ? b * largura + a : -1 }; }
    }
    return r;
  }

  private campo(bx: number, bz: number): Uint16Array {
    const { largura, fundo } = this.t, chave = bz * largura + bx, pronto = this.guardados.get(chave);
    if (pronto) return pronto;
    const d = new Uint16Array(largura * fundo).fill(LONGE), filas: number[][] = Array.from({ length: ALCANCE + PESO_FECHADO + 1 }, () => []);
    d[chave] = 0; filas[0].push(chave);
    for (let k = 0; k < ALCANCE; k++) for (const i of filas[k]) {
      if (d[i] !== k) continue;
      const x = i % largura, z = (i - x) / largura, peso = Math.max(1, this.custo(x, z));
      for (const [a, b] of [[x + 1, z], [x - 1, z], [x, z + 1], [x, z - 1]]) {
        if (!this.custo(a, b)) continue;
        const n = b * largura + a, v = k + peso;
        if (v < d[n]) { d[n] = v; filas[v].push(n); }
      }
    }
    this.guardados.set(chave, d);
    if (this.guardados.size > GUARDADOS) this.guardados.delete(this.guardados.keys().next().value!);
    return d;
  }
}
