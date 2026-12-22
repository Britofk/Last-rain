import { randomInt } from "node:crypto";
import { Room, ServerError, matchMaker, type Client } from "colyseus";
import {
  ACAO, AGACHADO_VELOCIDADE, BARULHO, CACOS, COMECO, CORPO, DEMORA, DESVIO, EMPURRAO, ESQUIVA, FOLEGO, ITENS, JANELA, LETRAS_CODIGO, MAX_JOGADORES, MAX_NOME, OCO, PARADO, PERSONAGENS, PORTA, RECEITAS, SEGUNDOS_PARA_RECONECTAR, SOCO,
  TAMANHO_CODIGO, TAREFA, TICKS_POR_SEGUNDO, VIDA_OBJETO, VISIVEL, acharTravessia, alcanca, alcancaChao, alcancaMovel, aplicarEstado, buscarPersonagem, cabe, cargaMaxima, dentroDaZona, entreAngulos, iniciarSalto, listarObjetos, listarRecipientes, mover,
  novoTerreno, objetoPerto, pertoDePeca, pesoDe, sortearSaque, usosDe, passoSalto, sairDoVao, passoTravessia, validarComando, velocidadeEsquiva, type Comando, type Movel, type OpcoesEntrada, type Personagem, type Recipiente as MovelComItens, type Salto, type Travessia,
} from "@uc/shared";
import { Enxame, type Presa } from "./enxame.ts";
import { Estado, Item, Jogador, Objeto, Oco, Recipiente } from "./estado.ts";
import { MAPA } from "./mapas.ts";

/** Sem notícias do navegador por este tempo, o personagem para. */
const TICKS_SEM_COMANDO = TICKS_POR_SEGUNDO / 2;
/** Tempo entre a morte e o corpo se levantar como Oco. */
const TICKS_PARA_VIRAR = 4 * TICKS_POR_SEGUNDO;
/** Itens soltos no mundo e dentro de um móvel. Passando disso, os do chão mais antigos somem. */
const MAXIMO = { chao: 250, movel: 40 };

interface Controle {
  comando: Comando; tick: number; personagem: Personagem;
  salto: Salto | null; travessia: Travessia | null; podePular: number;
  golpeEm: number; podeGolpear: number; ultimoGolpe: number; /** Posição na sequência de três golpes. */ serie: number;
  /** Direção e tempo decorrido da esquiva. */ esquiva: { dx: number; dz: number; t: number; tipo: number } | null; podeEsquivar: number;
  feridoEm: number; morreuEm: number;
  folego: number; cansado: boolean; sangra: number;
  /** Barulho feito por uma ação, somado ao dos passos no próximo cálculo. */ estalo: number;
  /** Valores exatos; o estado leva só o inteiro. */ comida: number; agua: number;
  /** Vida que ainda vai voltar pelo curativo. */ cura: number; /** Tiques de enjoo pela água suja. */ doente: number;
  /** O que está fazendo parado; andar, brigar ou apanhar interrompe. */ tarefa: { fim: number; pronto: () => void } | null;
}
const novoControle = (personagem: Personagem, tick: number): Controle =>
  ({ comando: PARADO, tick, personagem, salto: null, travessia: null, podePular: 0, golpeEm: 0, podeGolpear: 0, ultimoGolpe: -1e9, serie: 0, esquiva: null, podeEsquivar: 0, feridoEm: 0, morreuEm: 0, folego: 100, cansado: false, sangra: 0, estalo: 0, comida: 100, agua: 100, cura: 0, doente: 0, tarefa: null });

export class MundoRoom extends Room<{ state: Estado; metadata: { ocupados: string[] } }> {
  maxClients = MAX_JOGADORES;
  maxMessagesPerSecond = 60;
  patchRate = 1000 / TICKS_POR_SEGUNDO;
  state = new Estado();
  private controles = new Map<string, Controle>();
  /** Portas e janelas deste mundo, por bloco. */
  private moveis = new Map<number, Movel>(listarObjetos(MAPA).map((o) => [o.bloco, o]));
  private vidas = new Map<number, number>();
  private terreno = novoTerreno(MAPA);
  private saque = new Map<number, MovelComItens>(listarRecipientes(MAPA).map((r) => [r.bloco, r]));
  private proximoItem = 0;
  /** O que cada morto que se levantou carrega. */
  private bolsos = new Map<string, Item[]>();
  private enxame = new Enxame(this.terreno, new Set(this.moveis.keys()), {
    criar: (id) => { const o = new Oco(); this.state.ocos.set(id, o); return o; },
    remover: (id) => { this.state.ocos.delete(id); },
    morder: (id, dano) => this.ferir(id, dano),
    bater: (bloco, dano) => this.bater(bloco, dano),
    morreu: (id, x, z) => {
      const l = this.bolsos.get(id) ?? sortearSaque("bolsos").map(novoItem);
      this.bolsos.delete(id);
      for (const i of l) this.derrubar(i, x, z);
    },
  });

