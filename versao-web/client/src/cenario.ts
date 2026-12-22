import { Color, Group, InstancedMesh, Matrix4, Mesh, Quaternion, Vector3 } from "three";
import { TAMANHO_CHUNK as TC, aplicarEstado, dentroDaZona, novoTerreno, type Mapa, type Terreno, type Zona } from "@uc/shared";
import { Casas } from "./casas.ts";
import { Chao } from "./chao.ts";
import { Esquadrias } from "./esquadrias.ts";
import { mundo } from "./materiais.ts";
import type { Objetos } from "./objetos3d.ts";
import { ENCOSTA, OCUPA, montarPecas } from "./pecas3d.ts";
import type { Parte, Vegetacao } from "./vegetacao.ts";

/** Alcance de carregamento em chunks, para cada lado do centro da tela. */
const ALCANCE = 2;
/** Sorteio fixo por bloco: todos os jogadores veem o mesmo cenário. */
const acaso = (x: number, z: number, s = 0) => { const v = Math.sin(x * 127.1 + z * 311.7 + s * 74.7) * 43758.5453; return v - Math.floor(v); };
const EIXO = new Vector3(0, 1, 0), BRANCO = new Color(1, 1, 1);
/** Vizinhos na ordem de preferência para encostar um móvel, com o giro que o deixa de costas para a parede. */
const COSTAS = [[0, -1, 0], [-1, 0, Math.PI / 2], [0, 1, Math.PI], [1, 0, -Math.PI / 2]] as const;
/** Móveis que não procuram parede para encostar. */
const SOLTOS = new Set(["hidrante", "caixa", "barraca", "fogueira", "barril", "caixote", "tora", "lenha", "placa", "abajur"]);
interface Item { m: Matrix4; cor: Color }

/** Árvores: modelo, escala e tom. Pinheiros dominam a mata; perto das casas, árvores de copa larga. */
const MATA = [["Pine_1", 0.95], ["Pine_2", 0.95], ["Pine_3", 0.85], ["Pine_4", 0.95], ["CommonTree_1", 0.78], ["CommonTree_3", 0.72], ["CommonTree_4", 0.8]] as const;
const QUINTAL = [["CommonTree_1", 0.8], ["CommonTree_2", 0.85], ["CommonTree_3", 0.72], ["CommonTree_5", 0.8], ["TwistedTree_1", 0.4], ["TwistedTree_3", 0.38]] as const;

export class Cenario {
  readonly grupo = new Group();
  /** Paredes, portas e janelas como estão agora. */
  readonly terreno: Terreno;
  readonly esquadrias: Esquadrias;
  private chunks = new Map<string, Group>();
  /** Tapetes, quadros e outros objetos soltos do mapa, por bloco. */
  private enfeites = new Map<number, Zona[]>();
  private pecas: Record<string, Parte[]>;
  private chao: Chao;
  private casas: Casas;

  constructor(private mapa: Mapa, private plantas: Vegetacao, objetos: Objetos, paraSol: Vector3, paraCamera: Vector3) {
    this.terreno = novoTerreno(mapa);
    this.pecas = montarPecas(objetos);
    for (const e of mapa.zonas) if (e.tipo === "enfeite" && this.pecas[String(e.props.modelo)]) {
      const i = Math.floor(e.z + e.fundo / 2) * mapa.largura + Math.floor(e.x + e.largura / 2);
      this.enfeites.set(i, [...(this.enfeites.get(i) ?? []), e]);
    }
    this.chao = new Chao(mapa);
    this.casas = new Casas(mapa, objetos);
    this.esquadrias = new Esquadrias(mapa, objetos);
    this.grupo.add(this.casas.grupo, this.esquadrias.grupo);
    const agua = this.chao.superficie(paraSol, paraCamera);
    if (agua) this.grupo.add(agua);
  }

  mudarObjeto(bloco: number, estado: number) {
    const o = this.esquadrias.obter(bloco);
    if (!o) return;
    aplicarEstado(this.terreno, o, estado);
    this.esquadrias.mudar(bloco, estado);
  }

  /** Nome do chão num ponto, para o som dos passos. */
  solo(x: number, z: number): string {
    const i = Math.floor(z) * this.mapa.largura + Math.floor(x);
    return this.mapa.moita[i] ? "moita" : this.mapa.pecas[this.mapa.camadas.chao[i]]?.tipo ?? "grama";
  }

