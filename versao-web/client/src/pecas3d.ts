import { BoxGeometry, type BufferGeometry, type Material } from "three";
import { material, textura } from "./materiais.ts";
import { juntar, pintar, posta, type Objetos } from "./objetos3d.ts";
import type { Parte } from "./vegetacao.ts";

/** Quantos blocos cada móvel ocupa, em x e z, com a frente para +z. Os outros têm um só. */
export const OCUPA: Record<string, [number, number]> = { cama: [2, 2], mesa: [2, 2], sofa: [2, 1], banheira: [2, 1], carro: [2, 4], barraca: [3, 3] };
/** Móveis que ficam encostados: a distância do centro até a parede de trás. */
export const ENCOSTA: Record<string, number> = { armario: 0.32, estante: 0.32, geladeira: 0.34, tv: 0.24, criado: 0.26, lavatorio: 0.32, sofa: 0.1, vaso: 0.44 };

const C = (l: number, a: number, f: number, cor: string, x: number, y: number, z = 0) => pintar(new BoxGeometry(l, a, f).translate(x, y + a / 2, z), cor);
const BRANCA = "#efece2";
/** Uma estaca com a ponta aparada. */
const estaca = (x: number) => [C(0.13, 0.66, 0.035, BRANCA, x, 0.05, 0.035), pintar(new BoxGeometry(0.092, 0.092, 0.034).rotateZ(Math.PI / 4).translate(x, 0.71, 0.035), BRANCA)];

/** Peças repetidas em lote, por tipo do mapa. */
export function montarPecas(o: Objetos): Record<string, Parte[]> {
  const cor = material({}), tabua = material({ mapa: textura("madeira"), relevo: textura("madeira_n"), porMetro: 0.9 }), fina = material({ alta: true });
  const p = (geo: BufferGeometry, mat: Material = cor, sombra = true): Parte[] => [{ geo, mat, sombra }];
  const r: Record<string, Parte[]> = Object.fromEntries(Object.entries(o).filter(([n]) => !/^(janela|porta|coluna|tabuas|cadeira)/.test(n)).map(([n, g]) => [n, p(g)]));
  r.poste = p(o.poste, fina);
  for (const n of ["tapete", "tapete_listras", "tapete_oval", "quadro", "quadro_b", "quadro_c", "cogumelo"]) r[n][0].sombra = false;
  // Mesa posta com quatro cadeiras.
  r.mesa = p(juntar([o.mesa, ...[[-0.4, 0.62, Math.PI], [0.4, 0.62, Math.PI], [-0.4, -0.62, 0], [0.4, -0.62, 0]].map(([x, z, g]) => posta(o.cadeira, x, 0, z, g))]));
  r.cerca = p(juntar([C(0.11, 0.84, 0.11, BRANCA, 0, 0), C(0.16, 0.05, 0.16, BRANCA, 0, 0.84)]), tabua);
  r.trilho = p(juntar([C(0.5, 0.08, 0.04, BRANCA, 0.25, 0.18), C(0.5, 0.08, 0.04, BRANCA, 0.25, 0.54), ...estaca(0.17), ...estaca(0.38)]), tabua);
  r.faixa = p(C(1, 0.012, 0.16, "#b7a768", 0, 0), cor, false);
  return r;
}
