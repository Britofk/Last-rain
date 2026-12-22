import {
  ACAO, BARULHO, BATIDA, EMPURRAO, MORDIDA, OCO, OCOS, TICKS_POR_SEGUNDO as TPS, TRANSPOR, acharTravessia, cabe, entreAngulos, linhaLivre, mover, passoTravessia, visaoLivre,
  type Terreno, type TipoOco, type Travessia,
} from "@uc/shared";
import { Caminhos } from "./caminhos.ts";

const VISAO = { alcance: 9, meiaAbertura: 1.05, colado: 1.5 };
/** Quem acabou de ser visto entrando na moita ou se abaixando continua sendo visto por este tempo. */
const ATENTO = 1.5 * TPS;
const MEMORIA = 9 * TPS, CORPO_NO_CHAO = 10 * TPS, REPOSICAO = 90 * TPS;
const ESPACO = 0.6;

/** O que o enxame precisa saber de um jogador. */
export interface Presa { id: string; x: number; z: number; y: number; /** Raio em que se ouve, em metros. */ barulho: number; /** Fração do alcance da visão (ver VISIVEL). */ visivel: number; /** Esquivando: a mordida passa no vazio. */ livre?: boolean }
/** Os campos sincronizados de um Oco (o Schema do servidor serve aqui). */
export interface CorpoOco { tipo: number; origem: string; x: number; z: number; direcao: number; acao: number; vivo: boolean; golpes: number; feridas: number; gritos: number; travessias: number; cacando: boolean }
export interface Saida {
  criar(id: string): CorpoOco; remover(id: string): void; morder(presa: string, dano: number): void;
  /** Pancada numa porta ou janela fechada. */ bater(bloco: number, dano: number): void;
  /** Caiu de vez neste lugar. */ morreu?(id: string, x: number, z: number): void;
}

interface Mente {
  corpo: CorpoOco; def: TipoOco; vida: number;
  alvo: string | null; destino: { x: number; z: number } | null; lembraAte: number;
  passeio: { x: number; z: number } | null; decideEm: number;
  mordeEm: number; podeMorder: number; paradoAte: number; podeGritar: number; somEm: number; repoe: boolean;
  /** Cada Oco enxerga e ouve um pouco diferente. */ olhos: number; ouvidos: number;
  viuEm: number; derrubadoAte: number; buscas: number; travessia: Travessia | null; caidoAte: number; hesita: number; podeBater: number;
  /** Empurrado: voa nesta direção até este tique. */ voo: { dx: number; dz: number; ate: number } | null;
}

/** Todos os Ocos de um mundo. Decide tudo no servidor; não conhece rede nem salas. */
export class Enxame {
  private mentes = new Map<string, Mente>();
  private caminhos: Caminhos;
  private proximoId = 0;
  private agora = 0;
  private reposicoes: number[] = [];

  constructor(private mapa: Terreno, quebraveis: ReadonlySet<number>, private saida: Saida, private sorte = Math.random) {
    this.caminhos = new Caminhos(mapa, quebraveis);
  }

  get vivos() { return [...this.mentes.values()].filter((m) => m.corpo.vivo).length; }

  /** Uma porta ou janela mudou: os caminhos precisam ser refeitos. */
  terrenoMudou() { this.caminhos.limpar(); }

  /** Barulho solto (vidro quebrando, porta batendo): quem ouve vai ver o que foi. */
  barulho(x: number, z: number, raio: number) {
    for (const m of this.mentes.values()) if (m.corpo.vivo && !m.alvo && Math.hypot(m.corpo.x - x, m.corpo.z - z) < raio * m.ouvidos) this.avisar(m, x, z);
  }

  /** Há algum Oco neste vão? */
  ocupa(x: number, z: number, raio: number) { return [...this.mentes.values()].some((m) => m.corpo.vivo && Math.hypot(m.corpo.x - x, m.corpo.z - z) < raio); }

  /** Povoa as zonas "ocos" do mapa. */
  povoar() {
    for (const z of this.mapa.zonas.filter((o) => o.tipo === "ocos")) for (let i = 0; i < z.quantidade; i++) this.nascer([]);
  }

