import { ITENS, RECEITAS, usosDe, type DefItem } from "@uc/shared";

export interface ItemNaLista { id: string; tipo: string; usos: number }
export interface Conteudo {
  itens: ItemNaLista[]; mao: string; peso: number; carga: number; ferido: boolean;
  /** Móvel aberto diante do jogador. */ movel: { bloco: number; nome: string; itens: ItemNaLista[] } | null;
  chao: ItemNaLista[]; /** Receitas possíveis pelo lugar: fogo, torneira. */ perto: string[];
}
type Mandar = (tipo: string, dados: unknown) => void;

const VERBO: Partial<Record<DefItem["tipo"], string>> = { comida: "Comer", bebida: "Beber", cura: "Usar" };
const quilos = (v: number) => `${v.toLocaleString("pt-BR", { maximumFractionDigits: 1 })} kg`;
const no = <K extends keyof HTMLElementTagNameMap>(tag: K, classe = "", texto = "") => { const e = document.createElement(tag); if (classe) e.className = classe; if (texto) e.textContent = texto; return e; };
const botao = (texto: string, f: () => void, classe = "") => { const b = no("button", classe, texto); b.type = "button"; b.onclick = () => { f(); b.blur(); }; return b; };

function efeito(tipo: string, usos: number): string {
  const d = ITENS[tipo], l: string[] = [];
  if (d.arma) return `Estado ${Math.round((usos / usosDe(tipo)) * 100)}%`;
  if (d.comida) l.push(`Comida ${d.comida > 0 ? "+" : ""}${d.comida}`);
  if (d.agua) l.push(`Água ${d.agua > 0 ? "+" : ""}${d.agua}`);
  if (d.vida) l.push(`Vida +${d.vida}`);
  if (usosDe(tipo) > 1) l.push(`${usos} de ${usosDe(tipo)} usos`);
  if (d.nota) l.push(d.nota);
  return l.join(" · ");
}

/** Painel da mochila, do móvel aberto e do chão. Só mostra o que o servidor mandou e envia pedidos. */
export class Inventario {
  aberto = false;
  private antes = "";
  constructor(private raiz: HTMLElement, private fotos: Record<string, string>, private mandar: Mandar) { raiz.hidden = true; }

  mostrar(v: boolean) { this.aberto = v; this.raiz.hidden = !v; if (!v) this.antes = ""; }

  atualizar(c: Conteudo) {
    if (!this.aberto) return;
    const s = JSON.stringify(c);
    if (s === this.antes) return;
    this.antes = s;
    const rolagem = [...this.raiz.querySelectorAll("ul")].map((u) => u.scrollTop);
    this.raiz.replaceChildren(this.mochila(c), this.fora(c));
    [...this.raiz.querySelectorAll("ul")].forEach((u, i) => { u.scrollTop = rolagem[i] ?? 0; });
  }

  private mochila(c: Conteudo) {
    const s = no("section"), topo = no("header"), peso = no("span", c.peso > c.carga * 0.85 ? "cheio" : "", `${quilos(c.peso)} de ${quilos(c.carga)}`);
    topo.append(no("h3", "", "Você carrega"), peso);
    s.append(topo, this.lista(c.itens, c.mao, "Nada nos bolsos.", (i) => {
      const d = ITENS[i.tipo], l: HTMLElement[] = [];
      if (d.arma) l.push(botao(i.id === c.mao ? "Tirar da mão" : "Empunhar", () => this.mandar("usar", { item: i.id })));
      else if (VERBO[d.tipo] && (d.tipo !== "cura" || c.ferido)) l.push(botao(VERBO[d.tipo]!, () => this.mandar("usar", { item: i.id })));
      l.push(c.movel ? botao("Guardar", () => this.mandar("largar", { bloco: c.movel!.bloco, item: i.id }), "leve") : botao("Largar", () => this.mandar("largar", { item: i.id }), "leve"));
      return l;
    }));
    const tem = (t: string) => c.itens.filter((i) => i.tipo === t).length, l = RECEITAS.filter((r) => Object.keys(r.usa).some(tem));
    if (l.length) {
      const u = no("ul", "receitas");
      for (const r of l) {
        const falta = Object.entries(r.usa).filter(([t, n]) => tem(t) < n).map(([t, n]) => `${n - tem(t)} ${ITENS[t].nome.toLowerCase()}`), longe = !!r.perto && !c.perto.includes(r.id);
        const li = no("li"), t = no("div");
        t.append(no("b", "", r.nome), no("small", "", falta.length ? `Falta ${falta.join(" e ")}` : longe ? `Só ${r.onde}` : `Gasta ${Object.entries(r.usa).map(([k, n]) => `${n} ${ITENS[k].nome.toLowerCase()}`).join(", ")}`));
        const b = botao("Fazer", () => this.mandar("fabricar", { receita: r.id }));
        b.disabled = falta.length > 0 || longe;
        li.append(this.foto(r.faz), t, b); u.append(li);
      }
      s.append(no("h3", "", "Dá para fazer"), u);
    }
    return s;
  }

  private fora(c: Conteudo) {
    const s = no("section"), pegar = (bloco?: number) => (i: ItemNaLista) => [botao("Pegar", () => this.mandar("pegar", { bloco, item: i.id }))];
    if (c.movel) {
      const { bloco, nome, itens } = c.movel, topo = no("header");
      topo.append(no("h3", "", nome));
      if (itens.length > 1) topo.append(botao("Pegar tudo", () => this.mandar("pegar", { bloco }), "leve"));
      s.append(topo, this.lista(itens, "", "Vazio.", pegar(bloco)));
    }
    if (c.chao.length || !c.movel) {
      const topo = no("header");
      topo.append(no("h3", "", "No chão"));
      if (c.chao.length > 1) topo.append(botao("Pegar tudo", () => this.mandar("pegar", {}), "leve"));
      s.append(topo, this.lista(c.chao, "", "Nada por perto. Procure nos móveis.", pegar()));
    }
    return s;
  }

  /** Itens iguais aparecem numa linha só. */
  private lista(itens: ItemNaLista[], mao: string, vazio: string, acoes: (i: ItemNaLista) => HTMLElement[]) {
    if (!itens.length) return no("p", "vazio", vazio);
    const u = no("ul"), grupos = new Map<string, ItemNaLista[]>();
    for (const i of itens) { const k = ITENS[i.tipo].arma ? i.id : `${i.tipo}/${i.usos}`; grupos.set(k, [...(grupos.get(k) ?? []), i]); }
    for (const g of grupos.values()) {
      const i = g[0], d = ITENS[i.tipo], li = no("li", i.id === mao && mao ? "na-mao" : ""), t = no("div"), b = no("span", "botoes");
      t.append(no("b", "", g.length > 1 ? `${d.nome} ×${g.length}` : d.nome), no("small", "", [i.id === mao && mao ? "Na mão" : "", quilos(d.peso * g.length), efeito(i.tipo, i.usos)].filter(Boolean).join(" · ")));
      b.append(...acoes(i));
      li.append(this.foto(i.tipo), t, b); u.append(li);
    }
    return u;
  }
  private foto(tipo: string) { const f = no("img"); f.alt = ""; f.src = this.fotos[tipo] ?? ""; return f; }
}