  /** Mantém só os chunks em volta do centro da tela (cx, cz) e atualiza telhados e recortes pelo jogador (x, z). */
  atualizar(x: number, z: number, vx = x, vz = z) {
    const cx = Math.floor(vx / TC), cz = Math.floor(vz / TC);
    for (const [chave, g] of this.chunks) {
      const [a, b] = chave.split(",").map(Number);
      if (Math.max(Math.abs(a - cx), Math.abs(b - cz)) > ALCANCE + 1) {
        g.traverse((o) => { if (o instanceof InstancedMesh) o.dispose(); else if (o instanceof Mesh) o.geometry.dispose(); });
        this.grupo.remove(g); this.chunks.delete(chave);
      }
    }
    for (let b = cz - ALCANCE; b <= cz + ALCANCE; b++) for (let a = cx - ALCANCE; a <= cx + ALCANCE; a++) {
      if (a < 0 || b < 0 || a * TC >= this.mapa.largura || b * TC >= this.mapa.fundo || this.chunks.has(`${a},${b}`)) continue;
      const g = this.montar(a, b);
      this.chunks.set(`${a},${b}`, g); this.grupo.add(g);
    }
    const dentro: Zona | null = this.casas.atualizar((zona) => dentroDaZona(zona, x, z));
    mundo.uDentro.value = dentro ? 1 : 0;
    if (dentro) mundo.uInterior.value.set(dentro.x, dentro.z, dentro.x + dentro.largura, dentro.z + dentro.fundo);
  }

  private tipo(camada: number[], x: number, z: number): string {
    const { largura, fundo, pecas } = this.mapa;
    return x < 0 || z < 0 || x >= largura || z >= fundo ? "" : pecas[camada[z * largura + x]]?.tipo ?? "";
  }

  private montar(a: number, b: number): Group {
    const { camadas: c, largura, fundo } = this.mapa, g = new Group();
    const pecas = new Map<string, Item[]>(), plantas = new Map<string, Item[]>();
    const guardar = (onde: Map<string, Item[]>, tipo: string, x: number, z: number, giro: number, escala: number, cor: Color, y = 0) => {
      const l = onde.get(tipo) ?? onde.set(tipo, []).get(tipo)!;
      l.push({ cor, m: new Matrix4().compose(new Vector3(x, y, z), new Quaternion().setFromAxisAngle(EIXO, giro), new Vector3(escala, escala, escala)) });
    };
    const por = (tipo: string, x: number, z: number, giro = 0) => {
      if (!this.pecas[tipo]) return console.warn(`Peça sem modelo 3D: ${tipo}`);
      guardar(pecas, tipo, x + 0.5, z + 0.5, giro, 1, BRANCO);
    };
    /** Planta com giro, tamanho e tom sorteados para o bloco. */
    const plantar = (tipo: string, x: number, z: number, escala: number, s: number, tom = "#d8dcc4", solta = 0, luz = 1) => {
      const claro = luz * (0.82 + acaso(x, z, s + 3) * 0.3);
      guardar(plantas, tipo, x + 0.5 + (acaso(x, z, s) - 0.5) * solta, z + 0.5 + (acaso(x, z, s + 1) - 0.5) * solta, acaso(x, z, s + 2) * 6.28, escala * (0.85 + acaso(x, z, s + 4) * 0.35), new Color(tom).multiplyScalar(claro));
    };

    for (let z = b * TC; z < Math.min((b + 1) * TC, fundo); z++) for (let x = a * TC; x < Math.min((a + 1) * TC, largura); x++) {
      const solo = this.tipo(c.chao, x, z), p = this.tipo(c.paredes, x, z), mv = this.tipo(c.moveis, x, z), nt = this.tipo(c.natureza, x, z), r = acaso(x, z, 9);
      if (solo === "asfalto") { // tracejado no meio da rua, no sentido dela
        const rua = (i: number, j: number) => this.tipo(c.chao, x + i, z + j) === "asfalto";
        if (x % 4 < 2 && rua(0, 2) && rua(0, -2) && !rua(0, 3) && !rua(0, -3)) por("faixa", x, z);
        else if (z % 4 < 2 && rua(1, 0) && rua(-2, 0) && !rua(2, 0) && !rua(-3, 0)) por("faixa", x - 0.5, z, Math.PI / 2);
      }
      for (const e of this.enfeites.get(z * largura + x) ?? []) guardar(pecas, String(e.props.modelo), e.x + e.largura / 2, e.z + e.fundo / 2, (Number(e.props.giro) * Math.PI) / 180, 1, BRANCO, Number(e.props.altura));
      if (p === "cerca") {
        por("cerca", x, z);
        ([[1, 0], [0, -1], [-1, 0], [0, 1]] as const).forEach(([i, j], n) => { if (this.tipo(c.paredes, x + i, z + j) === "cerca") por("trilho", x, z, (n * Math.PI) / 2); });
      }
      if (mv && mv !== "resto") this.mobiliar(mv, x, z, (t, px, pz, giro) => guardar(pecas, t, px, pz, giro, 1, BRANCO));

      if (nt === "arvore") {
        const borda = Math.min(x, z, largura - 1 - x, fundo - 1 - z), lista = borda < 9 ? MATA : QUINTAL, q = acaso(x, z, 12);
        if (r < 0.05) plantar("DeadTree_5", x, z, 0.36, 10, "#e8ddd0", 0, 2.4);
        else { const [t, e] = lista[Math.floor(q * lista.length)]; plantar(t, x, z, e, 10, t.startsWith("Pine") ? "#d8d8c4" : t.startsWith("Twisted") ? "#e6dccb" : "#dcdcc0", 0, t.startsWith("Pine") ? 1.9 : 1); }
        if (acaso(x, z, 20) < 0.4) plantar("Fern_1", x, z, 0.13, 21, "#dbe3bd", 1.2);
        if (borda < 12 && acaso(x, z, 24) < 0.16) guardar(pecas, "cogumelo", x + 0.5 + (acaso(x, z, 25) < 0.5 ? 0.55 : -0.55), z + 1, r * 40, 1, BRANCO);
      } else if (nt === "moita") for (let i = 0; i < 2; i++) plantar("Moita", x, z, 1.05, 80 + i * 7, i ? "#c9d3a8" : "#d9dcb4", 0.7);
      else if (nt === "arbusto" && solo === "terra") por(z % 4 ? "abobora" : "milho", x, z, r * 6.28);
      else if (nt === "arbusto") plantar(r < 0.3 ? "Bush_Common_Flowers" : r < 0.6 ? "Plant_7_Big" : "Bush_Common", x, z, 0.52, 10, "#d6d8ba");
      else if (nt === "pedra" && r < 0.3) por("toco", x, z, r * 20);
      else if (nt === "pedra") plantar(`Rock_Medium_${1 + Math.floor(r * 3)}`, x, z, 0.32, 10, "#d6d3c8", 0, 1.7);
      if (solo !== "grama" || p || mv) continue;
      // Capim em tufos: mais denso onde o sorteio "grande" manda, ralo no resto.
      const mancha = acaso(Math.floor(x / 4), Math.floor(z / 4), 7), quantos = nt === "pedra" ? 1 : mancha < 0.35 ? 1 : mancha < 0.7 ? 2 : 3;
      for (let i = 0; i < quantos; i++) plantar(acaso(x, z, 30 + i) < 0.75 ? "Grass_Common_Short" : "Grass_Wispy_Short", x, z, 0.3, 40 + i * 5, mancha > 0.5 ? "#aebb83" : "#c3c08a", 1);
      if (!nt && acaso(x, z, 60) < 0.025) plantar("Flower_3_Group", x, z, 0.24, 61, "#e2dcc4", 0.8);
      if (!nt && acaso(x, z, 70) < 0.02) plantar("Plant_1", x, z, 0.4, 71, "#dde3bd", 0.8);
    }

    g.add(this.chao.pedaco(a * TC, b * TC, TC));
    for (const [lista, partes] of [[pecas, this.pecas], [plantas, this.plantas]] as const) for (const [tipo, itens] of lista) for (const q of partes[tipo] ?? []) {
      const malha = new InstancedMesh(q.geo, q.mat, itens.length);
      itens.forEach((t, i) => { malha.setMatrixAt(i, t.m); malha.setColorAt(i, t.cor); });
      malha.castShadow = q.sombra; malha.receiveShadow = true;
      g.add(malha);
    }
    return g;
  }

