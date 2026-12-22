export interface Personagem {
  id: string;
  nome: string;
  papel: string;
  detalhe: string;
  /** Modelo provisório do kit; os definitivos entram na etapa de arte. */
  modelo: string;
  andar: number;
  correr: number;
  vida: number;
  /** Multiplica o raio do barulho dos passos. */
  barulho: number;
  /** Quilos que carrega sem mochila. */
  carga: number;
  /** Multiplica o tempo dos curativos. */
  tratamento: number;
}

export const PERSONAGENS: readonly Personagem[] = [
  { id: "dandara", nome: "Dandara", papel: "Enfermeira, 29", detalhe: "Cura mais rápido, carrega menos", modelo: "Sam", andar: 1.6, correr: 4, vida: 100, barulho: 1, carga: 11, tratamento: 0.6 },
  { id: "tonho", nome: "Tonho", papel: "Pedreiro, 54", detalhe: "Corre menos, constrói melhor", modelo: "Shaun", andar: 1.6, correr: 3.4, vida: 100, barulho: 1, carga: 15, tratamento: 1 },
  { id: "jade", nome: "Jade", papel: "Entregadora, 19", detalhe: "Rápida e silenciosa, mas frágil", modelo: "Lis", andar: 1.6, correr: 4.6, vida: 75, barulho: 0.75, carga: 15, tratamento: 1 },
  { id: "caio", nome: "Caio", papel: "Mecânico, 33", detalhe: "Vai consertar veículos", modelo: "Matt", andar: 1.6, correr: 4, vida: 100, barulho: 1, carga: 15, tratamento: 1 },
];

export const buscarPersonagem = (id: unknown): Personagem | undefined =>
  PERSONAGENS.find((p) => p.id === id);
