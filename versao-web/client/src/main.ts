import "@fontsource/barlow/latin-400.css";
import "@fontsource/barlow/latin-500.css";
import "@fontsource/barlow-condensed/latin-600.css";
import "@fontsource/barlow-condensed/latin-700.css";
import "./estilo.css";
import { CORPO, PERSONAGENS, TAMANHO_CODIGO } from "@uc/shared";
import { Cenario } from "./cenario.ts";
import { Entrada } from "./entrada.ts";
import { PARA_CAMERA, PARA_SOL, Palco } from "./palco.ts";
import { Inventario } from "./inventario.ts";
import { carregarItens } from "./itens3d.ts";
import { Partida, type Avisos } from "./partida.ts";
import { carregarObjetos } from "./objetos3d.ts";
import { carregarPersonagens } from "./personagens3d.ts";
import { Som } from "./som.ts";
import { carregarVegetacao } from "./vegetacao.ts";
import { buscarMapa, buscarSala, criarMundo, entrarNoMundo, esquecerVolta, guardarVolta, tentarVoltar, type Sala } from "./rede.ts";

const el = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;
const menu = el("menu"), jogo = el("jogo"), aviso = el("aviso"), conexao = el("conexao");
const nome = el<HTMLInputElement>("nome"), codigo = el<HTMLInputElement>("codigo");
const criar = el<HTMLButtonElement>("criar"), entrar = el<HTMLButtonElement>("entrar");

const palco = new Palco(el<HTMLCanvasElement>("tela"));
const som = new Som();
const entrada = new Entrada(el("tela"), {
  zoom: (p) => palco.zoom(p), arrastar: (x, y) => palco.arrastar(x, y), pular: () => partida?.pular(), esquivar: () => partida?.esquivar(), interagir: () => partida?.interagir(), atacar: (p) => partida?.atacar(p), mudo: () => mostrarSom(som.alternar()), mochila: () => partida?.mochila(), fechar: () => partida?.fecharPainel(), trocarArma: () => partida?.trocarArma(),
});
let fotos: Record<string, string> = {}, icones: Record<string, string> = {};
let cenario: Cenario | null = null, partida: Partida | null = null;

/* ---------- menu ---------- */
const escolhido = () => document.querySelector<HTMLInputElement>("[name=personagem]:checked")?.value ?? "";

function montarCartas() {
  el("cartas").replaceChildren(...PERSONAGENS.map((p) => {
    const carta = document.createElement("label");
    carta.className = "carta";
    carta.innerHTML = `<input type="radio" name="personagem" value="${p.id}"><img alt="" src="${fotos[p.id]}"><b>${p.nome}</b><span>${p.papel}</span><span>${p.detalhe}</span>`;
    return carta;
  }));
  marcarOcupados([]);
}

function marcarOcupados(ocupados: string[]) {
  const opcoes = [...document.querySelectorAll<HTMLInputElement>("[name=personagem]")];
  for (const o of opcoes) o.disabled = ocupados.includes(o.value);
  if (!opcoes.some((o) => o.checked && !o.disabled)) {
    for (const o of opcoes) o.checked = false;
    const livre = opcoes.find((o) => !o.disabled);
    if (livre) livre.checked = true;
  }
}

/** Com código preenchido, entrar é a ação principal; sem código, criar. */
async function conferirCodigo() {
  const c = codigo.value.trim().toUpperCase(), completo = c.length === TAMANHO_CODIGO;
  entrar.classList.toggle("principal", c.length > 0);
  criar.classList.toggle("principal", c.length === 0);
  aviso.textContent = "";
  if (!completo) return marcarOcupados([]);
  try {
    const s = await buscarSala(c);
    if (codigo.value.trim().toUpperCase() !== c) return;
    if (!s.existe) {
      aviso.textContent = `Nenhum mundo aberto com o código ${c}.`;
      entrar.classList.remove("principal"); criar.classList.add("principal");
    }
    else if (s.cheia) aviso.textContent = "Este mundo já tem quatro jogadores.";
    marcarOcupados(s.ocupados);
  } catch { aviso.textContent = "Sem resposta do servidor. Confira se ele está ligado."; }
}

async function abrir(como: () => Promise<Sala>) {
  aviso.textContent = "";
  criar.disabled = entrar.disabled = true;
  try { jogar(await como()); }
  catch (e) {
    const m = e instanceof Error ? e.message : "";
    aviso.textContent = /not found|no rooms/i.test(m) ? "Esse mundo não está mais aberto." : /locked|full/i.test(m) ? "Este mundo já tem quatro jogadores."
      : m && !/fetch|network|offline/i.test(m) ? m : "Sem resposta do servidor. Confira se ele está ligado.";
    const c = codigo.value.trim();
    if (c.length === TAMANHO_CODIGO) buscarSala(c).then((s) => marcarOcupados(s.ocupados)).catch(() => {});
  } finally { criar.disabled = entrar.disabled = false; }
}
const opcoes = () => { localStorage.setItem("uc-nome", nome.value.trim()); return { nome: nome.value, personagem: escolhido() }; };