  por(tipo: number, x: number, z: number, origem = "", repoe = false): string {
    const id = `o${this.proximoId++}`, corpo = this.saida.criar(id), def = OCOS[tipo];
    Object.assign(corpo, { tipo, origem, x, z, direcao: this.sorte() * Math.PI * 2 });
    this.mentes.set(id, { corpo, def, vida: def.vida, alvo: null, destino: null, lembraAte: 0, passeio: null, decideEm: this.agora + this.sorte() * 5 * TPS, mordeEm: 0, podeMorder: 0, paradoAte: 0, podeGritar: 0, somEm: 0, repoe,
      olhos: 0.75 + this.sorte() * 0.5, ouvidos: 0.75 + this.sorte() * 0.5, viuEm: -1e9, derrubadoAte: 0, buscas: 0, travessia: null, caidoAte: 0, hesita: 0, podeBater: 0, voo: null });
    return id;
  }

  passo(dt: number, presas: Presa[]) {
    this.agora++;
    let n = 0;
    for (const [id, m] of this.mentes) {
      if (!m.corpo.vivo) { if (this.agora >= m.somEm) { this.mentes.delete(id); this.saida.remover(id); } continue; }
      if ((this.agora + n++) % 4 === 0) this.perceber(m, presas);
      this.agir(m, presas, dt);
    }
    this.afastar();
    if (this.reposicoes.length && this.agora >= this.reposicoes[0] && this.nascer(presas)) this.reposicoes.shift();
  }

  /** Golpe em leque à frente do jogador. Devolve quantos foram atingidos. */
  golpear(x: number, z: number, direcao: number, g: { dano: number; alcance: number; meiaAbertura: number; empurrao: number; derruba?: boolean; /** Quantos pega de uma vez, do mais perto ao mais longe. */ alvos?: number }): number {
    let atingidos = 0;
    const longe = (m: Mente) => Math.hypot(m.corpo.x - x, m.corpo.z - z);
    for (const [id, m] of [...this.mentes].sort((a, b) => longe(a[1]) - longe(b[1]))) {
      if (atingidos >= (g.alvos ?? Infinity)) break;
      const c = m.corpo, dx = c.x - x, dz = c.z - z, d = Math.hypot(dx, dz);
      if (!c.vivo || d > g.alcance || (d > 0.4 && entreAngulos(Math.atan2(dx, dz), direcao) > g.meiaAbertura) || !linhaLivre(this.mapa, x, z, c.x, c.z, 0.05)) continue;
      atingidos++;
      m.vida -= g.dano * (this.agora < m.caidoAte ? 2 : 1); // caído, leva o dobro
      c.feridas = (c.feridas + 1) & 255;
      const l = d || 1;
      if (!m.travessia) this.empurrar(c, (dx / l) * g.empurrao, (dz / l) * g.empurrao);
      m.paradoAte = Math.max(m.paradoAte, this.agora + 9); m.mordeEm = 0;
      this.avisar(m, x, z);
      if (g.derruba && m.vida > 0 && !m.travessia) {
        c.direcao = Math.atan2(-dx, -dz); // cai de costas, de frente para quem empurrou
        m.voo = { dx: dx / l, dz: dz / l, ate: this.agora + EMPURRAO.voo * TPS };
        m.derrubadoAte = m.caidoAte = m.paradoAte = this.agora + EMPURRAO.caido * TPS;
      }
      if (m.vida <= 0) {
        c.vivo = false; c.acao = ACAO.parado; m.somEm = this.agora + CORPO_NO_CHAO;
        this.saida.morreu?.(id, c.x, c.z);
        if (m.repoe) this.reposicoes.push(this.agora + REPOSICAO);
      }
    }
    return atingidos;
  }

  private avisar(m: Mente, x: number, z: number) { m.destino = { x, z }; m.passeio = null; m.buscas = 0; m.lembraAte = this.agora + MEMORIA; }

  private perceber(m: Mente, presas: Presa[]) {
    const c = m.corpo;
    let perto = Infinity, achada: Presa | null = null, viu = false;
    for (const p of presas) {
      const dx = p.x - c.x, dz = p.z - c.z, d = Math.hypot(dx, dz);
      const f = p.id === m.alvo && this.agora - m.viuEm < ATENTO ? Math.max(p.visivel, 0.7) : p.visivel;
      const ve = d < VISAO.alcance * m.olhos * f && (d < VISAO.colado * Math.min(1, f * 2) || entreAngulos(Math.atan2(dx, dz), c.direcao) < VISAO.meiaAbertura) && visaoLivre(this.mapa, c.x, c.z, p.x, p.z);
      if ((ve || d < p.barulho * m.ouvidos) && d < perto) { perto = d; achada = p; viu = ve; }
    }
    if (!achada) return;
    m.alvo = achada.id;
    if (viu) m.viuEm = this.agora;
    this.avisar(m, achada.x, achada.z);
    if (viu && m.def.grita && this.agora >= m.podeGritar) {
      c.gritos = (c.gritos + 1) & 255;
      m.podeGritar = this.agora + 15 * TPS; m.paradoAte = this.agora + TPS;
      for (const o of this.mentes.values()) if (o !== m && o.corpo.vivo && Math.hypot(o.corpo.x - c.x, o.corpo.z - c.z) < BARULHO.grito) this.avisar(o, achada.x, achada.z);
    }
  }

