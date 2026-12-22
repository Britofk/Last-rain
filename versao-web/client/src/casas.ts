import { BoxGeometry, BufferAttribute, BufferGeometry, Color, Group, Mesh, type Material } from "three";
import { ALTURA_ANDAR as H, type Mapa, type Zona } from "@uc/shared";
import { material, textura } from "./materiais.ts";
import { juntar, marcar, pintar, posta, type Objetos } from "./objetos3d.ts";

/** Meia espessura das paredes: a mesma da colisão. */
const E = 0.1;
const BRANCO = "#f1eee6", REBOCO = "#e6d9bf", AZULEJO = "#c7dbd8";
type Feito = "tabuado" | "tijolo" | "reboco" | "liso";

/**
 * Casas de madeira no estilo dos subúrbios americanos: tábuas claras por fora, telhado cinza, varanda na frente.
 * Portas e janelas são peças prontas; aqui entram a parede em volta delas, o telhado e os acabamentos.
 */
export class Casas {
  readonly grupo = new Group();
  private telhados: { zona: Zona; tapa: Zona[]; malha: Group }[] = [];
  private mats: Record<Feito, Material>;

  constructor(private mapa: Mapa, private objetos: Objetos) {
    this.mats = {
      tabuado: material({ mapa: textura("tabuado"), relevo: textura("tabuado_n"), porMetro: 0.55, alta: true, casa: true }),
      tijolo: material({ mapa: textura("tijolo"), relevo: textura("tijolo_n"), porMetro: 0.6, alta: true, casa: true }),
      reboco: material({ mapa: textura("reboco"), relevo: textura("reboco_n"), porMetro: 0.4, alta: true, casa: true }),
      liso: material({ alta: true, casa: true }),
    };
    const telha = material({ mapa: textura("telha"), relevo: textura("telha_n"), alta: true }), oitao = material({ mapa: textura("tabuado"), relevo: textura("tabuado_n"), porMetro: 0.55, alta: true });
    const tijolo = material({ mapa: textura("tijolo"), relevo: textura("tijolo_n"), porMetro: 0.6, alta: true }), liso = material({ alta: true });
    const interiores = mapa.zonas.filter((z) => z.tipo === "interior"), varandas = mapa.zonas.filter((z) => z.tipo === "varanda");
    const cobrir = (zona: Zona, tapa: Zona[], partes: [BufferGeometry, Material][]) => {
      const malha = new Group();
      for (const [g, m] of partes) malha.add(sombreada(new Mesh(g, m)));
      this.telhados.push({ zona, tapa, malha }); this.grupo.add(malha);
    };
    for (const z of interiores) {
      this.grupo.add(this.paredes(z));
      const tel = String(z.props.telha ?? "#8b8f96"), partes: [BufferGeometry, Material][] = [[telhado(z, "telhas", tel), telha], [telhado(z, "oitoes", z.cor), oitao], [beiral(z), liso]];
      if (z.props.chamine_x !== undefined) {
        const l = Math.min(z.largura, z.fundo) / 2, topo = H + l * 0.5 + 0.75;
        partes.push([juntar([caixa(z.x + Number(z.props.chamine_x) + 0.5, H - 0.1, z.z + Number(z.props.chamine_z) + 0.5, 0.8, topo - H, 0.8, "#b98a78"), caixa(z.x + Number(z.props.chamine_x) + 0.5, topo - 0.1, z.z + Number(z.props.chamine_z) + 0.5, 0.95, 0.14, 0.95, "#8d8b86")]), tijolo]);
      }
      cobrir(z, [], partes);
    }
    for (const v of varandas) {
      const casa = interiores.find((c) => v.x < c.x + c.largura && v.x + v.largura > c.x && (v.z === c.z + c.fundo || v.z + v.fundo === c.z));
      if (!casa) continue;
      const sul = v.z > casa.z;
      cobrir(v, [casa], [[alpendre(v, sul, String(v.props.telha ?? "#8b8f96")), telha], [forro(v, sul), liso]]);
      this.grupo.add(this.varanda(v, sul));
    }
  }

  /** Some o telhado de onde o jogador está. Devolve a casa, se estiver dentro de uma. */
  atualizar(dentroDe: (z: Zona) => boolean): Zona | null {
    let casa: Zona | null = null;
    for (const t of this.telhados) {
      const dentro = dentroDe(t.zona);
      t.malha.visible = !dentro && !t.tapa.some(dentroDe);
      if (dentro && t.zona.tipo === "interior") casa = t.zona;
    }
    return casa;
  }

  private tipo(camada: number[], x: number, z: number) { return this.mapa.pecas[camada[z * this.mapa.largura + x]]?.tipo ?? ""; }

