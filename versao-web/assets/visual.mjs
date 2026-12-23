/**
 * Visual próprio de cada sobrevivente: parte dos quatro corpos do kit, tira peças, troca cores da paleta e veste acessórios de outras bibliotecas CC0.
 * As medidas daqui usam o corpo normalizado: x de -1 a 1 (mão a mão), y para cima, z para a frente.
 */
import sharp from "sharp";

const NOVAS = 32; // a última linha da textura do kit está vazia: 32 cores novas cabem nela

/** Vestimentas. "tira" e "pinta" recebem um triângulo { x, y, z, cor, peca: { min, max, cor } }; cor em "rrggbb" da paleta do kit. */
const PELE = "845424"; // dos corpos Sam e Matt
const pintura = (t) => t.peca.cor === "242424" && t.y > 0.33 && t.peca.max[0] - t.peca.min[0] < 0.11 && t.peca.max[1] - t.peca.min[1] < 0.06; // riscos pretos no rosto
export const VISUAIS = {
  Dandara: {
    corpo: "Sam", tira: pintura,
    pinta: (t) => {
      const perna = t.y < -0.2 && Math.abs(t.x) < 0.3;
      if (t.cor === "b46c24" && t.y > 0.3) return "2f8f74"; // touca
      if (t.cor === "54543c" || t.cor === "9c3c0c") return "35a083"; // blusa do uniforme
      if (t.cor === "3c3c3c" && t.y > 0) return "e9efe9"; // gola
      if (perna && t.y > -0.6 && ["242424", "b46c24", PELE].includes(t.cor)) return "2f8f74";
      if (perna && t.cor === "3c3c3c") return "e9efe9"; // tênis brancos
    },
  },
  Caio: {
    corpo: "Matt",
    pinta: (t) => {
      const manga = Math.abs(t.x) > 0.22 && t.y > -0.1;
      if (t.y > -0.05 && t.y < 0.27 && Math.abs(t.x) > 0.1 && Math.abs(t.x) < 0.5 && ["b46c24", "845424", "9c6c24"].includes(t.cor) && (manga || t.y > 0.17)) return "d8d3c4";
      if (["b46c24", "9c6c24", "845424"].includes(t.cor) && !manga && t.y < 0.2 && t.cor !== PELE) return t.y > 0.1 && Math.abs(t.x) < 0.07 ? "d8d3c4" : "2f62ad";
      if (t.cor === "b46c24" && manga) return "d8d3c4"; // camiseta
      if (["546c54", "3c6c6c"].includes(t.cor)) return "2f62ad";
    },
  },
};

/** Moradores da Vila que viraram Ocos: o corpo é o de um sobrevivente, com a pele sem vida, a roupa desbotada e manchas escuras. */
const mancha = (t, quanto) => { const s = Math.sin(Math.round(t.x * 14) * 12.9898 + Math.round(t.y * 14) * 78.233 + Math.round(t.z * 14) * 37.719) * 43758.5453; return s - Math.floor(s) < quanto; };
const morador = (corpo, pele, roupas) => ({
  corpo,
  pinta: (t) => {
    if (pele.includes(t.cor)) {
      if (Math.abs(t.x) > 0.84 || (t.y > 0.27 && t.y < 0.36 && t.z > 0.12)) return "6a2a26"; // mãos e boca
      return mancha(t, 0.05) ? "7a4238" : "93a878";
    }
    const nova = roupas[t.cor];
    return nova && t.y < 0.3 && mancha(t, 0.07) ? "5a2a26" : nova;
  },
});
export const MORADORES = {
  OcoFeirante: morador("Lis", ["cc9c6c"], { "245484": "7c4a3a", b48424: "a8a088", "3c6c6c": "6d5a7a", "543c24": "4a4038", "6c2424": "54483c" }),
  OcoPedreiro: morador("Matt", ["845424"], { b46c24: "8a8f94", "546c54": "4d5a70", "3c6c6c": "4d5a70", "3c240c": "2e2a28", b4846c: "b0a890" }),
  OcoEstudante: morador("Sam", ["845424"], { "54543c": "c9cdc8", "9c3c0c": "3f5f96", b46c24: "3f5f96", "3c3c3c": "30405e", "543c24": "2e2622" }),
  OcoAposentado: morador("Shaun", ["cc9c6c"], { "9c3c0c": "b9b9b0", "6c3c0c": "6b6250", "3c6c6c": "7b7358", "9c6c24": "8c7c5c", "9c843c": "a59a7a", "546c54": "7e5f4c" }),
};

