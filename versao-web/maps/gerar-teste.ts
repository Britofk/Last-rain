/**
 * Gera o primeiro rascunho do mapa de teste (64 × 64) no formato do Tiled.
 * Uso: npm run mapa            cria os arquivos que faltam
 *      npm run mapa -- --refazer  substitui o mapa (perde o que foi editado no Tiled)
 */
import { existsSync, writeFileSync } from "node:fs";
import { deflateSync } from "node:zlib";

const N = 64, PX = 32;
const aqui = (n: string) => new URL(n, import.meta.url);

type Def = [tipo: string, cor: [number, number, number], props?: Record<string, string | number | boolean>];
const DEFS: Def[] = [
  ["grama", [94, 110, 62]],
  ["terra", [122, 95, 66]],
  ["asfalto", [66, 68, 72]],
  ["piso", [158, 134, 104]],
  ["agua", [58, 92, 104], { bloqueia: true }],
  ["calcada", [168, 166, 158]],
  ["ladrilho", [206, 206, 200]],
  ["parede", [206, 190, 160], { bloqueia: true, bloqueia_visao: true, fina: true }],
  ["janela", [150, 196, 206], { bloqueia: true, fina: true, destrutivel: true, vida: 20, interacao: "abrir" }],
  ["porta", [120, 72, 44], { bloqueia: true, fina: true, destrutivel: true, vida: 100, interacao: "abrir" }],
  ["cerca", [236, 232, 220], { bloqueia: true, pulavel: true, fina: true }],
  ["arvore", [48, 78, 44], { bloqueia: true }],
  ["arbusto", [72, 98, 52]],
  ["moita", [38, 92, 40], { esconde: true }],
  ["pedra", [128, 128, 122], { bloqueia: true, pulavel: true }],
  ["caixa", [170, 130, 76], { bloqueia: true, pulavel: true, interacao: "vasculhar", tabela_de_saque: "galpao" }],
  ["resto", [90, 90, 90], { bloqueia: true }], // continuação de um móvel de mais de um bloco
  ["cama", [166, 84, 74], { bloqueia: true }],
  ["criado", [150, 110, 70], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "quarto" }],
  ["armario", [112, 78, 50], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "quarto" }],
  ["estante", [132, 92, 58], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "sala" }],
  ["sofa", [92, 112, 140], { bloqueia: true }],
  ["poltrona", [92, 112, 140], { bloqueia: true }],
  ["tv", [40, 44, 52], { bloqueia: true }],
  ["centro", [150, 108, 68], { bloqueia: true }],
  ["mesa", [150, 108, 68], { bloqueia: true }],
  ["geladeira", [222, 224, 220], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "cozinha" }],
  ["fogao", [200, 204, 204], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "cozinha" }],
  ["pia", [180, 190, 196], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "cozinha" }],
  ["balcao", [170, 140, 104], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "cozinha" }],
  ["banheira", [230, 236, 240], { bloqueia: true }],
  ["vaso", [240, 240, 240], { bloqueia: true }],
  ["lavatorio", [230, 236, 240], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "banheiro" }],
  ["lavadora", [214, 220, 224], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "lavanderia" }],
  ["secadora", [206, 212, 216], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "lavanderia" }],
  ["planta", [70, 120, 60], { bloqueia: true }],
  ["carro", [150, 60, 50], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "carro" }],
  ["lixeira", [90, 100, 104], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "lixo" }],
  ["hidrante", [190, 60, 44], { bloqueia: true }],
  ["poste", [70, 76, 80], { bloqueia: true }],
  ["banco", [140, 104, 66], { bloqueia: true }],
  ["barraca", [96, 120, 84], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "acampamento" }],
  ["fogueira", [180, 96, 48], { bloqueia: true }],
  ["barril", [150, 84, 60], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "galpao" }],
  ["caixote", [176, 132, 84], { bloqueia: true, pulavel: true, interacao: "vasculhar", tabela_de_saque: "galpao" }],
  ["bancada", [142, 100, 66], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "ferramentas" }],
  ["tora", [124, 88, 56], { bloqueia: true, pulavel: true }],
  ["lenha", [134, 96, 60], { bloqueia: true, interacao: "vasculhar", tabela_de_saque: "lenha" }],
  ["placa", [160, 120, 78], { bloqueia: true }],
  ["abajur", [230, 214, 170], { bloqueia: true }],
];
const T = Object.fromEntries(DEFS.map(([t], i) => [t, i + 1]));

