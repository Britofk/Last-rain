import {
  ACAO, ITENS, JANELA, NOME_MOVEL, OCO, PASSO, PERSONAGENS, RECEITAS, SOCO, TAREFA, TRANSPOR, acharTravessia, alcanca, alcancaChao, alcancaMovel, buscarPersonagem, cargaMaxima, entreAngulos, listarRecipientes, objetoPerto, pertoDePeca, pesoDe, recipientePerto, usosDe, visaoLivre,
  type Comando, type EstadoVisto, type ItemVisto, type JogadorVisto, type Movel, type OcoVisto, type Recipiente,
} from "@uc/shared";
import type { Cenario } from "./cenario.ts";
import type { Entrada } from "./entrada.ts";
import { ATRASO, Relogio, Trilha } from "./interpolacao.ts";
import type { Conteudo, Inventario, ItemNaLista } from "./inventario.ts";
import { ItensNoChao } from "./itens3d.ts";
import type { Palco } from "./palco.ts";
import { Boneco, aparenciaJogador, aparenciaOco } from "./personagens3d.ts";
import type { Sala } from "./rede.ts";
import type { Som } from "./som.ts";

/** Envio fora do ritmo do desenho: um PC lento não anda mais devagar. */
const LEITURA_MS = 25, REPETIR_MS = 100;
/** Ocos mais longe que isso do centro da tela, em metros, não são desenhados nem animados. */
const VISTA = 34;
/** Ocos atrás do personagem só são percebidos até esta distância. */
const NUCA = 7;

const FAZENDO = ["", "Vasculhando", "Comendo", "Bebendo", "Tratando a ferida", "Fazendo"];

interface Contadores { golpes: number; feridas: number; travessias: number }
interface Presenca extends Contadores { esquivas: number; boneco: Boneco; trilha: Trilha; etiqueta: HTMLSpanElement; dados: JogadorVisto; personagem: string; gestos: number; acao: number; nova: boolean; passada: Passada; tarefaEm: number; tarefa: number; quebras: number; coisas: number }
interface OcoNaTela extends Contadores { boneco: Boneco; trilha: Trilha; dados: OcoVisto; gritos: number; cacando: boolean; vivo: boolean; acao: number; nova: boolean; passada: Passada; voz: number; gemeEm: number; visto: number }
interface Passada { x: number; z: number; andou: number }

export interface Avisos {
  lista(l: { nome: string; papel: string; conectado: boolean; vivo: boolean; eu: boolean }[]): void;
  corpo(c: { vida: number; vidaMaxima: number; folego: number; comida: number; agua: number; doente: boolean; curando: boolean; arma: string; sangrando: boolean; escondido: boolean; agachado: boolean }): void;
  ferido(): void;
  /** O que está fazendo e quanto já fez, de 0 a 1; null quando nada. */
  tarefa(t: { nome: string; feito: number } | null): void;
  /** O que dá para fazer aqui: tecla e ação. */
  dicas(d: [tecla: string, acao: string][]): void;
  /** Personagem que morreu e os que ainda podem ser escolhidos; null quando está vivo. */
  morte(m: { personagem: string; pronto: boolean; livres: string[] } | null): void;
}

/** Desenha o que o servidor manda, faz o som e envia os comandos do jogador. Não decide nada. */
export class Partida {
  private presencas = new Map<string, Presenca>();
  private ocos = new Map<string, OcoNaTela>();
  private objetos = new Map<number, { estado: number; batidas: number }>();
  private relogio = new Relogio();
  private ultimo: Comando = { dx: 0, dz: 0, correr: false, agachar: false };
  private enviadoEm = 0;
  private leitura = window.setInterval(() => this.enviar(), LEITURA_MS);
  /** O desenho anda um pouco atrás do servidor; animações e sons esperam a mesma hora da posição. */
  private agenda: { t: number; f: () => void }[] = [];
  private dicaEm = 0;
  private noChao: ItensNoChao;
  private saque: Recipiente[];
  /** Móvel aberto no painel, ou sendo vasculhado para abrir. */
  private movel: Recipiente | null = null;