const hex = (r, g, b) => [r, g, b].map((v) => Math.round(v).toString(16).padStart(2, "0")).join("");

/** Aplica um visual ao documento do corpo. "ler" abre um .glb de assets/originais. */
export async function vestir(doc, visual, ler) {
  const raiz = doc.getRoot(), buffer = raiz.listBuffers()[0];
  const no = raiz.listNodes().find((n) => n.getMesh() && n.getSkin()), prim = no.getMesh().listPrimitives()[0], ossos = no.getSkin().listJoints().map((n) => n.getName());
  const textura = raiz.listTextures()[0], { data, info } = await sharp(textura.getImage()).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const L = info.width, A = info.height;
  const leia = (nome) => { const a = prim.getAttribute(nome), n = a.getElementSize(), v = [], e = []; for (let i = 0; i < a.getCount(); i++) { a.getElement(i, e); v.push(e.slice(0, n)); } return v; };
  const P = leia("POSITION"), N = leia("NORMAL"), U = leia("TEXCOORD_0"), J = leia("JOINTS_0"), W = leia("WEIGHTS_0"), I = prim.getIndices().getArray();
  const min = [0, 1, 2].map((k) => Math.min(...P.map((p) => p[k]))), max = [0, 1, 2].map((k) => Math.max(...P.map((p) => p[k])));
  const centro = min.map((v, k) => (v + max[k]) / 2), meio = Math.max(...min.map((v, k) => (max[k] - v) / 2));
  const Q = P.map((p) => p.map((v, k) => (v - centro[k]) / meio));
  // Peças soltas da malha.
  const mesmo = new Map(), pai = P.map((_, i) => i), r = (i) => { while (pai[i] !== i) i = pai[i] = pai[pai[i]]; return i; };
  P.forEach((p, i) => { const c = p.map((v) => v.toFixed(4)).join(); if (mesmo.has(c)) pai[r(i)] = r(mesmo.get(c)); else mesmo.set(c, i); });
  for (let i = 0; i < I.length; i += 3) { pai[r(I[i + 1])] = r(I[i]); pai[r(I[i + 2])] = r(I[i]); }
  const pecas = new Map(), tris = [];
  for (let i = 0; i < I.length; i += 3) {
    const v = [I[i], I[i + 1], I[i + 2]], u = [0, 1].map((k) => (((v.reduce((s, q) => s + U[q][k], 0) / 3) % 1) + 1) % 1), o = (Math.floor(u[1] * A) * L + Math.floor(u[0] * L)) * 4;
    const cor = hex(...[0, 1, 2].map((k) => Math.floor(data[o + k] / 24) * 24 + 12)), id = r(v[0]);
    if (!pecas.has(id)) pecas.set(id, { min: [9, 9, 9], max: [-9, -9, -9], cores: {}, n: 0 });
    const p = pecas.get(id); p.n++; p.cores[cor] = (p.cores[cor] ?? 0) + 1;
    for (const q of v) for (let k = 0; k < 3; k++) { p.min[k] = Math.min(p.min[k], Q[q][k]); p.max[k] = Math.max(p.max[k], Q[q][k]); }
    const [x, y, z] = [0, 1, 2].map((k) => v.reduce((s, q) => s + Q[q][k], 0) / 3);
    tris.push({ v, x, y, z, cor, peca: p });
  }
  for (const p of pecas.values()) p.cor = Object.entries(p.cores).sort((a, b) => b[1] - a[1])[0][0];
  // Cores novas na última linha.
  const cores = [], uv = (cor) => { let i = cores.indexOf(cor); if (i < 0) i = cores.push(cor) - 1; return [(i + 0.5) / NOVAS, 1 - 0.5 / NOVAS]; };
  const s = { p: [], n: [], u: [], j: [], w: [] };
  const ponto = (p, n, u, j, w) => { s.p.push(...p); s.n.push(...n); s.u.push(...u); s.j.push(...j); s.w.push(...w); };
  for (const t of tris) {
    if (visual.tira?.(t)) continue;
    const nova = visual.pinta?.(t);
    for (const q of t.v) ponto(P[q], N[q], nova ? uv(nova) : U[q], J[q], W[q]);
  }
  for (const a of visual.veste ?? []) {
    const outro = await ler(a.de), alvo = [], osso = ossos.indexOf(a.osso);
    if (osso < 0) throw new Error(`osso ${a.osso}? ${ossos}`);
    for (const n of outro.getRoot().listNodes()) {
      if (!n.getMesh() || (a.no && n.getName() !== a.no) || (a.malha && n.getMesh().getName() !== a.malha)) continue;
      for (const pr of n.getMesh().listPrimitives()) {
        const k = a.materiais?.indexOf(pr.getMaterial()?.getName()) ?? 0;
        if (k < 0) continue;
        const gp = pr.getAttribute("POSITION"), gn = pr.getAttribute("NORMAL"), gc = pr.getAttribute("COLOR_0"), e = [];
        const vira = (v) => a.dePe ? [v[0], v[2], -v[1]] : a.gira === "z" ? [v[2], -v[1], v[0]] : [v[0], v[1], v[2]];
        const idx = pr.getIndices()?.getArray() ?? [...Array(gp.getCount()).keys()];
        for (const i of idx) {
          gp.getElement(i, e); const p = vira(e); gn.getElement(i, e); const nn = vira(e); let c = a.cores?.[k];
          if (!c) { gc.getElement(i, e); c = hex(...e.slice(0, 3).map((v) => Math.round(Math.min(1, v) ** (1 / 2.2) * 8) / 8 * 255)); }
          alvo.push({ p, n: nn, c });
        }
      }
    }
    if (!alvo.length) throw new Error(`nada em ${a.de}`);
    const lo = [0, 1, 2].map((k) => Math.min(...alvo.map((t) => t.p[k]))), hi = [0, 1, 2].map((k) => Math.max(...alvo.map((t) => t.p[k])));
    const cx = ["x", "y", "z"].map((k) => a.caixa[k]), justo = Math.min(...cx.map((c, k) => (c ? (c[1] - c[0]) / (hi[k] - lo[k]) : Infinity)));
    alvo.forEach((t, i) => ponto(t.p.map((v, k) => {
      const c = cx[k], m = c ? (c[0] + c[1]) / 2 : a.z ?? 0, f = c ? (c[1] - c[0]) / (hi[k] - lo[k]) : justo;
      return (m + (v - (lo[k] + hi[k]) / 2) * f) * meio + centro[k];
    }), t.n, uv(alvo[i - (i % 3)].c), [osso, 0, 0, 0], [1, 0, 0, 0]));
  }
  if (cores.length > NOVAS) throw new Error(`cores demais: ${cores.length}`);
  const lado = Math.floor(L / NOVAS);
  cores.forEach((c, i) => { for (let y = A - lado; y < A; y++) for (let x = i * lado; x < (i + 1) * lado; x++) data.set([0, 2, 4].map((k) => parseInt(c.slice(k, k + 2), 16)).concat(255), (y * L + x) * 4); });
  textura.setImage(new Uint8Array(await sharp(data, { raw: { width: L, height: A, channels: 4 } }).png().toBuffer())).setMimeType("image/png");
  const criar = (tipo, v) => doc.createAccessor().setType(tipo).setBuffer(buffer).setArray(v);
  prim.setIndices(criar("SCALAR", Uint32Array.from({ length: s.p.length / 3 }, (_, i) => i)));
  for (const a of prim.listSemantics()) prim.setAttribute(a, null);
  prim.setAttribute("POSITION", criar("VEC3", new Float32Array(s.p))).setAttribute("NORMAL", criar("VEC3", new Float32Array(s.n))).setAttribute("TEXCOORD_0", criar("VEC2", new Float32Array(s.u)))
    .setAttribute("JOINTS_0", criar("VEC4", new Uint16Array(s.j))).setAttribute("WEIGHTS_0", criar("VEC4", new Float32Array(s.w)));
}
