import { describe, expect, it } from "vitest";
import {
  ACAO, BARULHO, EMPURRAO, JANELA, OCO, PASSO, PORTA, SOCO, TRANSPOR, VISIVEL, acharTravessia, aplicarEstado, blocoSolido, cabe, iniciarSalto, linhaLivre, listarObjetos, novoTerreno, passoSalto, passoTravessia, visaoLivre, type Mapa,
} from "@uc/shared";
import { Enxame, type CorpoOco, type Presa } from "../src/enxame.ts";
import { MAPA } from "../src/mapas.ts";

/** Mapa de texto: # parede, = cerca, D porta, W janela, . livre. Paredes finas, como no jogo. */
function desenho(...l: string[]): Mapa {
  const t = l.join("");
  const de = (c: string) => [...t].map((k) => (c.includes(k) ? 1 : 0));
  const pecas = Object.fromEntries(["", "parede", "porta", "janela", "cerca"].map((tipo, i) => [i, { tipo }])) as any;
  return { largura: l[0].length, fundo: l.length, solido: de("#=DW"), pulavel: de("="), opaco: de("#D"), fina: de("#=DW"), moita: de("%"), zonas: [], pecas, camadas: { paredes: [...t].map((k) => ".#DW=".indexOf(k)) } as any };
}
function enxame(mapa: Mapa, sorte = () => 0.5) {
  const m = novoTerreno(mapa), objetos = listarObjetos(mapa), corpos = new Map<string, CorpoOco>(), mordidas: number[] = [], batidas: number[] = [];
  const e: Enxame = new Enxame(m, new Set(objetos.map((o) => o.bloco)), {
    criar: (id) => { const c: CorpoOco = { tipo: 0, origem: "", x: 0, z: 0, direcao: 0, acao: 0, vivo: true, golpes: 0, feridas: 0, gritos: 0, travessias: 0, cacando: false }; corpos.set(id, c); return c; },
    remover: (id) => { corpos.delete(id); }, morder: (_p, d) => { mordidas.push(d); },
    bater: (b) => { batidas.push(b); if (batidas.length === 4) { aplicarEstado(m, objetos.find((o) => o.bloco === b)!, 2); e.terrenoMudou(); } },
  }, sorte);
  return { e, m, corpos, mordidas, batidas, rodar: (n: number, p: Presa[]) => { for (let i = 0; i < n; i++) e.passo(PASSO, p); } };
}
const presa = (x: number, z: number, barulho = 0, visivel: number = VISIVEL.emPe): Presa => ({ id: "p", x, z, y: 0, barulho, visivel });

describe("pulo e travessia", () => {
  const m = desenho("......", "......", "......", "======", "......", "......", "######", "......");
  it("o pulo comum não passa por cima da cerca", () => {
    for (const correr of [false, true]) {
      const c = { x: 2.5, z: 2.6, y: 0, direcao: 0 }, s = iniciarSalto({ dx: 0, dz: 1, correr, agachar: false }, { andar: 1.6, correr: 4 });
      while (!passoSalto(m, c, s, PASSO)) expect(cabe(m, c.x, c.z)).toBe(true);
      expect(c.z).toBeLessThan(3.2);
    }
  });
  it("apoiando as mãos, passa para o outro lado em linha reta e termina em lugar livre", () => {
    for (const [z, dz] of [[2.6, 1], [3.1, 1], [4.4, -1]]) {
      const c = { x: 2.3, z, direcao: 0 }, v = acharTravessia(m, c.x, c.z, 0, dz)!;
      expect(v).not.toBeNull();
      let n = 0;
      while (!passoTravessia(c, v, PASSO)) n++;
      expect((n + 1) * PASSO).toBeCloseTo(TRANSPOR.duracao, 1);
      expect(c.x).toBe(2.3);
      expect((c.z - 3.5) * dz).toBeCloseTo(TRANSPOR.distancia / 2);
      expect(cabe(m, c.x, c.z)).toBe(true);
    }
    expect(acharTravessia(m, 2.5, 1, 0, 1)).toBeNull(); // longe
    expect(acharTravessia(m, 2.5, 5.9, 0, 1)).toBeNull(); // parede
  });
  it("só passa por janela aberta ou quebrada; porta fechada barra o corpo e a vista", () => {
    const t = novoTerreno(desenho("......", "......", "##W#D#", "......", "......")), [janela, porta] = listarObjetos(t);
    expect([janela.tipo, porta.tipo, janela.emX]).toEqual(["janela", "porta", true]);
    expect(acharTravessia(t, 2.7, 1.9, 0, 1)).toBeNull();
    aplicarEstado(t, janela, JANELA.quebrada);
    expect(acharTravessia(t, 2.7, 1.9, 0, 1)).toMatchObject({ x1: 2.5 });
    expect(cabe(t, 2.5, 2.5)).toBe(false);
    expect([visaoLivre(t, 2.5, 0.5, 2.5, 4.5), visaoLivre(t, 4.5, 0.5, 4.5, 4.5), visaoLivre(t, 0.5, 0.5, 0.5, 4.5)]).toEqual([true, false, false]);
    aplicarEstado(t, porta, PORTA.aberta);
    expect([visaoLivre(t, 4.5, 0.5, 4.5, 4.5), linhaLivre(t, 4.5, 0.5, 4.5, 4.5), blocoSolido(t, 4, 2)]).toEqual([true, true, false]);
  });
});

