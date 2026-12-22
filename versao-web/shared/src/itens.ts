import { visaoLivre, type Mapa } from "./mapa.ts";
import type { Personagem } from "./personagens.ts";

/** Golpe com arma na mão. Os mesmos campos do soco (ver SOCO), mais o que só arma tem. */
export interface Arma {
  dano: number; alcance: number; meiaAbertura: number; atraso: number; intervalo: number; empurrao: number;
  /** Dano contra porta e vidro. */ quebra: number;
  /** Quantos Ocos o golpe pega de uma vez. */ alvos: number;
  /** Fôlego por golpe. */ folego: number;
  /** Estocada em vez de golpe em arco. */ ponta?: boolean;
}
export type TipoItem = "comida" | "bebida" | "cura" | "arma" | "material" | "mochila";
export interface DefItem {
  nome: string; tipo: TipoItem; /** Quilos. */ peso: number;
  /** Quanto enche, de 0 a 100. Pode ser negativo: comida salgada dá sede. */ comida?: number; agua?: number;
  /** Vida recuperada aos poucos. */ vida?: number;
  /** Água da torneira: quem bebe adoece por estes segundos. */ doenca?: number;
  /** O que sobra depois de usar. */ sobra?: string;
  /** Vezes que dá para usar. Nas armas, golpes certeiros até quebrar. */ usos?: number;
  arma?: Arma; nota?: string;
}

const golpe = (dano: number, alcance: number, intervalo: number, folego: number, a: Partial<Arma> = {}): Arma =>
  ({ dano, alcance, intervalo, folego, meiaAbertura: 0.95, atraso: 0.28, empurrao: 0.5, quebra: 25, alvos: 1, ...a });

export const ITENS: Record<string, DefItem> = {
  feijao: { nome: "Feijão em lata", tipo: "comida", peso: 0.5, comida: 34, agua: 4 },
  sardinha: { nome: "Sardinha em lata", tipo: "comida", peso: 0.2, comida: 20, agua: -5 },
  pao: { nome: "Pão amanhecido", tipo: "comida", peso: 0.3, comida: 22, agua: -4 },
  biscoito: { nome: "Biscoito", tipo: "comida", peso: 0.1, comida: 10, agua: -3 },
  chocolate: { nome: "Chocolate", tipo: "comida", peso: 0.1, comida: 14 },
  amendoim: { nome: "Pasta de amendoim", tipo: "comida", peso: 0.4, comida: 14, agua: -3, usos: 3 },
  maca: { nome: "Maçã", tipo: "comida", peso: 0.2, comida: 10, agua: 6 },
  banana: { nome: "Banana", tipo: "comida", peso: 0.2, comida: 12, agua: 3 },
  cenoura: { nome: "Cenoura", tipo: "comida", peso: 0.1, comida: 8, agua: 3 },
  milho: { nome: "Milho", tipo: "comida", peso: 0.3, comida: 14, agua: 2 },
  cogumelo: { nome: "Cogumelo", tipo: "comida", peso: 0.1, comida: 7, agua: 1 },
  agua: { nome: "Garrafa de água", tipo: "bebida", peso: 0.6, agua: 40, sobra: "garrafa" },
  agua_suja: { nome: "Água da torneira", tipo: "bebida", peso: 0.6, agua: 40, doenca: 40, sobra: "garrafa", nota: "Adoece. Ferva antes de beber." },
  refrigerante: { nome: "Refrigerante", tipo: "bebida", peso: 0.35, agua: 22, comida: 4 },
  leite: { nome: "Leite em caixa", tipo: "bebida", peso: 1, agua: 28, comida: 12 },
  pano: { nome: "Tira de pano", tipo: "cura", peso: 0.1, vida: 6, nota: "Estanca o sangue." },
  curativo: { nome: "Curativo", tipo: "cura", peso: 0.1, vida: 22, nota: "Estanca o sangue." },
  kit: { nome: "Kit de primeiros socorros", tipo: "cura", peso: 1, vida: 45, usos: 3, nota: "Estanca o sangue." },
  faca: { nome: "Faca", tipo: "arma", peso: 0.3, usos: 25, arma: golpe(34, 1.45, 0.55, 3, { ponta: true, atraso: 0.2, meiaAbertura: 0.7, empurrao: 0.2, quebra: 15 }) },
  martelo: { nome: "Martelo", tipo: "arma", peso: 0.9, usos: 45, arma: golpe(32, 1.55, 0.65, 4) },
  frigideira: { nome: "Frigideira", tipo: "arma", peso: 1.2, usos: 40, arma: golpe(28, 1.55, 0.7, 4, { empurrao: 0.9 }) },
  rolo: { nome: "Rolo de massa", tipo: "arma", peso: 0.6, usos: 22, arma: golpe(26, 1.55, 0.6, 4) },
  violao: { nome: "Violão", tipo: "arma", peso: 1.8, usos: 8, arma: golpe(42, 1.9, 0.95, 7, { alvos: 2, empurrao: 1.2, atraso: 0.35 }) },
  enxada: { nome: "Enxada", tipo: "arma", peso: 1.7, usos: 32, arma: golpe(40, 1.95, 0.9, 6, { alvos: 2, atraso: 0.34 }) },
  pa: { nome: "Pá", tipo: "arma", peso: 1.8, usos: 38, arma: golpe(42, 1.95, 0.95, 6, { alvos: 2, empurrao: 0.9, atraso: 0.35 }) },
  machado: { nome: "Machado", tipo: "arma", peso: 2, usos: 45, arma: golpe(60, 1.8, 0.95, 7, { atraso: 0.35, quebra: 50 }) },
  taco: { nome: "Taco com arame", tipo: "arma", peso: 1.4, usos: 30, arma: golpe(46, 1.8, 0.8, 5, { alvos: 2, empurrao: 0.8, atraso: 0.32 }) },
  serra: { nome: "Taco com serra", tipo: "arma", peso: 2.2, usos: 26, arma: golpe(62, 1.85, 0.95, 7, { alvos: 2, atraso: 0.35, quebra: 35 }) },
  lanca: { nome: "Lança improvisada", tipo: "arma", peso: 1.3, usos: 16, arma: golpe(50, 2.3, 0.8, 5, { ponta: true, meiaAbertura: 0.5, atraso: 0.25, quebra: 15 }) },
  garrafa: { nome: "Garrafa vazia", tipo: "material", peso: 0.1 },
  madeira: { nome: "Madeira", tipo: "material", peso: 1.2 },
  sucata: { nome: "Sucata de metal", tipo: "material", peso: 0.9 },
  mochila: { nome: "Mochila", tipo: "mochila", peso: 0.8, nota: "Aumenta em 6 kg o que se carrega." },
};
export type IdItem = string;

