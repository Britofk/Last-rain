import { readFileSync } from "node:fs";
import { lerMapa, type ConjuntoTiled, type Mapa, type MapaTiled } from "@uc/shared";

const ler = (nome: string) => JSON.parse(readFileSync(new URL(`../../maps/${nome}`, import.meta.url), "utf8"));

export function carregarMapa(nome: string): Mapa {
  const tiled = ler(`${nome}.tmj`) as MapaTiled;
  const origem = tiled.tilesets[0]?.source;
  if (!origem) throw new Error(`O mapa ${nome} precisa usar o conjunto de peças externo pecas.tsj.`);
  return lerMapa(tiled, ler(origem) as ConjuntoTiled);
}

export const MAPA = carregarMapa("teste");