criar.onclick = () => abrir(() => criarMundo(opcoes()));
el<HTMLFormElement>("entrada").onsubmit = (e) => {
  e.preventDefault();
  const c = codigo.value.trim().toUpperCase();
  if (!c) return void criar.click();
  if (c.length !== TAMANHO_CODIGO) { aviso.textContent = `O código tem ${TAMANHO_CODIGO} letras e números.`; codigo.focus(); return; }
  void abrir(() => entrarNoMundo(c, opcoes()));
};
codigo.oninput = () => void conferirCodigo();

/* ---------- jogo ---------- */
function jogar(sala: Sala) {
  if (!cenario) return;
  (document.activeElement as HTMLElement | null)?.blur();
  const endereco = new URL(location.href);
  endereco.searchParams.set("sala", sala.roomId);
  history.replaceState(null, "", endereco);
  el("sala-codigo").textContent = sala.roomId;
  palco.soltar(); entrada.agachado = false;
  menu.hidden = true; jogo.hidden = false; conexao.hidden = true; entrada.ligada = true;
  guardarVolta(sala);
  partida = new Partida(sala, palco, cenario, entrada, som, el("nomes"), { corpo: mostrarCorpo, dicas: mostrarDicas, tarefa: mostrarTarefa, ferido: mostrarDor, morte: mostrarMorte, lista: (l) => {
    el("lista").replaceChildren(...l.map((j) => {
      const li = document.createElement("li"), n = document.createElement("span"), s = document.createElement("small");
      n.textContent = j.eu ? `${j.nome} (você)` : j.nome;
      s.textContent = !j.conectado ? "sem conexão" : j.vivo ? j.papel : "morto";
      li.classList.toggle("fora", !j.conectado || !j.vivo);
      li.append(n, s);
      return li;
    }));
  } }, new Inventario(el("mochila"), icones, (tipo, dados) => sala.connection.isOpen && sala.send(tipo, dados)));
  sala.onDrop(() => { conexao.textContent = "Conexão perdida. Tentando voltar…"; conexao.hidden = false; });
  sala.onReconnect(() => { conexao.hidden = true; guardarVolta(sala); });
  sala.onLeave(() => voltarAoMenu("A conexão com o mundo terminou."));
  el("sair").onclick = () => { void sala.leave(); voltarAoMenu(""); };
  if (import.meta.env.DEV) Object.assign(window, { __uc: { sala, palco, cenario } });
}

function medir(id: string, atual: number, maxima: number) {
  const v = el(id);
  v.querySelector("i")!.style.transform = `scaleX(${atual / maxima})`;
  v.querySelector("b")!.textContent = String(atual);
  v.setAttribute("aria-valuenow", String(atual)); v.setAttribute("aria-valuemax", String(maxima));
}
function mostrarCorpo(c: Parameters<Avisos["corpo"]>[0]) {
  medir("vida", c.vida, c.vidaMaxima); medir("folego", c.folego, 100); medir("comida", c.comida, 100); medir("agua", c.agua, 100);
  for (const m of ["comida", "agua"] as const) el(m).classList.toggle("baixo", c[m] < CORPO.baixo);
  el("folego").classList.toggle("baixo", c.folego < 25);
  const e = [c.sangrando && "Sangrando", c.escondido ? "Escondido na moita" : c.agachado && "Agachado, em silêncio", c.folego < 25 && "Sem fôlego", c.comida < CORPO.baixo && (c.comida ? "Com fome" : "Morrendo de fome"), c.agua < CORPO.baixo && (c.agua ? "Com sede" : "Morrendo de sede"), c.doente && "Doente", c.curando && "Melhorando", c.arma].filter(Boolean) as string[];
  el("estados").replaceChildren(...e.map((t) => { const li = document.createElement("li"); li.textContent = t; li.className = /^(Sangrando|Doente|Morrendo)/.test(t) ? "ruim" : /^(Escondido|Melhorando)/.test(t) ? "bom" : ""; return li; }));
}

function mostrarTarefa(t: Parameters<Avisos["tarefa"]>[0]) {
  const v = el("tarefa");
  if (v.hidden !== !t) v.hidden = !t;
  if (!t) return;
  v.querySelector("span")!.textContent = t.nome;
  v.querySelector("i")!.style.transform = `scaleX(${t.feito})`;
}