  constructor(private sala: Sala, private palco: Palco, private cenario: Cenario, private entrada: Entrada, private som: Som, private nomes: HTMLElement, private avisos: Avisos, private painel: Inventario) {
    this.noChao = new ItensNoChao(palco.cena);
    this.saque = listarRecipientes(cenario.terreno);
    sala.onStateChange((e) => {
      if (!e.jogadores || !e.ocos) return;
      this.relogio.receber(e.tick, performance.now() / 1000);
      const depois = (f: () => void) => this.agenda.push({ t: e.tick * PASSO, f });
      this.atualizarObjetos(e, depois);
      e.jogadores.forEach((j, id) => {
        let p = this.presencas.get(id);
        if (p && p.personagem !== j.personagem) { this.remover(p); p = undefined; }
        if (!p) this.presencas.set(id, (p = this.criar(j)));
        this.atualizarJogador(e.tick, p, j, id === sala.sessionId, depois);
      });
      for (const [id, p] of this.presencas) if (!e.jogadores.get(id)) { this.remover(p); this.presencas.delete(id); }
      this.atualizarOcos(e.tick, e.ocos, depois);
      this.noChao.atualizar(e.chao);
      this.mostrarItens();
      this.informar(e.mortos);
    });
  }

  private atualizarJogador(tick: number, p: Presenca, j: JogadorVisto, eu: boolean, depois: (f: () => void) => void) {
    const som = (nome: string, volume = 1, alcance = 16) => this.som.tocar(nome, { x: p.trilha.fim.x, z: p.trilha.fim.z, volume, alcance });
    p.trilha.receber(tick, j);
    if (p.acao !== j.acao) {
      const antes = p.acao, { acao } = j;
      p.acao = acao;
      depois(() => {
        p.boneco.acao(acao);
        if (acao === ACAO.pular) som("pulo", 0.8);
        if (antes === ACAO.pular) som("pouso", 0.8);
      });
    }
    if (p.travessias !== j.travessias) {
      p.travessias = j.travessias;
      depois(() => { p.boneco.tocar("Transpor", 1, true); som("pano", 0.7); });
      // Mãos na cerca, pernas por cima, pés no chão.
      const t = tick * PASSO, em = (k: number, f: () => void) => this.agenda.push({ t: t + TRANSPOR.duracao * k, f });
      em(0.12, () => som("apoio", 0.7)); em(0.4, () => som("pano", 0.6)); em(0.62, () => som("pouso", 0.9));
    }
    if (p.esquivas !== j.esquivas) { p.esquivas = j.esquivas; depois(() => { p.boneco.tocar(["Rolar", "Recuar", "DesviarEsq", "DesviarDir"][j.desvio], 1, true); som("deslize", 0.9); }); }
    const mao = j.itens.get(j.mao)?.tipo ?? "";
    let mochila = false, coisas = 0;
    j.itens.forEach((i) => { coisas++; if (i.tipo === "mochila") mochila = true; });
    if (j.vida || j.virou) { p.boneco.segurar(mao); p.boneco.mochila(mochila); }
    if (p.quebras !== j.quebras) { p.quebras = j.quebras; som("quebra_arma"); }
    if (p.coisas !== coisas) { p.coisas = coisas; if (!p.nova && p.tarefa === j.tarefa) som("pega", 1, 8); }
    if (p.tarefaEm !== j.tarefaEm || p.tarefa !== j.tarefa) {
      p.tarefaEm = j.tarefaEm; p.tarefa = j.tarefa;
      if (!j.tarefa) p.boneco.soltar();
      else if (j.tarefa === TAREFA.comer) { som("come", 1, 8); this.agenda.push({ t: tick * PASSO + 1, f: () => { if (p.tarefa === TAREFA.comer) som("come", 0.8, 8); } }); }
      else som(j.tarefa === TAREFA.vasculhar ? "abre_movel" : j.tarefa === TAREFA.beber ? "garrafa" : "pano", 1, 10);
    }
    if (p.gestos !== j.gestos) { p.gestos = j.gestos; p.boneco.tocar("Mexer", 1.9); }
    if (p.golpes !== j.golpes) { p.golpes = j.golpes; p.boneco.tocar(["Soco", "SocoOutro", "Empurrao", "Slash", "Stab"][j.golpe], this.ritmo(j)); som("soco", 0.7); }
    if (p.feridas !== j.feridas) {
      p.feridas = j.feridas;
      if (j.vida) p.boneco.ferir();
      som("mordida", 0.9);
      if (eu) this.avisos.ferido();
    }
    if (!j.vida) p.boneco.cair();
    p.boneco.raiz.visible = !j.virou;
  }

