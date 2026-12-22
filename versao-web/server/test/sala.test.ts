import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { boot, type ColyseusTestServer } from "@colyseus/testing";
import { NOME_DA_SALA, type EstadoVisto } from "@uc/shared";
import { app } from "../src/app.ts";

let t: ColyseusTestServer<any>;
beforeAll(async () => { t = await boot(app as any); });
afterAll(async () => { await t.shutdown(); });
beforeEach(async () => { await t.cleanup(); });

const espera = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function ate(cond: () => boolean, ms = 3000) {
  const fim = Date.now() + ms;
  while (!cond()) { if (Date.now() > fim) throw new Error("tempo esgotado"); await espera(20); }
}
const criar = (nome: string, personagem: string) => t.sdk.create(NOME_DA_SALA, { nome, personagem });
const entrar = (id: string, nome: string, personagem: string) => t.sdk.joinById(id, { nome, personagem });
const estado = (r: any) => r.state as EstadoVisto;

describe("sala", () => {
  it("dois jogadores entram pelo código e um vê o outro andar", async () => {
    const a = await criar("Ana", "jade");
    expect(a.roomId).toMatch(/^[A-HJKMNP-Z2-9]{5}$/);
    const b = await entrar(a.roomId, "Beto", "tonho");
    await ate(() => estado(b).jogadores?.size === 2);
    const x0 = estado(b).jogadores.get(a.sessionId)!.x;
    a.send("mover", { dx: 1, dz: 0, correr: true });
    await ate(() => estado(b).jogadores.get(a.sessionId)!.x > x0 + 0.8);
    expect(estado(b).jogadores.get(a.sessionId)!.acao).toBe(2);
    await ate(() => estado(b).jogadores.get(a.sessionId)!.acao === 0); // para sozinho sem novos comandos
  });

  it("recusa personagem repetido, inválido e código errado", async () => {
    const a = await criar("Ana", "jade");
    await expect(entrar(a.roomId, "Beto", "jade")).rejects.toThrow(/já está em uso/);
    await expect(entrar(a.roomId, "Beto", "ninguem")).rejects.toThrow(/Escolha/);
    await expect(entrar("ZZZZZ", "Beto", "tonho")).rejects.toThrow();
  });

  it("não aceita o quinto jogador", async () => {
    const a = await criar("A", "jade");
    for (const p of ["tonho", "dandara", "caio"]) await entrar(a.roomId, p, p);
    await expect(entrar(a.roomId, "E", "jade")).rejects.toThrow();
  });

  it("ignora posição enviada pelo navegador e comando inválido", async () => {
    const a = await criar("A", "caio");
    await ate(() => estado(a).jogadores?.size === 1);
    const antes = estado(a).jogadores.get(a.sessionId)!.x;
    a.send("mover", { x: 5, z: 5, dx: "abc", dz: null });
    await espera(200);
    expect(estado(a).jogadores.get(a.sessionId)!.x).toBe(antes);
  });

  it("quem cai volta com o mesmo personagem", async () => {
    const a = await criar("A", "caio");
    const b = await entrar(a.roomId, "B", "jade");
    await ate(() => estado(b).jogadores?.size === 2);
    const token = a.reconnectionToken, id = a.sessionId;
    (a as any).reconnection.enabled = false;
    a.connection.close(4010);
    await ate(() => estado(b).jogadores.get(id)?.conectado === false);
    const de_volta = await t.sdk.reconnect(token);
    expect(de_volta.sessionId).toBe(id);
    await ate(() => estado(b).jogadores.get(id)?.conectado === true);
    expect(estado(b).jogadores.get(id)!.personagem).toBe("caio");
  });

  it("libera o personagem de quem sai", async () => {
    const a = await criar("A", "caio");
    const b = await entrar(a.roomId, "B", "jade");
    await b.leave();
    await ate(() => estado(a).jogadores.size === 1);
    const c = await entrar(a.roomId, "C", "jade");
    expect(c.roomId).toBe(a.roomId);
  });

  it("abre e quebra janela só para quem está ao alcance, e todos veem", async () => {
    const a = await criar("A", "caio"), b = await entrar(a.roomId, "B", "jade"), sala: any = t.getRoomById(a.roomId);
    await ate(() => estado(b).jogadores?.size === 2);
    const j = sala.state.jogadores.get(a.sessionId), o = [...sala.moveis.values()].find((m: any) => m.tipo === "janela" && m.emX), id = String(o.bloco);
    a.send("interagir"); await espera(100);
    expect(estado(b).objetos.get(id)!.estado).toBe(0);
    j.x = o.x + 0.5; j.z = o.z + 1.1;
    a.send("interagir");
    await ate(() => estado(b).objetos.get(id)!.estado === 1);
    a.send("interagir");
    await ate(() => estado(b).objetos.get(id)!.estado === 0);
    a.send("atacar", { direcao: Math.PI });
    await ate(() => estado(b).objetos.get(id)!.estado === 2);
    a.send("mover", { dx: 0, dz: -1, correr: false }); a.send("mover", { dx: 0, dz: 0 }); a.send("pular");
    await ate(() => estado(b).jogadores.get(a.sessionId)!.z < o.z);
    expect(estado(b).jogadores.get(a.sessionId)!.travessias).toBe(1);
  });

  it("corrida gasta o fôlego e agachar é mais lento", async () => {
    const a = await criar("A", "caio");
    await ate(() => estado(a).jogadores?.size === 1);
    const eu = () => estado(a).jogadores.get(a.sessionId)!;
    for (let i = 0; i < 12; i++) { a.send("mover", { dx: 1, dz: 0, correr: true }); await espera(100); }
    expect(eu().folego).toBeLessThan(97);
    a.send("mover", { dx: 1, dz: 0, correr: true, agachar: true });
    await ate(() => eu().acao === 5);
  });

  it("esquiva anda mais que uma corrida, gasta fôlego e não se repete em seguida", async () => {
    const a = await criar("A", "caio");
    await ate(() => estado(a).jogadores?.size === 1);
    const eu = () => estado(a).jogadores.get(a.sessionId)!, x0 = eu().x, z0 = eu().z;
    a.send("mover", { dx: 1, dz: 0 }); a.send("mover", { dx: 1, dz: 0 }); a.send("esquivar"); a.send("esquivar"); a.send("mover", { dx: 0, dz: 0 });
    await ate(() => eu().acao === 8);
    await ate(() => eu().acao === 0);
    expect(Math.hypot(eu().x - x0, eu().z - z0)).toBeGreaterThan(2);
    expect(eu().esquivas).toBe(1);
    expect(eu().folego).toBeLessThan(97);
  });

  it("três golpes seguidos: soco, outro soco e empurrão", async () => {
    const a = await criar("A", "caio");
    await ate(() => estado(a).jogadores?.size === 1);
    const eu = () => estado(a).jogadores.get(a.sessionId)!, vistos: number[] = [];
    for (let n = 1; n <= 3; n++) { a.send("atacar", { direcao: 0 }); await ate(() => eu().golpes === n); vistos.push(eu().golpe); await espera(560); }
    expect(vistos).toEqual([0, 1, 2]);
    await espera(1300);
    a.send("atacar", { direcao: 0 }); await ate(() => eu().golpes === 4);
    expect(eu().golpe).toBe(0);
  });

  it("dois toques no espaço: o pulo vira esquiva; parado, recua sem virar as costas", async () => {
    const a = await criar("A", "caio");
    await ate(() => estado(a).jogadores?.size === 1);
    const eu = () => estado(a).jogadores.get(a.sessionId)!, z0 = eu().z, d0 = eu().direcao;
    a.send("pular"); await ate(() => eu().acao === 3);
    a.send("esquivar"); await ate(() => eu().acao === 8);
    expect(eu().y).toBeLessThan(0.25);
    await ate(() => eu().acao === 0);
    expect(eu().desvio).toBe(1);
    expect(eu().z).toBeLessThan(z0 - 1);
    expect(eu().direcao).toBeCloseTo(d0);
  });

  it("no meio da briga desvia de lado; andando, rola", async () => {
    const a = await criar("A", "caio");
    await ate(() => estado(a).jogadores?.size === 1);
    const eu = () => estado(a).jogadores.get(a.sessionId)!;
    a.send("atacar", { direcao: 0 }); await ate(() => eu().golpes === 1);
    a.send("mover", { dx: 1, dz: 0 }); a.send("esquivar");
    await ate(() => eu().esquivas === 1);
    expect(eu().desvio).toBe(2);
    await espera(1500);
    a.send("mover", { dx: 1, dz: 0 }); await espera(100); a.send("mover", { dx: 1, dz: 0 }); a.send("esquivar");
    await ate(() => eu().esquivas === 2);
    expect(eu().desvio).toBe(0);
  });
});