  private agir(m: Mente, presas: Presa[], dt: number) {
    const c = m.corpo;
    c.cacando = m.destino !== null;
    if (m.travessia) {
      c.acao = ACAO.transpor;
      if (!passoTravessia(c, m.travessia, dt)) return;
      m.travessia = null; m.mordeEm = 0;
      m.caidoAte = m.paradoAte = this.agora + TRANSPOR.caido * TPS; // cai do outro lado e demora a levantar
    }
    if (m.voo) {
      const passo = (EMPURRAO.longe / EMPURRAO.voo) * dt;
      this.empurrar(c, m.voo.dx * passo, m.voo.dz * passo);
      if (this.agora >= m.voo.ate) m.voo = null;
    }
    c.acao = this.agora < m.derrubadoAte ? ACAO.derrubado : this.agora < m.caidoAte ? ACAO.caido : ACAO.parado;
    if (m.mordeEm) { // mordida já começou: acerta se a presa não saiu do alcance
      if (this.agora < m.mordeEm) return;
      m.mordeEm = 0;
      const p = presas.find((k) => k.id === m.alvo);
      if (p && !p.livre && p.y < 0.5 && Math.hypot(p.x - c.x, p.z - c.z) < MORDIDA.alcanceFinal) this.saida.morder(p.id, m.def.dano);
      return;
    }
    if (this.agora < m.paradoAte) return;

    if (m.destino) {
      const p = presas.find((k) => k.id === m.alvo);
      if (p && Math.hypot(p.x - c.x, p.z - c.z) < MORDIDA.alcance && linhaLivre(this.mapa, c.x, c.z, p.x, p.z, 0.05)) {
        c.direcao = Math.atan2(p.x - c.x, p.z - c.z);
        if (this.agora >= m.podeMorder) {
          c.golpes = (c.golpes + 1) & 255;
          m.mordeEm = this.agora + MORDIDA.atraso * TPS; m.podeMorder = this.agora + MORDIDA.intervalo * TPS;
        }
        return;
      }
      if (this.agora > m.lembraAte) { m.destino = null; m.alvo = null; m.decideEm = this.agora + 2 * TPS; return; }
      if (Math.hypot(m.destino.x - c.x, m.destino.z - c.z) > 0.7) return this.irPara(m, m.destino, m.buscas ? m.def.velocidade * 0.7 : m.def.velocidade, dt, ACAO.correr);
      // Chegou e não achou ninguém: procura em volta por alguns segundos.
      const a = this.sorte() * Math.PI * 2, d = 1.5 + this.sorte() * 2.5, x = c.x + Math.sin(a) * d, z = c.z + Math.cos(a) * d;
      if (linhaLivre(this.mapa, c.x, c.z, x, z)) { m.destino = { x, z }; m.buscas++; m.paradoAte = this.agora + TPS * (0.4 + this.sorte()); }
      return;
    }

    // À toa: anda um pouco, para, escolhe outro rumo.
    if (m.passeio && Math.hypot(m.passeio.x - c.x, m.passeio.z - c.z) > 0.4 && this.agora < m.decideEm) return this.irPara(m, m.passeio, m.def.velocidade * 0.5, dt, ACAO.andar);
    if (m.passeio) { m.passeio = null; m.decideEm = this.agora + (2 + this.sorte() * 6) * TPS; return; }
    if (this.agora < m.decideEm) return;
    // Quase metade das vezes anda na direção de outro Oco: com o tempo, formam bandos.
    const par = this.sorte() < 0.4 ? [...this.mentes.values()].find((o) => o !== m && o.corpo.vivo && Math.abs(Math.hypot(o.corpo.x - c.x, o.corpo.z - c.z) - 7) < 5) : undefined;
    const a = par ? Math.atan2(par.corpo.x - c.x, par.corpo.z - c.z) : this.sorte() * Math.PI * 2, d = 2 + this.sorte() * 4, x = c.x + Math.sin(a) * d, z = c.z + Math.cos(a) * d;
    m.decideEm = this.agora + 12 * TPS;
    if (linhaLivre(this.mapa, c.x, c.z, x, z)) m.passeio = { x, z }; else m.decideEm = this.agora + TPS;
  }