  messages = {
    mover: (client: Client, dados: unknown) => {
      const c = this.controles.get(client.sessionId);
      if (c) { c.comando = validarComando(dados); c.tick = this.state.tick; }
    },
    pular: (client: Client) => {
      const c = this.controles.get(client.sessionId), j = this.state.jogadores.get(client.sessionId);
      if (!c || !j || !j.vida || c.salto || c.travessia || c.esquiva || this.state.tick < c.podePular) return;
      const { dx, dz } = c.comando.dx || c.comando.dz ? c.comando : { dx: Math.sin(j.direcao), dz: Math.cos(j.direcao) };
      const v = acharTravessia(this.terreno, j.x, j.z, dx, dz);
      if (v) {
        c.travessia = v; c.estalo = BARULHO.transpor; j.travessias = (j.travessias + 1) & 255;
        this.gastar(c, FOLEGO.transpor);
        if (this.state.objetos.get(String(v.bloco))?.estado === JANELA.quebrada && this.moveis.get(v.bloco)?.tipo === "janela" && Math.random() < CACOS.chance) { c.sangra = CACOS.sangra; this.ferir(client.sessionId, CACOS.dano); }
      } else if (c.folego >= FOLEGO.pular) { c.salto = iniciarSalto(c.comando, c.personagem); this.gastar(c, FOLEGO.pular); }
    },
    esquivar: (client: Client) => {
      const c = this.controles.get(client.sessionId), j = this.state.jogadores.get(client.sessionId), tick = this.state.tick;
      if (!c || !j || !j.vida || c.travessia || c.esquiva || tick < c.podeEsquivar || c.folego < FOLEGO.esquiva) return;
      // Dois toques no espaço: o primeiro já virou pulo, e a esquiva toma o lugar dele.
      if (c.salto) { c.salto = null; j.y = 0; this.gastar(c, -FOLEGO.pular); }
      const { dx, dz } = c.comando, n = Math.hypot(dx, dz), s = Math.sin(j.direcao), k = Math.cos(j.direcao);
      // Andando, rola para a frente. Parado, recua. No meio da briga, desvia sem dar as costas.
      const ao = (dx * s + dz * k) / (n || 1), lado = (dx * k - dz * s) / (n || 1);
      const tipo = !n ? DESVIO.recuo : tick - c.ultimoGolpe > ESQUIVA.briga * TICKS_POR_SEGUNDO || ao > 0.7 ? DESVIO.rolar : ao < -0.7 ? DESVIO.recuo : lado > 0 ? DESVIO.esquerda : DESVIO.direita;
      c.esquiva = n ? { dx: dx / n, dz: dz / n, t: 0, tipo } : { dx: -s, dz: -k, t: 0, tipo };
      j.desvio = tipo;
      c.podeEsquivar = tick + ESQUIVA.intervalo * TICKS_POR_SEGUNDO; c.golpeEm = 0; c.podeGolpear = 0; c.estalo = BARULHO.esquiva;
      j.esquivas = (j.esquivas + 1) & 255;
      this.gastar(c, FOLEGO.esquiva);
    },
    atacar: (client: Client, dados: { direcao?: unknown } | undefined) => {
      const c = this.controles.get(client.sessionId), j = this.state.jogadores.get(client.sessionId), tick = this.state.tick;
      if (!c || !j || !j.vida || c.salto || c.travessia || c.esquiva || tick < c.podeGolpear) return;
      const d = Number(dados?.direcao);
      if (Number.isFinite(d)) j.direcao = Math.atan2(Math.sin(d), Math.cos(d));
      c.serie = tick - c.ultimoGolpe <= SOCO.sequencia * TICKS_POR_SEGUNDO ? (c.serie + 1) % 3 : 0;
      j.golpe = c.serie;
      j.golpes = (j.golpes + 1) & 255;
      const arma = armaNaMao(j);
      if (arma && j.golpe !== 2) j.golpe = arma.ponta ? 4 : 3;
      const g = j.golpe === 2 ? EMPURRAO : arma ?? SOCO;
      this.parar(j, c);
      c.ultimoGolpe = tick;
      c.golpeEm = tick + g.atraso * TICKS_POR_SEGUNDO;
      c.podeGolpear = tick + g.intervalo * TICKS_POR_SEGUNDO;
    },
    interagir: (client: Client, dados: { bloco?: unknown } | undefined) => {
      const c = this.controles.get(client.sessionId), j = this.state.jogadores.get(client.sessionId);
      if (!c || !j || !j.vida || c.salto || c.travessia || c.esquiva) return;
      const pedido = this.moveis.get(Number(dados?.bloco ?? -1));
      const o = pedido && alcanca(this.terreno, pedido, j.x, j.z) ? pedido : objetoPerto(this.terreno, [...this.moveis.values()], j.x, j.z, j.direcao), e = o && this.state.objetos.get(String(o.bloco));
      if (!o || !e || e.estado > PORTA.aberta) return; // arrombada ou quebrada não fecha mais
      if (e.estado === PORTA.aberta && o.tipo === "porta" && !this.liberar(o)) return;
      j.direcao = Math.atan2(o.x + 0.5 - j.x, o.z + 0.5 - j.z);
      j.gestos = (j.gestos + 1) & 255;
      c.estalo = BARULHO.porta;
      this.parar(j, c);
      this.mudar(o, e.estado ? 0 : 1);
    },
    vasculhar: (client: Client, dados: { bloco?: unknown } | undefined) => {
      const q = this.livre(client), r = this.saque.get(Number(dados?.bloco));
      if (!q || !r || this.state.recipientes.has(String(r.bloco))) return;
      const [j, c] = q, a = alcancaMovel(this.terreno, r.blocos, j.x, j.z);
      if (!a) return;
      j.direcao = Math.atan2(a.x - j.x, a.z - j.z);
      this.comecar(j, c, TAREFA.vasculhar, DEMORA.vasculhar, () => {
        c.estalo = BARULHO.vasculhar;
        if (this.state.recipientes.has(String(r.bloco))) return; // outra pessoa abriu primeiro
        const novo = new Recipiente();
        for (const t of sortearSaque(r.tabela)) novo.itens.set(this.chave(), novoItem(t));
        this.state.recipientes.set(String(r.bloco), novo);
      });
    },
    pegar: (client: Client, dados: { bloco?: unknown; item?: unknown } | undefined) => {
      const q = this.livre(client);
      if (!q) return;
      const [j] = q, doMovel = dados?.bloco !== undefined, de = doMovel ? this.aberto(j, dados?.bloco) : this.state.chao;
      if (!de) return;
      const ids = typeof dados?.item === "string" ? [dados.item] : [...de.keys()];
      let pegou = false;
      for (const id of ids) {
        const i = de.get(id);
        if (!i || (!doMovel && !alcancaChao(this.terreno, i, j.x, j.z)) || !this.aguenta(j, i.tipo)) continue;
        de.delete(id);
        j.itens.set(id, copia(i));
        pegou = true;
      }
      if (pegou) j.gestos = (j.gestos + 1) & 255;
    },
    largar: (client: Client, dados: { bloco?: unknown; item?: unknown } | undefined) => {
      const q = this.livre(client), id = String(dados?.item);
      if (!q) return;
      const [j, c] = q, i = j.itens.get(id), movel = dados?.bloco !== undefined ? this.aberto(j, dados.bloco) : null;
      if (!i || (dados?.bloco !== undefined && (!movel || movel.size >= MAXIMO.movel))) return;
      // Sem a mochila, o resto precisa caber nos braços.
      const resto = [...j.itens.entries()].filter(([k]) => k !== id).map(([, v]) => v);
      if (i.tipo === "mochila" && pesoDe(resto) > cargaMaxima(c.personagem, resto)) return;
      this.tirar(j, id);
      if (movel) movel.set(id, copia(i)); else this.derrubar(i, j.x + Math.sin(j.direcao) * 0.5, j.z + Math.cos(j.direcao) * 0.5, id, j);
      j.gestos = (j.gestos + 1) & 255;
    },
    usar: (client: Client, dados: { item?: unknown } | undefined) => {
      const q = this.livre(client), id = String(dados?.item);
      if (!q) return;
      const [j, c] = q, i = j.itens.get(id), d = i && ITENS[i.tipo];
      if (!i || !d) return;
      if (d.arma) { j.mao = j.mao === id ? "" : id; return; }
      if (d.tipo !== "comida" && d.tipo !== "bebida" && d.tipo !== "cura") return;
      if (d.tipo === "cura" && j.vida >= j.vidaMaxima && !c.sangra) return; // não gasta curativo à toa
      const [tarefa, demora] = d.tipo === "cura" ? [TAREFA.curar, DEMORA.curar * c.personagem.tratamento] : d.tipo === "comida" ? [TAREFA.comer, DEMORA.comer] : [TAREFA.beber, DEMORA.beber];
      this.comecar(j, c, tarefa, demora, () => {
        if (j.itens.get(id) !== i) return;
        c.comida = limitar(c.comida + (d.comida ?? 0)); c.agua = limitar(c.agua + (d.agua ?? 0));
        if (d.vida) { c.cura = Math.max(c.cura, d.vida); c.sangra = 0; }
        if (d.doenca) c.doente = d.doenca * TICKS_POR_SEGUNDO;
        if (i.usos > 1) { i.usos--; return; }
        this.tirar(j, id);
        if (d.sobra) j.itens.set(this.chave(), novoItem(d.sobra));
      });
    },
    fabricar: (client: Client, dados: { receita?: unknown } | undefined) => {
      const q = this.livre(client), r = RECEITAS.find((k) => k.id === dados?.receita);
      if (!q || !r) return;
      const [j, c] = q, pode = () => this.separar(j, r.usa) && (!r.perto || pertoDePeca(this.terreno, r.perto, j.x, j.z));
      if (!pode()) return;
      this.comecar(j, c, TAREFA.fabricar, r.segundos, () => {
        const gasta = pode() && this.separar(j, r.usa);
        if (!gasta) return;
        for (const id of gasta) this.tirar(j, id);
        for (let n = 0; n < (r.quantos ?? 1); n++) {
          const i = novoItem(r.faz);
          if (this.aguenta(j, r.faz)) j.itens.set(this.chave(), i); else this.derrubar(i, j.x, j.z, undefined, j);
        }
      });
    },
    renascer: async (client: Client, dados: { personagem?: unknown } | undefined) => {
      const j = this.state.jogadores.get(client.sessionId), p = buscarPersonagem(dados?.personagem);
      if (!j || !p || !j.virou || this.ocupados().includes(p.id)) return;
      this.vestir(j, p);
      this.controles.set(client.sessionId, novoControle(p, this.state.tick));
      await this.setMetadata({ ocupados: this.ocupados() });
    },
  };

