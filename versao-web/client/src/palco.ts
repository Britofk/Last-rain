import { ACESFilmicToneMapping, Color, DirectionalLight, HemisphereLight, OrthographicCamera, Matrix4, Mesh, PCFShadowMap, Scene, Vector2, Vector3, WebGLRenderer } from "three";
import { PERSONAGENS } from "@uc/shared";
import { geometriaItem, materialItem, tiposDeItem } from "./itens3d.ts";
import { mundo } from "./materiais.ts";
import { Boneco, aparenciaJogador } from "./personagens3d.ts";

/** Metros visíveis na vertical em cada nível de zoom. */
const NIVEIS = [9, 14, 21];
/** Até onde dá para arrastar a câmera, em metros. */
const PASSEIO = 30;
const DISTANCIA = 60, INCLINACAO = (30 * Math.PI) / 180;
export const PARA_CAMERA = new Vector3(Math.cos(INCLINACAO) * Math.SQRT1_2, Math.sin(INCLINACAO), Math.cos(INCLINACAO) * Math.SQRT1_2);
export const PARA_SOL = new Vector3(-0.35, 1, 0.55).normalize();

export class Palco {
  readonly cena = new Scene();
  readonly camera = new OrthographicCamera(-1, 1, 1, -1, 1, 200);
  private render: WebGLRenderer;
  private sol = new DirectionalLight("#dfe0d2", 1.9);
  private nivel = 1;
  private altura = NIVEIS[1];
  private alvo = new Vector3();
  /** Quanto a câmera foi arrastada para longe do jogador, em metros. */
  private desvio = new Vector2();
  private voltando = false;
  /** Nitidez atual; cai sozinha em computadores lentos. */
  private nitidez = Math.min(devicePixelRatio, 2);
  private media = 1 / 60;
  private folga = 0;

  constructor(tela: HTMLCanvasElement) {
    this.render = new WebGLRenderer({ canvas: tela, antialias: true });
    this.render.shadowMap.enabled = true;
    this.render.shadowMap.type = PCFShadowMap;
    this.render.toneMapping = ACESFilmicToneMapping;
    this.render.toneMappingExposure = 1.05;
    this.cena.background = new Color("#1b2625");
    this.cena.add(new HemisphereLight("#c6d3d6", "#6d6a5c", 2.5), this.sol, this.sol.target);
    this.sol.castShadow = true;
    this.sol.shadow.mapSize.set(2048, 2048);
    this.sol.shadow.bias = -0.0006; this.sol.shadow.normalBias = 0.03;
    Object.assign(this.sol.shadow.camera, { left: -24, right: 24, top: 24, bottom: -24, near: 1, far: 90 });
    mundo.uDirecao.value.copy(PARA_CAMERA);
    addEventListener("resize", () => this.ajustar());
    this.ajustar();
  }

  zoom(passo: number) { this.nivel = Math.max(0, Math.min(NIVEIS.length - 1, this.nivel + passo)); }

  /** Centraliza a câmera. "jogador" liga o recorte das paredes em volta dele. */
  mirar(x: number, z: number, jogador: boolean, andando = false) {
    if (andando) this.voltando = true;
    this.alvo.set(x + this.desvio.x, 0.8, z + this.desvio.y);
    mundo.uAlvo.value.set(x, jogador ? 0.9 : -99, z);
  }

  /** Arrasta o mapa: o chão acompanha o ponteiro. */
  arrastar(px: number, py: number) {
    this.voltando = false;
    const m = this.altura / Math.max(1, innerHeight), d = px * m * Math.SQRT1_2, v = ((py * m) / Math.sin(INCLINACAO)) * Math.SQRT1_2;
    this.desvio.add(new Vector2(-d - v, d - v)).clampLength(0, PASSEIO);
  }
  /** Chão no centro da tela. */
  get centro() { return this.alvo; }
  soltar() { this.desvio.set(0, 0); }

  desenhar(dt: number) {
    if (this.voltando) { this.desvio.multiplyScalar(Math.exp(-5 * dt)); if (this.desvio.lengthSq() < 0.0004) { this.desvio.set(0, 0); this.voltando = false; } }
    mundo.uTempo.value += dt;
    this.aliviar(dt);
    this.altura += (NIVEIS[this.nivel] - this.altura) * (1 - Math.exp(-9 * dt));
    this.projetar();
    this.camera.position.copy(this.alvo).addScaledVector(PARA_CAMERA, DISTANCIA);
    this.camera.lookAt(this.alvo);
    // O sol anda em passos inteiros, para a sombra não tremer.
    this.sol.target.position.set(Math.round(this.alvo.x), 0, Math.round(this.alvo.z));
    this.sol.position.copy(this.sol.target.position).addScaledVector(PARA_SOL, 45);
    this.render.render(this.cena, this.camera);
  }

