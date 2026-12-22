import type { Comando } from "./movimento.ts";

export const ACAO = { parado: 0, andar: 1, correr: 2, pular: 3, agachado: 4, andarAgachado: 5, transpor: 6, caido: 7, esquivar: 8, derrubado: 9 } as const;

/** O que o navegador manda ao entrar. */
export interface OpcoesEntrada { nome: string; personagem: string }
/** Nome da mensagem → conteúdo. O navegador só envia intenção, nunca posição. */
export interface MensagensDoJogador { mover: Comando; pular: null; esquivar: null; atacar: { direcao: number }; /** Bloco da porta ou janela que a dica mostra. */ interagir: { bloco: number } | null; renascer: { personagem: string };
  /** Abre o móvel. */ vasculhar: { bloco: number }; /** Do móvel (ou do chão, sem bloco) para a mochila; sem item, tudo. */ pegar: { bloco?: number; item?: string }; /** Para o móvel, ou para o chão. */ largar: { bloco?: number; item: string };
  /** Come, bebe, trata a ferida ou empunha. */ usar: { item: string }; fabricar: { receita: string } }

/** O estado como o navegador o enxerga. */
export interface ItemVisto { tipo: string; usos: number; x: number; z: number }
export interface JogadorVisto { nome: string; personagem: string; x: number; z: number; direcao: number; acao: number; conectado: boolean;
  /** Altura do pulo. */ y: number; vida: number; vidaMaxima: number; folego: number; sangrando: boolean; /** Dentro de uma moita, sem ser visto. */ escondido: boolean;
  /** Contadores: cada aumento toca a animação uma vez. */ golpes: number; /** Qual golpe da sequência: 0 e 1 socos, 2 empurrão, 3 corte, 4 estocada. */ golpe: number; feridas: number; travessias: number; esquivas: number; /** Tipo da última esquiva (ver DESVIO). */ desvio: number; gestos: number;
  /** O corpo já se levantou como Oco. */ virou: boolean;
  comida: number; agua: number; doente: boolean; curando: boolean; itens: Colecao<ItemVisto>; mao: string; quebras: number; /** Ver TAREFA. */ tarefa: number; tarefaDura: number; tarefaEm: number }
export interface OcoVisto { tipo: number; origem: string; x: number; z: number; direcao: number; acao: number; vivo: boolean; golpes: number; feridas: number; gritos: number; travessias: number; /** Está atrás de alguém. */ cacando: boolean }
/** Porta ou janela. A chave é o número do bloco. */
export interface ObjetoVisto { estado: number; /** Pancadas recebidas. */ batidas: number }
export interface Colecao<T> { forEach(f: (v: T, id: string) => void): void; get(id: string): T | undefined; size: number }
export interface EstadoVisto { tick: number; jogadores: Colecao<JogadorVisto>; ocos: Colecao<OcoVisto>; objetos: Colecao<ObjetoVisto>; recipientes: Colecao<{ itens: Colecao<ItemVisto> }>; chao: Colecao<ItemVisto>; /** Personagens mortos neste mundo, separados por vírgula. */ mortos: string }

export interface InfoSala { existe: boolean; cheia: boolean; ocupados: string[] }
