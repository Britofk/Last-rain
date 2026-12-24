/**
 * Recorta os modelos do Kit Prédios Brasil Low Poly (Kayque Rotondo, CC0) para o jogo. Uso: npm run predios
 *
 * Os modelos são cascas, sem cômodos. O térreo passa a ser a parede do próprio jogo, com porta que abre e janela que quebra.
 * Do modelo ficam:
 *   <nome>_cima  tudo acima do teto do térreo: telhado, andar de cima, caixa-d'água. Some quando o jogador entra.
 *   <nome>_cor   o mesmo, só o que tem a cor da parede: branco, para cada casa receber a sua.
 *   <nome>_fora  o que fica em volta da casa no térreo: varanda, garagem, toldo, escada. Os pilares cortados ganham tampa.
 *   <nome>       o que nunca some: na prefeitura, os mastros. Nos marcos, tudo.
 * Os marcos da cidade em que não se entra vão inteiros, numa peça só.
 * O andar de cima não tem modelo próprio: quem está nele vê as paredes do jogo, como no térreo, e "cima" some do mesmo jeito.
 * A exceção é a casa de laje, cujo andar de cima é o próprio telhado: ali "cima" continua à vista, com o piso em H.
 *
 * maps/predios.json guarda onde essas peças barram a passagem, para o gerador do mapa.
 *
 * No kit, a frente olha para -z; aqui ela é girada para +z. As medidas de "corpo" já são giradas.
 */
import { NodeIO, Document } from "@gltf-transform/core";
import { weld } from "@gltf-transform/functions";
import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const de = (n) => fileURLToPath(new URL(`./originais/predios-brasil/${n}.glb`, import.meta.url));
const io = new NodeIO();
/** Altura do teto do térreo, igual a Regras.ALTURA_ANDAR. */
const H = 2.7;
const FERRO = [0.05, 0.06, 0.07];
const TELHA = /terracota|telha|fibrocimento/;

/**
 * corpo: [x0, x1, z0, z1] das paredes no modelo. blocos: quantos blocos elas ocupam no mapa (de fora a fora).
 * corte: altura do teto do térreo no modelo. alto: metros por unidade dali para cima. chao: base das paredes, se não for 0.
 * livre: o que está em volta não barra ninguém. ajuste(p): mexe num ponto do modelo antes da escala. espelho: troca esquerda e direita. inteira(material, caixa): peça que vai toda em "cima", sem corte.
 * sempre(x, z): peça inteira que não some com o prédio (mastros com as bandeiras).
 * piso(x, z): altura do chão embaixo da peça, quando não é a mesma da casa.
 * sem(x, z, y, material): peças que saem, porque o mapa tem a sua. mais: caixas a acrescentar, já em metros [parte, x, y, z, largura, altura, fundo, cor, queda].
 * parede: material que recebe a cor da casa. fora(x, z, y, material): o que fica em volta, pelo centro de cada peça.
 */
