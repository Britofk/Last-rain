import { Group, Mesh, MeshLambertMaterial, type BufferGeometry, type Scene } from "three";
import type { ItemVisto } from "@uc/shared";
import { carregarObjetos, type Objetos } from "./objetos3d.ts";

let modelos: Objetos = {};
export async function carregarItens() { modelos = await carregarObjetos("itens"); }
export const geometriaItem = (tipo: string): BufferGeometry | undefined => modelos[tipo];
export const tiposDeItem = () => Object.keys(modelos);
export const materialItem = () => new MeshLambertMaterial({ vertexColors: true });

/** Itens soltos no chão, para todos os jogadores. */
export class ItensNoChao {
  private grupo = new Group();
  private malhas = new Map<string, Mesh>();
  private material = materialItem();
  constructor(private cena: Scene) { cena.add(this.grupo); }

  atualizar(chao: { forEach(f: (i: ItemVisto, id: string) => void): void; get(id: string): ItemVisto | undefined }) {
    chao.forEach((i, id) => {
      const g = geometriaItem(i.tipo);
      if (this.malhas.has(id) || !g) return;
      if (!g.boundingBox) g.computeBoundingBox();
      const m = new Mesh(g, this.material), b = g.boundingBox!, giro = (Number(id.slice(1)) || 0) * 2.4, meio = (b.min.z + b.max.z) / 2, e = 1.15;
      // Armas têm o cabo na origem: centraliza para ficar onde caiu.
      m.scale.setScalar(e); m.rotation.y = giro;
      m.position.set(i.x - Math.sin(giro) * meio * e, 0.02 - b.min.y * e, i.z - Math.cos(giro) * meio * e);
      m.castShadow = m.receiveShadow = true;
      this.grupo.add(m); this.malhas.set(id, m);
    });
    for (const [id, m] of this.malhas) if (!chao.get(id)) { m.removeFromParent(); this.malhas.delete(id); }
  }
  descartar() { this.grupo.removeFromParent(); this.malhas.clear(); this.material.dispose(); }
}