  private atualizarOcos(tick: number, ocos: EstadoVisto["ocos"], depois: (f: () => void) => void) {
    ocos.forEach((o, id) => {
      let n = this.ocos.get(id);
      if (!n) {
        const acaso = (Number(id.slice(1)) * 0.618) % 1, boneco = new Boneco(aparenciaOco(o.tipo, o.origem, acaso));
        this.palco.cena.add(boneco.raiz);
        this.ocos.set(id, (n = { boneco, trilha: new Trilha(), dados: o, golpes: o.golpes, feridas: o.feridas, gritos: o.gritos, travessias: o.travessias, cacando: o.cacando, vivo: o.vivo, acao: -1, nova: true,
          passada: { x: o.x, z: o.z, andou: 0 }, voz: (o.tipo === OCO.encharcado ? 0.72 : o.tipo === OCO.gritador ? 1.15 : 0.85) + acaso * 0.22, gemeEm: 1 + acaso * 9, visto: 0 }));
      }
      const oco = n, falar = (nome: string, volume = 1, alcance = 20) => this.falar(oco, nome, volume, alcance);
      n.trilha.receber(tick, o);
      if (n.acao !== o.acao) {
        const { acao } = o;
        n.acao = acao;
        depois(() => { oco.boneco.acao(acao); if (acao === ACAO.derrubado) { oco.boneco.tocar("Derrubado", 1, true); this.agenda.push({ t: tick * PASSO + 0.4, f: () => this.som.tocar("queda", { x: o.x, z: o.z, volume: 0.9 }) }); } if (acao === ACAO.caido) { oco.boneco.tocar("Levantar", 1.1); this.som.tocar("pouso", { x: o.x, z: o.z }); } });
      }
      if (n.travessias !== o.travessias) { n.travessias = o.travessias; depois(() => { oco.boneco.tocar("Transpor", TRANSPOR.duracao / TRANSPOR.duracaoOco, true); this.som.tocar("apoio", { x: o.x, z: o.z, volume: 0.8 }); }); }
      if (n.golpes !== o.golpes) { n.golpes = o.golpes; n.boneco.tocar(o.origem ? "Punch" : "Arranhar", o.origem ? 0.95 : 1.5); falar("oco_ataca", 1, 14); }
      if (n.gritos !== o.gritos) { n.gritos = o.gritos; n.boneco.tocar("Wave", 1.6); this.som.tocar("oco_grita", { x: o.x, z: o.z, volume: 1, alcance: 40, ritmo: 1.05 }); }
      if (n.feridas !== o.feridas) { n.feridas = o.feridas; n.boneco.ferir(); this.som.tocar("acerto", { x: o.x, z: o.z }); if (o.vivo) falar("oco_dor", 0.8); }
      if (n.cacando !== o.cacando) { n.cacando = o.cacando; if (o.cacando) { falar("oco_nota", 1, 16); n.gemeEm = 2 + Math.random() * 3; } }
      if (n.vivo && !o.vivo) { n.vivo = false; n.boneco.cair(); falar("oco_morre"); }
    });
    for (const [id, n] of this.ocos) if (!ocos.get(id)) { n.boneco.descartar(); this.ocos.delete(id); }
  }

  /** Voz de um Oco: atrás de parede chega abafada. */
  private falar(n: OcoNaTela, nome: string, volume: number, alcance: number) {
    const { x, z } = n.dados, eu = this.eu?.dados;
    this.som.tocar(nome, { x, z, volume, alcance, ritmo: n.voz, abafado: !!eu && !visaoLivre(this.cenario.terreno, eu.x, eu.z, x, z) });
  }