  private irPara(m: Mente, destino: { x: number; z: number }, vel: number, dt: number, acao: number) {
    const c = m.corpo;
    const rumo = linhaLivre(this.mapa, c.x, c.z, destino.x, destino.z) ? { ...destino, obstaculo: -1 } : this.caminhos.proximo(c.x, c.z, destino.x, destino.z);
    if (!rumo) return;
    const dx = rumo.x - c.x, dz = rumo.z - c.z, d = Math.hypot(dx, dz);
    if (d < 0.01) return;
    if (rumo.obstaculo >= 0 && d < 0.72) return this.vencer(m, rumo.obstaculo, dx, dz);
    m.hesita = 0;
    if (mover(this.mapa, c, { dx: dx / d, dz: dz / d, correr: false }, { andar: vel, correr: vel }, dt)) c.acao = acao;
  }

  /** Diante de um obstáculo: passa por cima de cerca e janela aberta; bate no que está fechado. */
  private vencer(m: Mente, bloco: number, dx: number, dz: number) {
    const c = m.corpo;
    c.direcao = Math.atan2(dx, dz);
    if (this.mapa.pulavel[bloco]) {
      m.hesita ||= this.agora + (0.5 + this.sorte() * 0.8) * TPS;
      if (this.agora < m.hesita) return;
      m.hesita = 0;
      m.travessia = acharTravessia(this.mapa, c.x, c.z, dx, dz, TRANSPOR.duracaoOco);
      if (m.travessia) c.travessias = (c.travessias + 1) & 255;
    } else if (this.agora >= m.podeBater) {
      m.podeBater = this.agora + BATIDA.intervalo * TPS * (0.8 + this.sorte() * 0.4);
      c.golpes = (c.golpes + 1) & 255;
      this.saida.bater(bloco, BATIDA.dano);
    }
  }

  /** Abre espaço entre Ocos encostados, sem empurrar ninguém para dentro da parede. */
  private afastar() {
    const l = [...this.mentes.values()].filter((m) => m.corpo.vivo && !m.travessia).map((m) => m.corpo);
    for (let i = 0; i < l.length; i++) for (let j = i + 1; j < l.length; j++) {
      const a = l[i], b = l[j], dx = b.x - a.x, dz = b.z - a.z;
      if (Math.abs(dx) > ESPACO || Math.abs(dz) > ESPACO) continue;
      const d = Math.hypot(dx, dz);
      if (d >= ESPACO) continue;
      const f = (ESPACO - d) * 0.15, ux = d ? dx / d : 1, uz = d ? dz / d : 0;
      this.empurrar(a, -ux * f, -uz * f); this.empurrar(b, ux * f, uz * f);
    }
  }

  private empurrar(c: CorpoOco, dx: number, dz: number) {
    if (cabe(this.mapa, c.x + dx, c.z)) c.x += dx;
    if (cabe(this.mapa, c.x, c.z + dz)) c.z += dz;
  }

  /** Cria um Oco em alguma zona, longe dos jogadores. */
  private nascer(presas: Presa[]): boolean {
    const zonas = this.mapa.zonas.filter((o) => o.tipo === "ocos" && o.quantidade > 0);
    const total = zonas.reduce((s, z) => s + z.quantidade, 0);
    for (let t = 0; t < 40; t++) {
      let r = this.sorte() * total;
      const o = zonas.find((k) => (r -= k.quantidade) < 0) ?? zonas[0];
      if (!o) return false;
      const x = o.x + this.sorte() * o.largura, z = o.z + this.sorte() * o.fundo;
      if (!cabe(this.mapa, x, z) || presas.some((p) => Math.hypot(p.x - x, p.z - z) < 18)) continue;
      const s = this.sorte(), agua = /açude|rio|represa/i.test(o.nome);
      this.por(s < 0.12 ? OCO.gritador : s < (agua ? 0.7 : 0.25) ? OCO.encharcado : OCO.comum, x, z, "", true);
      return true;
    }
    return false;
  }
}
