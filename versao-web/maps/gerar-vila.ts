/**
 * Gera a Vila do Calado (192 × 192, com dois andares) no formato do Tiled, em mapas/vila.tmj.
 * Uso: npm run vila            cria os arquivos que faltam
 *      npm run vila -- --refazer  substitui o mapa (perde o que foi editado no Tiled)
 *
 * As casas são as do interior do Brasil: o telhado, a varanda e o andar de cima vêm de arte/modelos/predios.glb (ver assets/predios.mjs);
 * aqui entram o térreo, os cômodos e os móveis. Toda planta é desenhada com a frente para baixo (sul) e girada para a rua do lote.
 *
 * O andar de cima fica na mesma grade, 192 blocos mais abaixo: o bloco (x, z) dele é (x, z + 192). Só há piso dentro das casas que têm andar.
 * Uma escada são quatro blocos em linha reta, repetidos nos dois andares; em cima, eles são o vão.
 */
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { conjunto, DEFS, imagem, mapaTiled, type Def, type Obj } from "./comum";

const N = 192;
const VASCULHA = (tabela: string) => ({ bloqueia: true, interacao: "vasculhar", tabela_de_saque: tabela });
/** As peças do mapa de teste mais as da Vila. */
const PECAS: Def[] = [
  ...DEFS.map(([t, cor, p]): Def => (t === "barraca" ? [t, cor, VASCULHA("barraca")] : [t, cor, p])), // armas só com sorte
  ["muro", [226, 216, 196], { bloqueia: true, pulavel: true, fina: true }],
  ["estorvo", [120, 110, 100], { bloqueia: true }], // parte de um prédio: toldo, balcão, tanque
  ["mureta", [170, 150, 126], { bloqueia: true, pulavel: true }], // idem, mas baixa
  ["predio", [150, 120, 100], { bloqueia: true, bloqueia_visao: true }],
  ["prateleira", [186, 170, 140], VASCULHA("mercado")],
  ["gondola", [170, 156, 130], { bloqueia: true }],
  ["geladeira_loja", [190, 210, 220], VASCULHA("bebidas")],
  ["balcao_loja", [176, 130, 84], VASCULHA("caixa")],
  ["carteira", [196, 140, 84], VASCULHA("escola")],
  ["mesinha", [196, 140, 84], { bloqueia: true }],
  ["lousa", [50, 90, 70], { bloqueia: true }],
  ["banco_igreja", [110, 70, 44], { bloqueia: true, pulavel: true }],
  ["altar", [230, 220, 200], VASCULHA("igreja")],
  ["remedio", [214, 230, 224], VASCULHA("farmacia")],
  ["maca", [220, 226, 230], { bloqueia: true }],
  ["ipe", [220, 180, 60], { bloqueia: true }],
  ["arvore_praca", [70, 120, 60], { bloqueia: true }],
  ["jardineira", [190, 110, 110], { bloqueia: true, pulavel: true }],
  ["guarda_sol", [230, 190, 90], { bloqueia: true }],
  // Para onde cada escada sobe: leste, oeste, sul e norte. Não bloqueia: é o mapa que barra os lados (ver Mapa.cabe).
  ["escada_l", [150, 104, 62]], ["escada_o", [150, 104, 62]], ["escada_s", [150, 104, 62]], ["escada_n", [150, 104, 62]],
  ["escrivaninha", [186, 150, 104], VASCULHA("escritorio")],
  ["arquivo", [139, 151, 155], VASCULHA("escritorio")],
  ["aparador", [186, 150, 104], { bloqueia: true }],
  ["bandeira", [47, 138, 78], { bloqueia: true }],
];
const T = Object.fromEntries(PECAS.map(([t], i) => [t, i + 1]));
const OCUPA = JSON.parse(readFileSync(new URL("predios.json", import.meta.url), "utf8")) as Record<string, [number, number, number][]>;

