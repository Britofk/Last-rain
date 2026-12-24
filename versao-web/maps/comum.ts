/** O que os geradores de mapa têm em comum: as peças do Tiled, o desenho delas e a gravação. */
import { deflateSync } from "node:zlib";

export const PX = 32;
export type Def = [tipo: string, cor: [number, number, number], props?: Record<string, string | number | boolean>];
export const DEFS: Def[] = [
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
export const T = Object.fromEntries(DEFS.map(([t], i) => [t, i + 1]));

/* ---------- desenho das peças para enxergar o mapa no Tiled ---------- */
export function png(larg: number, alt: number, cor: (x: number, y: number) => number[]): Buffer {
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

export interface Obj { name: string; type: string; x: number; y: number; w: number; h: number; props?: Record<string, string | number> }
const tipoProp = (v: unknown) => (typeof v === "boolean" ? "bool" : typeof v === "number" ? (Number.isInteger(v) ? "int" : "float") : "string");
export const conjunto = (nome: string, defs: Def[]) => ({
  type: "tileset", version: "1.10", tiledversion: "1.12.2", name: nome, image: `${nome}.png`,
  imagewidth: defs.length * PX, imageheight: PX, tilewidth: PX, tileheight: PX, columns: defs.length, tilecount: defs.length, margin: 0, spacing: 0,
  tiles: defs.map(([type, , p = {}], id) => ({ id, type, properties: Object.entries(p).sort().map(([name, value]) => ({ name, type: tipoProp(value), value })) })),
});
export const imagem = (defs: Def[]) => png(defs.length * PX, PX, (x, y) => {
  const cor = defs[Math.floor(x / PX)][1], b = x % PX === 0 || y === 0 || x % PX === PX - 1 || y === PX - 1;
  return cor.map((v) => (b ? v - 24 : v));
});
/** "andar": fundo de cada andar, quando o de cima vem logo abaixo do térreo no desenho. */
export function mapaTiled(N: number, fonte: string, camadas: Record<string, number[]>, zonas: Obj[], andar = 0) {
  const nomes = Object.keys(camadas), fundo = andar ? andar * 2 : N;
  return {
    type: "map", version: "1.10", tiledversion: "1.12.2", orientation: "orthogonal", renderorder: "right-down", infinite: false, compressionlevel: -1,
    width: N, height: fundo, tilewidth: PX, tileheight: PX, nextlayerid: 6, nextobjectid: zonas.length + 1, ...(andar ? { properties: [{ name: "andar", type: "int", value: andar }] } : {}),
    tilesets: [{ firstgid: 1, source: fonte }],
    layers: [
      ...nomes.map((name, i) => ({ id: i + 1, name, type: "tilelayer", width: N, height: fundo, x: 0, y: 0, opacity: 1, visible: true, data: camadas[name] })),
      { id: 5, name: "zonas", type: "objectgroup", draworder: "topdown", x: 0, y: 0, opacity: 1, visible: true,
        objects: zonas.map((o, i) => ({ id: i + 1, name: o.name, type: o.type, x: o.x * PX, y: o.y * PX, width: o.w * PX, height: o.h * PX, rotation: 0, visible: true,
          properties: Object.entries(o.props ?? {}).map(([name, value]) => ({ name, type: tipoProp(value), value })) })) },
    ],
  };
}