  private atualizarObjetos(e: EstadoVisto, depois: (f: () => void) => void) {
    e.objetos?.forEach((o, id) => {
      const bloco = Number(id), v = this.objetos.get(bloco), tipo = this.cenario.esquadrias.obter(bloco)?.tipo;
      if (!v) { this.objetos.set(bloco, { estado: o.estado, batidas: o.batidas }); this.cenario.mudarObjeto(bloco, o.estado); return; }
      const largura = this.cenario.terreno.largura, x = (bloco % largura) + 0.5, z = Math.floor(bloco / largura) + 0.5;
      if (v.batidas !== o.batidas) { v.batidas = o.batidas; this.cenario.esquadrias.bater(bloco); this.som.tocar("batida", { x, z, alcance: 26 }); }
      if (v.estado === o.estado) return;
      const { estado } = o;
      v.estado = estado;
      this.cenario.mudarObjeto(bloco, estado);
      depois(() => this.som.tocar(tipo === "porta" ? ["porta_fecha", "porta_abre", "arromba"][estado] : ["janela", "janela", "vidro", "cacos"][estado], { x, z, volume: estado === 2 ? 1.3 : 0.9, alcance: estado === 2 ? 34 : 16 }));
    });
  }

  quadro(dt: number) {
    const servidor = this.relogio.servidor(performance.now() / 1000), t = servidor - ATRASO;
    for (let i = 0; i < this.agenda.length; i++) if (this.agenda[i].t <= t) { this.agenda.splice(i--, 1)[0].f(); }
    let mx = 0, mz = 0;
    for (const [id, p] of this.presencas) {
      const pose = p.trilha.em(t);
      if (!pose) continue;
      p.boneco.raiz.position.set(pose.x, pose.y, pose.z);
      if (p.nova) { p.boneco.raiz.rotation.y = pose.direcao; p.nova = false; }
      p.boneco.virar(pose.direcao, dt);
      const { tarefa } = p.dados;
      if (tarefa && !p.boneco.ocupado) p.boneco.tocar(tarefa === TAREFA.comer || tarefa === TAREFA.beber ? "Consumir" : "Mexer", 0.8);
      p.boneco.animar(dt);
      if (id === this.sala.sessionId) {
        this.avisos.tarefa(tarefa ? { nome: FAZENDO[tarefa], feito: Math.max(0, Math.min(1, (servidor / PASSO - p.dados.tarefaEm) / p.dados.tarefaDura)) } : null);
        mx = pose.x; mz = pose.z;
        const c = this.ultimo;
        this.palco.mirar(pose.x, pose.z, true, (c.dx !== 0 || c.dz !== 0) && !this.entrada.arrastando);
        this.cenario.atualizar(pose.x, pose.z, this.palco.centro.x, this.palco.centro.z);
        this.som.ouvir(pose.x, pose.z);
      }
      this.pisar(p, pose.x, pose.z);
    }
    this.cenario.esquadrias.animar(dt);
    const eu = this.eu, olhar = eu?.boneco.raiz.rotation.y ?? 0, centro = this.palco.centro;
    for (const n of this.ocos.values()) {
      const pose = n.trilha.em(t);
      if (!pose) continue;
      const d = Math.hypot(pose.x - mx, pose.z - mz);
      // Só se vê o que o personagem veria: nada atrás de parede, e pouco atrás da nuca.
      const vejo = !eu?.dados.vida || ((d < NUCA || entreAngulos(Math.atan2(pose.x - mx, pose.z - mz), olhar) < 1.75) && visaoLivre(this.cenario.terreno, mx, mz, pose.x, pose.z));
      n.visto = n.nova ? (vejo ? 1 : 0) : Math.max(0, Math.min(1, n.visto + (vejo ? dt * 5 : -dt * 2.5)));
      n.boneco.raiz.visible = n.visto > 0.02 && Math.hypot(pose.x - centro.x, pose.z - centro.z) < VISTA;
      n.boneco.raiz.position.set(pose.x, 0, pose.z);
      if (n.nova) { n.boneco.raiz.rotation.y = pose.direcao; n.nova = false; }
      if (n.vivo) {
        n.gemeEm -= dt;
        if (n.gemeEm <= 0) { n.gemeEm = n.cacando ? 4 + Math.random() * 5 : 12 + Math.random() * 20; this.falar(n, "oco_geme", n.cacando ? 1 : 0.6, n.cacando ? 16 : 11); }
        if (d < 14) this.arrastarPes(n, pose.x, pose.z);
      }
      if (!n.boneco.raiz.visible) continue;
      n.boneco.opacidade(n.visto);
      n.boneco.virar(pose.direcao, dt * 0.5);
      n.boneco.animar(dt);
    }
    this.som.fundo("mata", 1);
    this.som.fundo("agua", Math.max(0, 1 - Math.hypot(mx - 10, mz - 52.5) / 17));
    if (servidor > this.dicaEm) { this.dicaEm = servidor + 0.12; this.aconselhar(); }
  }

