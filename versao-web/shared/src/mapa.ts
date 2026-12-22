import { RAIO_CORPO } from "./constantes.ts";

export interface Peca {
  id: number;
  tipo: string;
  bloqueia: boolean;
  /** Parede, porta, janela ou cerca: ocupa só uma faixa no meio do bloco. */
  fina: boolean;
  /** Moita: dá para entrar e sumir de vista. */
  esconde: boolean;
  /** Bloqueia quem anda, mas dá para passar por cima. */
  pulavel: boolean;
  bloqueiaVisao: boolean;
  destrutivel: boolean;
  vida: number;
  interacao: string;
  tabelaDeSaque: string;
}

export interface Zona { nome: string; tipo: string; x: number; z: number; largura: number; fundo: number; /** Quantos Ocos surgem (zonas "ocos"). */ quantidade: number; /** Cor das paredes (zonas "interior"). */ cor: string; /** Outras propriedades da zona no Tiled. */ props: Record<string, unknown> }

export const CAMADAS = ["chao", "paredes", "moveis", "natureza"] as const;
export type Camada = (typeof CAMADAS)[number];

export interface Mapa {
  largura: number;
  fundo: number;
  pecas: Record<number, Peca>;
  camadas: Record<Camada, number[]>;
  zonas: Zona[];
  /** 1 = bloqueia passagem. Índice: z * largura + x. */
  solido: number[];
  /** 1 = sólido por cima do qual se passa. */
  pulavel: number[];
  /** 1 = tapa a visão. */
  opaco: number[];
  /** 1 = ocupa só uma faixa no meio do bloco. */
  fina: number[];
  /** 1 = moita. */
  moita: number[];
}

/* Formato dos arquivos do Tiled, só o que usamos. */
interface PropTiled { name: string; value: unknown }
export interface ConjuntoTiled { tiles?: { id: number; type?: string; class?: string; properties?: PropTiled[] }[] }
interface ObjetoTiled { name: string; type?: string; class?: string; x: number; y: number; width: number; height: number; properties?: PropTiled[] }
export interface MapaTiled {
  width: number; height: number; tilewidth: number;
  tilesets: { firstgid: number; source?: string }[];
  layers: { name: string; type: string; data?: unknown; objects?: ObjetoTiled[] }[];
}

/** O Tiled guarda giro e espelhamento nos bits altos do número da peça. */
const SEM_GIRO = 0x0fffffff;

export function lerMapa(tiled: MapaTiled, conjunto: ConjuntoTiled): Mapa {
  const { width: largura, height: fundo } = tiled;
  const primeiro = tiled.tilesets[0]?.firstgid ?? 1;
  const pecas: Record<number, Peca> = {};
  for (const t of conjunto.tiles ?? []) {
    const p = Object.fromEntries((t.properties ?? []).map((x) => [x.name, x.value]));
    const id = t.id + primeiro;
    pecas[id] = {
      id,
      tipo: t.type || t.class || "",
      bloqueia: p.bloqueia === true,
      fina: p.fina === true,
      esconde: p.esconde === true,
      pulavel: p.pulavel === true,
      bloqueiaVisao: p.bloqueia_visao === true,
      destrutivel: p.destrutivel === true,
      vida: Number(p.vida ?? 0),
      interacao: String(p.interacao ?? ""),
      tabelaDeSaque: String(p.tabela_de_saque ?? ""),
    };
  }

  const camadas = {} as Record<Camada, number[]>;
  const vazio = () => new Array<number>(largura * fundo).fill(0);
  const solido = vazio(), pulavel = vazio(), opaco = vazio(), fina = vazio(), moita = vazio();
  for (const nome of CAMADAS) {
    const c = tiled.layers.find((l) => l.name === nome && l.type === "tilelayer");
    if (!c) throw new Error(`O mapa não tem a camada "${nome}".`);
    if (!Array.isArray(c.data) || c.data.length !== largura * fundo)
      throw new Error(`Camada "${nome}" inválida: no Tiled, use o formato CSV e mapa de tamanho fixo.`);
    camadas[nome] = c.data.map((gid: number, i: number) => {
      const id = gid & SEM_GIRO;
      if (id && !pecas[id]) throw new Error(`Peça ${id} desconhecida na camada "${nome}".`);
      if (id && pecas[id].bloqueia) {
        // Duas peças no mesmo bloco: só dá para pular se todas deixarem.
        pulavel[i] = pecas[id].pulavel && (!solido[i] || pulavel[i]) ? 1 : 0;
        solido[i] = 1;
      }
      if (id && pecas[id].bloqueiaVisao) opaco[i] = 1;
      if (id && pecas[id].fina) fina[i] = 1;
      if (id && pecas[id].esconde) moita[i] = 1;
      return id;
    });
  }

  const px = tiled.tilewidth;
  const propsDe = (o: ObjetoTiled) => Object.fromEntries((o.properties ?? []).map((p) => [p.name, p.value]));
  const zonas = (tiled.layers.find((l) => l.name === "zonas")?.objects ?? []).map((o) => ({
    nome: o.name, tipo: o.type || o.class || "",
    x: o.x / px, z: o.y / px, largura: o.width / px, fundo: o.height / px,
    quantidade: Number(o.properties?.find((p) => p.name === "quantidade")?.value ?? 0),
    cor: String(o.properties?.find((p) => p.name === "cor")?.value ?? "#cdbb97"),
    props: propsDe(o),
  }));
  return { largura, fundo, pecas, camadas, zonas, solido, pulavel, opaco, fina, moita };
}