export interface Receita { id: string; nome: string; usa: Record<string, number>; faz: string; quantos?: number; /** Peças do mapa que precisam estar ao lado. */ perto?: string[]; onde?: string; segundos: number }
export const RECEITAS: readonly Receita[] = [
  { id: "encher", nome: "Encher na torneira", usa: { garrafa: 1 }, faz: "agua_suja", perto: ["pia", "lavatorio", "banheira"], onde: "ao lado de uma pia ou banheira", segundos: 2 },
  { id: "ferver", nome: "Ferver a água", usa: { agua_suja: 1 }, faz: "agua", perto: ["fogueira", "fogao"], onde: "ao lado de um fogão ou fogueira", segundos: 5 },
  { id: "curativo", nome: "Fazer curativo", usa: { pano: 2 }, faz: "curativo", segundos: 3 },
  { id: "lanca", nome: "Montar lança", usa: { madeira: 1, faca: 1, pano: 1 }, faz: "lanca", segundos: 4 },
  { id: "serra", nome: "Montar taco com serra", usa: { madeira: 1, sucata: 2, pano: 1 }, faz: "serra", segundos: 5 },
];

type Tabela = { /** Chance de não ter nada. */ vazio: number; de: number; ate: number; itens: Record<string, number> };
/** Quanto maior o número, mais comum. As chaves são o "tabela_de_saque" das peças no Tiled. */
export const SAQUE: Record<string, Tabela> = {
  cozinha: { vazio: 0.15, de: 1, ate: 4, itens: { feijao: 7, sardinha: 6, pao: 4, biscoito: 5, amendoim: 2, maca: 4, banana: 3, cenoura: 3, leite: 3, refrigerante: 4, agua: 6, garrafa: 4, faca: 2, frigideira: 2, rolo: 2, pano: 2 } },
  quarto: { vazio: 0.3, de: 1, ate: 3, itens: { pano: 9, chocolate: 3, biscoito: 2, curativo: 2, mochila: 2, violao: 1.2, agua: 2, taco: 0.6 } },
  sala: { vazio: 0.35, de: 1, ate: 2, itens: { biscoito: 4, chocolate: 4, refrigerante: 4, pano: 4, violao: 1.5, garrafa: 2, taco: 0.6 } },
  banheiro: { vazio: 0.2, de: 1, ate: 3, itens: { curativo: 7, pano: 6, kit: 1.5, garrafa: 2 } },
  lavanderia: { vazio: 0.25, de: 1, ate: 3, itens: { pano: 10, garrafa: 3, martelo: 1 } },
  galpao: { vazio: 0.25, de: 1, ate: 3, itens: { madeira: 6, sucata: 6, pano: 3, martelo: 1.5, enxada: 1.2, pa: 1.2, garrafa: 3, feijao: 2, agua: 1.5 } },
  ferramentas: { vazio: 0, de: 2, ate: 4, itens: { martelo: 4, sucata: 6, madeira: 5, pa: 2, enxada: 2, machado: 1.2, pano: 3, serra: 0.6 } },
  lenha: { vazio: 0, de: 2, ate: 4, itens: { madeira: 10, machado: 1, cogumelo: 2 } },
  acampamento: { vazio: 0, de: 3, ate: 5, itens: { agua: 5, feijao: 5, sardinha: 4, chocolate: 3, curativo: 3, mochila: 2.5, faca: 2.5, machado: 1.5, kit: 1 } },
  carro: { vazio: 0.35, de: 1, ate: 3, itens: { agua: 4, refrigerante: 4, biscoito: 4, pano: 4, kit: 1.5, sucata: 4, martelo: 1.5, taco: 1, mochila: 1 } },
  lixo: { vazio: 0.3, de: 1, ate: 3, itens: { garrafa: 9, sucata: 6, pano: 4, sardinha: 2, madeira: 3 } },
  bolsos: { vazio: 0.7, de: 1, ate: 1, itens: { pano: 6, biscoito: 3, chocolate: 2, garrafa: 2, curativo: 1.5, faca: 0.8, sucata: 2 } },
};
export function sortearSaque(tabela: string, sorte: () => number = Math.random): string[] {
  const t = SAQUE[tabela];
  if (!t || sorte() < t.vazio) return [];
  const l = Object.entries(t.itens), total = l.reduce((s, [, p]) => s + p, 0), n = t.de + Math.floor(sorte() * (t.ate - t.de + 1));
  return Array.from({ length: n }, () => { let r = sorte() * total; for (const [id, p] of l) if ((r -= p) < 0) return id; return l[0][0]; });
}
/** O que cada um traz no bolso ao entrar no mundo. */
export const COMECO: Record<string, string[]> = { dandara: ["agua", "biscoito", "curativo", "curativo"], tonho: ["agua", "biscoito", "martelo"], jade: ["agua", "chocolate", "mochila"], caio: ["agua", "biscoito", "sucata", "faca"] };