  /** Abaixo de 40 quadros por segundo por um tempo, desenha com menos pixels. */
  private aliviar(dt: number) {
    if (dt <= 0 || dt > 0.09) return; // aba oculta ou engasgo isolado
    this.media += (dt - this.media) * 0.03;
    this.folga = this.media > 1 / 40 ? this.folga + dt : 0;
    if (this.folga < 2 || this.nitidez <= 0.7) return;
    this.nitidez = Math.max(0.7, this.nitidez * 0.8);
    this.folga = 0; this.media = 1 / 60;
    if (this.nitidez < 1 && this.sol.shadow.mapSize.x > 1024) { this.sol.shadow.mapSize.set(1024, 1024); this.sol.shadow.map?.dispose(); this.sol.shadow.map = null; }
    this.ajustar();
  }

  /** Ponto do mundo, na altura do peito, embaixo de um pixel da tela. */
  noMundo(px: number, py: number): { x: number; z: number } {
    const v = new Vector2((px / innerWidth) * 2 - 1, 1 - (py / innerHeight) * 2), o = new Vector3(v.x, v.y, -1).unproject(this.camera);
    const t = (o.y - 0.8) / PARA_CAMERA.y;
    return { x: o.x - PARA_CAMERA.x * t, z: o.z - PARA_CAMERA.z * t };
  }

  get diagnostico() { return { ...this.render.info.render, nitidez: this.nitidez }; }

  /** Posição na tela, em pixels, de um ponto do mundo. */
  naTela(x: number, y: number, z: number): { x: number; y: number } {
    const v = new Vector3(x, y, z).project(this.camera);
    return { x: ((v.x + 1) / 2) * innerWidth, y: ((1 - v.y) / 2) * innerHeight };
  }

  /** Uma foto de cada personagem para a tela de escolha. */
  retratos(): Record<string, string> {
    const cena = new Scene(), cam = new OrthographicCamera(-0.92, 0.92, 0.92, -0.92, 0.1, 20);
    const luz = new DirectionalLight("#ffe9c9", 2.6);
    luz.position.set(-1, 2, 3); cam.position.set(1.2, 1.5, 4); cam.lookAt(0, 0.83, 0);
    cena.add(new HemisphereLight("#dfe8ea", "#6b6250", 2), luz);
    const fotos: Record<string, string> = {};
    this.render.setPixelRatio(1); this.render.setSize(320, 320, false); this.render.setClearColor(0, 0);
    for (const p of PERSONAGENS) {
      const b = new Boneco(aparenciaJogador(p.id));
      b.animar(0.4); cena.add(b.raiz);
      this.render.render(cena, cam);
      fotos[p.id] = this.render.domElement.toDataURL("image/png");
      b.descartar();
    }
    this.ajustar();
    return fotos;
  }

  /** Um ícone de cada item, tirado do próprio modelo. */
  icones(): Record<string, string> {
    const cena = new Scene(), cam = new OrthographicCamera(-1, 1, 1, -1, 0.1, 20), luz = new DirectionalLight("#ffe9c9", 2.8), mat = materialItem(), fotos: Record<string, string> = {}, c = new Vector3();
    const frente = new Vector3(1, 1, 1).normalize(), ponta = new Vector3(1, 0, -1).normalize().add(new Vector3(-1, 2, -1).normalize()).normalize(), emPe = new Matrix4().makeBasis(new Vector3().crossVectors(frente, ponta), frente, ponta);
    luz.position.set(-1, 3, 2); cam.position.set(4, 4, 4); cam.lookAt(0, 0, 0);
    cena.add(new HemisphereLight("#dfe8ea", "#6b6250", 2.4), luz);
    this.render.setPixelRatio(1); this.render.setSize(96, 96, false); this.render.setClearColor(0, 0);
    for (const tipo of tiposDeItem()) {
      const g = geometriaItem(tipo)!, m = new Mesh(g, mat);
      g.computeBoundingSphere(); g.computeBoundingBox();
      const arma = g.boundingBox!.max.z - g.boundingBox!.min.z > 0.75, r = 1 / g.boundingSphere!.radius;
      // Armas são compridas: em pé na diagonal da foto. O resto, visto de frente e de cima.
      if (arma) { m.quaternion.setFromRotationMatrix(emPe); if (g.boundingBox!.max.y - g.boundingBox!.min.y > 2 * (g.boundingBox!.max.x - g.boundingBox!.min.x)) m.rotateZ(Math.PI / 2); } // de face
      m.scale.setScalar(r * (arma ? 1.02 : 0.98)); m.updateMatrixWorld();
      m.position.copy(c.copy(g.boundingSphere!.center).applyMatrix4(m.matrixWorld)).negate();
      cena.add(m); this.render.render(cena, cam); fotos[tipo] = this.render.domElement.toDataURL("image/png"); m.removeFromParent();
    }
    mat.dispose(); this.ajustar();
    return fotos;
  }

  private ajustar() {
    this.render.setPixelRatio(this.nitidez);
    this.render.setSize(innerWidth, innerHeight, false);
    this.projetar();
  }
  private projetar() {
    const h = this.altura / 2, l = (h * innerWidth) / Math.max(1, innerHeight);
    Object.assign(this.camera, { left: -l, right: l, top: h, bottom: -h });
    this.camera.updateProjectionMatrix();
  }
}