export type Grade = Pick<Mapa, "largura" | "fundo" | "solido"> & Partial<Pick<Mapa, "pulavel" | "opaco" | "fina" | "moita">>;

export function blocoSolido(m: Grade, bx: number, bz: number): boolean {
  return bx < 0 || bz < 0 || bx >= m.largura || bz >= m.fundo || m.solido[bz * m.largura + bx] === 1;
}

/** Meia espessura das paredes finas, em metros. */
const MEIA_PAREDE = 0.1;
/** O quadrado de meio lado r em (x, z) encosta na parede fina deste bloco? */
function tocaFina(m: Grade, bx: number, bz: number, x: number, z: number, r: number): boolean {
  const dx = x - bx - 0.5, dz = z - bz - 0.5, e = MEIA_PAREDE + r, f = (a: number, b: number) => a >= 0 && b >= 0 && a < m.largura && b < m.fundo && m.fina![b * m.largura + a] === 1;
  if (Math.abs(dx) < e && Math.abs(dz) < e) return true;
  // Braços da parede até os blocos vizinhos que também são parede.
  if (Math.abs(dz) < e && (dx > 0 ? f(bx + 1, bz) : f(bx - 1, bz))) return true;
  return Math.abs(dx) < e && (dz > 0 ? f(bx, bz + 1) : f(bx, bz - 1));
}

/** O corpo (um quadrado de lado 2 × raio) cabe nesta posição? */
export function cabe(m: Grade, x: number, z: number, raio = RAIO_CORPO): boolean {
  for (let bz = Math.floor(z - raio); bz <= Math.floor(z + raio); bz++)
    for (let bx = Math.floor(x - raio); bx <= Math.floor(x + raio); bx++)
      if (blocoSolido(m, bx, bz) && !(m.fina?.[bz * m.largura + bx] && !tocaFina(m, bx, bz, x, z, raio))) return false;
  return true;
}

/** Um corpo deste raio consegue ir em linha reta de um ponto ao outro? */
export function linhaLivre(m: Grade, x0: number, z0: number, x1: number, z1: number, raio = RAIO_CORPO): boolean {
  const n = Math.ceil(Math.hypot(x1 - x0, z1 - z0) / 0.25);
  for (let i = 1; i <= n; i++) if (!cabe(m, x0 + ((x1 - x0) * i) / n, z0 + ((z1 - z0) * i) / n, raio)) return false;
  return true;
}

/**
 * Bloco livre que representa uma posição. Quem está encostado numa parede fina está dentro do bloco dela;
 * aqui vale o bloco vizinho do lado certo da parede.
 */
export function blocoLivre(m: Grade, x: number, z: number): { x: number; z: number } {
  const bx = Math.floor(x), bz = Math.floor(z);
  if (!blocoSolido(m, bx, bz)) return { x: bx, z: bz };
  let melhor = { x: bx, z: bz }, d = Infinity;
  for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
    const k = Math.hypot(bx + i + 0.5 - x, bz + j + 0.5 - z);
    if (k < d && !blocoSolido(m, bx + i, bz + j) && linhaLivre(m, x, z, bx + i + 0.5, bz + j + 0.5, 0.05)) { d = k; melhor = { x: bx + i, z: bz + j }; }
  }
  return melhor;
}

/** Dá para enxergar de um ponto ao outro? Só parede e porta fechada tapam. */
export function visaoLivre(m: Grade, x0: number, z0: number, x1: number, z1: number): boolean {
  const n = Math.ceil(Math.hypot(x1 - x0, z1 - z0) / 0.1);
  for (let i = 1; i < n; i++) {
    const x = x0 + ((x1 - x0) * i) / n, z = z0 + ((z1 - z0) * i) / n, bx = Math.floor(x), bz = Math.floor(z), b = bz * m.largura + bx;
    if (m.opaco?.[b] === 1 && !(m.fina?.[b] && !tocaFina(m, bx, bz, x, z, 0))) return false;
  }
  return true;
}

export const dentroDaZona = (o: Zona, x: number, z: number): boolean =>
  x >= o.x && x < o.x + o.largura && z >= o.z && z < o.z + o.fundo;