  /** Um som de passo a cada distância andada, conforme o chão. */
  private pisar(p: Presenca, x: number, z: number) {
    const s = p.passada, a = p.dados.acao;
    const d = Math.hypot(x - s.x, z - s.z);
    s.x = x; s.z = z;
    if (!p.dados.vida || d > 1 || (a !== ACAO.andar && a !== ACAO.correr && a !== ACAO.andarAgachado)) return;
    s.andou += d;
    const solo = this.cenario.solo(x, z), correndo = a === ACAO.correr;
    if (s.andou < (correndo ? 1.35 : a === ACAO.andar ? 0.78 : 0.6)) return;
    s.andou = 0;
    const nome = solo === "moita" ? "passo_moita" : solo === "piso" ? "passo_casa" : solo === "terra" ? "passo_terra" : solo === "grama" ? "passo_grama" : "passo_rua";
    const volume = correndo ? 0.8 : a === ACAO.andar ? 0.4 : 0.12;
    this.som.tocar(nome, { x, z, volume, ritmo: correndo ? 1.08 : 0.95, alcance: correndo ? 20 : 12 });
    if (correndo) this.som.tocar("pano", { x, z, volume: 0.14 });
  }
  private arrastarPes(n: OcoNaTela, x: number, z: number) {
    const s = n.passada;
    s.andou += Math.hypot(x - s.x, z - s.z); s.x = x; s.z = z;
    if (s.andou < 0.7) return;
    s.andou = 0;
    const solo = this.cenario.solo(x, z);
    this.som.tocar(solo === "piso" ? "passo_casa" : solo === "asfalto" ? "passo_terra" : "passo_grama", { x, z, volume: 0.35, ritmo: 0.75, alcance: 9 });
  }

  /** Velocidade da animação do golpe, para o contato coincidir com o do servidor. */
  private ritmo(j: JogadorVisto) {
    const a = ITENS[j.itens.get(j.mao)?.tipo ?? ""]?.arma;
    return j.golpe === 2 ? 1.25 : j.golpe > 2 && a ? 0.78 / a.intervalo : 1.35;
  }

