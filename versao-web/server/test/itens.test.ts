import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { ColyseusTestServer } from "@colyseus/testing";
import { ITENS, NOME_DA_SALA, PERSONAGENS, RECEITAS, SAQUE, COMECO, alcancaMovel, cabe, cargaMaxima, listarRecipientes, pesoDe, sortearSaque, type EstadoVisto } from "@uc/shared";
import { app } from "../src/app.ts";
import { Item } from "../src/estado.ts";
import { MAPA } from "../src/mapas.ts";

// Porta própria: os arquivos de teste rodam ao mesmo tempo.
let t: ColyseusTestServer<any>;
beforeAll(async () => { await (app as any).listen(2569); t = new ColyseusTestServer(app as any); });
afterAll(async () => { await t.shutdown(); });
beforeEach(async () => { await t.cleanup(); });
const espera = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function ate(cond: () => unknown, ms = 5000) { const fim = Date.now() + ms; while (!cond()) { if (Date.now() > fim) throw new Error("tempo esgotado"); await espera(20); } }
const estado = (r: any) => r.state as EstadoVisto;

/** Um lugar de onde a mão chega no móvel. */
function diante(r: ReturnType<typeof listarRecipientes>[number]) {
  for (const b of r.blocos) for (const [dx, dz] of [[0.5, 1.4], [0.5, -0.4], [1.4, 0.5], [-0.4, 0.5]]) {
    const x = (b % MAPA.largura) + dx, z = Math.floor(b / MAPA.largura) + dz;
    if (cabe(MAPA, x, z) && alcancaMovel(MAPA, r.blocos, x, z)) return { x, z };
  }
  return null;
}
async function dois(pa = "caio", pb = "jade") {
  const a = await t.sdk.create(NOME_DA_SALA, { nome: "A", personagem: pa }), b = await t.sdk.joinById(a.roomId, { nome: "B", personagem: pb }), sala: any = t.getRoomById(a.roomId);
  await ate(() => estado(b).jogadores?.size === 2);
  sala.enxame.mentes.clear(); sala.state.ocos.clear();
  const ja = sala.state.jogadores.get(a.sessionId), jb = sala.state.jogadores.get(b.sessionId);
  return { a, b, sala, ja, jb, ca: sala.controles.get(a.sessionId) };
}
const dar = (j: any, id: string, tipo: string, usos = ITENS[tipo].usos ?? 1) => j.itens.set(id, Object.assign(new Item(), { tipo, usos }));
const tipos = (c: any) => [...c.values()].map((i: any) => i.tipo).sort();
const cozinha = listarRecipientes(MAPA).filter((r) => r.tabela === "cozinha" && diante(r))[0];

describe("catálogo", () => {
  it("saque, receitas e bolsos só usam itens que existem, e cada móvel tem tabela e lugar para vasculhar", () => {
    const usados = [...Object.values(SAQUE).flatMap((s) => Object.keys(s.itens)), ...RECEITAS.flatMap((r) => [r.faz, ...Object.keys(r.usa)]), ...Object.values(COMECO).flat(), ...Object.values(ITENS).flatMap((i) => i.sobra ?? [])];
    expect(usados.filter((i) => !ITENS[i])).toEqual([]);
    const l = listarRecipientes(MAPA);
    expect(l.length).toBeGreaterThan(20);
    expect(l.filter((r) => !SAQUE[r.tabela])).toEqual([]);
    expect(l.filter((r) => !diante(r)).map((r) => `${r.tipo} ${r.x},${r.z}`)).toEqual([]);
    for (const p of PERSONAGENS) { const c = COMECO[p.id].map((tipo) => ({ tipo })); expect(pesoDe(c)).toBeLessThan(cargaMaxima(p, c)); }
    for (const nome of Object.keys(SAQUE)) for (let i = 0; i < 50; i++) for (const s of sortearSaque(nome)) expect(ITENS[s]).toBeTruthy();
  });
});