let dicasAntes = "";
function mostrarDicas(d: [string, string][]) {
  const s = JSON.stringify(d);
  if (s === dicasAntes) return;
  dicasAntes = s;
  el("dicas").replaceChildren(...d.map(([tecla, acao]) => { const li = document.createElement("li"), k = document.createElement("kbd"); k.textContent = tecla; li.append(k, ` ${acao}`); return li; }));
}

const mostrarSom = (mudo: boolean) => { el("som").textContent = mudo ? "Ligar som" : "Desligar som"; };
mostrarSom(som.mudo);
const volume = el<HTMLInputElement>("volume");
volume.value = String(Math.round(som.volume * 100));
volume.oninput = () => som.ajustar(Number(volume.value) / 100);
volume.onchange = () => volume.blur();
el("som").onclick = (e) => { mostrarSom(som.alternar()); (e.currentTarget as HTMLElement).blur(); };

const mostrarDor = () => void el("dor").animate([{ opacity: 1 }, { opacity: 0 }], { duration: 650, easing: "ease-out" });

function mostrarMorte(m: { personagem: string; pronto: boolean; livres: string[] } | null) {
  const caixa = el("morte");
  caixa.hidden = !m;
  if (!m) return;
  const quem = PERSONAGENS.find((p) => p.id === m.personagem)!;
  el("morte-titulo").textContent = `${quem.nome} morreu`;
  el("morte-texto").textContent = !m.pronto ? "O corpo ainda está quente." : m.livres.length ? "O corpo se levantou e agora anda com os Ocos. Escolha quem continua." : "O corpo se levantou. Não há mais ninguém livre neste mundo: espere um personagem ficar disponível.";
  el("morte-cartas").replaceChildren(...(m.pronto ? m.livres : []).map((id) => {
    const p = PERSONAGENS.find((x) => x.id === id)!, b = document.createElement("button");
    b.type = "button"; b.className = "carta";
    b.innerHTML = `<img alt="" src="${fotos[id]}"><b>${p.nome}</b><span>${p.papel}</span>`;
    b.onclick = () => { partida?.renascer(id); b.blur(); };
    return b;
  }));
}

function voltarAoMenu(motivo: string) {
  if (!partida) return;
  partida.encerrar(); partida = null; entrada.ligada = false; esquecerVolta();
  palco.soltar(); jogo.hidden = true; menu.hidden = false; el("morte").hidden = true;
  codigo.value = new URL(location.href).searchParams.get("sala") ?? "";
  void conferirCodigo().then(() => { if (motivo) aviso.textContent = motivo; });
}

el("copiar").onclick = async (e) => {
  const b = e.currentTarget as HTMLButtonElement;
  try { await navigator.clipboard.writeText(location.href); b.textContent = "Link copiado"; }
  catch { b.textContent = "Copie da barra de endereço"; }
  setTimeout(() => (b.textContent = "Copiar link"), 2000);
  b.blur();
};

/* ---------- início ---------- */
let antes = performance.now();
function quadro(agora: number) {
  const dt = Math.min(0.1, Math.max(0, (agora - antes) / 1000));
  antes = agora;
  if (partida) partida.quadro(dt);
  else if (cenario) { palco.mirar(26 + Math.sin(agora / 14000) * 6, 28, false); cenario.atualizar(26, 28); }
  palco.desenhar(dt);
  partida?.posicionarNomes();
  requestAnimationFrame(quadro);
}

async function iniciar() {
  nome.value = localStorage.getItem("uc-nome") ?? "";
  codigo.value = (new URL(location.href).searchParams.get("sala") ?? "").toUpperCase().slice(0, TAMANHO_CODIGO);
  criar.disabled = entrar.disabled = true;
  aviso.textContent = "Carregando o vale…";
  try {
    const [mapa, plantas, objetos] = await Promise.all([buscarMapa(), carregarVegetacao(), carregarObjetos(), carregarPersonagens(), carregarItens(), som.carregar().catch((e) => console.error("Sons indisponíveis:", e))]);
    fotos = palco.retratos(); icones = palco.icones();
    montarCartas();
    cenario = new Cenario(mapa, plantas, objetos, PARA_SOL, PARA_CAMERA);
    palco.cena.add(cenario.grupo);
    requestAnimationFrame(quadro);
    const volta = await tentarVoltar();
    criar.disabled = entrar.disabled = false;
    if (volta) jogar(volta); else await conferirCodigo();
  } catch (e) {
    console.error(e);
    aviso.textContent = "Não foi possível carregar o jogo. Confira se o servidor está ligado e atualize a página.";
  }
}
void iniciar();