  async onCreate() {
    do this.roomId = gerarCodigo();
    while ((await matchMaker.query({ roomId: this.roomId })).length > 0);
    await this.setMetadata({ ocupados: [] });
    for (const o of this.moveis.values()) {
      const e = new Objeto(), z = MAPA.zonas.find((k) => k.tipo === "interior" && dentroDaZona(k, o.x, o.z));
      const deDentro = z && o.x > z.x && o.z > z.z && o.x < z.x + z.largura - 1 && o.z < z.z + z.fundo - 1;
      e.estado = o.tipo === "porta" && deDentro ? PORTA.aberta : 0; // portas entre cômodos começam abertas
      this.state.objetos.set(String(o.bloco), e);
      this.vidas.set(o.bloco, VIDA_OBJETO[o.tipo]);
      aplicarEstado(this.terreno, o, e.estado);
    }
    this.enxame.povoar();
    this.setFixedTimestep(({ dt }) => this.passo(dt), TICKS_POR_SEGUNDO);
  }

  async onJoin(client: Client, opcoes: Partial<OpcoesEntrada> = {}) {
    const personagem = buscarPersonagem(opcoes?.personagem);
    if (!personagem) throw new ServerError(400, "Escolha um personagem.");
    if (this.ocupados().includes(personagem.id)) throw new ServerError(409, `${personagem.nome} já está em uso ou morreu neste mundo.`);

    const j = new Jogador();
    j.nome = limparNome(opcoes.nome) || personagem.nome;
    this.vestir(j, personagem);
    j.conectado = true;
    this.state.jogadores.set(client.sessionId, j);
    this.controles.set(client.sessionId, novoControle(personagem, this.state.tick));
    await this.setMetadata({ ocupados: this.ocupados() });
  }