describe("itens na sala", () => {
  it("vasculhar mostra o mesmo conteúdo aos dois, e o que um pega some para o outro", async () => {
    const { a, b, ja, jb, sala } = await dois(), id = String(cozinha.bloco), p = diante(cozinha)!;
    a.send("vasculhar", { bloco: cozinha.bloco }); await espera(150);
    expect(ja.tarefa).toBe(0); // longe demais
    Object.assign(ja, p); Object.assign(jb, p);
    a.send("vasculhar", { bloco: cozinha.bloco });
    await ate(() => estado(b).jogadores.get(a.sessionId)!.tarefa === 1);
    expect(estado(b).recipientes.get(id)).toBeUndefined();
    await ate(() => estado(a).recipientes.get(id) && estado(b).recipientes.get(id));
    sala.state.recipientes.get(id).itens.clear();
    dar(sala.state.recipientes.get(id), "x1", "feijao"); dar(sala.state.recipientes.get(id), "x2", "agua");
    await ate(() => estado(b).recipientes.get(id)!.itens.size === 2 && estado(a).recipientes.get(id)!.itens.size === 2);
    a.send("pegar", { bloco: cozinha.bloco, item: "x1" }); b.send("pegar", { bloco: cozinha.bloco, item: "x1" });
    await ate(() => estado(b).recipientes.get(id)!.itens.size === 1 && estado(a).recipientes.get(id)!.itens.size === 1);
    await espera(100);
    expect([ja, jb].filter((j) => j.itens.has("x1")).length).toBe(1); // nunca duplica
    const dono = ja.itens.has("x1") ? a : b;
    dono.send("largar", { bloco: cozinha.bloco, item: "x1" });
    await ate(() => estado(a).recipientes.get(id)!.itens.size === 2 && estado(b).recipientes.get(id)!.itens.size === 2);
  });

  it("andar interrompe a busca", async () => {
    const { a, ja, sala } = await dois();
    Object.assign(ja, diante(cozinha));
    a.send("vasculhar", { bloco: cozinha.bloco });
    await ate(() => ja.tarefa === 1);
    a.send("mover", { dx: 1, dz: 0 }); await ate(() => ja.tarefa === 0); a.send("mover", { dx: 0, dz: 0 });
    await espera(1800);
    expect(sala.state.recipientes.size).toBe(0);
  });

  it("item largado no chão aparece para o outro, que pega; o peso tem limite e a mochila aumenta", async () => {
    const { a, b, ja, jb } = await dois("dandara", "tonho");
    ja.itens.clear(); jb.itens.clear();
    dar(ja, "k", "faca"); a.send("largar", { item: "k" });
    await ate(() => estado(b).chao.size === 1);
    Object.assign(jb, { x: ja.x, z: ja.z });
    b.send("pegar", { item: "k" });
    await ate(() => estado(a).jogadores.get(b.sessionId)!.itens.get("k") && estado(a).chao.size === 0);
    for (let i = 0; i < 5; i++) dar(ja, `m${i}`, "pa"); // 9 kg
    dar(jb, "p1", "serra"); b.send("largar", { item: "p1" });
    await ate(() => estado(a).chao.size === 1);
    a.send("pegar", {}); await espera(150);
    expect(ja.itens.size).toBe(5); // 11,2 kg passa dos 11 da Dandara
    dar(ja, "mo", "mochila"); a.send("pegar", {});
    await ate(() => ja.itens.has("p1"));
    a.send("largar", { item: "mo" }); await espera(150);
    expect(ja.itens.has("mo")).toBe(true); // sem ela, o resto não cabe
  });

  it("comer e beber enchem os medidores, água da torneira adoece, e a garrafa sobra", async () => {
    const { a, ja, ca } = await dois();
    ja.itens.clear(); ca.comida = 40; ca.agua = 30;
    dar(ja, "f", "feijao"); dar(ja, "s", "agua_suja");
    a.send("usar", { item: "f" }); await ate(() => !ja.itens.has("f"));
    expect(ja.comida).toBeGreaterThan(70);
    a.send("usar", { item: "s" }); await ate(() => ja.doente);
    expect(ja.agua).toBeGreaterThan(65);
    expect(tipos(ja.itens)).toEqual(["garrafa"]);
    const v = ja.vida; await ate(() => ja.vida < v);
  }, 15000);

  it("sem água, perde vida; com fome, a vida não volta", async () => {
    const { ja, ca } = await dois();
    ja.vida = 50; ca.agua = 0; ca.comida = 60;
    await ate(() => ja.vida === 49, 7000);
    ca.agua = 40; await espera(300);
    expect(ja.vida).toBe(49);
  }, 12000);

  it("curativo estanca e recupera aos poucos; Dandara se trata mais rápido", async () => {
    const { a, b, ja, jb, ca, sala } = await dois("dandara", "caio"), cb = sala.controles.get(b.sessionId);
    for (const [j, c] of [[ja, ca], [jb, cb]]) { j.itens.clear(); j.vida = 50; c.sangra = 200; dar(j, "c", "curativo"); }
    a.send("usar", { item: "c" }); b.send("usar", { item: "c" });
    await ate(() => !ja.itens.has("c"));
    expect(jb.itens.has("c")).toBe(true);
    expect(ca.sangra).toBe(0);
    const v = ja.vida; await ate(() => ja.vida >= v + 5);
    await ate(() => !jb.itens.has("c"));
  });

  it("fabrica com os materiais, e ferver água só ao lado do fogo", async () => {
    const { a, ja } = await dois();
    ja.itens.clear();
    dar(ja, "1", "madeira"); dar(ja, "2", "faca"); a.send("fabricar", { receita: "lanca" }); await espera(150);
    expect(ja.tarefa).toBe(0);
    dar(ja, "3", "pano"); dar(ja, "4", "agua_suja");
    a.send("fabricar", { receita: "ferver" }); await espera(150);
    expect(ja.tarefa).toBe(0);
    a.send("fabricar", { receita: "lanca" });
    await ate(() => tipos(ja.itens).join() === "agua_suja,lanca", 7000);
    const fogao = listarRecipientes(MAPA).find((r) => r.tipo === "fogao" && diante(r))!;
    Object.assign(ja, diante(fogao));
    a.send("fabricar", { receita: "ferver" });
    await ate(() => tipos(ja.itens).join() === "agua,lanca", 7000);
  }, 15000);

  it("arma na mão bate mais forte, gasta e quebra; largar a arma esvazia a mão", async () => {
    const { a, b, ja, sala } = await dois();
    ja.itens.clear(); dar(ja, "m", "machado", 2);
    a.send("usar", { item: "m" });
    await ate(() => estado(b).jogadores.get(a.sessionId)!.mao === "m");
    const bate = async () => { const id = sala.enxame.por(1, ja.x + 1, ja.z), m = sala.enxame.mentes.get(id), n = ja.golpes; a.send("atacar", { direcao: Math.PI / 2 }); await ate(() => ja.golpes !== n); await espera(450); const v = m.vida; sala.enxame.mentes.clear(); sala.state.ocos.clear(); return 90 - v; };
    expect(await bate()).toBe(60);
    expect(ja.golpe).toBe(3);
    expect(ja.itens.get("m").usos).toBe(1);
    await espera(1700); expect(await bate()).toBeGreaterThan(50);
    expect(ja.mao).toBe(""); expect(ja.itens.has("m")).toBe(false); expect(ja.quebras).toBe(1);
    dar(ja, "f", "faca"); a.send("usar", { item: "f" }); await ate(() => ja.mao === "f");
    a.send("largar", { item: "f" }); await ate(() => ja.mao === "");
  }, 15000);

  it("quem morre vira um Oco com os itens; derrubado, eles caem no chão", async () => {
    const { a, b, ja, sala } = await dois();
    ja.itens.clear(); dar(ja, "g", "kit"); dar(ja, "h", "violao", 5);
    sala.ferir(a.sessionId, 255);
    await ate(() => estado(b).jogadores.get(a.sessionId)!.virou, 7000);
    expect(ja.itens.size).toBe(0);
    const [id] = [...sala.bolsos.keys()], m = sala.enxame.mentes.get(id);
    m.vida = 1; sala.enxame.golpear(m.corpo.x, m.corpo.z, 0, { dano: 10, alcance: 1, meiaAbertura: 4, empurrao: 0 });
    await ate(() => estado(b).chao.size === 2);
    expect(tipos(estado(b).chao as any)).toEqual(["kit", "violao"]);
    expect([...(estado(b).chao as any).values()].find((i: any) => i.tipo === "violao").usos).toBe(5);
  }, 12000);

  it("ignora pedidos inválidos", async () => {
    const { a, ja } = await dois(), n = ja.itens.size;
    for (const [m, d] of [["pegar", null], ["pegar", { bloco: "x" }], ["pegar", { bloco: cozinha.bloco, item: "x" }], ["largar", { item: {} }], ["usar", { item: 3 }], ["fabricar", { receita: "ouro" }], ["vasculhar", null], ["usar", null]] as const) a.send(m, d);
    await espera(200);
    expect(ja.itens.size).toBe(n);
    a.send("mover", { dx: 1, dz: 0 }); await ate(() => ja.acao === 1);
  });
});