  /** Mostra as teclas que servem para o que está à frente. */
  private aconselhar() {
    const eu = this.eu?.dados, d: [string, string][] = [];
    if (eu?.vida && eu.acao !== ACAO.transpor && eu.acao !== ACAO.esquivar && eu.acao !== ACAO.pular) {
      const { terreno, esquadrias } = this.cenario, c = this.ultimo, anda = c.dx !== 0 || c.dz !== 0;
      const estado = (o: Movel) => this.objetos.get(o.bloco)?.estado ?? 0;
      const v = acharTravessia(terreno, eu.x, eu.z, anda ? c.dx : Math.sin(eu.direcao), anda ? c.dz : Math.cos(eu.direcao));
      if (v) { const j = esquadrias.obter(v.bloco); d.push(["Espaço", !j ? "passar por cima" : estado(j) === JANELA.quebrada ? "pular a janela (os cacos cortam)" : "pular a janela"]); }
      const a = this.alvo(eu), o = a?.porta;
      if (a?.item) d.push(["E", `pegar ${ITENS[a.item.tipo].nome.toLowerCase()}`]);
      if (a?.movel) {
        const r = this.sala.state.recipientes?.get(String(a.movel.bloco)), nome = NOME_MOVEL[a.movel.tipo]?.toLowerCase() ?? "móvel", visto = this.painel.aberto && this.movel === a.movel;
        if (!eu.tarefa) d.push(["E", visto ? "fechar" : !r ? `vasculhar: ${nome}` : `abrir: ${nome}${r.itens.size ? "" : " (vazio)"}`]);
      }
      if (o) {
        const e = estado(o), nome = o.tipo === "porta" ? "a porta" : "a janela";
        const preso = e === 1 && o.tipo === "porta" && [...this.ocos.values()].some((n) => n.dados.vivo && Math.hypot(n.dados.x - o.x - 0.5, n.dados.z - o.z - 0.5) < 0.55);
        if (preso) d.push(["!", "um Oco está no vão da porta"]); else if (e < 2) d.push(["E", `${e ? "fechar" : "abrir"} ${nome}`]);
        if (o.tipo === "janela" && e === 0) d.push(["F", "quebrar o vidro"]);
        if (o.tipo === "janela" && e === JANELA.quebrada) d.push(["F", "tirar os cacos"]);
      }
    }
    this.avisos.dicas(d);
  }
  /** O que a tecla E usa: item aos pés, porta ou móvel, o que estiver mais à mão. */
  private alvo(eu: JogadorVisto): { porta?: Movel; movel?: Recipiente; item?: ItemVisto; id?: string } | null {
    const t = this.cenario.terreno, m = this.mao, porta = this.aoAlcance(eu);
    if (porta && m?.o === porta) return { porta };
    let perto: { item: ItemVisto; id: string; d: number } | null = null;
    this.sala.state.chao?.forEach((item, id) => { const d = Math.hypot(item.x - eu.x, item.z - eu.z); if ((!perto || d < perto.d) && alcancaChao(t, item, eu.x, eu.z)) perto = { item, id, d }; });
    const item = perto as { item: ItemVisto; id: string; d: number } | null, r = recipientePerto(t, this.saque, eu.x, eu.z, eu.direcao);
    if (item && item.d < 0.8) return item;
    if (porta) {
      const dx = porta.x + 0.5 - eu.x, dz = porta.z + 0.5 - eu.z, h = Math.hypot(dx, dz) || 1, nota = h + (1 - (dx * Math.sin(eu.direcao) + dz * Math.cos(eu.direcao)) / h) * 0.6;
      if (!r || nota <= r.nota) return { porta };
    }
    return r ? { movel: r.r } : item;
  }

  /** Atualiza o painel; o móvel fecha sozinho quando se sai de perto. */
  private mostrarItens() {
    const eu = this.eu?.dados, s = this.sala.state, t = this.cenario.terreno;
    if (!eu?.vida) { this.painel.mostrar(false); this.movel = null; return; }
    const r = this.movel, aberto = r && s.recipientes.get(String(r.bloco));
    if (r && !alcancaMovel(t, r.blocos, eu.x, eu.z)) { this.movel = null; if (aberto) this.painel.mostrar(false); }
    else if (r && aberto && this.esperando) { this.esperando = false; this.painel.mostrar(true); }
    else if (r && !aberto && !eu.tarefa && performance.now() - this.pediuEm > 600) { this.movel = null; this.esperando = false; } // interrompido
    if (!this.painel.aberto) return;
    const lista = (c: { forEach(f: (i: ItemVisto, id: string) => void): void }) => { const l: ItemNaLista[] = []; c.forEach((i, id) => l.push({ id, tipo: i.tipo, usos: i.usos })); return l; };
    const itens = lista(eu.itens), chao: ItemNaLista[] = [];
    s.chao.forEach((i, id) => { if (alcancaChao(t, i, eu.x, eu.z)) chao.push({ id, tipo: i.tipo, usos: i.usos }); });
    const c: Conteudo = { itens, mao: eu.mao, peso: pesoDe(itens), carga: cargaMaxima(buscarPersonagem(eu.personagem)!, itens), ferido: eu.vida < eu.vidaMaxima || eu.sangrando, chao,
      movel: this.movel && aberto ? { bloco: this.movel.bloco, nome: NOME_MOVEL[this.movel.tipo] ?? "Móvel", itens: lista(aberto.itens) } : null,
      perto: RECEITAS.filter((k) => k.perto && pertoDePeca(t, k.perto, eu.x, eu.z)).map((k) => k.id) };
    this.painel.atualizar(c);
  }
  private esperando = false; private pediuEm = 0;

