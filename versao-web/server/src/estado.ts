import { schema, t, type SchemaType } from "@colyseus/schema";

/** Um item, no bolso de alguém, num móvel ou no chão. */
export const Item = schema({ tipo: t.string(), usos: t.uint8().default(1), /** Só no chão. */ x: t.float32().default(0), z: t.float32().default(0) }, "Item");
export type Item = SchemaType<typeof Item>;
/** Móvel já vasculhado. Antes disso, ninguém recebe o que há dentro. */
export const Recipiente = schema({ itens: t.map(Item) }, "Recipiente");
export type Recipiente = SchemaType<typeof Recipiente>;

export const Jogador = schema({
  nome: t.string(),
  personagem: t.string(),
  x: t.float32(),
  y: t.float32().default(0),
  z: t.float32(),
  direcao: t.float32(),
  acao: t.uint8(),
  conectado: t.boolean(),
  vida: t.uint8(),
  vidaMaxima: t.uint8(),
  golpes: t.uint8().default(0),
  golpe: t.uint8().default(0),
  feridas: t.uint8().default(0),
  travessias: t.uint8().default(0),
  esquivas: t.uint8().default(0),
  desvio: t.uint8().default(0),
  gestos: t.uint8().default(0),
  folego: t.uint8().default(100),
  sangrando: t.boolean().default(false),
  escondido: t.boolean().default(false),
  virou: t.boolean().default(false),
  comida: t.uint8().default(100),
  agua: t.uint8().default(100),
  doente: t.boolean().default(false),
  curando: t.boolean().default(false),
  itens: t.map(Item),
  /** Chave do item na mão, ou vazio. */
  mao: t.string().default(""),
  quebras: t.uint8().default(0),
  tarefa: t.uint8().default(0),
  /** Duração da tarefa, em tiques, e quando começou. */
  tarefaDura: t.uint16().default(0),
  tarefaEm: t.uint32().default(0),
}, "Jogador");
export type Jogador = SchemaType<typeof Jogador>;

export const Oco = schema({
  tipo: t.uint8(),
  /** Personagem que virou este Oco, ou vazio. */
  origem: t.string().default(""),
  x: t.float32(),
  z: t.float32(),
  direcao: t.float32(),
  acao: t.uint8().default(0),
  vivo: t.boolean().default(true),
  golpes: t.uint8().default(0),
  feridas: t.uint8().default(0),
  gritos: t.uint8().default(0),
  travessias: t.uint8().default(0),
  cacando: t.boolean().default(false),
}, "Oco");
export type Oco = SchemaType<typeof Oco>;

/** Porta ou janela. A chave no mapa é o número do bloco. */
export const Objeto = schema({ estado: t.uint8(), batidas: t.uint8().default(0) }, "Objeto");
export type Objeto = SchemaType<typeof Objeto>;

export const Estado = schema({
  tick: t.uint32().default(0),
  jogadores: t.map(Jogador),
  ocos: t.map(Oco),
  objetos: t.map(Objeto),
  /** Móveis já vasculhados, por bloco. */
  recipientes: t.map(Recipiente),
  chao: t.map(Item),
  mortos: t.string().default(""),
}, "Estado");
export type Estado = SchemaType<typeof Estado>;