  /** Escolhe para onde o móvel olha: de costas para a parede, virado para a rua ou para a televisão. */
  private mobiliar(tipo: string, x: number, z: number, por: (t: string, x: number, z: number, giro: number) => void) {
    const { camadas: c } = this.mapa, [l, f] = OCUPA[tipo] ?? [1, 1], muro = (i: number, j: number) => ["parede", "janela", "porta"].includes(this.tipo(c.paredes, i, j));
    if (tipo === "carro") {
      const deitado = this.tipo(c.moveis, x + 2, z) === "resto" && this.tipo(c.moveis, x + 3, z) === "resto";
      const giro = (deitado ? Math.PI / 2 : 0) + (acaso(x, z, 90) < 0.5 ? Math.PI : 0) + (acaso(x, z, 91) - 0.5) * 0.08;
      return por(`carro_${(x + z) % 3}`, x + (deitado ? 2 : 1), z + (deitado ? 1 : 2), giro);
    }
    let giro = 0, px = x + l / 2, pz = z + f / 2;
    if (tipo === "poste" || tipo === "banco") giro = this.tipo(c.chao, x, z + 1) === "asfalto" || this.tipo(c.chao, x, z + 2) === "asfalto" ? 0 : Math.PI;
    else if (tipo === "sofa" || tipo === "poltrona") {
      let perto = 99;
      for (let j = -6; j <= 6; j++) for (let i = -6; i <= 6; i++) if (this.tipo(c.moveis, x + i, z + j) === "tv" && Math.abs(i) + Math.abs(j) < perto) {
        perto = Math.abs(i) + Math.abs(j);
        giro = l > 1 || Math.abs(j) >= Math.abs(i) ? (j > 0 ? 0 : Math.PI) : i > 0 ? Math.PI / 2 : -Math.PI / 2;
      }
    } else if (tipo !== "mesa" && tipo !== "centro" && !SOLTOS.has(tipo)) {
      const v = COSTAS.find(([i, j]) => muro(x + (i > 0 ? l * i : i), z + (j > 0 ? f * j : j)));
      if (v) {
        giro = v[2];
        // A parede tem 20 cm e fica no meio do bloco dela: sobra espaço para encostar o móvel.
        const recua = l * f > 1 ? 0.3 : 0.9 - (ENCOSTA[tipo] ?? 0.48);
        px += v[0] * recua; pz += v[1] * recua;
      }
    }
    por(tipo, px, pz, giro);
  }
}