const CASAS = {
  terrea: { de: "casa_terrea", corpo: [-0.55, 0.45, -0.44, 0.18], blocos: [12, 9], corte: 0.45, alto: 6, parede: "amarelo_pastel" },
  popular: { de: "casa_popular", corpo: [-0.57, 0.33, -0.38, 0.18], blocos: [12, 8], corte: 0.42, alto: 6.4, parede: "rosa_pastel" },
  alpendre: { de: "casa_alpendre", corpo: [-0.57, 0.45, -0.44, 0.08], blocos: [12, 7], corte: 0.42, alto: 6.4, parede: "parede", fora: (x, z) => z > 0.105 && z < 0.39 && x > -0.6 && x < 0.49 },
  quintal: { de: "casa_quintal", corpo: [-0.56, 0.06, -0.38, 0.24], blocos: [9, 9], corte: 0.41, alto: 6.4, parede: "azul_pastel" },
  sobrado: { de: "casa_sobrado", corpo: [-0.58, 0.18, -0.45, 0.15], blocos: [8, 8], corte: 0.35, alto: 6.6, parede: "verde_agua", fora: (x, z) => x > 0.2 && z < 0.18 },
  dois_andares: { de: "casa_dois_andares", corpo: [-0.56, 0.27, -0.44, 0.1], blocos: [8, 9], corte: 0.375, alto: 6.6, parede: "creme", fora: (x, z) => x > 0.29 && z < 0.14 },
  // A escada do modelo termina no fundo do lote; a do jogo é outra, na mesma parede, e chega num patamar ao lado da laje.
  // O quartinho fechado de cima vira um telheiro com quatro esteios, para se poder andar embaixo.
  laje: { de: "casa_laje", corpo: [-0.68, 0.42, -0.56, 0.17], blocos: [10, 9], corte: 0.452, alto: 6.2, parede: "reboco", inteira: (m) => m === "concreto_escuro",
    sem: (x, z, y, m) => x > 0.43 || (y > 0.46 && z < -0.15 && x < -0.1 && m !== "fibrocimento"),
    mais: [...[[-4.3, -3.7], [-0.1, -3.7], [-4.3, -0.05], [-0.1, -0.05]].map(([x, z]) => ["cima", x, 2.7, z, 0.16, 1.75, 0.16, [0.36, 0.2, 0.1]]),
      ["fora", 5.4, 2.5, -3, 1.2, 0.19, 1, [0.3, 0.29, 0.26]], ["fora", 5.88, 0, -3.35, 0.16, 2.5, 0.16, [0.3, 0.29, 0.26]],
      ["fora", 5.96, 2.7, -3, 0.05, 0.95, 0.05, FERRO], ["fora", 5.96, 2.7, -3.45, 0.05, 0.95, 0.05, FERRO], ["fora", 5.96, 3.62, -3, 0.06, 0.05, 1, FERRO], ["fora", 5.4, 3.62, -3.47, 1.1, 0.05, 0.05, FERRO], ["fora", 4.9, 2.7, -3.47, 0.05, 0.95, 0.05, FERRO],
      ["fora", 6.02, 2.25, -0.5, 0.06, 0.05, 4, FERRO, -0.675], ...[1.45, 0.15, -1.15].map((z) => ["fora", 6.02, 0.675 * (1.5 - z) - 0.05, z, 0.05, 0.97, 0.05, FERRO])] },
  madeira: { de: "casa_madeira", corpo: [-0.4, 0.16, -0.37, 0.21], blocos: [9, 9], corte: 0.43, chao: 0.13, alto: 7, parede: "tabua_verde", fora: (x, z) => x > 0.18 && x < 0.42 && z < 0.24 },
  taipa: { de: "casa_taipa", corpo: [-0.43, 0.27, -0.33, 0.09], blocos: [10, 8], corte: 0.31, alto: 7.5, parede: "barro", fora: (x, z) => x > 0.27 && x < 0.42 && z < -0.1 },
  colonial: { de: "casa_colonial_esquina", corpo: [-0.56, 0.56, -0.45, 0.4], blocos: [12, 10], corte: 0.39, alto: 6.8, parede: "parede" },
  geminados: { de: "sobrados_geminados", corpo: [-0.62, 0.62, -0.4, 0.16], blocos: [13, 9], corte: 0.42, alto: 6.4, fora: (x, z, y) => z > 0.19 && z < 0.4 && y > 0.2 },
  comercio: { de: "sobrado_comercio", corpo: [-0.63, 0.64, -0.5, 0.34], blocos: [12, 10], corte: 0.45, alto: 6.2, parede: "lilas_pastel", fora: (x, z, y) => z > 0.37 && y > 0.2 },
  // A torre do kit é mais larga que a base de cinco blocos que o jogo consegue centralizar: aperta até ela.
  igreja: { de: "igreja_matriz", corpo: [-0.31, 0.31, -0.66, 0.21], blocos: [13, 13], corte: 0.36, alto: 8.5, parede: "parede", guarda: (x, z) => Math.abs(x) < 0.2 && z > 0.17 && z < 0.5, ajuste: (p) => { if (Math.abs(p[0]) < 0.2 && p[2] > 0.17) p[0] *= 0.83; } },
  escola: { livre: true, de: "escola_estadual", corpo: [-0.66, 0.6, -0.62, 0.44], blocos: [40, 22], corte: 0.27, alto: 13, parede: "creme", fora: (x, z, y, m) => x < 0.2 && x > -0.7 && z > -0.2 && z < 0.665 && !/^(muro|concreto|grama|verde_escola|metal|madeira|verde|verde_escuro)$/.test(m) },
  mercado: { de: "mercado_municipal", corpo: [-0.68, 0.68, -0.54, 0.34], blocos: [34, 22], corte: 0.42, alto: 11, parede: "ocre" },
  farmacia: { livre: true, de: "posto_saude", corpo: [-0.6, 0.4, -0.4, 0.06], blocos: [18, 9], corte: 0.33, alto: 8, parede: "parede", fora: (x, z, y, m) => z > 0.07 && z < 0.32 && x < 0.44 && x > 0.03 && !/madeira|verde$|verde_escuro|grama/.test(m) },
  // As colunas do pórtico abrem um pouco, para cada uma cair no meio de um bloco e deixar livre a frente da porta.
  prefeitura: { de: "prefeitura", corpo: [-0.5, 0.5, -0.46, 0.06], blocos: [18, 11], corte: 0.315, chao: 0.065, alto: 10, parede: "rosa_paco", sempre: (x, z) => z > 0.3,
    // As janelas de cima do modelo são blocos azuis; o jogo desenha as suas no lugar (ver _janelas_de_cima, em casas.gd).
    sem: (x, z, y, m) => m === "vidro_escuro" && y > 0.36 && y < 0.53,
    fora: (x, z, y, m) => m !== "granito" && ((Math.abs(x) < 0.24 && z > 0.1 && z < 0.26) || z > 0.3), ajuste: (p, x, z) => { if (z > 0.3) p[1] += 0.05; else if (z > 0.14 && z < 0.2) p[0] += Math.sign(x) * (Math.abs(x) > 0.1 ? 0.033 : 0.027); }, piso: (x, z) => (z > 0.3 ? 0.015 : 0.065) },
  // Só a loja tem parede; o resto do posto fica em volta. As bombas chegam mais perto dela, o piso das ilhas baixa até a altura de um pé e a marquise encurta, para a porta aparecer de cima.
  posto_combustivel: { de: "posto_combustivel", corpo: [0.07, 0.69, -0.54, -0.12], blocos: [10, 7], corte: 0.292, chao: 0.012, alto: 9, parede: "parede", espelho: true, inteira: (m, b) => m === "pvc" || (b[2] > 0.25 && b[2] < 0.26),
    fora: (x, z, y, m) => !/grama|vidro$/.test(m) && (z > -0.105 || x > 0.69 || x < 0.05), ajuste: (p, x, z) => { if (z > -0.09 && !(z < 0 && x > 0.3)) p[0] += 0.2; if (x > 0.3 && z > -0.06 && z < -0.04 && p[2] > -0.08) p[2] = -0.085; if (p[1] < 0.046) p[1] = 0.012 + (p[1] - 0.012) * 0.12; } },
};
/** Marcos inteiros: metros por unidade na horizontal e na vertical. */
const MARCOS = {
  galpao_feira: ["galpao_feira", 15, 8],
  caixa_dagua: ["caixa_dagua_taca", 7, 9], ipe: ["arvore_ipe", 12, 7.5], arvore_praca: ["arvore_pequena", 10, 7], jardineira: ["jardineira", 3, 3], guarda_sol: ["guarda_sol_a", 5.5, 5.5],
};

