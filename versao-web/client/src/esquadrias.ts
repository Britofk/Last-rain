import { BoxGeometry, BufferAttribute, BufferGeometry, Group, Mesh, type Material } from "three";
import { JANELA, PORTA, listarObjetos, type Mapa, type Movel } from "@uc/shared";
import { material } from "./materiais.ts";
import { juntar, marcar, pintar, type Objetos } from "./objetos3d.ts";

interface Item { o: Movel; peca: Group; folha: Mesh; estado: number; alvo: number; tremor: number; caindo: number }
const VIDRO = "#a9cdd2", BAIXO = 0.8, ALTO = 2, MEIO = 0.44;

/** Portas e janelas: a parte que se mexe. O batente fica na parede. */
export class Esquadrias {
  readonly grupo = new Group();
  private itens = new Map<number, Item>();
  private vidro = material({ alta: true, casa: true, opacidade: 0.42 });

  constructor(mapa: Mapa, objetos: Objetos) {
    const madeira: Material = material({ alta: true, casa: true });
    for (const o of listarObjetos(mapa)) {
      const peca = new Group(), eixo = o.emX ? 0 : 1, porta = o.tipo === "porta";
      peca.position.set(o.x + 0.5, 0, o.z + 0.5);
      peca.rotation.y = o.emX ? 0 : -Math.PI / 2;
      const casa = mapa.zonas.find((z) => z.tipo === "interior" && o.x >= z.x && o.z >= z.z && o.x < z.x + z.largura && o.z < z.z + z.fundo);
      const fora = casa && (o.x === casa.x || o.z === casa.z || o.x === casa.x + casa.largura - 1 || o.z === casa.z + casa.fundo - 1);
      const g = porta ? objetos.porta_folha.clone() : new BufferGeometry();
      if (porta && fora) tingir(g, String(casa.props.porta ?? "#8e3b32"));
      const folha = new Mesh(porta ? marcar(g, o.x + 0.5, o.z + 0.5, eixo) : g, porta ? madeira : this.vidro);
      folha.castShadow = porta; folha.receiveShadow = true;
      if (porta) folha.position.x = -0.46; else folha.renderOrder = 2;
      peca.add(folha); this.grupo.add(peca);
      const i: Item = { o, peca, folha, estado: -1, alvo: 0, tremor: 0, caindo: 0 };
      this.itens.set(o.bloco, i);
      this.mudar(o.bloco, 0, true);
    }
  }

  obter(bloco: number): Movel | undefined { return this.itens.get(bloco)?.o; }

  mudar(bloco: number, estado: number, ja = false) {
    const i = this.itens.get(bloco);
    if (!i || i.estado === estado) return;
    i.estado = estado;
    if (i.o.tipo === "porta") {
      i.alvo = estado === PORTA.aberta ? -1.75 : 0;
      i.caindo = estado === PORTA.arrombada ? 1 : 0;
      if (ja) i.folha.rotation.y = i.alvo;
      if (!i.caindo) { i.folha.rotation.x = 0; i.folha.position.set(-0.46, 0, 0); }
    } else {
      i.folha.geometry.dispose();
      i.folha.geometry = marcar(vidraca(estado, bloco), i.o.x + 0.5, i.o.z + 0.5, i.o.emX ? 0 : 1);
    }
  }
  /** Pancada: treme por um instante. */
  bater(bloco: number) { const i = this.itens.get(bloco); if (i) i.tremor = 1; }

  animar(dt: number) {
    for (const i of this.itens.values()) {
      if (i.o.tipo === "porta") {
        i.folha.rotation.y += (i.alvo - i.folha.rotation.y) * (1 - Math.exp(-11 * dt));
        if (i.caindo && i.folha.rotation.x < 1.52) { i.folha.rotation.x = Math.min(1.52, i.folha.rotation.x + dt * 5); i.folha.position.y = 0.06; }
      }
      if (i.tremor > 0) i.tremor = Math.max(0, i.tremor - dt * 4);
      const s = i.tremor ? Math.sin(i.tremor * 34) * 0.035 * i.tremor : 0;
      i.peca.position.x = i.o.x + 0.5 + (i.o.emX ? 0 : s); i.peca.position.z = i.o.z + 0.5 + (i.o.emX ? s : 0);
    }
  }
}

/** Multiplica a cor da madeira pela cor da casa, sem mexer no metal da maçaneta. */
function tingir(g: BufferGeometry, cor: string) {
  const c = pintar(new BoxGeometry(), cor).getAttribute("color"), a = g.getAttribute("color");
  for (let i = 0; i < a.count; i++) {
    if (a.getX(i) <= a.getZ(i) * 1.3) continue;
    const luz = 0.75 + a.getX(i) * 0.5;
    a.setXYZ(i, c.getX(0) * luz, c.getY(0) * luz, c.getZ(0) * luz);
  }
}

function vidraca(estado: number, semente: number): BufferGeometry {
  if (estado === JANELA.fechada) return pintar(new BoxGeometry(2 * MEIO, ALTO - BAIXO, 0.02).translate(0, (ALTO + BAIXO) / 2, 0), VIDRO);
  // Aberta: a folha de baixo sobe e fica atrás da de cima.
  if (estado === JANELA.aberta) return juntar([-0.02, 0.03].map((z) => pintar(new BoxGeometry(2 * MEIO, 0.5, 0.02).translate(0, ALTO - 0.25, z), VIDRO)));
  const p: number[] = [];
  if (estado === JANELA.quebrada) { // cacos presos em volta da moldura
    const sorte = (n: number) => { const v = Math.sin(semente * 12.9 + n * 78.2) * 43758.5; return v - Math.floor(v); }, L = ALTO - BAIXO, volta = 2 * (2 * MEIO + L), N = 15;
    const borda = (s: number): [number, number, number, number] => { // posição na moldura e direção para dentro
      s = ((s % volta) + volta) % volta;
      if (s < 2 * MEIO) return [-MEIO + s, BAIXO, 0, 1]; s -= 2 * MEIO;
      if (s < L) return [MEIO, BAIXO + s, -1, 0]; s -= L;
      if (s < 2 * MEIO) return [MEIO - s, ALTO, 0, -1];
      return [-MEIO, ALTO - (s - 2 * MEIO), 1, 0];
    };
    for (let i = 0; i < N; i++) {
      if (sorte(i) < 0.15) continue;
      const a = borda((i * volta) / N), b = borda(((i + 1) * volta) / N), alto = 0.12 + sorte(i + 40) * 0.26;
      p.push(a[0], a[1], 0, b[0], b[1], 0, (a[0] + b[0]) / 2 + a[2] * alto, (a[1] + b[1]) / 2 + a[3] * alto, 0);
    }
  }
  const g = new BufferGeometry();
  g.setAttribute("position", new BufferAttribute(new Float32Array(p), 3));
  g.setAttribute("normal", new BufferAttribute(new Float32Array(p.map((_, i) => (i % 3 === 2 ? 1 : 0))), 3));
  return pintar(g, "#d3e8ea");
}