  private paredes(c: Zona): Group {
    const partes: Record<Feito, BufferGeometry[]> = { tabuado: [], tijolo: [], reboco: [], liso: [] }, { paredes, chao } = this.mapa.camadas, O = this.objetos;
    const x1 = c.x + c.largura - 1, z1 = c.z + c.fundo - 1, na = (x: number, z: number) => x >= c.x && z >= c.z && x <= x1 && z <= z1;
    const muro = (x: number, z: number) => na(x, z) && ["parede", "janela", "porta"].includes(this.tipo(paredes, x, z));
    const venezianas = String(c.props.porta ?? "#4a5a60");

    /** Face vertical no plano da parede. "n" é o lado para onde olha: 0 +x, 1 -x, 2 +z, 3 -z. */
    const face = (x: number, z: number, n: number, a: number, b: number, fixo: number, y0: number, y1: number, eixo: number) => {
      const fora = !na(x + (n === 0 ? 1 : n === 1 ? -1 : 0), z + (n === 2 ? 1 : n === 3 ? -1 : 0));
      const faixa = (de: Feito, cor: string, p: number, q: number) => {
        const lo = Math.max(y0, p), hi = Math.min(y1, q);
        if (hi - lo > 1e-4) partes[de].push(marcar(pintar(quadro(n, a, b, fixo, lo, hi), cor), x + 0.5, z + 0.5, eixo));
      };
      if (fora) { faixa("tijolo", "#a8776a", 0, 0.28); faixa("tabuado", c.cor, 0.28, H); }
      else {
        const vx = x + (n === 0 ? 1 : n === 1 ? -1 : 0), vz = z + (n === 2 ? 1 : n === 3 ? -1 : 0);
        faixa("liso", BRANCO, 0, 0.13); faixa("reboco", this.tipo(chao, vx, vz) === "ladrilho" ? AZULEJO : REBOCO, 0.13, H);
      }
    };
    /** Trecho de parede. "emX": corre no eixo x. De a até b no próprio eixo, com ou sem as pontas. */
    const trecho = (x: number, z: number, emX: boolean, a: number, b: number, y0: number, y1: number, pontaA: boolean, pontaB: boolean) => {
      const cx = x + 0.5, cz = z + 0.5, ei = emX ? 0 : 1;
      if (emX) {
        face(x, z, 2, cx + a, cx + b, cz + E, y0, y1, ei); face(x, z, 3, cx + a, cx + b, cz - E, y0, y1, ei);
        if (pontaA) face(x, z, 1, cz - E, cz + E, cx + a, y0, y1, ei); if (pontaB) face(x, z, 0, cz - E, cz + E, cx + b, y0, y1, ei);
      } else {
        face(x, z, 0, cz + a, cz + b, cx + E, y0, y1, ei); face(x, z, 1, cz + a, cz + b, cx - E, y0, y1, ei);
        if (pontaA) face(x, z, 3, cx - E, cx + E, cz + a, y0, y1, ei); if (pontaB) face(x, z, 2, cx - E, cx + E, cz + b, y0, y1, ei);
      }
      // Tampas de cima e de baixo: a de cima aparece quando o telhado some; a de baixo escurece o corte.
      const [l, f] = emX ? [b - a, 2 * E] : [2 * E, b - a], mx = emX ? cx + (a + b) / 2 : cx, mz = emX ? cz : cz + (a + b) / 2;
      for (const [y, baixo] of [[y1, false], [y0, true]] as const) partes.liso.push(marcar(pintar(tampa(mx, y, mz, l, f, baixo), "#6b625a"), cx, cz, ei));
    };
    const liso = (g: BufferGeometry, x: number, z: number, eixo: number) => partes.liso.push(marcar(g, x + 0.5, z + 0.5, eixo));

    for (let z = c.z; z <= z1; z++) for (let x = c.x; x <= x1; x++) {
      const t = this.tipo(paredes, x, z), oe = muro(x - 1, z), le = muro(x + 1, z), no = muro(x, z - 1), su = muro(x, z + 1), cx = x + 0.5, cz = z + 0.5;
      if (t === "parede") {
        const emX = oe || le;
        if (emX) trecho(x, z, true, oe ? -0.5 : -E, le ? 0.5 : E, 0, H, !oe, !le);
        if (no || su || !emX) {
          if (emX) { if (no) trecho(x, z, false, -0.5, -E, 0, H, false, false); if (su) trecho(x, z, false, E, 0.5, 0, H, false, false); }
          else trecho(x, z, false, no ? -0.5 : -E, su ? 0.5 : E, 0, H, !no, !su);
        }
        if ((x === c.x || x === x1) && (z === c.z || z === z1)) // cantoneira branca nas quinas
          liso(caixa(cx, 0, cz, 0.27, H, 0.27, BRANCO), x, z, 0);
      } else if (t === "janela" || t === "porta") {
        const emX = oe && le, giro = emX ? 0 : -Math.PI / 2, ei = emX ? 0 : 1;
        if (t === "janela") {
          trecho(x, z, emX, -0.5, 0.5, 0, 0.8, false, false); trecho(x, z, emX, -0.5, 0.5, 2, H, false, false);
          for (const s of [-1, 1]) trecho(x, z, emX, s < 0 ? -0.5 : 0.44, s < 0 ? -0.44 : 0.5, 0.8, 2, s > 0, s < 0);
          liso(posta(O.janela_caixilho, cx, 0, cz, giro), x, z, ei);
          const fora = emX ? (z === c.z ? -1 : z === z1 ? 1 : 0) : x === c.x ? -1 : x === x1 ? 1 : 0;
          if (fora) for (const s of [-1, 1]) for (const [y, a] of [[0.76, 0.6], [1.42, 0.62]]) {
            const d = fora * (E + 0.03), o = s * 0.72;
            liso(caixa(cx + (emX ? o : d), y, cz + (emX ? d : o), emX ? 0.3 : 0.05, a, emX ? 0.05 : 0.3, venezianas), x, z, ei);
          }
        } else {
          trecho(x, z, emX, -0.5, 0.5, 2.15, H, false, false);
          liso(posta(O.porta_batente, cx, 0, cz, giro), x, z, ei);
        }
      } else if (x === c.x || x === x1 || z === c.z || z === z1) { // vão da garagem: só a viga e o portão erguido
        const emX = z === c.z || z === z1;
        trecho(x, z, emX, -0.5, 0.5, 2.15, H, false, false);
        liso(caixa(cx, 2.05, cz, emX ? 1 : 0.24, 0.12, emX ? 0.24 : 1, BRANCO), x, z, emX ? 0 : 1);
      }
    }
    const g = new Group();
    for (const [de, l] of Object.entries(partes)) if (l.length) g.add(sombreada(new Mesh(juntar(l), this.mats[de as Feito])));
    return g;
  }