export const usosDe = (tipo: string): number => ITENS[tipo]?.usos ?? 1;
type Coisa = { tipo: string };
export const pesoDe = (itens: Iterable<Coisa>): number => { let s = 0; for (const i of itens) s += ITENS[i.tipo]?.peso ?? 0; return Math.round(s * 100) / 100; };
/** Uma mochila só: a segunda não soma. */
export const cargaMaxima = (p: Pick<Personagem, "carga">, itens: Iterable<Coisa>): number => { for (const i of itens) if (i.tipo === "mochila") return p.carga + 6; return p.carga; };

/** Fome e sede vão de 100 (satisfeito) a 0. Um dia do jogo tem 40 minutos. */
export const CORPO = {
  /** Pontos por segundo, parado ou andando. */ fome: 100 / (55 * 60), sede: 100 / (35 * 60), /** Correndo gasta mais. */ correndo: 1.8,
  /** Abaixo disso, cansa mais e não se recupera. */ baixo: 25, /** Acima disso, a vida volta devagar. */ bem: 50, /** Segundos por ponto de vida, bem alimentado. */ volta: 8,
  /** Segundos por ponto de vida perdido, com o medidor zerado. */ semComida: 10, semAgua: 6, doente: 4,
  /** Segundos por ponto de vida ao se tratar. */ cura: 0.4,
};