  /** Caiu sem avisar: o personagem fica guardado por um tempo. */
  onDrop(client: Client) {
    const j = this.state.jogadores.get(client.sessionId);
    const c = this.controles.get(client.sessionId);
    if (!j || !c) return;
    j.conectado = false;
    c.comando = PARADO;
    this.allowReconnection(client, SEGUNDOS_PARA_RECONECTAR);
  }

  onReconnect(client: Client) {
    const j = this.state.jogadores.get(client.sessionId);
    if (j) j.conectado = true;
  }

  async onLeave(client: Client) {
    const j = this.state.jogadores.get(client.sessionId);
    if (j) for (const [id, i] of [...j.itens.entries()]) this.derrubar(i, j.x, j.z, id); // quem sai deixa as coisas no mundo
    this.state.jogadores.delete(client.sessionId);
    this.controles.delete(client.sessionId);
    await this.setMetadata({ ocupados: this.ocupados() });
  }

  private passo(dt: number) {
    this.state.tick++;
    const tick = this.state.tick, presas: Presa[] = [];
    this.state.jogadores.forEach((j, id) => {
      const c = this.controles.get(id);
      if (!c) return;
      if (!j.vida) return this.apodrecer(j, c);
      if (tick - c.tick > TICKS_SEM_COMANDO) c.comando = PARADO;
      const cc = c.comando;
      if (c.tarefa && (cc.dx || cc.dz || c.salto || c.travessia || c.esquiva)) this.parar(j, c);
      if (c.tarefa && tick >= c.tarefa.fim) { const { pronto } = c.tarefa; this.parar(j, c); pronto(); }
      let barulho = c.estalo, gasto = -FOLEGO.parado;
      c.estalo = 0;
      this.viver(id, j, c, dt);
      if (!j.vida) return;
      const moita = MAPA.moita[Math.floor(j.z) * MAPA.largura + Math.floor(j.x)] === 1;
      if (c.travessia) {
        j.acao = ACAO.transpor; gasto = 0;
        if (passoTravessia(j, c.travessia, dt)) { c.travessia = null; c.podePular = tick + 2; }
      } else if (c.esquiva) {
        const e = c.esquiva, vel = velocidadeEsquiva(e.t, e.tipo), olhar = j.direcao;
        j.acao = ACAO.esquivar; gasto = 0;
        mover(this.terreno, j, { dx: e.dx, dz: e.dz, correr: false }, { andar: vel, correr: vel }, dt);
        j.direcao = e.tipo === DESVIO.rolar ? Math.atan2(e.dx, e.dz) : olhar;
        const fim = (e.t += dt) >= ESQUIVA.duracao - 1e-6;
        j.y = fim || e.tipo === DESVIO.rolar ? 0 : 0.2 * Math.max(0, Math.sin((Math.PI * e.t) / 0.45));
        if (fim) c.esquiva = null;
      } else if (c.salto) {
        j.acao = ACAO.pular; gasto = 0;
        if (passoSalto(this.terreno, j, c.salto, dt)) { c.salto = null; c.podePular = tick + 4; barulho = BARULHO.pular; }
      } else {
        const golpeando = tick < c.podeGolpear - 3, direcao = j.direcao, { agachar } = c.comando, correr = c.comando.correr && !c.cansado && !golpeando;
        const andar = golpeando ? 0.8 : agachar ? AGACHADO_VELOCIDADE : moita ? 1.1 : c.personagem.andar;
        const andou = mover(this.terreno, j, { ...c.comando, correr }, { andar, correr: c.personagem.correr * (moita ? 0.6 : 1) }, dt);
        if (golpeando) j.direcao = direcao; // continua virado para o golpe
        j.acao = agachar ? (andou ? ACAO.andarAgachado : ACAO.agachado) : !andou ? ACAO.parado : correr ? ACAO.correr : ACAO.andar;
        if (andou) {
          barulho = Math.max(barulho, agachar ? BARULHO.agachado : correr ? BARULHO.correr : moita ? BARULHO.moita : BARULHO.andar);
          gasto = correr ? FOLEGO.correr : -FOLEGO.andando;
        }
      }
      if (c.golpeEm && tick >= c.golpeEm) {
        c.golpeEm = 0;
        const forca = 0.5 + 0.5 * Math.min(1, c.folego / 50); // cansado, bate mais fraco
        const arma = j.golpe > 2 ? armaNaMao(j) : null;
        this.gastar(c, arma?.folego ?? FOLEGO.golpe);
        const g = j.golpe === 2 ? { ...EMPURRAO, empurrao: 0, derruba: true } : arma ?? SOCO;
        const acertou = this.enxame.golpear(j.x, j.z, j.direcao, { ...g, dano: g.dano * forca }) > 0 || this.quebrar(j, arma?.quebra ?? SOCO.quebra);
        if (arma && acertou) this.desgastar(j);
        barulho = Math.max(barulho, BARULHO.golpe);
      }
      const fraco = c.comida < CORPO.baixo || c.agua < CORPO.baixo;
      this.gastar(c, (fraco ? (gasto < 0 ? gasto * 0.5 : gasto * 1.3) : gasto) * dt);
      j.folego = Math.round(c.folego);
      j.escondido = moita && (j.acao === ACAO.parado || j.acao === ACAO.agachado || j.acao === ACAO.andarAgachado) && tick >= c.podeGolpear;
      if (c.sangra && tick % TICKS_POR_SEGUNDO === 0) {
        c.sangra--; c.feridoEm = tick;
        if (j.vida <= 1) this.ferir(id, 1); else j.vida--;
      }
      j.sangrando = c.sangra > 0;
      if (!j.vida) return;
      presas.push({ id, x: j.x, z: j.z, y: j.y, livre: c.esquiva !== null && c.esquiva.t <= ESQUIVA.livre, barulho: barulho * c.personagem.barulho,
        visivel: j.escondido ? VISIVEL.naMoita : c.comando.agachar || moita ? VISIVEL.agachado : VISIVEL.emPe });
    });
    this.enxame.passo(dt, presas);
  }

