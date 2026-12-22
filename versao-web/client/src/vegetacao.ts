import { BufferAttribute, DoubleSide, type BufferGeometry, Mesh, type Material, type MeshStandardMaterial } from "three";
import { carregarModelo } from "./carregar.ts";
import { material } from "./materiais.ts";
import { abrir as copiar } from "./objetos3d.ts";

export interface Parte { geo: BufferGeometry; mat: Material; sombra: boolean }
/** Plantas e pedras do Stylized Nature MegaKit, prontas para repetir em lote. */
export type Vegetacao = Record<string, Parte[]>;

/** Geometria pronta, com a cor em branco: o tom vem de cada planta. */
function abrir(o: Mesh): BufferGeometry {
  const g = copiar(o, ["position", "normal", "uv"]);
  return g.setAttribute("color", new BufferAttribute(new Float32Array(g.getAttribute("position").count * 3).fill(1), 3));
}

export async function carregarVegetacao(): Promise<Vegetacao> {
  const { scene } = await carregarModelo("natureza");
  const r: Vegetacao = {}, prontos = new Map<string, Material>();
  scene.traverse((o) => {
    if (!(o instanceof Mesh)) return;
    const origem = o.material as MeshStandardMaterial;
    let nome = o.name, p: typeof o.parent = o;
    while (p && p !== scene) { nome = p.name || nome; p = p.parent; }
    const arvore = /Tree|Pine/.test(nome), pedra = nome.startsWith("Rock"), capim = nome.startsWith("Grass"), casca = origem.name.startsWith("Bark");
    const chave = `${origem.name}|${arvore}`;
    if (!prontos.has(chave)) prontos.set(chave, material({
      mapa: origem.map, lado: casca ? undefined : DoubleSide, fina: !casca, corteAlfa: casca || pedra || capim ? 0 : 0.45, alta: arvore,
      vento: pedra ? 0 : arvore ? 0.0022 : capim ? 0.11 : 0.05, tremor: arvore && !casca ? 0.02 : 0, amassa: capim,
    }));
    (r[nome] ??= []).push({ geo: abrir(o), mat: prontos.get(chave)!, sombra: !capim });
    // A moita é o mesmo arbusto, bem maior: abre passagem e fica vazada em volta do jogador.
    if (nome === "Bush_Common") (r.Moita ??= []).push({ geo: r[nome].at(-1)!.geo, sombra: true, mat: material({ mapa: origem.map, lado: DoubleSide, fina: true, corteAlfa: 0.45, alta: true, vento: 0.03, tremor: 0.008, abre: true }) });
  });
  return r;
}