describe("Ocos", () => {
  const casa = desenho("..........", "..........", "..######..", "..#....#..", "..#....#..", "..#....#..", "..##.###..", "..........", "..........");
  it("ouve passos atrás da parede, dá a volta pela porta e morde", () => {
    const { e, corpos, mordidas, rodar } = enxame(casa);
    const id = e.por(OCO.comum, 5.5, 0.5);
    rodar(400, [presa(5.5, 3.5, BARULHO.correr)]);
    const c = corpos.get(id)!;
    expect(Math.hypot(c.x - 5.5, c.z - 3.5)).toBeLessThan(1.4);
    expect(mordidas.length).toBeGreaterThan(0);
  });
  it("não percebe quem está quieto do outro lado da parede", () => {
    const { e, corpos, rodar } = enxame(casa);
    const id = e.por(OCO.comum, 5.5, 0.5);
    corpos.get(id)!.direcao = 0;
    rodar(20, [presa(5.5, 3.5, 0)]);
    expect(corpos.get(id)!.acao).not.toBe(ACAO.correr);
  });
  it("três socos derrubam um comum, e o corpo some depois", () => {
    const { e, corpos, rodar } = enxame(casa);
    const id = e.por(OCO.comum, 1, 1.9);
    for (let i = 0; i < 3; i++) { const c = corpos.get(id)!; expect(e.golpear(c.x, c.z - 1, 0, SOCO)).toBe(1); }
    expect(corpos.get(id)!.vivo).toBe(false);
    expect(e.golpear(1, 1, 0, SOCO)).toBe(0);
    rodar(201, []);
    expect(corpos.has(id)).toBe(false);
  });
  it("soco não atinge quem está atrás nem do outro lado da parede", () => {
    const { e } = enxame(casa);
    e.por(OCO.comum, 5.5, 1.6);
    expect(e.golpear(5.5, 0.8, Math.PI, SOCO)).toBe(0);
    expect(e.golpear(5.5, 3.01, Math.PI, SOCO)).toBe(0);
  });
  const fechada = desenho("..........", "..........", "..##D###..", "..#....#..", "..#....#..", "..######..", "..........");
  it("bate na porta fechada até arrombar e então entra", () => {
    const { e, corpos, batidas, rodar } = enxame(fechada), id = e.por(OCO.comum, 4.5, 0.6);
    rodar(500, [presa(4.5, 4, BARULHO.correr)]);
    expect(batidas).toHaveLength(4);
    expect(corpos.get(id)!.z).toBeGreaterThan(2.7);
  });
  it("passa por cima da cerca, cai do outro lado e só depois se levanta", () => {
    const { e, corpos, rodar } = enxame(desenho("......", "......", "======", "......", "......", "......")), id = e.por(OCO.comum, 2.5, 1), c = corpos.get(id)!, vistas = new Set<number>();
    for (let i = 0; i < 200; i++) { rodar(1, [presa(2.5, 5, BARULHO.correr)]); vistas.add(c.acao); }
    expect(c.travessias).toBe(1);
    expect(vistas).toContain(ACAO.transpor); expect(vistas).toContain(ACAO.caido);
    expect(c.z).toBeGreaterThan(3);
  });
  it("não percebe quem está quieto na moita, mas acha quem ele viu entrar", () => {
    const campo = desenho(...Array.from({ length: 12 }, () => ".".repeat(12)));
    for (const [seguiaAntes, acha] of [[0, false], [20, true]] as const) {
      const { e, corpos, rodar } = enxame(campo), c = corpos.get(e.por(OCO.comum, 6, 2))!;
      c.direcao = 0;
      rodar(seguiaAntes, [presa(6, 7)]);
      rodar(160, [presa(6, 7, 0, VISIVEL.naMoita)]);
      expect(Math.hypot(c.x - 6, c.z - 7) < 2.5).toBe(acha);
    }
  });
  it("o vidro quebrando chama quem está longe", () => {
    const { e, corpos, rodar } = enxame(desenho(...Array.from({ length: 24 }, () => ".".repeat(24)))), c = corpos.get(e.por(OCO.comum, 3, 12))!;
    e.barulho(15, 12, BARULHO.vidro);
    rodar(100, []);
    expect(c.x).toBeGreaterThan(5);
  });
  it("o grito chama os outros", () => {
    const aberto = desenho(...Array.from({ length: 24 }, () => ".".repeat(24)));
    const { e, corpos, rodar } = enxame(aberto);
    const g = e.por(OCO.gritador, 12, 12), longe = e.por(OCO.comum, 1, 12);
    corpos.get(g)!.direcao = 0;
    rodar(10, [presa(12, 16)]);
    expect(corpos.get(g)!.gritos).toBe(1);
    rodar(40, [presa(12, 16)]);
    expect(corpos.get(longe)!.x).toBeGreaterThan(1.8);
  });
  let k = 7;
  it("30 Ocos perseguindo cabem com folga em um passo do servidor (50 ms)", () => {
    const { e, m, corpos, rodar } = enxame(MAPA, () => ((k = (k * 16807) % 2147483647) / 2147483647));
    e.povoar();
    expect(corpos.size).toBe(30);
    for (const c of corpos.values()) expect(cabe(MAPA, c.x, c.z)).toBe(true);
    const t = performance.now(), n = 600;
    for (let i = 0; i < n; i++) rodar(1, [presa(32 + Math.sin(i / 40) * 8, 32.5, 99)]);
    const media = (performance.now() - t) / n;
    console.log(`média por passo: ${media.toFixed(2)} ms`);
    expect(media).toBeLessThan(10);
    for (const c of corpos.values()) if (c.acao !== ACAO.transpor) expect(cabe(m, c.x, c.z)).toBe(true);
  });
});

