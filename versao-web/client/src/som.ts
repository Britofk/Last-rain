/** Sons do jogo: posição, distância e parede no caminho mudam o que se ouve. */
interface Toque { x?: number; z?: number; volume?: number; ritmo?: number; /** Metros até sumir. */ alcance?: number; abafado?: boolean }
const CHAVE = "uc-mudo", CHAVE_VOLUME = "uc-volume", MAXIMO = 24;
/** Quanto cada som toca no jogo, de 0 a 1. Os arquivos têm todos o mesmo nível; é aqui que se equilibra. */
const NIVEL: Record<string, number> = {
  oco_geme: 0.22, oco_nota: 0.26, oco_ataca: 0.28, oco_dor: 0.22, oco_morre: 0.26, oco_grita: 0.4,
  passo_grama: 0.3, passo_terra: 0.28, passo_rua: 0.28, passo_casa: 0.3, passo_moita: 0.34, pulo: 0.3, pouso: 0.34, queda: 0.4, apoio: 0.34, pano: 0.3, deslize: 0.42,
  soco: 0.3, acerto: 0.45, mordida: 0.4, vidro: 0.6, cacos: 0.36, porta_abre: 0.36, porta_fecha: 0.4, janela: 0.3, batida: 0.42, arromba: 0.6, abre_movel: 0.3, pega: 0.2, garrafa: 0.24, come: 0.24, quebra_arma: 0.4, mata: 0.16, agua: 0.22,
};
/** Mínimo de segundos entre duas vozes de Ocos do mesmo tipo, para um bando não virar gritaria. */
const RESPIRO: Record<string, number> = { oco_geme: 2.2, oco_nota: 1.5, oco_ataca: 0.7, oco_dor: 0.35 };

export class Som {
  private ctx = new AudioContext();
  private geral = this.ctx.createGain();
  private bancos = new Map<string, AudioBuffer[]>();
  private ultima = new Map<string, number>();
  private tocando = 0;
  private falou = new Map<string, number>();
  volume = Number(localStorage.getItem(CHAVE_VOLUME) ?? 0.6);
  private ouvido = { x: 0, z: 0 };
  private fundos = new Map<string, GainNode>();
  mudo = localStorage.getItem(CHAVE) === "1";

  constructor() {
    const teto = this.ctx.createDynamicsCompressor();
    teto.threshold.value = -18; teto.ratio.value = 8; teto.attack.value = 0.002;
    this.geral.connect(teto).connect(this.ctx.destination);
    this.geral.gain.value = this.ganho;
    // O navegador só libera o som depois de um clique ou tecla.
    const acordar = () => { if (this.ctx.state === "suspended") void this.ctx.resume(); };
    addEventListener("pointerdown", acordar); addEventListener("keydown", acordar);
  }

  async carregar() {
    const base = `${import.meta.env.BASE_URL}sons/`, lista = (await (await fetch(`${base}lista.json`)).json()) as Record<string, number>;
    await Promise.all(Object.entries(lista).map(async ([nome, n]) => {
      this.bancos.set(nome, await Promise.all(Array.from({ length: n }, async (_, i) => this.ctx.decodeAudioData(await (await fetch(`${base}${nome}_${i}.ogg`)).arrayBuffer()))));
    }));
  }

  private get ganho() { return this.mudo ? 0 : this.volume ** 1.5 * 1.6; }
  /** Volume geral, de 0 a 1. */
  ajustar(v: number) {
    this.volume = Math.max(0, Math.min(1, v));
    localStorage.setItem(CHAVE_VOLUME, String(this.volume));
    this.geral.gain.setTargetAtTime(this.ganho, this.ctx.currentTime, 0.05);
  }

  alternar(): boolean {
    this.mudo = !this.mudo;
    localStorage.setItem(CHAVE, this.mudo ? "1" : "0");
    this.geral.gain.setTargetAtTime(this.ganho, this.ctx.currentTime, 0.05);
    return this.mudo;
  }

  ouvir(x: number, z: number) { this.ouvido.x = x; this.ouvido.z = z; }

  tocar(nome: string, o: Toque = {}) {
    const banco = this.bancos.get(nome);
    if (!banco || this.mudo || this.ctx.state !== "running" || this.tocando >= MAXIMO) return;
    const agora = this.ctx.currentTime, voz = nome.startsWith("oco_");
    if (agora - (this.falou.get(nome) ?? -9) < (RESPIRO[nome] ?? 0)) return;
    let volume = (o.volume ?? 1) * (NIVEL[nome] ?? 0.3), lado = 0;
    if (o.x !== undefined && o.z !== undefined) {
      const dx = o.x - this.ouvido.x, dz = o.z - this.ouvido.z, d = Math.hypot(dx, dz), alcance = o.alcance ?? 18;
      if (d >= alcance) return;
      volume *= (1 - d / alcance) ** 1.6;
      lado = Math.max(-0.85, Math.min(0.85, ((dx - dz) * Math.SQRT1_2) / 9)); // direita da tela
    }
    if (volume < 0.002) return;
    this.falou.set(nome, agora);
    // Sorteia sem repetir a variação anterior.
    let i = Math.floor(Math.random() * banco.length);
    if (banco.length > 1 && i === this.ultima.get(nome)) i = (i + 1) % banco.length;
    this.ultima.set(nome, i);
    const fonte = this.ctx.createBufferSource(), ganho = this.ctx.createGain(), pan = this.ctx.createStereoPanner();
    fonte.buffer = banco[i];
    fonte.playbackRate.value = (o.ritmo ?? 1) * (0.94 + Math.random() * 0.12);
    ganho.gain.value = volume; pan.pan.value = lado;
    let fim: AudioNode = fonte.connect(ganho);
    // Vozes sem agudos: de longe não agridem.
    if (o.abafado || voz) { const f = this.ctx.createBiquadFilter(); f.type = "lowpass"; f.frequency.value = o.abafado ? 700 : 2600; fim = fim.connect(f); }
    fim.connect(pan).connect(this.geral);
    this.tocando++;
    fonte.onended = () => { this.tocando--; pan.disconnect(); };
    fonte.start();
  }

  /** Som contínuo de fundo, com o volume mudando aos poucos. */
  fundo(nome: string, volume: number) {
    volume *= NIVEL[nome] ?? 0.3;
    let g = this.fundos.get(nome);
    if (!g) {
      const b = this.bancos.get(nome)?.[0];
      if (!b || volume <= 0) return;
      g = this.ctx.createGain(); g.gain.value = 0;
      const f = this.ctx.createBufferSource();
      f.buffer = b; f.loop = true;
      f.connect(g).connect(this.geral); f.start();
      this.fundos.set(nome, g);
    }
    g.gain.setTargetAtTime(volume, this.ctx.currentTime, 0.4);
  }
}