  mochila() {
    if (!this.eu?.dados.vida) return;
    this.painel.mostrar(!this.painel.aberto);
    if (!this.painel.aberto) this.movel = null;
    this.mostrarItens();
  }
  fecharPainel() { this.painel.mostrar(false); this.movel = null; }
  /** R: próxima arma da mochila; depois da última, mãos livres. */
  trocarArma() {
    const eu = this.eu?.dados, armas: string[] = [];
    if (!eu?.vida) return;
    eu.itens.forEach((i, id) => { if (ITENS[i.tipo].arma) armas.push(id); });
    const n = armas[armas.indexOf(eu.mao) + 1] ?? eu.mao;
    if (n) this.mandar("usar", { item: n });
  }

  /** A última porta usada continua valendo enquanto a pessoa não sai do lugar. */
  private mao: { o: Movel; x: number; z: number } | null = null;
  private aoAlcance(eu: JogadorVisto): Movel | null {
    const { terreno } = this.cenario, m = this.mao;
    if (m && Math.hypot(m.x - eu.x, m.z - eu.z) < 0.7 && alcanca(terreno, m.o, eu.x, eu.z)) return m.o;
    this.mao = null;
    return objetoPerto(terreno, this.moveis, eu.x, eu.z, eu.direcao);
  }
  private get moveis(): Movel[] { return (this.listaMoveis ??= [...this.objetos.keys()].map((b) => this.cenario.esquadrias.obter(b)!).filter(Boolean)); }
  private listaMoveis?: Movel[];

  /** Depois de desenhar, para os nomes acompanharem a câmera deste quadro. */
  posicionarNomes() {
    for (const p of this.presencas.values()) {
      const { x, y, z } = p.boneco.raiz.position, s = this.palco.naTela(x, y + 2.0, z);
      p.etiqueta.style.transform = `translate(${s.x.toFixed(1)}px, ${s.y.toFixed(1)}px) translate(-50%, -100%)`;
      p.etiqueta.classList.toggle("fora", !p.dados.conectado);
      p.etiqueta.hidden = !p.dados.vida;
    }
  }

  private get eu() { return this.presencas.get(this.sala.sessionId); }
  private mandar(tipo: string, dados?: unknown) { if (this.sala.connection.isOpen) this.sala.send(tipo, dados); }

  pular() { if (this.eu?.dados.vida) { this.enviar(); this.mandar("pular"); } }
  esquivar() { if (this.eu?.dados.vida) { this.enviar(); this.mandar("esquivar"); } }
  interagir() {
    const eu = this.eu?.dados, a = eu?.vida ? this.alvo(eu) : null, o = a?.porta;
    if (!eu || !a) return;
    if (a.item) return this.mandar("pegar", { item: a.id });
    if (a.movel) {
      if (this.painel.aberto && this.movel === a.movel) return this.fecharPainel();
      if (eu.tarefa) return;
      this.movel = a.movel;
      if (this.sala.state.recipientes.get(String(a.movel.bloco))) { this.painel.mostrar(true); this.som.tocar("abre_movel", { x: eu.x, z: eu.z, volume: 0.7 }); return this.mostrarItens(); }
      this.esperando = true; this.pediuEm = performance.now();
      return this.mandar("vasculhar", { bloco: a.movel.bloco });
    }
    if (!o) return;
    this.mao = { o, x: eu.x, z: eu.z };
    this.mandar("interagir", { bloco: o.bloco });
  }

  /** Clique: golpeia na direção do ponteiro. Tecla F: no Oco mais próximo, na janela ou porta ao lado, ou para a frente. */
  atacar(ponto: { x: number; y: number } | null) {
    const eu = this.eu;
    if (!eu?.dados.vida) return;
    const { x, z } = eu.boneco.raiz.position;
    let alvo = ponto ? this.palco.noMundo(ponto.x, ponto.y) : null;
    if (!alvo) {
      let perto = (ITENS[eu.dados.itens.get(eu.dados.mao)?.tipo ?? ""]?.arma?.alcance ?? SOCO.alcance) + 1;
      for (const n of this.ocos.values()) {
        const p = n.boneco.raiz.position, d = Math.hypot(p.x - x, p.z - z);
        if (n.dados.vivo && d < perto && visaoLivre(this.cenario.terreno, x, z, p.x, p.z)) { perto = d; alvo = p; }
      }
      const o = alvo ? null : objetoPerto(this.cenario.terreno, this.moveis, x, z, eu.dados.direcao, 1.2);
      if (o) alvo = { x: o.x + 0.5, z: o.z + 0.5 };
    }
    this.mandar("atacar", { direcao: alvo ? Math.atan2(alvo.x - x, alvo.z - z) : eu.dados.direcao });
  }