describe("empurrão e esquiva", () => {
  const campo = () => desenho(...Array.from({ length: 9 }, () => "........."));
  it("o empurrão joga o Oco para longe, de costas, e ele demora a levantar", () => {
    const { e, corpos, mordidas, rodar } = enxame(campo());
    const c = corpos.get(e.por(OCO.comum, 4.5, 4.5))!;
    expect(e.golpear(4.5, 3.6, 0, { ...EMPURRAO, empurrao: 0, derruba: true })).toBe(1);
    rodar(12, []);
    expect(c.acao).toBe(ACAO.derrubado);
    expect(c.z).toBeGreaterThan(4.5 + EMPURRAO.longe * 0.8);
    expect(Math.abs(c.direcao)).toBeCloseTo(Math.PI);
    rodar(30, [presa(c.x, c.z - 0.8)]);
    expect(mordidas).toEqual([]);
    rodar(40, [presa(c.x, c.z - 0.8)]);
    expect(mordidas.length).toBeGreaterThan(0);
  });
  it("empurrado contra a parede, não atravessa", () => {
    const { e, corpos, rodar } = enxame(desenho("......", "......", "......", "######", "......")), c = corpos.get(e.por(OCO.comum, 2.5, 2.5))!;
    e.golpear(2.5, 1.6, 0, { ...EMPURRAO, empurrao: 0, derruba: true });
    rodar(20, []);
    expect(c.z).toBeLessThan(3.4);
  });
  it("quem está esquivando não é mordido", () => {
    for (const livre of [true, false]) {
      const { e, mordidas, rodar } = enxame(campo());
      e.por(OCO.comum, 4.5, 4.5);
      rodar(30, [{ ...presa(4.5, 5.3, 5), livre }]);
      expect(mordidas.length > 0).toBe(!livre);
    }
  });
});
