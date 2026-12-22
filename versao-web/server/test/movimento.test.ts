import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { cabe, lerMapa, listarObjetos, mover, PARADO, PASSO, validarComando, blocoSolido } from "@uc/shared";

const ler = (n: string) => JSON.parse(readFileSync(new URL(`../../maps/${n}`, import.meta.url), "utf8"));
const mapa = lerMapa(ler("teste.tmj"), ler("pecas.tsj"));
const vel = { andar: 1.6, correr: 4 };
/** 6 × 6 livre com uma parede na coluna 3. */
const sala = { largura: 6, fundo: 6, solido: Array.from({ length: 36 }, (_, i) => (i % 6 === 3 ? 1 : 0)) };

describe("movimento", () => {
  it("anda 1,6 m e corre 4 m em um segundo", () => {
    const livre = { ...sala, solido: new Array(36).fill(0) };
    for (const [correr, dist] of [[false, 1.6], [true, 4]] as const) {
      const c = { x: 1, z: 1, direcao: 0 };
      for (let i = 0; i < 20; i++) mover(livre, c, { dx: 1, dz: 0, correr }, vel, PASSO);
      expect(c.x - 1).toBeCloseTo(dist, 5);
    }
  });
  it("não atravessa parede e desliza rente a ela", () => {
    const c = { x: 2, z: 1, direcao: 0 };
    for (let i = 0; i < 60; i++) mover(sala, c, validarComando({ dx: 1, dz: 1, correr: true }), vel, PASSO);
    expect(c.x).toBeLessThanOrEqual(2.7);
    expect(c.z).toBeGreaterThan(4);
  });
  it("contorna a quina e passa por uma porta mesmo desalinhado, sem entrar na parede", () => {
    const porta = { largura: 6, fundo: 6, solido: Array.from({ length: 36 }, (_, i) => (Math.floor(i / 6) === 3 && i % 6 !== 2 ? 1 : 0)) };
    for (const x of [2.1, 2.9]) {
      const c = { x, z: 1.5, direcao: 0 };
      for (let i = 0; i < 40; i++) { mover(porta, c, { dx: 0, dz: 1, correr: true }, vel, PASSO); expect(cabe(porta, c.x, c.z)).toBe(true); }
      expect(c.z).toBeGreaterThan(5);
    }
    const reto = { x: 4.5, z: 1.5, direcao: 0 }; // parede cheia: continua parado
    for (let i = 0; i < 40; i++) mover(porta, reto, { dx: 0, dz: 1, correr: true }, vel, PASSO);
    expect(reto.z).toBeLessThan(2.71);
    expect(reto.x).toBe(4.5);
  });
  it("não sai do mapa", () => {
    const c = { x: 1, z: 1, direcao: 0 };
    for (let i = 0; i < 60; i++) mover(sala, c, { dx: -1, dz: 0, correr: true }, vel, PASSO);
    expect(c.x).toBeGreaterThanOrEqual(0.3);
  });
  it("comando adulterado não dá velocidade extra", () => {
    const c = validarComando({ dx: 900, dz: 0, correr: "sim" });
    expect(c).toEqual({ dx: 1, dz: 0, correr: false, agachar: false });
    for (const ruim of [null, "x", { dx: NaN, dz: 1 }, { dx: Infinity, dz: 0 }, {}]) expect(validarComando(ruim)).toEqual(PARADO);
  });
});

describe("mapa de teste", () => {
  it("tem 64 × 64 blocos e lê as propriedades das peças", () => {
    expect([mapa.largura, mapa.fundo]).toEqual([64, 64]);
    const parede = Object.values(mapa.pecas).find((p) => p.tipo === "parede")!;
    expect(parede).toMatchObject({ bloqueia: true, bloqueiaVisao: true });
  });
  it("com as portas abertas, dá para ir a pé do início até dentro de cada construção", () => {
    const ini = mapa.zonas.find((z) => z.tipo === "inicio")!;
    const portas = new Set(listarObjetos(mapa).filter((o) => o.tipo === "porta").map((o) => o.bloco));
    const fila = [[Math.floor(ini.x), Math.floor(ini.z)]], visto = new Set([String(fila[0])]);
    while (fila.length) {
      const [x, z] = fila.pop()!;
      for (const [a, b] of [[x + 1, z], [x - 1, z], [x, z + 1], [x, z - 1]])
        if ((!blocoSolido(mapa, a, b) || portas.has(b * mapa.largura + a)) && !visto.has(`${a},${b}`)) { visto.add(`${a},${b}`); fila.push([a, b]); }
    }
    for (const casa of mapa.zonas.filter((z) => z.tipo === "interior"))
      for (let z = casa.z; z < casa.z + casa.fundo; z++) for (let x = casa.x; x < casa.x + casa.largura; x++)
        if (!blocoSolido(mapa, x, z)) expect(visto.has(`${x},${z}`), `${casa.nome} ${x},${z}`).toBe(true);
    for (let z = ini.z; z < ini.z + ini.fundo; z++) expect(cabe(mapa, ini.x + 0.5, z + 0.5)).toBe(true);
  });
  it("tem portas e janelas em paredes retas, com passagem dos dois lados das janelas de fora", () => {
    const l = listarObjetos(mapa);
    expect(l.filter((o) => o.tipo === "janela").length).toBeGreaterThan(15);
    for (const o of l) {
      const f = (x: number, z: number) => mapa.fina[z * mapa.largura + x] === 1 && mapa.pulavel[z * mapa.largura + x] !== 1;
      expect(o.emX ? f(o.x - 1, o.z) && f(o.x + 1, o.z) : f(o.x, o.z - 1) && f(o.x, o.z + 1), `${o.tipo} ${o.x},${o.z}`).toBe(true);
    }
  });
});