  renascer(personagem: string) { this.mandar("renascer", { personagem }); }

  encerrar() {
    clearInterval(this.leitura);
    for (const p of this.presencas.values()) this.remover(p);
    for (const n of this.ocos.values()) n.boneco.descartar();
    for (const b of this.objetos.keys()) this.cenario.mudarObjeto(b, 0);
    this.noChao.descartar(); this.fecharPainel(); this.avisos.tarefa(null);
    this.som.fundo("mata", 0); this.som.fundo("agua", 0);
    this.presencas.clear(); this.ocos.clear(); this.sala.removeAllListeners();
  }

  private enviar() {
    const agora = performance.now();
    const c = this.entrada.ler(), u = this.ultimo;
    const mudou = c.dx !== u.dx || c.dz !== u.dz || c.correr !== u.correr || c.agachar !== u.agachar;
    const andando = c.dx !== 0 || c.dz !== 0;
    if (!mudou && !(andando && agora - this.enviadoEm >= REPETIR_MS)) return;
    if (!this.sala.connection.isOpen) return;
    this.sala.send("mover", c);
    this.ultimo = c; this.enviadoEm = agora;
  }

  private criar(j: JogadorVisto): Presenca {
    const boneco = new Boneco(aparenciaJogador(j.personagem)), etiqueta = document.createElement("span");
    etiqueta.textContent = j.nome;
    this.nomes.append(etiqueta);
    this.palco.cena.add(boneco.raiz);
    return { boneco, trilha: new Trilha(), etiqueta, dados: j, personagem: j.personagem, golpes: j.golpes, feridas: j.feridas, travessias: j.travessias, esquivas: j.esquivas, gestos: j.gestos, acao: 0, nova: true, passada: { x: j.x, z: j.z, andou: 0 }, tarefa: 0, tarefaEm: j.tarefaEm, quebras: j.quebras, coisas: j.itens.size };
  }
  private remover(p: Presenca) { p.boneco.descartar(); p.etiqueta.remove(); }

  private nomeDaArma(eu: JogadorVisto) { const i = eu.itens.get(eu.mao); return i ? `${ITENS[i.tipo].nome} ${Math.round((i.usos / usosDe(i.tipo)) * 100)}%` : ""; }

  private assinatura = ""; private corpoAntes = "";
  private informar(mortos: string) {
    const l = [...this.presencas].map(([id, p]) => ({
      nome: p.dados.nome, papel: PERSONAGENS.find((x) => x.id === p.dados.personagem)!.nome, conectado: p.dados.conectado, vivo: p.dados.vida > 0, eu: id === this.sala.sessionId,
    }));
    const eu = this.eu?.dados;
    if (!eu) return;
    const corpo = { vida: eu.vida, vidaMaxima: eu.vidaMaxima, folego: eu.folego, comida: eu.comida, agua: eu.agua, doente: eu.doente, curando: eu.curando, arma: this.nomeDaArma(eu), sangrando: eu.sangrando, escondido: eu.escondido, agachado: eu.acao === ACAO.agachado || eu.acao === ACAO.andarAgachado }, k = JSON.stringify(corpo);
    if (k !== this.corpoAntes) { this.corpoAntes = k; this.avisos.corpo(corpo); }
    const s = JSON.stringify([l, eu.vida > 0, eu.virou, eu.personagem, mortos]);
    if (s === this.assinatura) return;
    this.assinatura = s;
    this.avisos.lista(l);
    const usados = new Set([...mortos.split(","), ...[...this.presencas.values()].filter((p) => p.dados.vida).map((p) => p.dados.personagem)]);
    this.avisos.morte(eu.vida ? null : { personagem: eu.personagem, pronto: eu.virou, livres: PERSONAGENS.filter((p) => !usados.has(p.id)).map((p) => p.id) });
  }
}