let semente = 47;
const sorte = () => ((semente = (semente * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
const camada = () => new Array<number>(2 * N * N).fill(0);
const chao = camada().fill(T.grama, 0, N * N), paredes = camada(), moveis = camada(), natureza = camada();
/** Onde não nasce mato. */
const limpo = new Uint8Array(N * N);
const por = (c: number[], x: number, z: number, tipo: string) => { if (x >= 0 && z >= 0 && x < N && z < 2 * N) c[z * N + x] = T[tipo]; };
const area = (c: number[], x: number, z: number, l: number, f: number, tipo: string) => { for (let j = z; j < z + f; j++) for (let i = x; i < x + l; i++) por(c, i, j, tipo); };
const limpar = (x: number, z: number, l: number, f: number) => { for (let j = Math.max(0, z); j < Math.min(N, z + f); j++) for (let i = Math.max(0, x); i < Math.min(N, x + l); i++) limpo[j * N + i] = 1; };
const zonas: Obj[] = [];
const enfeite = (modelo: string, x: number, z: number, giro = 0, altura = 0.01) => zonas.push({ name: modelo, type: "enfeite", x: x - 0.5, y: z - 0.5, w: 1, h: 1, props: { modelo, giro, altura } });

/* ---------- ruas ---------- */
const RUAS = [[0, 100, 192, 5], [92, 0, 5, 192], [40, 52, 111, 5], [40, 148, 111, 5], [40, 52, 5, 101], [146, 52, 5, 101]] as const;
for (const [x, z, l, f] of RUAS) l > f ? area(chao, x, z - 2, l, f + 4, "calcada") : area(chao, x - 2, z, l + 4, f, "calcada");
for (const [x, z] of [[40, 52], [146, 52], [40, 148], [146, 148]]) area(chao, x - 2, z - 2, 9, 9, "calcada");
for (const [x, z, l, f] of RUAS) area(chao, x, z, l, f, "asfalto");

/* ---------- lotes e plantas ---------- */
type Lado = "S" | "N" | "L" | "O";
const GIRO: Record<Lado, number> = { S: 0, N: 180, L: 90, O: -90 };
/** Um lote visto com a frente para o sul: u corre pela rua e v vai dos fundos até ela. */
class Lote {
  constructor(readonly x: number, readonly z: number, readonly lado: Lado, readonly l: number, readonly f: number) {}
  /** O mesmo lote, no andar de cima. */
  acima() { return new Lote(this.x, this.z + N, this.lado, this.l, this.f); }
  /** Retângulo do lote -> retângulo do mapa. */
  leva(u: number, v: number, w = 1, h = 1): [number, number, number, number] {
    switch (this.lado) {
      case "S": return [this.x + u, this.z + v, w, h];
      case "N": return [this.x + this.l - u - w, this.z + this.f - v - h, w, h];
      case "L": return [this.x + v, this.z + this.l - u - w, h, w];
      default: return [this.x + this.f - v - h, this.z + u, h, w];
    }
  }
  area(c: number[], u: number, v: number, w: number, h: number, tipo: string) { area(c, ...this.leva(u, v, w, h), tipo); }
  por(c: number[], u: number, v: number, tipo: string) { const [x, z] = this.leva(u, v); por(c, x, z, tipo); }
  /** Móvel de w × h blocos: a peça fica no canto de menor x e z; o resto continua dela. */
  movel(u: number, v: number, tipo: string, w = 1, h = 1) { const r = this.leva(u, v, w, h); area(moveis, ...r, "resto"); por(moveis, r[0], r[1], tipo); }
  /** Tipo da escada que, no desenho, sobe para o lado de "k". */
  escada(k: string) {
    const [x0, z0] = this.leva(5, 5), [x1, z1] = this.leva(5 + SOBE[k][0], 5 + SOBE[k][1]);
    return x1 > x0 ? "escada_l" : x1 < x0 ? "escada_o" : z1 > z0 ? "escada_s" : "escada_n";
  }
  livre(u: number, v: number) { const [x, z] = this.leva(u, v), i = z * N + x; return !paredes[i] && !moveis[i] && !natureza[i]; }
}

/**
 * # parede, W janela, D porta de fora, d porta de dentro, _ vão aberto, . piso, espaço: fora, X estorvo.
 * Escada: ^ sobe para os fundos, Y para a frente, > para a direita, < para a esquerda. Ela aparece igual nas linhas dos dois andares.
 * Maiúsculas continuam o móvel ao lado.
 */
const SOBE: Record<string, [number, number]> = { "^": [0, -1], Y: [0, 1], ">": [1, 0], "<": [-1, 0] };
const MOVEIS: Record<string, [string, number, number]> = {
  b: ["cama", 2, 2], n: ["criado", 1, 1], a: ["armario", 1, 1], e: ["estante", 1, 1], s: ["sofa", 2, 1], f: ["poltrona", 1, 1], v: ["tv", 1, 1], m: ["centro", 1, 1], t: ["mesa", 2, 2],
  g: ["geladeira", 1, 1], q: ["fogao", 1, 1], p: ["pia", 1, 1], k: ["balcao", 1, 1], u: ["banheira", 2, 1], o: ["vaso", 1, 1], l: ["lavatorio", 1, 1], w: ["lavadora", 1, 1], i: ["planta", 1, 1], x: ["caixa", 1, 1],
  "1": ["prateleira", 1, 1], "!": ["gondola", 1, 1], "2": ["geladeira_loja", 1, 1], "3": ["balcao_loja", 1, 1], "4": ["carteira", 1, 1], "$": ["mesinha", 1, 1], "5": ["lousa", 3, 1],
  j: ["banco_igreja", 3, 1], h: ["altar", 3, 1], "8": ["remedio", 1, 1], "9": ["maca", 1, 2],
  r: ["escrivaninha", 2, 1], c: ["arquivo", 1, 1], A: ["aparador", 2, 1], y: ["bandeira", 1, 1], z: ["banco", 1, 1],
};
interface Planta {
  /** Nome em predios.glb. */
  modelo: string; linhas: string[];
  /** Corpo do modelo dentro da planta: [u, v, largura, fundo]. Sem isso, a planta toda. */
  corpo?: [number, number, number, number];
  /** Partes com parede própria, quando não é um retângulo só. */
  partes?: [number, number, number, number][];
  /** Área de ladrilho: cozinha, banheiro, loja. */
  ladrilho?: [number, number, number, number][];
  /** Acabamento por fora: reboco, tabuado ou tijolo. */
  fora?: string;
  /** Andar de cima, do mesmo tamanho; o ladrilho dele. "aberto": é uma laje ao ar livre, sem parede nem telhado. */
  cima?: string[]; ladrilhoCima?: [number, number, number, number][]; aberto?: boolean;
}
const PLANTAS: Record<string, Planta> = {
  terrea: { modelo: "terrea", ladrilho: [[6, 0, 6, 5], [0, 6, 5, 3]], linhas: [
    "###W####W###",
    "#bBn.#gpqk.#",
    "#BB..#.....#",
    "W....d...tTW",
    "#a...#...TT#",
    "###d####_###",
    "#l..d.....v#",
    "#o..#e...sS#",
    "##W###D##W##"] },
  popular: { modelo: "popular", ladrilho: [[0, 0, 6, 4], [8, 5, 4, 3]], linhas: [
    "####W###W###",
    "#gpqtT#bB.a#",
    "#...TT#BB..#",
    "W.....d...nW",
    "##_######d##",
    "#v.....e#.l#",
    "#sS.....#.o#",
    "##W##D###W##"] },
  alpendre: { modelo: "alpendre", ladrilho: [[4, 0, 8, 4], [8, 5, 4, 2]], linhas: [
    "##W####W####",
    "#bBn#gpqktT#",
    "#BB.#....TT#",
    "W...d......W",
    "#####_###d##",
    "#fm....e#.o#",
    "##W##D###W##"] },
  quintal: { modelo: "quintal", ladrilho: [[0, 0, 4, 5], [6, 5, 3, 4]], linhas: [
    "##W##W###",
    "#gpq#bBn#",
    "#...#BB.#",
    "W...#...#",
    "#k..d...W",
    "##_###d##",
    "#v...#.o#",
    "#sS..#.l#",
    "##W#D##W#"] },
  sobrado: { modelo: "sobrado", ladrilho: [[0, 0, 8, 5]], linhas: [
    "##W##W##",
    "#gpqk..#",
    "#.....^#",
    "W..$..^#",
    "##_##.^#",
    "#v..e.^#",
    "#sS....#",
    "#W#D##W#"], ladrilhoCima: [[0, 0, 5, 3]], cima: [
    "########",
    "#ol.d..#",
    "#####.^#",
    "W.a.d.^W",
    "#...#.^#",
    "#bB.##^#",
    "#BB.n# #",
    "###WW###"] },
  dois_andares: { modelo: "dois_andares", ladrilho: [[0, 0, 8, 6], [0, 5, 4, 4]], linhas: [
    "########",
    "#.>>>>i#",
    "#.....g#",
    "W.tT..qW",
    "#.TT..p#",
    "#d###_##",
    "#..#v.f#",
    "#lo#e..#",
    "##W##D##"], cima: [
    "########",
    "#i>>>>.#",
    "#......#",
    "##d##d##",
    "#...#.a#",
    "#a..#..W",
    "#bB.#bB#",
    "#BBn#BB#",
    "#WW##W##"] },
  laje: { modelo: "laje", corpo: [0, 0, 10, 9], partes: [[0, 0, 10, 9]], ladrilho: [[4, 0, 6, 5], [0, 5, 4, 4]], linhas: [
    "##W###W### ",
    "#bBn#gpqk# ",
    "#BB.#....#^",
    "W...d..tT#^",
    "#a..#..TT#^",
    "##d###_###^",
    "#o.l#v..e# ",
    "#...#..sS# ",
    "##W###D#W# "], aberto: true, cima: [
    ".......... ",
    ".wlx...XX..",
    ".......XX.^",
    ".......XX.^",
    "..........^",
    "..........^",
    ".......... ",
    ".......... ",
    "X....X...X "] },
  madeira: { modelo: "madeira", fora: "tabuado", ladrilho: [[0, 5, 4, 4]], linhas: [
    "##W###W##",
    "#bBn#gpq#",
    "#BB.#...#",
    "W...d...W",
    "#a..#k..#",
    "##d###_##",
    "#o.#v...D",
    "#l.#sS..#",
    "##W##W###"] },
  taipa: { modelo: "taipa", linhas: [
    "###W###W##",
    "#bB.a#qpk#",
    "#BB..#...#",
    "W....d...W",
    "#n...#.tT#",
    "##_###.TT#",
    "#e......f#",
    "##W##D####"] },
  colonial: { modelo: "colonial", ladrilho: [[5, 0, 7, 5]], linhas: [
    "##W###W##W##",
    "#..e.#lo#gp#",
    "#^...#..#..#",
    "#^tT.d..#.qW",
    "#^TT.#..#..#",
    "#^...####_##",
    "#....e....v#",
    "W....m.....W",
    "#ff.....sS.#",
    "#W#W#D##W###"], ladrilhoCima: [[8, 0, 4, 5]], cima: [
    "###W###W####",
    "#...#bBn#ol#",
    "#^..#BB.#..W",
    "#^..#a..#..#",
    "W^..##d##d##",
    "#^.........W",
    "###d#__###d#",
    "#bB.#..#bB.#",
    "#BBn#ef#BBn#",
    "#W#W##W##W##"] },
  // Duas moradias iguais, uma o espelho da outra, com a escada encostada na parede do meio.
  geminados: { modelo: "geminados", ladrilho: [[0, 0, 13, 6]], linhas: [
    "##W#######W##",
    "#gpq.k#k.qpg#",
    "#....^#^....#",
    "WtT..^#^..tTW",
    "#TT..^#^..TT#",
    "####.^#^.####",
    "#v....#....v#",
    "#sS...#...sS#",
    "#W#D#####D#W#"], ladrilhoCima: [[0, 0, 4, 4], [9, 0, 4, 4]], cima: [
    "#############",
    "#lo#..#..#ol#",
    "#..d.^#^.d..#",
    "####.^#^.####",
    "W..d.^#^.d..W",
    "#.a##^#^##n.#",
    "#.bB# # #bB.#",
    "#nBB# # #BBa#",
    "##WW#####WW##"] },
  comercio: { modelo: "comercio", ladrilho: [[4, 0, 8, 4], [0, 4, 12, 6]], linhas: [
    "#######W##W#",
    "#.>>>>gpq#o#",
    "#........#l#",
    "W.e......d.#",
    "#####_######",
    "#1.!...1..2#",
    "#!.1...!..2#",
    "#1.!......2#",
    "#......33..#",
    "#___##D##W##"], ladrilhoCima: [[7, 0, 5, 4]], cima: [
    "############",
    "#i>>>>.#ol.#",
    "#......d...W",
    "##d##__#####",
    "#a..#.e#a..#",
    "#...#..d...#",
    "#...#v.#...W",
    "#bB.#..#.bB#",
    "#BBn#sS#nBB#",
    "#WW###W##WW#"] },
  igreja: { modelo: "igreja", corpo: [0, 0, 13, 13], partes: [[0, 0, 13, 13], [12, 0, 4, 5], [4, 12, 5, 5]], linhas: [
    "#####W#W######W#",
    "#....hHH....#.a#",
    "#...........#.x#",
    "W...........d..W",
    "#...........####",
    "#.jJJ...jJJ.#   ",
    "W...........W   ",
    "#.jJJ...jJJ.#   ",
    "#...........#   ",
    "W.jJJ...jJJ.W   ",
    "#...........#   ",
    "#.jJJ...jJJ.#   ",
    "##W##___##W##   ",
    "    #...#       ",
    "    W...W       ",
    "    #...#       ",
    "    ##D##       "] },
  prefeitura: { modelo: "prefeitura", ladrilho: [[0, 0, 6, 5], [12, 0, 6, 5]], linhas: [
    "##################",
    "#gpqk#i....i#lolo#",
    "#....d......d....#",
    "#$..$#..^^..#....W",
    "######..^^..######",
    "#rRc.#..^^..#crR.W",
    "#....d..^^..d....#",
    "#rR..#......#.rR.W",
    "#....#......#....#",
    "#e.e.#iz..zi#.e.e#",
    "##W#W###DD###W#W##"], cima: [
    "##################",
    "#e..e#i....i#cccc#",
    "#....#......d....#",
    "#.tT.#..^^..#c..cW",
    "#.TT.#..^^..######",
    "#....d..^^..d...cW",
    "#.tT.#..^^..#....#",
    "#.TT.#......#.rR.W",
    "#....#......#....#",
    "#yAR.#iz..zi#y..e#",
    "##W#W###WW###W#W##"] },
  loja_posto: { modelo: "posto_combustivel", ladrilho: [[0, 0, 10, 7]], linhas: [
    "##########",
    "#222222#o#",
    "#......#l#",
    "W.1!1..d.#",
    "#......###",
    "#1!....3i#",
    "#WW#D#WWW#"] },
  farmacia: { modelo: "farmacia", ladrilho: [[0, 0, 18, 9]], linhas: [
    "###W###W###W###W##",
    "#9.9.#88888#gpk..#",
    "#9.9.#.....#....o#",
    "W....d.....d....lW",
    "#a..n#.....#..x.x#",
    "######.....#######",
    "#8.8..33......8..#",
    "W8..............8W",
    "###W###W####DD####"] },
};

/* Os dois prédios grandes são montados por partes. */
function grade(l: number, f: number) {
  const g = Array.from({ length: f }, () => new Array<string>(l).fill(" "));
  const p = (u: number, v: number, s: string) => [...s].forEach((c, i) => { g[v][u + i] = c; });
  return { p, sala: (u: number, v: number, w: number, h: number) => { for (let j = v; j < v + h; j++) for (let i = u; i < u + w; i++) g[j][i] = j === v || i === u || j === v + h - 1 || i === u + w - 1 ? "#" : ".";  },
    linhas: () => g.map((r) => r.join("")) };
}
function escola(): Planta {
  const { p, sala, linhas } = grade(40, 22);
  sala(0, 0, 10, 8); sala(9, 0, 10, 8); sala(18, 0, 10, 8);
  sala(27, 0, 13, 8); sala(27, 7, 13, 8); sala(27, 14, 13, 8);
  for (const u of [0, 9]) {
    p(u + 2, 0, "W"); p(u + 7, 0, "W"); p(u + 3, 1, "5%%"); p(u + 4, 7, "D"); p(u + 7, 7, "W");
    for (const v of [3, 5]) p(u + 2, v, v === 3 ? "4.$.$" : "$.$.4");
    p(u + 8, 6, "e");
  }
  p(20, 0, "W"); p(24, 0, "W"); p(19, 1, "gpqk2"); p(20, 4, "tT.tT"); p(20, 5, "TT.TT"); p(22, 7, "D"); p(25, 7, "W");
  p(27, 4, "d"); p(30, 0, "W"); p(35, 0, "W"); p(39, 3, "W"); p(28, 1, "e"); p(32, 1, "eee"); p(37, 1, "ee"); p(31, 4, "ee.ee"); p(33, 5, "tT"); p(33, 6, "TT"); p(37, 7, "d");
  p(27, 11, "D"); p(39, 10, "W"); p(32, 8, "5%%"); p(30, 10, "$.4.$.$"); p(30, 12, "4.$.$.$"); p(37, 13, "a"); p(30, 14, "d");
  p(39, 17, "W"); p(33, 21, "D"); p(30, 21, "W"); p(36, 21, "W"); p(28, 19, "a"); p(28, 20, "e"); p(37, 15, "ll"); p(38, 18, "o"); p(38, 20, "o"); p(32, 17, "3.."); p(35, 17, "n"); p(27, 18, "W");
  return { modelo: "escola", linhas: linhas(), partes: [[0, 0, 28, 8], [27, 0, 13, 22]], ladrilho: [[0, 0, 28, 8], [27, 0, 13, 22]] };
}
function mercado(): Planta {
  const { p, sala, linhas } = grade(34, 22);
  sala(0, 0, 34, 22); sala(0, 0, 34, 6);
  for (const u of [5, 12, 21, 28]) p(u, 0, "W");
  for (const u of [3, 7, 11, 22, 26, 30]) p(u, 21, "W");
  for (const v of [9, 13, 17]) { p(0, v, "W"); p(33, v, "W"); }
  p(16, 21, "DD"); p(16, 5, "d"); p(28, 5, "d");
  p(1, 1, "xx.x"); p(1, 3, "x"); p(8, 1, "xx"); p(14, 1, "ee"); p(20, 1, "x.xx"); p(31, 1, "a"); p(31, 3, "xx");
  for (let u = 2; u < 14; u += 2) p(u, 6, "2");
  p(20, 6, "k.k.p");
  for (const v of [9, 12, 15]) for (const u of [4, 20]) p(u, v, v === 12 ? "!1!!1!!1!!" : "1!!1!!1!!1");
  for (const u of [9, 12, 20, 23]) p(u, 18, "3");
  return { modelo: "mercado", linhas: linhas(), ladrilho: [[0, 0, 34, 22]] };
}
PLANTAS.escola = escola(); PLANTAS.mercado = mercado();

/** O que o modelo barra em volta das paredes: varanda, escada, balcão. */
function barrar(modelo: string, lado: Lado, cx: number, cz: number, tudo = false) {
  const n = new Map<number, [number, number]>();
  for (const [a, b, alto] of OCUPA[modelo] ?? []) {
    const p = (a + 0.5) / 2, q = (b + 0.5) / 2, [x, z] = lado === "S" ? [p, q] : lado === "N" ? [-p, -q] : lado === "L" ? [q, -p] : [-q, p];
    if (cx + x < 0 || cx + x >= N) continue; // passaria para a outra ponta da linha
    const i = Math.floor(cz + z) * N + Math.floor(cx + x), v = n.get(i) ?? [0, 0];
    n.set(i, [v[0] + 1, v[1] + alto]);
  }
  for (const [i, [quantos, altos]] of n) if (quantos > 1 && !paredes[i] && !moveis[i]) moveis[i] = T[tudo ? "predio" : altos * 2 >= quantos ? "estorvo" : "mureta"];
}
interface Cores { cor: string; porta: string; barra?: string }
/** Constrói a planta com o canto dos fundos em (u, v) do lote. */
function construir(nome: string, planta: Planta, lote: Lote, u0: number, v0: number, c: Cores) {
  const { linhas } = planta, l = linhas[0].length, f = linhas.length;
  const partes = planta.partes ?? [[0, 0, l, f] as [number, number, number, number]];
  for (const [u, v, w, h] of partes) lote.area(chao, u0 + u, v0 + v, w, h, "piso");
  for (const [u, v, w, h] of planta.ladrilho ?? []) lote.area(chao, u0 + u, v0 + v, w, h, "ladrilho");
  erguer(nome, linhas, lote, u0, v0);
  const props = { grupo: nome, cor: c.cor, porta: c.porta, barra: c.barra ?? c.cor, fora: planta.fora ?? "reboco" };
  for (const [u, v, w, h] of partes) { const r = lote.leva(u0 + u, v0 + v, w, h); zonas.push({ name: nome, type: "interior", x: r[0], y: r[1], w: r[2], h: r[3], props }); }
  if (planta.cima) subir(nome, planta, lote.acima(), u0, v0, props);
  const [u, v, w, h] = planta.corpo ?? [0, 0, l, f], r = lote.leva(u0 + u, v0 + v, w, h);
  zonas.push({ name: nome, type: "predio", x: r[0], y: r[1], w: r[2], h: r[3], props: { modelo: planta.modelo, giro: GIRO[lote.lado], grupo: nome, cor: c.cor } });
  barrar(planta.modelo, lote.lado, r[0] + r[2] / 2, r[1] + r[3] / 2);
  limpar(...lote.leva(u0 - 1, v0 - 1, (planta.modelo === "geminados" ? 12 : l) + 2, f + 2)); // os geminados cresceram um bloco; o mato ao lado continua como era
}
/** Paredes e móveis de um andar, a partir do desenho. */
function erguer(nome: string, linhas: string[], lote: Lote, u0: number, v0: number) {
  const l = linhas[0].length;
  linhas.forEach((linha, v) => {
    if (linha.length !== l) throw new Error(`${nome}: linha ${v} com ${linha.length} blocos, esperado ${l}: ${linha}`);
    [...linha].forEach((k, u) => {
      if (k === "#") lote.por(paredes, u0 + u, v0 + v, "parede"); else if (k === "W") lote.por(paredes, u0 + u, v0 + v, "janela");
      else if (k === "D" || k === "d") lote.por(paredes, u0 + u, v0 + v, "porta"); else if (k === "X") lote.por(moveis, u0 + u, v0 + v, "estorvo");
      else if (SOBE[k]) lote.por(moveis, u0 + u, v0 + v, lote.escada(k));
      else if (MOVEIS[k]) { const [t, w, h] = MOVEIS[k]; if (t !== "maca" || linhas[v - 1][u] !== "9") lote.movel(u0 + u, v0 + v, t, w, h); }
    });
  });
}
/** O andar de cima, conferindo se as escadas batem com as do térreo e têm por onde entrar e sair. */
function subir(nome: string, planta: Planta, lote: Lote, u0: number, v0: number, props: Obj["props"]) {
  const { linhas, cima = [] } = planta, l = linhas[0].length;
  if (cima.length !== linhas.length || cima[0].length !== l) throw new Error(`${nome}: o andar de cima não tem o tamanho do térreo`);
  const livre = (k: string | undefined) => k === "." || k === " ";
  cima.forEach((linha, v) => [...linha].forEach((k, u) => {
    const baixo = linhas[v][u], d = SOBE[k] ?? SOBE[baixo];
    if (d) {
      if (k !== baixo) throw new Error(`${nome}: a escada em ${u},${v} não é a mesma nos dois andares`);
      const [antes, depois] = [linhas[v - d[1]]?.[u - d[0]], cima[v + d[1]]?.[u + d[0]]];
      if (antes !== k && !livre(antes)) throw new Error(`${nome}: pé da escada entupido em ${u},${v}`);
      if (depois !== k && depois !== ".") throw new Error(`${nome}: alto da escada entupido em ${u},${v}`);
    } else if (k !== " ") lote.por(chao, u0 + u, v0 + v, planta.aberto ? "calcada" : "piso");
  }));
  for (const [u, v, w, h] of planta.ladrilhoCima ?? []) for (let j = v; j < v + h; j++) for (let i = u; i < u + w; i++) if (!SOBE[cima[j][i]]) lote.por(chao, u0 + i, v0 + j, "ladrilho");
  erguer(nome, cima, lote, u0, v0);
  const r = lote.leva(u0, v0, l, linhas.length);
  zonas.push({ name: nome, type: "interior", x: r[0], y: r[1], w: r[2], h: r[3], props: { ...props, andar: 1, ...(planta.aberto ? { aberto: 1 } : {}) } });
}
/** Prédio inteiro, em que não se entra. */
function marco(nome: string, modelo: string, cx: number, cz: number, lado: Lado, fechado = true) {
  barrar(modelo, lado, cx, cz, fechado);
  zonas.push({ name: nome, type: "predio", x: cx - 4, y: cz - 4, w: 8, h: 8, props: { modelo, giro: GIRO[lado] } });
}

/* ---------- as vinte casas ---------- */
const AMARELA = { cor: "#e8cd86", porta: "#7a4a2c", barra: "#8f3f33" }, ROSA = { cor: "#e6b0a4", porta: "#7fb0cc", barra: "#c98f86" }, CAL = { cor: "#eeeae0", porta: "#2f5f9e", barra: "#3b6da6" }, ANIL = { cor: "#9fc0dc", porta: "#8a5a34", barra: "#e9e6dc" },
  AGUA = { cor: "#97c9b6", porta: "#7a4a2c", barra: "#e9e6dc" }, CREME = { cor: "#e6d6ac", porta: "#5d4630", barra: "#8d8a86" }, REBOCO = { cor: "#c2bcb0", porta: "#7a4a2c" }, VERDE = { cor: "#789f6c", porta: "#8a5a34", barra: "#a9a598" }, BARRO = { cor: "#b08458", porta: "#6d4526", barra: "#86603e" },
  LILAS = { cor: "#c3b0da", porta: "#6b4a34", barra: "#7ba9b9" }, PESSEGO = { cor: "#e6bd92", porta: "#7a4a2c", barra: "#a9a598" }, TELHA_CLARA = { cor: "#dba06a", porta: "#3f6b4d", barra: "#8f3f33" };
/** x, z do canto do lote; frente; planta; u da casa; v da casa; cores; onde fica o portão. */
const CASAS: [number, number, Lado, string, number, number, Cores, number][] = [
  [47, 33, "S", "terrea", 0, 5, AMARELA, 6], [62, 33, "S", "sobrado", 0, 6, AGUA, 3], [77, 33, "S", "popular", 0, 6, ROSA, 5], [100, 33, "S", "geminados", 0, 5, PESSEGO, 5], [115, 33, "S", "alpendre", 0, 4, CAL, 5], [130, 33, "S", "quintal", 1, 5, ANIL, 5],
  [47, 155, "N", "laje", 0, 5, REBOCO, 6], [62, 155, "N", "popular", 0, 5, AGUA, 5], [77, 155, "N", "terrea", 0, 6, CAL, 6], [100, 155, "N", "dois_andares", 1, 5, CREME, 6], [115, 155, "N", "quintal", 2, 6, ROSA, 6], [130, 155, "N", "terrea", 0, 5, TELHA_CLARA, 6],
  [21, 62, "L", "colonial", 0, 6, CAL, 5], [21, 80, "L", "sobrado", 0, 6, AMARELA, 3], [21, 112, "L", "comercio", 0, 6, LILAS, 6], [21, 130, "L", "taipa", 0, 5, BARRO, 5],
  [153, 62, "O", "madeira", 0, 5, VERDE, 10], [153, 80, "O", "alpendre", 0, 4, AMARELA, 5], [153, 112, "O", "laje", 0, 5, { ...REBOCO, porta: "#3f6b8a" }, 6], [153, 130, "O", "popular", 0, 6, ANIL, 5],
];
CASAS.forEach(([x, z, lado, planta, u, v, cores, portao], n) => {
  const lote = new Lote(x, z, lado, 13, 17), p = PLANTAS[planta], l = p.linhas[0].length, fim = v + p.linhas.length;
  construir(`Casa ${n + 1}`, p, lote, u, v, cores);
  lote.area(chao, portao, fim, 1, 17 - fim, "calcada"); // caminho do portão até a porta
  if (planta === "alpendre") lote.area(chao, 0, fim, 12, 4, "calcada");
  if (planta === "sobrado") { lote.area(chao, 8, v, 4, 17 - v, "calcada"); if (n % 2) lote.movel(9, v + 2, "carro", 2, 4); }
  if (planta === "comercio") lote.area(chao, 0, fim, 13, 17 - fim, "calcada");
  if (planta === "taipa") lote.area(chao, 0, 0, 13, 17, "terra"), construirPiso(lote, p, u, v);
  if (planta === "madeira") lote.area(chao, 9, v + 6, 4, 1, "calcada"), lote.area(chao, 10, v + 7, 1, 17 - v - 7, "calcada");
  // Muro baixo na rua, com o portão aberto; cerca nos lados e nos fundos.
  const garagem = planta === "sobrado";
  if (planta !== "comercio") for (let i = 0; i < 13; i++) if (i !== portao && i !== portao + 1 && !(garagem && i > 8 && i < 12)) lote.por(paredes, i, 16, planta === "taipa" || planta === "madeira" ? "cerca" : "muro");
  const [a, b] = [planta === "comercio" ? v : 15, planta === "taipa" || planta === "madeira" ? "cerca" : "muro"];
  for (let j = 0; j <= a; j++) for (const i of [0, 12]) { const [mx, mz] = lote.leva(i, j); if (!paredes[mz * N + mx] && !moveis[mz * N + mx] && (j < v || j > fim)) por(paredes, mx, mz, j < v ? "cerca" : b); }
  for (let i = 0; i < 13; i++) if (i !== 6 + (n % 3)) lote.por(paredes, i, 0, "cerca");
  // Quintal: um pé de fruta, uma pilha de lenha, um caixote, um barril.
  const coisas = ["lenha", "barril", "caixote", "caixa"];
  for (const [i, j, t] of [[2, 1, coisas[n % 4]], [10, 2, coisas[(n + 1) % 4]], [11, 1, "barril"]] as const) if (j < v - 1 && lote.livre(i, j)) lote.movel(i, j, t);
  if (v > 4) lote.por(natureza, 5 - (n % 2), 2, "arvore"), lote.por(natureza, 8, 1, "arbusto");
  for (const [i, j] of [[1, 15], [2, 15], [11, 15], [8, 14]]) if (lote.livre(i, j) && chao[lote.leva(i, j)[1] * N + lote.leva(i, j)[0]] === T.grama && j > fim) lote.por(natureza, i, j, "arbusto");
  limpar(...lote.leva(0, 0, 13, 17));
});
/** O terreiro da casa de taipa cobre o lote; o piso de dentro volta por cima. */
function construirPiso(lote: Lote, p: Planta, u: number, v: number) { lote.area(chao, u, v, p.linhas[0].length, p.linhas.length, "piso"); }

/* ---------- prédios da cidade ---------- */
const sul = (x: number, z: number, l: number, f: number) => new Lote(x, z, "S", l, f);
area(chao, 58, 58, 20, 22, "calcada");
construir("Igreja", PLANTAS.igreja, sul(60, 61, 16, 17), 0, 0, { cor: "#efeae0", porta: "#6b4226", barra: "#cf9d48" });
area(chao, 99, 59, 44, 38, "calcada");
construir("Escola", PLANTAS.escola, sul(100, 60, 40, 22), 0, 0, { cor: "#e6d7ae", porta: "#3f7a58", barra: "#3f7a58" });
area(chao, 48, 118, 36, 26, "calcada");
construir("Mercado", PLANTAS.mercado, sul(49, 121, 34, 22), 0, 0, { cor: "#cf9d48", porta: "#5d4630", barra: "#ece6d8" });
area(chao, 100, 109, 20, 15, "calcada");
construir("Farmácia", PLANTAS.farmacia, sul(101, 110, 18, 13), 0, 0, { cor: "#eeeae0", porta: "#2e8a60", barra: "#2e8a60" });
area(chao, 171, 77, 21, 21, "calcada");
construir("Prefeitura", PLANTAS.prefeitura, sul(172, 78, 18, 11), 0, 0, { cor: "#e2a79c", porta: "#6b4226", barra: "#8f8b84" });
/* A loja olha para o leste, de onde a câmera a vê, e as bombas ficam entre ela e a rua. */
area(chao, 0, 107, 20, 17, "asfalto");
const limpoAntes = limpo.slice();
construir("Posto de gasolina", PLANTAS.loja_posto, new Lote(1, 115, "L", 10, 7), 0, 0, { cor: "#efece4", porta: "#4f7fa6", barra: "#2f7d80" });
limpo.set(limpoAntes); limpo[120 * N + 191] = 1; // o sorteio do mato não pode mudar: o que sobrar embaixo do posto sai depois dele
marco("Caixa-d'água", "caixa_dagua", 136.5, 118.5, "S");
marco("Feira coberta", "galpao_feira", 114, 136, "S", false); area(chao, 102, 129, 24, 14, "calcada");
for (const [x, z, l, f] of [[170, 76, 22, 23], [0, 106, 21, 19], [132, 114, 9, 9], [100, 127, 28, 18], [58, 58, 20, 22], [99, 58, 45, 40], [48, 118, 36, 28], [100, 108, 20, 17]]) limpar(x, z, l, f);

/* Praça da Matriz: canteiros com ipês em volta do cruzeiro das calçadas. */
area(chao, 48, 80, 41, 17, "calcada"); limpar(48, 80, 41, 17);
for (const x of [50, 58, 72, 80]) for (const z of [82, 91]) {
  area(chao, x, z, 7, 4, "grama");
  por(natureza, x + 1, z + 1, "ipe"); por(natureza, x + 5, z + 2, sorte() < 0.5 ? "ipe" : "arvore_praca"); por(natureza, x + 3, z + 1, "arbusto");
}
for (const x of [52, 60, 74, 82]) for (const z of [86, 90]) por(moveis, x, z, "banco");
for (const [x, z] of [[66, 84], [70, 84], [66, 93], [70, 93]]) por(moveis, x, z, "jardineira");
for (const [x, z] of [[56, 88], [78, 88]]) por(moveis, x, z, "guarda_sol");
por(natureza, 68, 88, "ipe");

/* Estacionamento do mercado, com as vagas ocupadas pela metade. */
area(chao, 48, 108, 41, 10, "asfalto"); limpar(47, 107, 43, 12);
const carro = (x: number, z: number, deitado = false) => { area(moveis, x, z, deitado ? 4 : 2, deitado ? 2 : 4, "resto"); por(moveis, x, z, "carro"); };
for (const x of [50, 54, 63, 74, 81]) carro(x, 109);
carro(84, 131); area(chao, 84, 124, 6, 20, "asfalto"); limpar(84, 118, 6, 28);

/* Horta comunitária. */
area(chao, 122, 110, 9, 13, "terra"); limpar(121, 109, 11, 15);
for (let z = 111; z < 122; z += 2) for (let x = 123; x < 130; x++) if (sorte() < 0.85) por(natureza, x, z, "arbusto");
const cercaH = (z: number, x0: number, x1: number, vaos: number[] = []) => { for (let x = x0; x <= x1; x++) if (!vaos.includes(x)) por(paredes, x, z, "cerca"); };
const cercaV = (x: number, z0: number, z1: number, vaos: number[] = []) => { for (let z = z0; z <= z1; z++) if (!vaos.includes(z)) por(paredes, x, z, "cerca"); };
cercaH(109, 121, 131); cercaH(123, 121, 131, [126]); cercaV(121, 110, 122); cercaV(131, 110, 122, [116]);

/* Açude, com a margem torta, e o acampamento na mata. */
for (let z = 156; z < 184; z++) for (let x = 3; x < 35; x++) {
  const d = Math.hypot((x - 18.5) / 14, (z - 170) / 11.5) + 0.07 * Math.sin(x * 0.9) + 0.06 * Math.cos(z * 1.1 + x * 0.3);
  if (d < 1) por(chao, x, z, "agua"); else if (d < 1.14) por(chao, x, z, "terra");
}
area(chao, 35, 168, 7, 3, "terra"); area(chao, 41, 153, 2, 18, "terra"); limpar(35, 167, 8, 5); limpar(40, 152, 4, 19);
area(chao, 10, 14, 14, 12, "terra"); limpar(9, 13, 16, 14);
area(moveis, 12, 15, 3, 3, "resto"); por(moveis, 12, 15, "barraca"); area(moveis, 19, 15, 3, 3, "resto"); por(moveis, 19, 15, "barraca");
for (const [x, z, t] of [[17, 20, "fogueira"], [15, 20, "tora"], [19, 20, "tora"], [22, 20, "caixote"], [22, 21, "barril"], [11, 22, "lenha"], [12, 24, "bancada"]] as const) por(moveis, x, z, t);
enfeite("saco", 14, 22.6, 70); enfeite("saco", 18.6, 23.2, 20);
area(chao, 24, 19, 68, 2, "terra"); limpar(24, 18, 68, 4); por(moveis, 88, 22, "placa"); // trilha até a Rua da Matriz

/* Rua: carros largados, postes, lixeiras, hidrantes. */
for (const [x, z, d] of [[30, 101, 1], [58, 103, 1], [84, 100, 1], [122, 103, 1], [160, 101, 1], [182, 103, 1], [93, 24, 0], [95, 66, 0], [92, 116, 0], [94, 140, 0], [93, 172, 0], [41, 70, 0], [43, 124, 0], [147, 88, 0], [148, 132, 0], [66, 53, 1], [120, 54, 1], [54, 150, 1], [128, 149, 1]] as const) carro(x, z, !!d);
const vagoRua = (x: number, z: number) => chao[z * N + x] === T.calcada && !moveis[z * N + x] && !paredes[z * N + x] && !natureza[z * N + x];
const naRua = (x: number, z: number, t: string) => { if (vagoRua(x, z)) por(moveis, x, z, t); };
for (let x = 6; x < N; x += 13) { naRua(x, 98, "poste"); naRua(x + 6, 106, "poste"); }
for (let x = 48; x < 144; x += 14) { naRua(x, 50, "poste"); naRua(x, 154, "poste"); }
for (let z = 8; z < N; z += 14) { naRua(90, z, "poste"); }
for (const z of [66, 78, 94, 118, 132, 144]) { naRua(38, z, "poste"); naRua(152, z, "poste"); }
for (const [x, z] of [[56, 51], [90, 60], [112, 58], [50, 106], [87, 106], [104, 98], [140, 98], [39, 90], [152, 126], [70, 153], [122, 153], [98, 128], [24, 98]]) naRua(x, z, "lixeira");
for (const [x, z] of [[90, 98], [98, 107], [45, 58], [145, 146]]) naRua(x, z, "hidrante");
/* Barricada abandonada na saída leste. */
for (const [x, z, t] of [[176, 100, "caixote"], [176, 101, "barril"], [177, 103, "caixote"], [177, 104, "caixa"]] as const) por(moveis, x, z, t);

/* Tapetes e quadros. */
for (const [n, c] of CASAS.entries()) {
  const lote = new Lote(c[0], c[1], c[2], 13, 17), linhas = PLANTAS[c[3]].linhas, v = linhas.findIndex((r) => r.includes("sS")), u = v < 0 ? -1 : linhas[v].indexOf("sS");
  if (v < 0) continue;
  const [x, z, w, h] = lote.leva(c[4] + u, c[5] + v, 2, 1), deitado = c[2] === "S" || c[2] === "N";
  enfeite(["tapete_listras", "tapete_oval", "tapete"][n % 3], x + w / 2, z + h / 2, deitado ? 0 : 90);
}

/* ---------- mato ---------- */
const vago = (x: number, z: number) => { const i = z * N + x; return x >= 0 && z >= 0 && x < N && z < N && chao[i] === T.grama && !paredes[i] && !moveis[i] && !natureza[i] && !limpo[i]; };
const moita = (x: number, z: number, l: number, f: number) => { for (let j = z; j < z + f; j++) for (let i = x; i < x + l; i++) if (vago(i, j)) por(natureza, i, j, "moita"); };
for (let n = 0; n < 230; n++) moita(Math.floor(sorte() * N), Math.floor(sorte() * N), 2 + Math.floor(sorte() * 2), 2 + Math.floor(sorte() * 2));
for (let z = 0; z < N; z++) for (let x = 0; x < N; x++) {
  if (!vago(x, z)) continue;
  const borda = Math.min(x, z, N - 1 - x, N - 1 - z), r = sorte();
  const perto = [-1, 0, 1].some((j) => [-1, 0, 1].some((i) => [T.arvore, T.ipe].includes(natureza[(z + j) * N + x + i])));
  const mata = perto ? 0 : borda < 5 ? 0.2 : borda < 16 ? 0.11 : 0.045;
  if (r < mata) por(natureza, x, z, "arvore"); else if (r < mata + 0.022) por(natureza, x, z, "arbusto"); else if (r < mata + 0.029) por(natureza, x, z, "pedra");
}

/* O pátio do posto cresceu para o sul. Vem depois do sorteio, para o resto do mato continuar no mesmo lugar. */
for (let z = 124; z < 128; z++) for (let x = 0; x < 20; x++) { natureza[z * N + x] = 0; if (chao[z * N + x] === T.grama) por(chao, x, z, "asfalto"); }

/* ---------- Ocos e chegada ---------- */
for (const [name, x, y, w, h, quantidade] of [
  ["Praça", 50, 80, 36, 15, 12], ["Escola", 101, 61, 38, 21, 8], ["Pátio da escola", 100, 83, 40, 13, 6], ["Mercado", 50, 122, 32, 20, 8], ["Estacionamento", 49, 108, 38, 10, 6], ["Farmácia", 102, 111, 16, 12, 5],
  ["Rua de Cima", 46, 34, 98, 20, 6], ["Rua de Baixo", 46, 150, 98, 20, 6], ["Rua do Açude", 22, 62, 22, 82, 5], ["Rua da Escola", 148, 62, 22, 82, 5],
  ["Prefeitura", 173, 79, 16, 9, 3], ["Prefeitura, em cima", 173, 79 + N, 16, 9, 2],
] as const) zonas.push({ name, type: "ocos", x, y, w, h, props: { quantidade } });
zonas.push({ name: "Início", type: "inicio", x: 93, y: 184, w: 3, h: 3 });

const refazer = process.argv.includes("--refazer");
const mapas = new URL("../../mapas/", import.meta.url);
function gravar(nome: string, dados: string | Buffer) {
  if (existsSync(new URL(nome, mapas)) && !refazer) return console.log(`${nome}: já existe, mantido (use --refazer para substituir)`);
  writeFileSync(new URL(nome, mapas), dados); console.log(`${nome}: criado`);
}
gravar("vila.png", imagem(PECAS));
gravar("vila.tsj", JSON.stringify(conjunto("vila", PECAS), null, 1));
gravar("vila.tmj", JSON.stringify(mapaTiled(N, "vila.tsj", { chao, paredes, moveis, natureza }, zonas, N)));