  private ferir(id: string, dano: number) {
    const j = this.state.jogadores.get(id), c = this.controles.get(id);
    if (!j || !c || !j.vida) return;
    j.vida = Math.max(0, j.vida - dano);
    j.feridas = (j.feridas + 1) & 255;
    c.feridoEm = this.state.tick;
    this.parar(j, c);
    if (j.vida) return;
    j.acao = ACAO.parado; j.y = 0;
    j.escondido = j.sangrando = false;
    c.salto = c.esquiva = null; c.sangra = 0;
    if (c.travessia) { // morreu em cima da cerca: cai do lado mais perto
      const v = c.travessia, fim = v.t > v.duracao / 2;
      j.x = fim ? v.x1 : v.x0; j.z = fim ? v.z1 : v.z0; c.travessia = null;
    }
    c.morreuEm = this.state.tick;
    // A morte é permanente. Se todos os personagens já caíram, a lista recomeça para ninguém ficar de fora.
    const mortos = new Set(this.mortos()).add(j.personagem);
    const vivos = [...this.state.jogadores.values()].filter((k) => k.vida).map((k) => k.personagem);
    if (PERSONAGENS.every((p) => mortos.has(p.id) || vivos.includes(p.id))) mortos.clear();
    this.state.mortos = [...mortos].join(",");
    void this.setMetadata({ ocupados: this.ocupados() });
  }