/* ---------- desenho das peças para enxergar o mapa no Tiled ---------- */
function png(larg: number, alt: number, cor: (x: number, y: number) => number[]): Buffer {
  const cru = Buffer.alloc(alt * (larg * 3 + 1));
  for (let y = 0; y < alt; y++) for (let x = 0; x < larg; x++)
    cru.set(cor(x, y).map((v) => Math.max(0, Math.min(255, v))), y * (larg * 3 + 1) + 1 + x * 3);
  const crc = (b: Buffer) => {
    let c = ~0;
    for (const v of b) { c ^= v; for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (c & 1 ? 0xedb88320 : 0); }
    return ~c >>> 0;
  };
  const bloco = (tipo: string, d: Buffer) => {
    const corpo = Buffer.concat([Buffer.from(tipo), d]), r = Buffer.alloc(corpo.length + 8);
    r.writeUInt32BE(d.length, 0); corpo.copy(r, 4); r.writeUInt32BE(crc(corpo), corpo.length + 4);
    return r;
  };
  const cab = Buffer.alloc(13);
  cab.writeUInt32BE(larg, 0); cab.writeUInt32BE(alt, 4); cab.set([8, 2, 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), bloco("IHDR", cab), bloco("IDAT", deflateSync(cru)), bloco("IEND", Buffer.alloc(0))]);
}