export const TAREFA = { nenhuma: 0, vasculhar: 1, comer: 2, beber: 3, curar: 4, fabricar: 5 } as const;
/** Segundos que cada coisa leva. Andar interrompe. */
export const DEMORA = { vasculhar: 1.6, comer: 2, beber: 1.6, curar: 3 };

export const ALCANCE_ITEM = 1.6;
export interface Recipiente { bloco: number; x: number; z: number; tipo: string; tabela: string; /** Blocos que o móvel ocupa. */ blocos: number[] }
export const NOME_MOVEL: Record<string, string> = {
  caixa: "Caixa", criado: "Criado-mudo", armario: "Armário", estante: "Estante", geladeira: "Geladeira", fogao: "Fogão", pia: "Pia", balcao: "Balcão", lavatorio: "Lavatório", lavadora: "Lavadora", secadora: "Secadora",
  carro: "Carro", lixeira: "Lixeira", barraca: "Barraca", barril: "Barril", caixote: "Caixote", bancada: "Bancada", lenha: "Pilha de lenha",
};

/** Móveis com tabela de saque. Os blocos "resto" encostados fazem parte do móvel. */
export function listarRecipientes(m: Mapa): Recipiente[] {
  const l: Recipiente[] = [], de = (b: number) => m.pecas[m.camadas.moveis[b]];
  m.camadas.moveis.forEach((id, bloco) => {
    const p = m.pecas[id];
    if (p?.interacao !== "vasculhar" || !p.tabelaDeSaque) return;
    const blocos = [bloco], x = bloco % m.largura, z = (bloco - x) / m.largura;
    for (let i = 0; i < blocos.length; i++) for (const d of [1, -1, m.largura, -m.largura]) {
      const b = blocos[i] + d, bx = b % m.largura, bz = (b - bx) / m.largura;
      if (de(b)?.tipo === "resto" && !blocos.includes(b) && bx >= x && bz >= z && bx < x + 4 && bz < z + 4) blocos.push(b);
    }
    l.push({ bloco, x, z, tipo: p.tipo, tabela: p.tabelaDeSaque, blocos });
  });
  return l;
}
/** Distância até a beirada do móvel, ou null se há parede no meio ou está longe demais. */
export function alcancaMovel(m: Mapa, blocos: number[], x: number, z: number): { d: number; x: number; z: number } | null {
  let melhor: { d: number; x: number; z: number } | null = null;
  for (const b of blocos) {
    const bx = b % m.largura, bz = (b - bx) / m.largura, d = Math.hypot(Math.max(bx - x, 0, x - bx - 1), Math.max(bz - z, 0, z - bz - 1));
    if (d <= 0.95 && (!melhor || d < melhor.d) && visaoLivre(m, x, z, bx + 0.5, bz + 0.5)) melhor = { d, x: bx + 0.5, z: bz + 0.5 };
  }
  return melhor;
}
export function recipientePerto(m: Mapa, lista: Recipiente[], x: number, z: number, direcao: number): { r: Recipiente; nota: number } | null {
  let melhor: { r: Recipiente; nota: number } | null = null;
  for (const r of lista) {
    if (Math.abs(r.x - x) > 6 || Math.abs(r.z - z) > 6) continue;
    const a = alcancaMovel(m, r.blocos, x, z);
    if (!a) continue;
    const dx = a.x - x, dz = a.z - z, h = Math.hypot(dx, dz) || 1, nota = h + (1 - (dx * Math.sin(direcao) + dz * Math.cos(direcao)) / h) * 0.6;
    if (!melhor || nota < melhor.nota) melhor = { r, nota };
  }
  return melhor;
}
/** Há uma destas peças ao lado? */
export function pertoDePeca(m: Mapa, tipos: readonly string[], x: number, z: number): boolean {
  for (let bz = Math.floor(z) - 2; bz <= z + 2; bz++) for (let bx = Math.floor(x) - 2; bx <= x + 2; bx++) {
    const b = bz * m.largura + bx;
    if (bx >= 0 && bz >= 0 && bx < m.largura && bz < m.fundo && tipos.includes(m.pecas[m.camadas.moveis[b]]?.tipo) && alcancaMovel(m, [b], x, z)) return true;
  }
  return false;
}
/** Item no chão: perto e sem parede no meio. */
export const alcancaChao = (m: Mapa, i: { x: number; z: number }, x: number, z: number): boolean => Math.hypot(i.x - x, i.z - z) <= ALCANCE_ITEM && visaoLivre(m, x, z, i.x, i.z);
