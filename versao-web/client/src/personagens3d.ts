import { AnimationMixer, Color, Group, Matrix4, Quaternion, Vector3, LoopOnce, LoopRepeat, Mesh, MeshLambertMaterial, SkinnedMesh, type AnimationAction, type AnimationClip, type MeshStandardMaterial, type Object3D } from "three";
import { clone } from "three/addons/utils/SkeletonUtils.js";
import { ACAO, OCO, OCOS, PERSONAGENS, buscarPersonagem } from "@uc/shared";
import { carregarModelo } from "./carregar.ts";
import { geometriaItem, materialItem } from "./itens3d.ts";

/** Encaixe das armas do kit no osso da mão, espelhado para a direita. */
const NA_MAO = new Matrix4().compose(new Vector3(-0.0116, 0.1046, -0.0458), new Quaternion(0.43332, -0.55689, -0.43981, 0.55559), new Vector3(1, 1, 1)).multiply(new Matrix4().makeRotationZ(Math.PI));
/** Lugar da mochila nas costas, no espaço do corpo. */
const NAS_COSTAS = new Matrix4().compose(new Vector3(0, 0.5, -0.42), new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), Math.PI), new Vector3(1, 1, 1));

/** Todos os corpos do kit usam a mesma escala: braços, mãos e tronco ficam no mesmo padrão. */
const ESCALA = 1.08;

interface Modelo { cena: Object3D; clipes: AnimationClip[] }
const modelos = new Map<string, Modelo>();

export async function carregarPersonagens() {
  const nomes = new Set([...PERSONAGENS.map((p) => p.modelo), ...OCOS.map((o) => o.modelo)]);
  await Promise.all([...nomes].map(async (n) => {
    const g = await carregarModelo(n);
    modelos.set(n, { cena: g.scene, clipes: g.animations });
  }));
}

interface Passada { clipe: string; ritmo: number }
export interface Aparencia {
  modelo: string; escala: number; tinta: string;
  /** Animação de base por ação do servidor, com a velocidade em que ela toca. */
  base: Record<number, Passada>;
}

const parado = { clipe: "Idle", ritmo: 1 };
export function aparenciaJogador(id: string): Aparencia {
  const p = buscarPersonagem(id)!;
  return { modelo: p.modelo, escala: 1, tinta: "#ffffff", base: {
    [ACAO.parado]: parado, [ACAO.andar]: { clipe: "Walk", ritmo: p.andar / 1.5 }, [ACAO.correr]: { clipe: "Run", ritmo: p.correr / 3.9 }, [ACAO.pular]: { clipe: "Jump", ritmo: 0.55 },
    [ACAO.agachado]: { clipe: "Agachado", ritmo: 1 }, [ACAO.andarAgachado]: { clipe: "AndarAgachado", ritmo: 0.85 },
  } };
}
export function aparenciaOco(tipo: number, origem: string, acaso: number): Aparencia {
  const v = OCOS[tipo].velocidade, base = { [ACAO.parado]: { clipe: "Idle", ritmo: 0.7 }, [ACAO.andar]: { clipe: "Walk", ritmo: 0.6 * v }, [ACAO.correr]: { clipe: "Walk", ritmo: 1.25 * v } };
  const morto = { [ACAO.parado]: { clipe: "OcoParado", ritmo: 0.8 }, [ACAO.andar]: { clipe: "OcoAndar", ritmo: 0.75 * v }, [ACAO.correr]: { clipe: "OcoAndar", ritmo: 1.5 * v } };
  if (origem) return { modelo: buscarPersonagem(origem)?.modelo ?? "Lis", escala: 1, tinta: "#8fb087", base };
  if (tipo === OCO.gritador) return { modelo: "OcoComum", escala: 0.98, tinta: "#ff9d8c", base: { ...morto, [ACAO.correr]: { clipe: "Run_Arms", ritmo: 0.75 } } };
  return { modelo: OCOS[tipo].modelo, escala: 0.98 + acaso * 0.12, tinta: tipo === OCO.encharcado ? "#a9c4c9" : acaso < 0.5 ? "#d9dcc0" : "#b9c6a4", base: morto };
}

export class Boneco {
  readonly raiz = new Group();
  private mixer: AnimationMixer;
  private atual: AnimationAction;
  private acaoAtual = 0;
  /** Animação única que segue o movimento do corpo e não pode ser cortada por outra menor. */
  private presa = 0;
  private unica: { a: AnimationAction; resta: number } | null = null;
  private caido = false;
  private brilho = 0;
  private materiais: MeshLambertMaterial[] = [];
  private corpo: Object3D;
  private presos = new Map<string, { tipo: string; malha: Mesh }>();

  constructor(private ap: Aparencia) {
    const m = modelos.get(ap.modelo);
    if (!m) throw new Error(`Modelo ausente: ${ap.modelo}`);
    const corpo = (this.corpo = clone(m.cena));
    corpo.scale.setScalar(ESCALA * ap.escala);
    corpo.traverse((o) => {
      if (!(o instanceof Mesh)) return;
      const mat = new MeshLambertMaterial({ map: (o.material as MeshStandardMaterial).map, color: ap.tinta });
      o.material = mat; this.materiais.push(mat);
      o.castShadow = o.receiveShadow = true;
      if (o instanceof SkinnedMesh) o.frustumCulled = false;
    });
    this.raiz.add(corpo);
    this.mixer = new AnimationMixer(corpo);
    this.atual = this.clipe(ap.base[0].clipe, ap.base[0].ritmo)!;
    this.atual.play();
    this.mixer.setTime(Math.random() * 2);
  }