/* ---------- mapa ---------- */
let semente = 19;
const sorte = () => ((semente = (semente * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
const camada = () => new Array<number>(N * N).fill(0);
const chao = camada().fill(T.grama), paredes = camada(), moveis = camada(), natureza = camada();
const por = (c: number[], x: number, z: number, tipo: string) => { c[z * N + x] = T[tipo]; };
const area = (c: number[], x: number, z: number, l: number, f: number, tipo: string) => {
  for (let j = z; j < z + f; j++) for (let i = x; i < x + l; i++) por(c, i, j, tipo);
};
interface Obj { name: string; type: string; x: number; y: number; w: number; h: number; props?: Record<string, string | number> }
const zonas: Obj[] = [];

area(chao, 0, 30, N, 5, "asfalto"); area(chao, 30, 0, 4, 30, "asfalto");               // rua principal e travessa
area(chao, 0, 28, 30, 2, "calcada"); area(chao, 34, 28, 30, 2, "calcada"); area(chao, 0, 35, N, 2, "calcada");
area(chao, 29, 0, 1, 28, "calcada"); area(chao, 34, 0, 1, 28, "calcada");
area(chao, 4, 48, 12, 9, "agua"); area(chao, 3, 47, 14, 1, "terra");                  // açude

/* Planta das casas: # parede, W janela, D porta de fora, d porta de dentro, _ vão aberto, . piso. Maiúsculas continuam o móvel ao lado. */
const MOVEIS: Record<string, string> = {
  b: "cama", n: "criado", a: "armario", e: "estante", s: "sofa", f: "poltrona", v: "tv", m: "centro", t: "mesa", g: "geladeira", q: "fogao", p: "pia", k: "balcao",
  u: "banheira", o: "vaso", l: "lavatorio", w: "lavadora", y: "secadora", i: "planta", x: "caixa", c: "carro",
  B: "resto", S: "resto", T: "resto", U: "resto", C: "resto",
};
interface Casa { nome: string; cor: string; porta: string; telha: string; x: number; z: number; planta: string[]; ladrilho?: [number, number, number, number][]; varanda?: [number, number, number, number]; chamine?: [number, number] }
function casa(c: Casa) {
  const l = c.planta[0].length, f = c.planta.length;
  area(chao, c.x, c.z, l, f, "piso");
  for (const [i, j, a, b] of c.ladrilho ?? []) area(chao, c.x + i, c.z + j, a, b, "ladrilho");
  c.planta.forEach((linha, j) => {
    if (linha.length !== l) throw new Error(`${c.nome}: linha ${j} com ${linha.length} blocos, esperado ${l}`);
    [...linha].forEach((k, i) => {
      if (k === "#") por(paredes, c.x + i, c.z + j, "parede"); else if (k === "W") por(paredes, c.x + i, c.z + j, "janela");
      else if (k === "D" || k === "d") por(paredes, c.x + i, c.z + j, "porta"); else if (MOVEIS[k]) por(moveis, c.x + i, c.z + j, MOVEIS[k]);
    });
  });
  zonas.push({ name: c.nome, type: "interior", x: c.x, y: c.z, w: l, h: f, props: { cor: c.cor, porta: c.porta, telha: c.telha, ...(c.chamine ? { chamine_x: c.chamine[0], chamine_z: c.chamine[1] } : {}) } });
  if (c.varanda) { const [i, j, a, b] = c.varanda; area(chao, c.x + i, c.z + j, a, b, "piso"); zonas.push({ name: `Varanda, ${c.nome}`, type: "varanda", x: c.x + i, y: c.z + j, w: a, h: b, props: { cor: c.cor, telha: c.telha } }); }
}
casa({ nome: "Casa branca", cor: "#e9e6dc", porta: "#8e3b32", telha: "#8b8f96", x: 13, z: 14, varanda: [3, 11, 8, 2], chamine: [1, 8], ladrilho: [[0, 0, 7, 5], [9, 6, 5, 4]], planta: [
  "#####W####W###",
  "#gpqk.#bB.a..#",
  "#.....#BB....#",
  "WtT...d......W",
  "#TT...#n...e.#",
  "###d######d###",
  "#.......#....#",
  "W.sS....d..uU#",
  "#.m.....#o.l.#",
  "#iv.....#....#",
  "####W#D###W###",
] });
casa({ nome: "Casa azul", cor: "#a9bccb", porta: "#e7e2d2", telha: "#6f7780", x: 38, z: 14, varanda: [5, 10, 6, 2], ladrilho: [[6, 0, 6, 5], [0, 6, 4, 3]], planta: [
  "###W####W###",
  "#bB.n#gpqk.#",
  "#BB..#.....#",
  "W....d..tT.W",
  "#a...#..TT.#",
  "###d##.....#",
  "#l..#......#",
  "#o..#.sS..e#",
  "#uU.#..v...#",
  "###W##D##W##",
] });
casa({ nome: "Casa verde", cor: "#a7b596", porta: "#3f5a63", telha: "#7d6d62", x: 40, z: 39, varanda: [4, -2, 6, 2], chamine: [11, 3], ladrilho: [[0, 7, 8, 2]], planta: [
  "###W##D##W###",
  "#v..i...#bB.#",
  "#.......#BB.#",
  "W.sS....d...W",
  "#...m...#.n.#",
  "#f......#a..#",
  "######d######",
  "#gpqk..d.wyx#",
  "#......#....#",
  "###W####D#W##",
] });
casa({ nome: "Garagem", cor: "#c9b18f", porta: "#6b5a49", telha: "#7a7f86", x: 19, z: 39, planta: [
  "##___##W####",
  "#.cC...xx.e#",
  "#.CC....x.e#",
  "#.CC......e#",
  "W.CC.......W",
  "#..........#",
  "#e.a.wy....#",
  "####W##D####",
] });
area(chao, 19, 40, 12, 6, "calcada"); area(chao, 20, 39, 5, 1, "calcada"); area(chao, 20, 37, 5, 2, "calcada");
area(chao, 27, 14, 2, 14, "calcada"); area(chao, 51, 14, 2, 14, "calcada");           // entradas de carro
area(chao, 19, 27, 1, 1, "calcada"); area(chao, 44, 26, 1, 2, "calcada"); area(chao, 26, 47, 1, 3, "terra");

/** Carro de 2 × 4 blocos. */
const carro = (x: number, z: number, deitado = false) => { area(moveis, x, z, deitado ? 4 : 2, deitado ? 2 : 4, "resto"); por(moveis, x, z, "carro"); };
carro(27, 17); carro(51, 19); carro(8, 31, true); carro(55, 33, true); carro(31, 9);

const cercaH = (z: number, x0: number, x1: number, vaos: number[] = []) => { for (let x = x0; x <= x1; x++) if (!vaos.includes(x)) por(paredes, x, z, "cerca"); };
const cercaV = (x: number, z0: number, z1: number, vaos: number[] = []) => { for (let z = z0; z <= z1; z++) if (!vaos.includes(z)) por(paredes, x, z, "cerca"); };
cercaH(27, 10, 26, [19]); cercaV(10, 6, 27); cercaH(6, 10, 28); cercaV(28, 6, 12, [9]);
cercaH(27, 36, 50, [44]); cercaV(36, 7, 27); cercaH(7, 36, 54); cercaV(54, 7, 27, [16]);
cercaH(55, 38, 55, [47]); cercaV(38, 41, 55); cercaV(55, 41, 55);
cercaH(50, 19, 29, [26]); cercaV(29, 50, 56); cercaV(19, 50, 56); cercaH(56, 19, 29);
area(chao, 20, 51, 9, 5, "terra");                                                    // horta
for (let j = 52; j < 55; j += 2) for (let i = 21; i < 28; i++) por(natureza, i, j, "arbusto");
for (const [x, z, t] of [[12, 29, "poste"], [26, 29, "poste"], [42, 29, "poste"], [58, 29, "poste"], [17, 35, "poste"], [36, 35, "poste"], [57, 35, "poste"], [35, 26, "hidrante"], [9, 35, "hidrante"], [50, 28, "lixeira"], [25, 28, "lixeira"], [38, 36, "lixeira"], [30, 36, "banco"],
  [15, 10, "caixa"], [16, 10, "caixa"], [53, 12, "caixa"], [31, 46, "caixa"]] as const) por(moveis, x, z, t);

/* Acampamento abandonado na mata do oeste. */
area(chao, 3, 15, 6, 7, "terra"); area(chao, 2, 17, 1, 3, "terra"); area(chao, 9, 18, 1, 3, "terra");
area(moveis, 3, 15, 3, 3, "resto"); por(moveis, 3, 15, "barraca");
for (const [x, z, t] of [[6, 19, "fogueira"], [6, 21, "tora"], [8, 19, "tora"], [7, 15, "caixote"], [8, 15, "barril"], [3, 19, "lenha"], [11, 26, "placa"],
  [28, 45, "bancada"], [29, 45, "barril"], [52, 11, "barril"], [32, 46, "caixote"], [32, 47, "barril"], [18, 48, "lenha"], [53, 40, "lenha"], [20, 23, "abajur"], [48, 22, "abajur"], [47, 40, "abajur"]] as const) por(moveis, x, z, t);

const longe = (x: number, z: number, d = 2) => zonas.filter((o) => o.type !== "ocos").every((o) => x < o.x - d || x > o.x + o.w + d - 1 || z < o.y - d || z > o.y + o.h + d - 1);
const vago = (x: number, z: number) => { const i = z * N + x; return x >= 0 && z >= 0 && x < N && z < N && chao[i] === T.grama && !paredes[i] && !moveis[i] && !natureza[i] && longe(x, z, 0); };
/** Moitas altas, sempre em grupo: dá para entrar e se esconder. */
const moita = (x: number, z: number, l: number, f: number) => { for (let j = z; j < z + f; j++) for (let i = x; i < x + l; i++) if (vago(i, j)) por(natureza, i, j, "moita"); };
for (const [x, z, l, f] of [[11, 17, 2, 3], [22, 25, 3, 2], [22, 8, 3, 2], [12, 7, 2, 2], [37, 18, 1, 4], [49, 24, 2, 3], [40, 9, 3, 2], [52, 9, 2, 2], [34, 38, 3, 2], [39, 50, 2, 3], [50, 50, 3, 2], [32, 43, 2, 3], [14, 38, 3, 2], [6, 38, 2, 3], [16, 44, 2, 3], [58, 40, 3, 2], [4, 24, 3, 2], [57, 23, 2, 3], [24, 1, 3, 3], [44, 2, 3, 3], [6, 10, 2, 3], [34, 58, 3, 3]]) moita(x, z, l, f);

for (let z = 0; z < N; z++) for (let x = 0; x < N; x++) {
  if (!vago(x, z) || !longe(x, z, 3)) continue;
  const borda = Math.min(x, z, N - 1 - x, N - 1 - z), r = sorte(), quintal = (x > 10 && x < 29 && z > 6 && z < 27) || (x > 36 && x < 54 && z > 7 && z < 27) || (x > 38 && x < 55 && z > 41 && z < 55);
  const perto = [-1, 0, 1].some((j) => [-1, 0, 1].some((i) => natureza[(z + j) * N + x + i] === T.arvore));
  const mata = perto ? 0 : quintal ? 0.05 : borda < 4 ? 0.34 : borda < 9 ? 0.16 : 0.05;
  if (r < mata) por(natureza, x, z, "arvore");
  else if (r < mata + 0.03) por(natureza, x, z, "arbusto");
  else if (r < mata + 0.038) por(natureza, x, z, "pedra");
}
for (const [name, x, y, w, h, quantidade] of [
  ["Mata do norte", 1, 1, 27, 4, 6], ["Fim da travessa", 35, 1, 26, 5, 6], ["Beira do açude", 2, 40, 14, 18, 5],
  ["Casa verde", 41, 40, 11, 8, 4], ["Garagem", 23, 41, 7, 5, 1], ["Fundos", 20, 57, 40, 6, 5], ["Rua leste", 56, 28, 7, 9, 3],
] as const) zonas.push({ name, type: "ocos", x, y, w, h, props: { quantidade } });
/** Enfeites não barram ninguém: modelo, centro em metros, giro em graus e altura do chão. */
for (const [modelo, x, z, giro, altura] of [
  ["tapete", 17.2, 22.4, 0, 0.01], ["tapete_listras", 21.6, 17.9, 90, 0.01], ["tapete_oval", 45.6, 21.4, 0, 0.01], ["tapete_listras", 41.1, 17.4, 0, 0.01], ["tapete", 43.8, 43.2, 90, 0.01], ["tapete_oval", 50.4, 42.4, 0, 0.01],
  ["quadro", 13.62, 23.4, 90, 1.25], ["quadro_b", 40, 14.62, 0, 1.25], ["quadro_c", 44.9, 39.62, 0, 1.3], ["saco", 4.4, 20.9, 70, 0],
] as const) zonas.push({ name: modelo, type: "enfeite", x: x - 0.5, y: z - 0.5, w: 1, h: 1, props: { modelo, giro, altura } });
zonas.push({ name: "Início", type: "inicio", x: 31, y: 31, w: 3, h: 3 });

const tipoProp = (v: unknown) => (typeof v === "boolean" ? "bool" : typeof v === "number" ? (Number.isInteger(v) ? "int" : "float") : "string");
const conjunto = {
  type: "tileset", version: "1.10", tiledversion: "1.12.2", name: "pecas", image: "pecas.png",
  imagewidth: DEFS.length * PX, imageheight: PX, tilewidth: PX, tileheight: PX, columns: DEFS.length, tilecount: DEFS.length, margin: 0, spacing: 0,
  tiles: DEFS.map(([type, , p = {}], id) => ({ id, type, properties: Object.entries(p).sort().map(([name, value]) => ({ name, type: tipoProp(value), value })) })),
};
const camadaT = (id: number, name: string, data: number[]) => ({ id, name, type: "tilelayer", width: N, height: N, x: 0, y: 0, opacity: 1, visible: true, data });
const mapa = {
  type: "map", version: "1.10", tiledversion: "1.12.2", orientation: "orthogonal", renderorder: "right-down", infinite: false, compressionlevel: -1,
  width: N, height: N, tilewidth: PX, tileheight: PX, nextlayerid: 6, nextobjectid: zonas.length + 1,
  tilesets: [{ firstgid: 1, source: "pecas.tsj" }],
  layers: [
    camadaT(1, "chao", chao), camadaT(2, "paredes", paredes), camadaT(3, "moveis", moveis), camadaT(4, "natureza", natureza),
    { id: 5, name: "zonas", type: "objectgroup", draworder: "topdown", x: 0, y: 0, opacity: 1, visible: true,
      objects: zonas.map((o, i) => ({ id: i + 1, name: o.name, type: o.type, x: o.x * PX, y: o.y * PX, width: o.w * PX, height: o.h * PX, rotation: 0, visible: true,
        properties: Object.entries(o.props ?? {}).map(([name, value]) => ({ name, type: tipoProp(value), value })) })) },
  ],
};

const refazer = process.argv.includes("--refazer");
function gravar(nome: string, dados: string | Buffer) {
  if (existsSync(aqui(nome)) && !refazer) return console.log(`${nome}: já existe, mantido (use --refazer para substituir)`);
  writeFileSync(aqui(nome), dados); console.log(`${nome}: criado`);
}
gravar("pecas.png", png(DEFS.length * PX, PX, (x, y) => {
  const cor = DEFS[Math.floor(x / PX)][1], b = x % PX === 0 || y === 0 || x % PX === PX - 1 || y === PX - 1;
  return cor.map((v) => (b ? v - 24 : v));
}));
gravar("pecas.tsj", JSON.stringify(conjunto, null, 1));
gravar("teste.tmj", JSON.stringify(mapa));
