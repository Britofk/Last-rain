import { PARADO, type Comando } from "@uc/shared";

const TECLAS: Record<string, [direita: number, cima: number]> = {
  KeyW: [0, 1], ArrowUp: [0, 1], KeyS: [0, -1], ArrowDown: [0, -1],
  KeyA: [-1, 0], ArrowLeft: [-1, 0], KeyD: [1, 0], ArrowRight: [1, 0],
};

export interface Acoes {
  zoom(passo: number): void;
  /** Arrasto com o botão do meio, em pixels. */
  arrastar(dx: number, dy: number): void;
  pular(): void;
  esquivar(): void;
  interagir(): void;
  /** Com ponto na tela (clique) ou sem (tecla F). */
  atacar(ponto: { x: number; y: number } | null): void;
  mudo(): void;
  mochila(): void;
  fechar(): void;
  trocarArma(): void;
}

/** Dois toques no espaço dentro deste tempo, em milissegundos, viram esquiva. */
const DOIS_TOQUES = 320;

/** Lê o teclado e o mouse. A direção sai no mundo, já girada para a câmera de 45°. */
export class Entrada {
  private teclas = new Set<string>();
  private arrasto: { id: number; x: number; y: number } | null = null;
  private espacoEm = -1e9;
  ligada = false;
  /** C liga e desliga; correr levanta. */
  agachado = false;

  constructor(tela: HTMLElement, a: Acoes) {
    addEventListener("keydown", (e) => {
      if (!this.ligada || e.ctrlKey || e.metaKey || e.altKey) return;
      if (e.code === "Equal" || e.code === "NumpadAdd") a.zoom(-1);
      if (e.code === "Minus" || e.code === "NumpadSubtract") a.zoom(1);
      this.teclas.add(e.code);
      if (e.code.startsWith("Arrow") || e.code === "Space" || e.code === "Tab") e.preventDefault();
      if (e.repeat) return;
      if (e.code === "Space") {
        const dois = e.timeStamp - this.espacoEm < DOIS_TOQUES;
        this.espacoEm = dois ? -1e9 : e.timeStamp;
        if (dois) a.esquivar(); else a.pular();
      }
      if (e.code === "KeyQ") a.esquivar();
      if (e.code === "KeyF") a.atacar(null);
      if (e.code === "KeyE") a.interagir();
      if (e.code === "KeyM") a.mudo();
      if (e.code === "Tab" || e.code === "KeyI") a.mochila();
      if (e.code === "Escape") a.fechar();
      if (e.code === "KeyR") a.trocarArma();
      if (e.code === "KeyC") this.agachado = !this.agachado;
      if (e.code.startsWith("Shift")) this.agachado = false;
    });
    addEventListener("keyup", (e) => this.teclas.delete(e.code));
    tela.addEventListener("pointerdown", (e) => {
      if (!this.ligada) return;
      if (e.button === 0) a.atacar({ x: e.clientX, y: e.clientY });
      if (e.button === 2) a.esquivar();
      if (e.button === 1) { this.arrasto = { id: e.pointerId, x: e.clientX, y: e.clientY }; tela.setPointerCapture(e.pointerId); tela.style.cursor = "grabbing"; }
    });
    tela.addEventListener("contextmenu", (e) => { if (this.ligada) e.preventDefault(); });
    // Sem isto o navegador liga a rolagem automática no clique do meio.
    tela.addEventListener("mousedown", (e) => { if (e.button === 1) e.preventDefault(); });
    tela.addEventListener("auxclick", (e) => e.preventDefault());
    tela.addEventListener("pointermove", (e) => {
      if (!this.arrasto || e.pointerId !== this.arrasto.id) return;
      a.arrastar(e.clientX - this.arrasto.x, e.clientY - this.arrasto.y);
      this.arrasto.x = e.clientX; this.arrasto.y = e.clientY;
    });
    const soltar = () => { this.arrasto = null; tela.style.cursor = ""; };
    tela.addEventListener("pointerup", (e) => { if (e.button === 1) soltar(); });
    tela.addEventListener("pointercancel", soltar);
    addEventListener("blur", () => { this.teclas.clear(); soltar(); });
    let ultimo = 0;
    addEventListener("wheel", (e) => {
      if (!this.ligada || this.arrasto || (e.target as Element | null)?.closest?.("#mochila") || e.timeStamp - ultimo < 180 || !e.deltaY) return;
      ultimo = e.timeStamp;
      a.zoom(Math.sign(e.deltaY));
    }, { passive: true });
  }

  get arrastando() { return this.arrasto !== null; }

  ler(): Comando {
    if (!this.ligada) return PARADO;
    let d = 0, c = 0;
    for (const t of this.teclas) { const v = TECLAS[t]; if (v) { d += v[0]; c += v[1]; } }
    d = Math.sign(d); c = Math.sign(c);
    const agachar = this.agachado;
    if (!d && !c) return agachar ? { ...PARADO, agachar } : PARADO;
    const dx = d - c, dz = -d - c, n = Math.hypot(dx, dz);
    return { dx: dx / n, dz: dz / n, correr: !agachar && (this.teclas.has("ShiftLeft") || this.teclas.has("ShiftRight")), agachar };
  }
}