/** Peças soltas do modelo: { material, cor, tris }, com a frente já virada para +z. */
async function pecas(nome) {
  const doc = await io.read(de(nome)), saida = [];
  for (const no of doc.getRoot().listNodes()) for (const p of no.getMesh()?.listPrimitives() ?? []) {
    const P = p.getAttribute("POSITION"), m = no.getWorldMatrix(), mat = p.getMaterial(), idx = p.getIndices()?.getArray() ?? Array.from({ length: P.getCount() }, (_, i) => i);
    const v = Array.from({ length: P.getCount() }, (_, i) => { const [x, y, z] = P.getElement(i, []); return [-(m[0] * x + m[4] * y + m[8] * z + m[12]), m[1] * x + m[5] * y + m[9] * z + m[13], -(m[2] * x + m[6] * y + m[10] * z + m[14])]; });
    // Vértices no mesmo lugar são o mesmo ponto: o que se toca é uma peça só.
    const pai = new Map(), chave = (q) => q.map((c) => Math.round(c * 1000)).join(), raiz = (k) => { while (pai.get(k) !== k) k = pai.get(k); return k; };
    for (const q of v) if (!pai.has(chave(q))) pai.set(chave(q), chave(q));
    const tris = [];
    for (let i = 0; i < idx.length; i += 3) { const t = [v[idx[i]], v[idx[i + 1]], v[idx[i + 2]]]; tris.push(t); for (const q of t.slice(1)) pai.set(raiz(chave(q)), raiz(chave(t[0]))); }
    const grupos = Map.groupBy(tris, (t) => raiz(chave(t[0])));
    for (const g of grupos.values()) saida.push({ material: mat.getName(), cor: tom(mat.getBaseColorFactor()), tris: g });
  }
  return saida;
}
/** As cores do kit são de brinquedo; aqui elas perdem um pouco de viço para combinar com o resto do vale. */
function tom(c) { const cinza = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]; return c.slice(0, 3).map((v) => (v + (cinza - v) * 0.18) * 0.84); }
const caixa = (tris) => { const b = [Infinity, -Infinity, Infinity, -Infinity, Infinity, -Infinity]; for (const t of tris) for (const p of t) for (let k = 0; k < 3; k++) { b[k * 2] = Math.min(b[k * 2], p[k]); b[k * 2 + 1] = Math.max(b[k * 2 + 1], p[k]); } return b; };

