import { describe, expect, it } from "vitest";
import { PORTA, aplicarEstado, cabe, listarObjetos, novoTerreno, objetoPerto, sairDoVao } from "@uc/shared";
import { MAPA } from "../src/mapas.ts";

const objetos = listarObjetos(MAPA), portas = objetos.filter((o) => o.tipo === "porta");
const lugar = (o: (typeof portas)[0], lado: number, d: number) => ({ x: o.x + 0.5 + (o.emX ? 0 : lado * d), z: o.z + 0.5 + (o.emX ? lado * d : 0) });

describe("portas do mapa", () => {
  it("alcança a porta dos dois lados, olhando para qualquer direção", () => {
    const t = novoTerreno(MAPA);
    for (const o of portas) aplicarEstado(t, o, PORTA.aberta);
    let vezes = 0;
    for (const o of portas) for (const lado of [-1, 1]) for (const d of [0, 0.3, 0.6, 1, 1.4, 1.8, 2]) for (let a = 0; a < 8; a++) {
      const { x, z } = lugar(o, lado, d);
      if (!cabe(t, x, z)) continue;
      vezes++;
      expect(objetoPerto(t, objetos, x, z, (a * Math.PI) / 4)?.tipo, `porta ${o.bloco}, ${lado * d} m`).toBe("porta");
    }
    expect(vezes).toBeGreaterThan(900);
  });
  it("quem está no vão sai para o lado em que está, e cabe lá com a porta fechada", () => {
    const t = novoTerreno(MAPA); // todas fechadas
    for (const o of portas) for (const lado of [-1, 1]) for (const d of [0.2, 0.35]) {
      const p = lugar(o, lado, d), s = sairDoVao(o, p.x, p.z, 0)!;
      expect(cabe(t, s.x, s.z), `porta ${o.bloco}`).toBe(true);
      expect(Math.sign(o.emX ? s.z - o.z - 0.5 : s.x - o.x - 0.5)).toBe(lado);
    }
    expect(sairDoVao(portas[0], portas[0].x + 0.5 + 2, portas[0].z + 2.5, 0)).toBeNull();
  });
  it("bem no meio do vão, sai para o lado que olha", () => {
    const o = portas.find((p) => p.emX)!;
    expect(sairDoVao(o, o.x + 0.5, o.z + 0.5, 0)!.z).toBeGreaterThan(o.z + 0.5);
    expect(sairDoVao(o, o.x + 0.5, o.z + 0.5, Math.PI)!.z).toBeLessThan(o.z + 0.5);
  });
});