  /** Piso erguido na borda, colunas e guarda-corpo dos lados. */
  private varanda(v: Zona, sul: boolean): Mesh {
    const l: BufferGeometry[] = [], borda = sul ? v.z + v.fundo - 0.22 : v.z + 0.22, vaos = Math.max(1, Math.round((v.largura - 0.4) / 2.6)), branca = pintar(this.objetos.coluna.clone(), BRANCO);
    for (let i = 0; i <= vaos; i++) l.push(posta(branca, v.x + 0.2 + ((v.largura - 0.4) * i) / vaos, 0, borda));
    return sombreada(new Mesh(juntar(l), material({ alta: true }))) as Mesh;
  }
}

function sombreada<T extends Mesh>(m: T): T { m.castShadow = m.receiveShadow = true; return m; }

/** Caixa pintada, apoiada em y e centrada em x/z. */
export const caixa = (x: number, y: number, z: number, l: number, a: number, f: number, cor: string) => pintar(new BoxGeometry(l, a, f).translate(x, y + a / 2, z), cor);

function malha(ps: number[][], tri: number[]): BufferGeometry {
  const g = new BufferGeometry();
  g.setAttribute("position", new BufferAttribute(new Float32Array(tri.flatMap((i) => ps[i])), 3));
  g.computeVertexNormals();
  return g;
}
/** Retângulo vertical. n: 0 +x, 1 -x, 2 +z, 3 -z. */
function quadro(n: number, a: number, b: number, fixo: number, y0: number, y1: number): BufferGeometry {
  const p = n < 2 ? [[fixo, y0, a], [fixo, y0, b], [fixo, y1, b], [fixo, y1, a]] : [[a, y0, fixo], [b, y0, fixo], [b, y1, fixo], [a, y1, fixo]];
  return malha(p, n === 1 || n === 2 ? [0, 1, 2, 0, 2, 3] : [0, 2, 1, 0, 3, 2]);
}
function tampa(x: number, y: number, z: number, l: number, f: number, baixo: boolean): BufferGeometry {
  const p = [[x - l / 2, y, z - f / 2], [x + l / 2, y, z - f / 2], [x + l / 2, y, z + f / 2], [x - l / 2, y, z + f / 2]];
  return malha(p, baixo ? [0, 1, 2, 0, 2, 3] : [0, 2, 1, 0, 3, 2]);
}