  private clipe(nome: string, ritmo: number): AnimationAction | null {
    const c = modelos.get(this.ap.modelo)!.clipes.find((k) => k.name === nome || k.name.endsWith(`|${nome}`));
    if (!c) return null;
    const a = this.mixer.clipAction(c);
    a.timeScale = ritmo;
    return a;
  }

  /** Movimento contínuo: parado, andar, correr ou pular. */
  acao(n: number) {
    if (n === this.acaoAtual || !this.ap.base[n]) return;
    const pousou = this.acaoAtual === ACAO.pular;
    this.acaoAtual = n;
    if (this.caido) return;
    const { clipe, ritmo } = this.ap.base[n], para = this.clipe(clipe, ritmo);
    if (!para) return;
    if (para !== this.atual) {
      para.reset(); para.timeScale = ritmo;
      para.setLoop(n === ACAO.pular ? LoopOnce : LoopRepeat, Infinity);
      para.clampWhenFinished = true;
      if (this.unica) { this.atual.stop(); } else { para.play(); this.atual.crossFadeTo(para, n === ACAO.pular ? 0.06 : 0.18, false); }
      this.atual = para;
    }
    if (pousou && (n === ACAO.parado || n === ACAO.agachado)) this.tocar("Jump_Land", 1.2);
  }

  /** Toca uma animação uma vez por cima do movimento e volta. */
  tocar(nome: string, ritmo = 1, presa = false) {
    const a = this.clipe(nome, ritmo);
    if (!a || this.caido || (this.presa > 0 && !presa && nome !== "Death")) return;
    this.presa = presa ? a.getClip().duration / ritmo - 0.15 : 0;
    if (this.unica && this.unica.a !== a) this.unica.a.fadeOut(0.08);
    a.reset(); a.timeScale = ritmo; a.setLoop(LoopOnce, 1); a.clampWhenFinished = true;
    a.fadeIn(0.06).play();
    if (!this.unica) this.atual.fadeOut(0.06);
    this.unica = { a, resta: a.getClip().duration / ritmo - 0.12 };
  }

  cair() {
    if (this.caido) return;
    this.tocar("Death", 0.9);
    this.unica = null; this.caido = true;
  }

  /** Item na mão direita, ou nada. */
  segurar(tipo: string) { this.prender("mao", tipo, "Middle1R", () => NA_MAO); }
  mochila(tem: boolean) {
    this.prender("costas", tem && this.ap.modelo !== "Shaun" /* já tem uma no modelo */ ? "mochila" : "", "Torso", (osso) => { // o osso tem giro próprio: desconta a pose de descanso
      const base = modelos.get(this.ap.modelo)!.cena; base.updateMatrixWorld(true);
      return base.getObjectByName(osso.name)!.matrixWorld.clone().invert().multiply(base.matrixWorld).multiply(NAS_COSTAS);
    });
  }
  private prender(lugar: string, tipo: string, nome: string, onde: (osso: Object3D) => Matrix4) {
    const p = this.presos.get(lugar);
    if ((p?.tipo ?? "") === tipo) return;
    if (p) { p.malha.removeFromParent(); this.materiais.splice(this.materiais.indexOf(p.malha.material as MeshLambertMaterial), 1); (p.malha.material as MeshLambertMaterial).dispose(); this.presos.delete(lugar); }
    const g = tipo && geometriaItem(tipo), osso = this.corpo.getObjectByName(nome);
    if (!g || !osso) return;
    const mat = materialItem(), malha = new Mesh(g, mat);
    malha.castShadow = true; malha.applyMatrix4(onde(osso)); osso.add(malha);
    this.materiais.push(mat); this.presos.set(lugar, { tipo, malha });
  }

  get ocupado() { return this.unica !== null; }
  /** Encerra a animação única e volta ao movimento. */
  soltar() { if (this.unica && this.presa <= 0) this.unica.resta = 0; }

  ferir() { this.brilho = 1; this.tocar("HitReact", 1.5); }

  /** Some e aparece aos poucos, quando sai ou entra na vista do jogador. */
  opacidade(v: number) {
    if (v === this.vista) return;
    this.vista = v;
    for (const m of this.materiais) { m.opacity = v; if (m.transparent !== v < 1) { m.transparent = v < 1; m.needsUpdate = true; } }
  }
  private vista = 1;

  /** Vira aos poucos, pelo lado mais curto. */
  virar(direcao: number, dt: number) {
    const d = Math.atan2(Math.sin(direcao - this.raiz.rotation.y), Math.cos(direcao - this.raiz.rotation.y));
    this.raiz.rotation.y += d * (1 - Math.exp(-14 * dt));
  }

  animar(dt: number) {
    if (this.presa > 0) this.presa -= dt;
    if (this.unica && (this.unica.resta -= dt) <= 0) {
      this.unica.a.fadeOut(0.14);
      this.atual.reset().fadeIn(0.14).play();
      this.unica = null;
    }
    if (this.brilho > 0) {
      this.brilho = Math.max(0, this.brilho - dt * 5);
      for (const m of this.materiais) m.emissive = new Color(0.28, 0.05, 0.03).multiplyScalar(this.brilho);
    }
    this.mixer.update(dt);
  }

  descartar() { this.mixer.stopAllAction(); this.raiz.removeFromParent(); for (const m of this.materiais) m.dispose(); }
}