  /** Fome, sede, enjoo e curativo. */
  private viver(id: string, j: Jogador, c: Controle, dt: number) {
    const tick = this.state.tick, esforco = j.acao === ACAO.correr ? CORPO.correndo : 1, cada = (s: number) => tick % Math.round(s * TICKS_POR_SEGUNDO) === 0;
    c.comida = limitar(c.comida - CORPO.fome * esforco * dt); c.agua = limitar(c.agua - CORPO.sede * esforco * dt);
    j.comida = Math.ceil(c.comida); j.agua = Math.ceil(c.agua);
    let perde = 0;
    if (c.doente) { c.doente--; if (cada(CORPO.doente)) perde++; }
    if (!c.comida && cada(CORPO.semComida)) perde++;
    if (!c.agua && cada(CORPO.semAgua)) perde++;
    if (perde) { c.feridoEm = tick; if (j.vida <= perde) this.ferir(id, perde); else j.vida -= perde; }
    if (j.vida && j.vida < j.vidaMaxima) {
      if (c.cura > 0) { if (cada(CORPO.cura)) { j.vida++; c.cura--; } }
      else if (!c.doente && !c.sangra && c.comida > CORPO.bem && c.agua > CORPO.bem && cada(CORPO.volta)) j.vida++;
    } else c.cura = 0;
    j.doente = c.doente > 0; j.curando = c.cura > 0;
  }