const BEIRA = 0.45, SUBIDA = 0.5;
/** Telhado de duas águas com a cumeeira no lado mais comprido. "u" corre pela cumeeira e "v" desce a água. */
function telhado(z: Zona, parte: "telhas" | "oitoes", cor: string): BufferGeometry {
  const deitado = z.largura >= z.fundo, oitao = parte === "oitoes", b = oitao ? -0.4 : BEIRA;
  const c = (deitado ? z.largura : z.fundo) / 2 + b, l = (deitado ? z.fundo : z.largura) / 2 + b, meia = (deitado ? z.fundo : z.largura) / 2 - 0.4;
  const h = H + meia * SUBIDA, y = h - l * SUBIDA, desce = Math.hypot(l, h - y);
  type P = { p: number[]; uv: number[] };
  const e = (u: number, v: number, a: number): P => ({ p: deitado ? [u, a, v] : [v, a, -u], uv: [u * 0.42, a === h ? 0 : desce * 0.42] });
  const A = e(-c, l, y), B = e(c, l, y), F = e(c, -l, y), G = e(-c, -l, y), T = e(-c, 0, h), U = e(c, 0, h);
  const tri = oitao ? [B, F, U, G, A, T] : [A, B, U, A, U, T, F, G, T, F, T, U], k = new Color(cor), g = new BufferGeometry();
  g.setAttribute("position", new BufferAttribute(new Float32Array(tri.flatMap((t) => t.p)), 3));
  g.setAttribute("uv", new BufferAttribute(new Float32Array(tri.flatMap((t) => t.uv)), 2));
  g.setAttribute("color", new BufferAttribute(new Float32Array(tri.flatMap(() => k.toArray())), 3));
  g.computeVertexNormals();
  return g.translate(z.x + z.largura / 2, oitao ? 0 : 0.02, z.z + z.fundo / 2);
}
/** Tábuas brancas na borda do telhado: ao longo das calhas e subindo pelos oitões. */
function beiral(z: Zona): BufferGeometry {
  const deitado = z.largura >= z.fundo, c = (deitado ? z.largura : z.fundo) / 2 + BEIRA, l = (deitado ? z.fundo : z.largura) / 2 + BEIRA, meia = l - BEIRA - 0.4;
  const h = H + meia * SUBIDA, y = h - l * SUBIDA, ang = Math.atan2(h - y, l), comp = Math.hypot(l, h - y), partes: BufferGeometry[] = [];
  for (const s of [-1, 1]) {
    partes.push(new BoxGeometry(2 * c, 0.2, 0.06).translate(0, y - 0.07, s * l));
    for (const t of [-1, 1]) partes.push(new BoxGeometry(0.06, 0.2, comp).rotateX(s * ang).translate(t * c, (y + h) / 2 - 0.07, (s * l) / 2));
  }
  const g = juntar(partes.map((p) => pintar(p, BRANCO)));
  if (!deitado) g.rotateY(Math.PI / 2);
  return g.translate(z.x + z.largura / 2, 0, z.z + z.fundo / 2);
}
/** Meia-água sobre a varanda, encostada na casa. */
function alpendre(v: Zona, sul: boolean, cor: string): BufferGeometry {
  const s = sul ? 1 : -1, casa = sul ? v.z - 0.4 : v.z + v.fundo + 0.4, ponta = sul ? v.z + v.fundo + 0.3 : v.z - 0.3, a = v.x - 0.25, b = v.x + v.largura + 0.25, k = new Color(cor);
  const p = [[a, 2.36, ponta], [b, 2.36, ponta], [b, 2.86, casa], [a, 2.86, casa]], uv = [[a, 1], [b, 1], [b, 0], [a, 0]], i = s > 0 ? [0, 1, 2, 0, 2, 3] : [0, 2, 1, 0, 3, 2], g = new BufferGeometry(), d = Math.abs(ponta - casa) * 0.42;
  g.setAttribute("position", new BufferAttribute(new Float32Array(i.flatMap((n) => p[n])), 3));
  g.setAttribute("uv", new BufferAttribute(new Float32Array(i.flatMap((n) => [uv[n][0] * 0.42, uv[n][1] * d])), 2));
  g.setAttribute("color", new BufferAttribute(new Float32Array(i.flatMap(() => k.toArray())), 3));
  g.computeVertexNormals();
  return g;
}
const forro = (v: Zona, sul: boolean) => juntar([
  caixa(v.x + v.largura / 2, 2.2, sul ? v.z + v.fundo - 0.22 : v.z + 0.22, v.largura + 0.1, 0.17, 0.2, BRANCO),
  ...[v.x + 0.1, v.x + v.largura - 0.1].map((x) => caixa(x, 2.2, v.z + v.fundo / 2, 0.12, 0.17, v.fundo, BRANCO)),
]);