/** Só o que fica acima de y. */
function acima(t, y) {
  const r = [];
  for (let i = 0; i < 3; i++) {
    const a = t[i], b = t[(i + 1) % 3];
    if (a[1] >= y) r.push([...a]);
    if ((a[1] >= y) !== (b[1] >= y)) { const k = (y - a[1]) / (b[1] - a[1]); r.push(a.map((v, j) => v + (b[j] - v) * k)); }
  }
  return r.length < 3 ? [] : r.length === 3 ? [r] : [[r[0], r[1], r[2]], [r[0], r[2], r[3]]];
}
/** Doze triângulos de uma caixa apoiada em y; "cai" inclina o topo e a base ao longo de z. */
function tijolo(x, y, z, l, a, f, cor, cai = 0) {
  const v = Array.from({ length: 8 }, (_, i) => { const w = (i >> 2 & 1) * f - f / 2; return [x + (i & 1) * l - l / 2, y + (i >> 1 & 1) * a + w * cai, z + w]; });
  return [[4, 5, 7], [4, 7, 6], [1, 0, 2], [1, 2, 3], [5, 1, 3], [5, 3, 7], [0, 4, 6], [0, 6, 2], [6, 7, 3], [6, 3, 2], [0, 1, 5], [0, 5, 4]].map((t) => t.map((i) => v[i]));
}
/** Fecha um pilar cortado na altura H: o contorno convexo dos pontos do corte, virado para cima. */
function tampa(tris) {
  const pts = tris.flat().filter((p) => Math.abs(p[1] - H) < 1e-6).sort((a, b) => a[0] - b[0] || a[2] - b[2]), vira = (o, a, b) => (a[0] - o[0]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[0] - o[0]);
  const meia = (l) => { const h = []; for (const p of l) { while (h.length > 1 && vira(h.at(-2), h.at(-1), p) <= 1e-9) h.pop(); h.push(p); } return h.slice(0, -1); };
  const volta = [...meia(pts), ...meia([...pts].reverse())];
  return volta.slice(2).map((p, i) => [volta[0], p, volta[i + 1]]);
}
const saida = new Document(), buffer = saida.createBuffer(), cena = saida.createScene("predios"), material = saida.createMaterial("predio");
/** Meios-metros [x, z, alto] ocupados entre o joelho e o ombro. Peça estreita (coluna, poste) não barra ninguém. */
const barra = {};
function ocupar(nome, tris) {
  const b = caixa(tris);
  if (Math.max(b[1] - b[0], b[5] - b[4]) < 0.6) return;
  const cel = (barra[nome] ??= new Map());
  for (const t of tris) for (const s of acima(t.map(([x, y, z]) => [x, -y, z]), -1.6)) for (const [a, u, v] of acima(s.map(([x, y, z]) => [x, -y, z]), 0.35)) {
    const n = Math.ceil(Math.max(Math.hypot(u[0] - a[0], u[2] - a[2]), Math.hypot(v[0] - a[0], v[2] - a[2]), Math.hypot(v[0] - u[0], v[2] - u[2])) / 0.2) + 1;
    for (let i = 0; i <= n; i++) for (let j = 0; j <= n - i; j++) {
      const k = [0, 2].map((e) => Math.floor((a[e] + ((u[e] - a[e]) * i + (v[e] - a[e]) * j) / n) * 2)).join();
      cel.set(k, cel.get(k) || b[3] > 1.25 ? 1 : 0);
    }
  }
}
function gravar(nome, lista) { // lista: [triângulo, cor]
  if (!lista.length) return;
  const pos = [], nor = [], cor = [];
  for (const [[a, b, c], rgb] of lista) {
    const u = b.map((v, k) => v - a[k]), v = c.map((w, k) => w - a[k]), n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]], q = Math.hypot(...n);
    if (q < 1e-7) continue;
    for (const p of [a, b, c]) { pos.push(...p); nor.push(...n.map((w) => w / q)); cor.push(...rgb); }
  }
  const ac = (v) => saida.createAccessor().setType("VEC3").setBuffer(buffer).setArray(new Float32Array(v));
  cena.addChild(saida.createNode(nome).setMesh(saida.createMesh(nome).addPrimitive(saida.createPrimitive().setMaterial(material).setAttribute("POSITION", ac(pos)).setAttribute("NORMAL", ac(nor)).setAttribute("COLOR_0", ac(cor)))));
  const b = caixa(lista.map(([t]) => t)).map((v) => v.toFixed(1));
  console.log(`${nome}: x ${b[0]}..${b[1]}  y ${b[2]}..${b[3]}  z ${b[4]}..${b[5]}, ${pos.length / 9} triângulos`);
}