  /** Jogador vivo, com as mãos livres para mexer em itens. */
  private livre(client: Client): [Jogador, Controle] | null {
    const c = this.controles.get(client.sessionId), j = this.state.jogadores.get(client.sessionId);
    return c && j && j.vida && !c.salto && !c.travessia && !c.esquiva ? [j, c] : null;
  }
  private comecar(j: Jogador, c: Controle, tarefa: number, segundos: number, pronto: () => void) {
    const dura = Math.round(segundos * TICKS_POR_SEGUNDO);
    c.comando = { ...PARADO, agachar: c.comando.agachar };
    c.tarefa = { fim: this.state.tick + dura, pronto };
    j.tarefa = tarefa; j.tarefaDura = dura; j.tarefaEm = this.state.tick;
  }
  private parar(j: Jogador, c: Controle) { c.tarefa = null; j.tarefa = TAREFA.nenhuma; }

  private chave() { return `i${this.proximoItem++}`; }
  private aguenta(j: Jogador, tipo: string) {
    const l = [...j.itens.values(), { tipo }];
    return pesoDe(l) <= cargaMaxima(buscarPersonagem(j.personagem)!, l);
  }
  /** Conteúdo de um móvel já vasculhado, se a mão chega nele. */
  private aberto(j: Jogador, bloco: unknown) {
    const r = this.saque.get(Number(bloco));
    return r && alcancaMovel(this.terreno, r.blocos, j.x, j.z) ? this.state.recipientes.get(String(r.bloco))?.itens : undefined;
  }
  /** Chaves dos itens que a receita gasta (os mais usados primeiro), ou null se falta algum. */
  private separar(j: Jogador, usa: Record<string, number>): string[] | null {
    const r: string[] = [];
    for (const [tipo, n] of Object.entries(usa)) {
      const l = [...j.itens.entries()].filter(([, i]) => i.tipo === tipo).sort((a, b) => a[1].usos - b[1].usos).slice(0, n);
      if (l.length < n) return null;
      r.push(...l.map(([id]) => id));
    }
    return r;
  }
  private tirar(j: Jogador, id: string) { j.itens.delete(id); if (j.mao === id) j.mao = ""; }
  /** Põe um item no chão, sem atravessar parede. */
  private derrubar(i: Item, x: number, z: number, id = this.chave(), de?: { x: number; z: number }) {
    const n = copia(i), a = Math.random() * Math.PI * 2, px = x + Math.cos(a) * 0.3, pz = z + Math.sin(a) * 0.3, serve = (ax: number, az: number) => cabe(this.terreno, ax, az, 0.1) && (!de || alcancaChao(this.terreno, { x: ax, z: az }, de.x, de.z));
    [n.x, n.z] = serve(px, pz) ? [px, pz] : serve(x, z) || !de ? [x, z] : [de.x, de.z];
    this.state.chao.set(id, n);
    if (this.state.chao.size > MAXIMO.chao) this.state.chao.delete([...this.state.chao.keys()][0]);
  }
  private desgastar(j: Jogador) {
    const i = j.itens.get(j.mao);
    if (!i) return;
    if (i.usos > 1) { i.usos--; return; }
    this.tirar(j, j.mao);
    j.quebras = (j.quebras + 1) & 255;
  }

  private gastar(c: Controle, quanto: number) {
    c.folego = Math.max(0, Math.min(100, c.folego - quanto));
    if (c.folego <= 0) c.cansado = true; else if (c.folego >= FOLEGO.recuperado) c.cansado = false;
  }

  /** Antes de fechar a porta, quem está no vão dá um passo para o lado. Um Oco no vão não deixa fechar. */
  private liberar(o: Movel): boolean {
    if (this.enxame.ocupa(o.x + 0.5, o.z + 0.5, 0.55)) return false;
    const saidas: [Jogador, { x: number; z: number }][] = [];
    for (const [id, j] of this.state.jogadores) {
      const s = j.virou ? null : sairDoVao(o, j.x, j.z, j.direcao);
      if (!s) continue;
      const c = this.controles.get(id);
      if (!j.vida || c?.salto || c?.travessia || c?.esquiva || !cabe(this.terreno, s.x, s.z)) return false;
      saidas.push([j, s]);
    }
    for (const [j, s] of saidas) { j.x = s.x; j.z = s.z; }
    return true;
  }

  private mudar(o: Movel, estado: number) {
    this.state.objetos.get(String(o.bloco))!.estado = estado;
    aplicarEstado(this.terreno, o, estado);
    this.enxame.terrenoMudou();
  }

