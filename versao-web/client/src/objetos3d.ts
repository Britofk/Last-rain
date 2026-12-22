import { BufferAttribute, BufferGeometry, Color, Matrix4, Mesh } from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { carregarModelo } from "./carregar.ts";

/** Móveis, carros e esquadrias, com a cor nos vértices. A frente olha para +z. */
export type Objetos = Record<string, BufferGeometry>;

/** Copia só os atributos pedidos, em números comuns, sem índice. */
export function abrir(o: Mesh, nomes: string[], indice = true): BufferGeometry {
  const g = new BufferGeometry();
  if (indice) g.setIndex(o.geometry.index);
  const idx = o.geometry.index!;
  for (const nome of nomes) {
    const a = o.geometry.getAttribute(nome);
    if (!a) continue;
    const n = indice ? a.count : idx.count, v = new Float32Array(n * 3 * (a.itemSize === 2 ? 2 / 3 : 1)), t = Math.min(3, a.itemSize);
    for (let i = 0; i < n; i++) for (let k = 0; k < t; k++) v[i * t + k] = a.getComponent(indice ? i : idx.getX(i), k);
    g.setAttribute(nome, new BufferAttribute(v, t));
  }
  o.updateWorldMatrix(true, false);
  return g.applyMatrix4(o.matrixWorld);
}

export async function carregarObjetos(arquivo = "objetos"): Promise<Objetos> {
  const { scene } = await carregarModelo(arquivo), r: Objetos = {};
  scene.traverse((o) => { if (o instanceof Mesh) r[o.name] = abrir(o, ["position", "normal", "color"], false); });
  return r;
}

export function pintar(g: BufferGeometry, cor: string): BufferGeometry {
  const r = g.index ? g.toNonIndexed() : g, c = new Color(cor), n = r.attributes.position.count, v = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) c.toArray(v, i * 3);
  r.setAttribute("color", new BufferAttribute(v, 3));
  r.deleteAttribute("uv");
  return r;
}

/** Marca de que parede a peça faz parte: centro do bloco e eixo (0 corre em x, 1 em z). Usado no recorte das casas. */
export function marcar(g: BufferGeometry, x: number, z: number, eixo: number): BufferGeometry {
  const n = g.attributes.position.count, v = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) v.set([x, z, eixo], i * 3);
  return g.setAttribute("aParede", new BufferAttribute(v, 3));
}

const M4 = new Matrix4();
/** Cópia girada e no lugar. */
export const posta = (g: BufferGeometry, x: number, y: number, z: number, giro = 0) => g.clone().applyMatrix4(M4.makeRotationY(giro).setPosition(x, y, z));
export const juntar = (l: BufferGeometry[]) => mergeGeometries(l)!;
