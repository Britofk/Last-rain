/** Raio, em metros, em que os Ocos escutam cada ação. */
export const BARULHO = { agachado: 1.2, andar: 5, correr: 12, pular: 6, transpor: 5, moita: 3.5, porta: 4, golpe: 7, esquiva: 5, batida: 10, vidro: 20, vasculhar: 2.5, cacos: 6, grito: 25 };

/** Quanto do alcance da visão dos Ocos vale contra o jogador. */
export const VISIVEL = { emPe: 1, agachado: 0.55, /** Dentro da moita, só quem está colado percebe. */ naMoita: 0.13 };

export interface TipoOco { nome: string; modelo: string; vida: number; velocidade: number; dano: number; grita: boolean }
/** A posição na lista é o "tipo" enviado ao navegador. */
export const OCOS: readonly TipoOco[] = [
  { nome: "Comum", modelo: "OcoComum", vida: 60, velocidade: 0.9, dano: 10, grita: false },
  { nome: "Encharcado", modelo: "OcoEncharcado", vida: 90, velocidade: 0.8, dano: 15, grita: false },
  { nome: "Gritador", modelo: "OcoComum", vida: 40, velocidade: 1.2, dano: 6, grita: true },
];
export const OCO = { comum: 0, encharcado: 1, gritador: 2 } as const;

/** Soco do jogador, até existirem armas. */
export const SOCO = { dano: 20, alcance: 1.5, meiaAbertura: 0.95, atraso: 0.2, intervalo: 0.5, empurrao: 0.4, /** Dano contra porta e vidro. */ quebra: 25,
  /** Quem bate de novo dentro deste tempo continua a sequência: soco, soco com a outra mão e empurrão. */ sequencia: 1.1 };
/** Terceiro golpe da sequência: fere pouco, mas joga os Ocos no chão. */
export const EMPURRAO = { dano: 8, alcance: 1.7, meiaAbertura: 1.1, atraso: 0.25, intervalo: 0.9, /** Metros que o Oco voa, e por quanto tempo. */ longe: 1.5, voo: 0.45, /** Segundos até ficar de pé. */ caido: 2.4 };
/** Rolamento para onde se anda, ou um salto curto sem dar as costas. */
export const DESVIO = { rolar: 0, recuo: 1, esquerda: 2, direita: 3 } as const;
/** Esquiva: rápida e curta. Enquanto dura "livre", nenhuma mordida acerta. */
export const ESQUIVA = { duracao: 0.7, livre: 0.5, velocidade: 5.2, intervalo: 0.9, /** Recuo e lados andam menos que o rolamento. */ curta: 0.65,
  /** Segundos depois de um golpe em que o corpo ainda encara o inimigo. */ briga: 1.2 };
/** Velocidade da esquiva, em metros por segundo, no instante t. */
export const velocidadeEsquiva = (t: number, tipo: number = DESVIO.rolar): number => ESQUIVA.velocidade * (tipo === DESVIO.rolar ? 1 : ESQUIVA.curta) * (1 - (0.45 * t) / ESQUIVA.duracao);
export const MORDIDA = { alcance: 1.05, alcanceFinal: 1.4, atraso: 0.4, intervalo: 1.5 };
/** Pancada de um Oco em porta ou janela. */
export const BATIDA = { dano: 5, intervalo: 1.2 };

/** Fôlego, de 0 a 100. Valores por segundo ou por ação. */
export const FOLEGO = { correr: 6, pular: 5, transpor: 6, golpe: 4, esquiva: 10, parado: 9, andando: 5, /** Sem fôlego, só volta a correr a partir daqui. */ recuperado: 25 };
export const AGACHADO_VELOCIDADE = 0.95;

/** Cortes ao passar por uma janela com cacos. */
export const CACOS = { chance: 0.6, dano: 6, /** Pontos de vida perdidos sangrando, um por segundo. */ sangra: 8 };

/** Diferença entre dois ângulos, de 0 a π. */
export const entreAngulos = (a: number, b: number): number => Math.abs(Math.atan2(Math.sin(a - b), Math.cos(a - b)));