  /** Pancada em porta ou janela fechada, de jogador ou de Oco. */
  private bater(bloco: number, dano: number) {
    const o = this.moveis.get(bloco), e = this.state.objetos.get(String(bloco));
    if (!o || !e || e.estado !== 0) return;
    const vida = this.vidas.get(bloco)! - dano, caiu = vida <= 0;
    this.vidas.set(bloco, vida);
    e.batidas = (e.batidas + 1) & 255;
    if (caiu) this.mudar(o, o.tipo === "porta" ? PORTA.arrombada : JANELA.quebrada);
    this.enxame.barulho(o.x + 0.5, o.z + 0.5, caiu && o.tipo === "janela" ? BARULHO.vidro : BARULHO.batida);
  }

  /** Soco que não acertou ninguém: quebra o vidro, tira os cacos ou bate na porta. */
  private quebrar(j: Jogador, forca: number): boolean {
    const o = objetoPerto(this.terreno, [...this.moveis.values()], j.x, j.z, j.direcao, 1.2), e = o && this.state.objetos.get(String(o.bloco));
    if (!o || !e || entreAngulos(Math.atan2(o.x + 0.5 - j.x, o.z + 0.5 - j.z), j.direcao) > 1) return false;
    if (o.tipo === "janela" && e.estado === JANELA.quebrada) { this.mudar(o, JANELA.limpa); this.enxame.barulho(j.x, j.z, BARULHO.cacos); }
    else if (e.estado === 0) this.bater(o.bloco, forca); else return false;
    return true;
  }

  /** O corpo de quem morreu se levanta como Oco, com a mesma aparência. */
  private apodrecer(j: Jogador, c: Controle) {
    if (j.virou || this.state.tick - c.morreuEm < TICKS_PARA_VIRAR) return;
    j.virou = true;
    const id = this.enxame.por(OCO.comum, j.x, j.z, j.personagem);
    this.bolsos.set(id, [...j.itens.values()].map(copia));
    j.itens.clear(); j.mao = "";
  }

  private vestir(j: Jogador, p: Personagem) {
    Object.assign(j, this.lugarLivre());
    j.personagem = p.id;
    j.vida = j.vidaMaxima = p.vida;
    j.y = j.direcao = 0;
    j.acao = ACAO.parado;
    j.virou = j.sangrando = j.escondido = false;
    j.folego = j.comida = j.agua = 100;
    j.itens.clear(); j.mao = ""; j.tarefa = 0; j.doente = j.curando = false;
    for (const t of COMECO[p.id] ?? []) j.itens.set(this.chave(), novoItem(t));
  }

  private mortos(): string[] { return this.state.mortos ? this.state.mortos.split(",") : []; }

  private ocupados(): string[] {
    const vivos = [...this.state.jogadores.values()].filter((j) => j.vida).map((j) => j.personagem);
    return [...new Set([...vivos, ...this.mortos()])];
  }

  private lugarLivre(): { x: number; z: number } {
    const o = MAPA.zonas.find((z) => z.tipo === "inicio") ?? { x: 0, z: 0, largura: MAPA.largura, fundo: MAPA.fundo };
    const outros = [...this.state.jogadores.values()];
    for (let z = o.z + 0.5; z < o.z + o.fundo; z++) for (let x = o.x + 0.5; x < o.x + o.largura; x++)
      if (cabe(MAPA, x, z) && outros.every((j) => Math.hypot(j.x - x, j.z - z) > 0.9)) return { x, z };
    return { x: o.x + 0.5, z: o.z + 0.5 };
  }
}

const limitar = (v: number) => Math.max(0, Math.min(100, v));
const novoItem = (tipo: string): Item => Object.assign(new Item(), { tipo, usos: usosDe(tipo) });
const copia = (i: Item): Item => Object.assign(new Item(), { tipo: i.tipo, usos: i.usos });
const armaNaMao = (j: Jogador) => ITENS[j.itens.get(j.mao)?.tipo ?? ""]?.arma ?? null;

const gerarCodigo = () => Array.from({ length: TAMANHO_CODIGO }, () => LETRAS_CODIGO[randomInt(LETRAS_CODIGO.length)]).join("");
const limparNome = (n: unknown) => (typeof n === "string" ? n.replace(/[\p{C}<>]/gu, "").trim().slice(0, MAX_NOME) : "");