for (const [nome, c] of Object.entries(CASAS)) {
  const [x0, x1, z0, z1] = c.corpo, base = c.chao ?? 0, ex = (c.blocos[0] - 0.74) / (x1 - x0), ez = (c.blocos[1] - 0.74) / (z1 - z0), mx = (x0 + x1) / 2, mz = (z0 + z1) / 2;
  /** Do modelo para metros; (cx, cz) é o centro da peça, para o ajuste. */
  const levar = (cx, cz) => (t) => { const r = t.map((p) => { const q = [...p]; c.ajuste?.(q, cx, cz); return [(q[0] - mx) * ex * (c.espelho ? -1 : 1), q[1] <= c.corte ? ((q[1] - base) * H) / (c.corte - base) : H + (q[1] - c.corte) * c.alto, (q[2] - mz) * ez]; }); return c.espelho ? r.reverse() : r; };
  const cima = [], tinta = [], fora = [], sempre = [];
  for (const p of await pecas(c.de)) {
    const b = caixa(p.tris), cx = (b[0] + b[1]) / 2, cz = (b[4] + b[5]) / 2, telhado = TELHA.test(p.material) && b[3] > c.corte - 0.03;
    // Árvore, poste e bandeira do lote não são da casa: a parte de cima ficaria no ar.
    const longe = Math.max(x0 - cx, cx - x1, z0 - cz, cz - z1), dela = c.fora?.(cx, cz, (b[2] + b[3]) / 2, p.material), leva = levar(cx, cz);
    if (c.sem?.(cx, cz, (b[2] + b[3]) / 2, p.material)) continue;
    if (c.inteira?.(p.material, b)) { for (const t of p.tris) cima.push([leva(t).map(([x, y, z]) => [x, y + 0.015, z]), p.cor]); continue; }
    if (!telhado && !dela && !c.guarda?.(cx, cz) && (longe > 0.1 || (longe > 0.03 && /^(verde|verde_escuro|flor|manga|banana|laranja)/.test(p.material)))) continue;
    if (c.sempre?.(cx, cz)) { if (b[3] > 0.025) for (const t of p.tris) for (const w of acima(t, c.piso?.(cx, cz) ?? base)) sempre.push([leva(w), p.cor]); if (!c.livre) ocupar(nome, p.tris.map(leva)); continue; }
    const [alvo, rgb] = p.material === c.parede ? [tinta, [1, 1, 1]] : [cima, p.cor];
    for (const t of telhado ? p.tris : p.tris.flatMap((t) => acima(t, c.corte))) alvo.push([leva(t), rgb]);
    if (telhado || !dela || b[3] < 0.025) continue;
    // Do que está em volta, só a parte de baixo; o resto já foi em "cima".
    for (const t of p.tris) for (const s of acima(t.map(([x, y, z]) => [x, -y, z]), -c.corte)) for (const w of acima(s.map(([x, y, z]) => [x, -y, z]), c.piso?.(cx, cz) ?? base)) fora.push([leva(w), p.cor]);
    if (b[3] > c.corte) { const k = caixa(p.tris.map(leva)); if (Math.max(k[1] - k[0], k[5] - k[4]) < 3 && k[2] < 1) for (const t of tampa(p.tris.flatMap((t) => acima(t, c.corte)).map(leva))) fora.push([t, p.cor]); }
    if (!c.livre) ocupar(nome, p.tris.map(leva));
  }
  for (const m of c.mais ?? []) for (const t of tijolo(...m.slice(1))) (m[0] === "cima" ? cima : fora).push([t, m[7]]);
  gravar(`${nome}_cima`, cima); gravar(`${nome}_cor`, tinta); gravar(`${nome}_fora`, fora); gravar(nome, sempre);
}
for (const [nome, [arquivo, e, ey]] of Object.entries(MARCOS)) {
  const lista = (await pecas(arquivo)).filter((p) => !(/^(grama|piso|areia|asfalto|concreto|terra)$/.test(p.material) && caixa(p.tris)[3] < 0.021)), b = caixa(lista.flatMap((p) => p.tris));
  const leva = (t) => t.map(([x, y, z]) => [(x - (b[0] + b[1]) / 2) * e, (y - b[2]) * ey, (z - (b[4] + b[5]) / 2) * e]);
  for (const p of lista) ocupar(nome, p.tris.map(leva));
  gravar(nome, lista.flatMap((p) => p.tris.map((t) => [leva(t), p.cor])));
}
await saida.transform(weld());
await io.write(fileURLToPath(new URL("../../arte/modelos/predios.glb", import.meta.url)), saida);
writeFileSync(new URL("../maps/predios.json", import.meta.url), JSON.stringify(Object.fromEntries(Object.entries(barra).map(([n, m]) => [n, [...m].map(([k, alto]) => [...k.split(",").map(Number), alto])]))));
