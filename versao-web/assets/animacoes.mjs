/**
 * Passa movimentos da Universal Animation Library (Quaternius) para o esqueleto dos personagens do kit.
 * Cada osso copia o quanto o osso de origem girou desde a pose em T; pernas e mãos são acertadas no fim.
 */
import { Quaternion, Vector3 } from "three";

const MAPA = { Body: "pelvis", Hips: "pelvis", Abdomen: "spine_01", Torso: "spine_03", Neck: "neck_01", Head: "Head" };
for (const [L, l] of [["L", "l"], ["R", "r"]]) Object.assign(MAPA, { [`Shoulder.${L}`]: `clavicle_${l}`, [`UpperArm.${L}`]: `upperarm_${l}`, [`LowerArm.${L}`]: `lowerarm_${l}`, [`UpperLeg.${L}`]: `thigh_${l}`, [`LowerLeg.${L}`]: `calf_${l}`, [`Foot.${L}`]: `foot_${l}` });
/** A primeira biblioteca usa outros nomes para os mesmos ossos. */
const NOMES1 = { pelvis: "DEF-hips", spine_01: "DEF-spine.001", spine_03: "DEF-spine.003", neck_01: "DEF-neck", Head: "DEF-head" };
for (const [L, l] of [["L", "l"], ["R", "r"]]) Object.assign(NOMES1, { [`clavicle_${l}`]: `DEF-shoulder.${L}`, [`upperarm_${l}`]: `DEF-upper_arm.${L}`, [`lowerarm_${l}`]: `DEF-forearm.${L}`, [`hand_${l}`]: `DEF-hand.${L}`, [`thigh_${l}`]: `DEF-thigh.${L}`, [`calf_${l}`]: `DEF-shin.${L}`, [`foot_${l}`]: `DEF-foot.${L}` });

/** Esqueleto do KayKit: menos ossos na coluna e nenhum pescoço ou clavícula. */
const NOMES3 = { pelvis: "hips", spine_01: "spine", spine_03: "chest", neck_01: "chest", Head: "head" };
for (const l of ["l", "r"]) Object.assign(NOMES3, { [`clavicle_${l}`]: "chest", [`upperarm_${l}`]: `upperarm.${l}`, [`lowerarm_${l}`]: `lowerarm.${l}`, [`hand_${l}`]: `hand.${l}`, [`thigh_${l}`]: `upperleg.${l}`, [`calf_${l}`]: `lowerleg.${l}`, [`foot_${l}`]: `foot.${l}` });

const V = (a) => new Vector3().fromArray(a), Q = (a) => new Quaternion().fromArray(a);

/** Lê uma trilha no instante t. */
function trilha(canal, t) {
  const s = canal.getSampler(), ts = s.getInput().getArray(), a = [], b = [];
  let i = 0;
  while (i < ts.length - 2 && t > ts[i + 1]) i++;
  const j = Math.min(i + 1, ts.length - 1), k = j === i ? 0 : Math.max(0, Math.min(1, (t - ts[i]) / (ts[j] - ts[i])));
  s.getOutput().getElement(i, a); s.getOutput().getElement(j, b);
  return a.length === 4 ? Q(a).slerp(Q(b), k) : V(a).lerp(V(b), k);
}

class Esqueleto {
  constructor(doc) {
    this.doc = doc; this.nos = [];
    const visitar = (n, pai) => { const o = { n, nome: n.getName(), pai, t: V(n.getTranslation()), q: Q(n.getRotation()), s: V(n.getScale()) }; this.nos.push(o); for (const f of n.listChildren()) visitar(f, o); };
    for (const n of doc.getRoot().listScenes()[0].listChildren()) visitar(n, null);
    this.por = Object.fromEntries(this.nos.map((o) => [o.nome, o]));
  }
  /** Posição e giro no mundo; "local" troca valores de alguns ossos. */
  mundo(local = {}) {
    const r = {};
    for (const o of this.nos) {
      const l = local[o.nome] ?? {}, t = l.t ?? o.t, q = l.q ?? o.q, p = o.pai && r[o.pai.nome];
      r[o.nome] = p ? { p: t.clone().multiply(p.s).applyQuaternion(p.q).add(p.p), q: p.q.clone().multiply(q), s: p.s.clone().multiply(o.s) } : { p: t.clone(), q: q.clone(), s: o.s.clone() };
    }
    return r;
  }
  animacao(nome) { const a = this.doc.getRoot().listAnimations().find((x) => x.getName() === nome); if (!a) throw new Error(`Sem animação ${nome}`); return a; }
  duracao(nome) { return Math.max(...this.animacao(nome).listSamplers().map((s) => s.getInput().getMax([])[0])); }
  quadro(nome, t, semRaiz = true) {
    const local = {};
    for (const c of this.animacao(nome).listChannels()) {
      const o = c.getTargetNode().getName(), tipo = c.getTargetPath();
      if (tipo === "scale" || (semRaiz && o === "root")) continue;
      (local[o] ??= {})[tipo === "rotation" ? "q" : "t"] = trilha(c, t);
    }
    return local;
  }
}

const mistura = (a, b, k) => {
  const r = {};
  for (const n of new Set([...Object.keys(a), ...Object.keys(b)])) { const x = a[n] ?? b[n], y = b[n] ?? a[n]; r[n] = { q: x.q?.clone().slerp(y.q ?? x.q, k), t: x.t?.clone().lerp(y.t ?? x.t, k) }; }
  return r;
};
/** Meio da sola do pé, em z, na pose de descanso (os corpos do kit têm todos o mesmo pé). */
const SOLA = -0.05;
/** Do meio da sola até a ponta do pé. */
const PONTA = 0.165;
const suave = (t) => { t = Math.max(0, Math.min(1, t)); return t * t * (3 - 2 * t); };
/** Curva por pontos [t, valor], suave entre eles. */
const curva = (pontos, t) => { let i = 0; while (i < pontos.length - 2 && t > pontos[i + 1][0]) i++; const [a, x] = pontos[i], [b, y] = pontos[i + 1]; return x + (y - x) * suave((t - a) / (b - a)); };

/** Curva por pontos [t, ...valores] que não para nos do meio; sai e chega parada. */
const fio = (pontos, n, t) => {
  let i = 0; while (i < pontos.length - 2 && t > pontos[i + 1][0]) i++;
  const a = pontos[i], b = pontos[i + 1], v = (k) => k <= 0 || k >= pontos.length - 1 ? 0 : (pontos[k + 1][n] - pontos[k - 1][n]) / (pontos[k + 1][0] - pontos[k - 1][0]);
  const d = b[0] - a[0], u = (t - a[0]) / d, u2 = u * u, u3 = u2 * u;
  return (2 * u3 - 3 * u2 + 1) * a[n] + (u3 - 2 * u2 + u) * d * v(i) + (3 * u2 - 2 * u3) * b[n] + (u3 - u2) * d * v(i + 1);
};

export function conversor(doc, ual1, ual2, kay) {
  const alvo = new Esqueleto(doc), fontes = [[new Esqueleto(ual2), (n) => n], [new Esqueleto(ual1), (n) => NOMES1[n]], [new Esqueleto(kay), (n) => NOMES3[n]]];
  const base = alvo.quadro("Idle", 0), rep = alvo.mundo(), dedos = (L) => ["Index1", "Middle1", "Pinky1"].map((d) => `${d}.${L}`).filter((d) => alvo.por[d]);
  const mao = (m, L) => dedos(L).reduce((s, d) => s.add(m[d].p), new Vector3()).divideScalar(dedos(L).length);
  const altura = rep.Body.p.y;
  // A cabeça do kit é enorme: numa cambalhota é ela que encosta no chão.
  let topo = 0;
  for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) { const a = p.getAttribute("POSITION"); if (a && m.getName().length) topo = Math.max(topo, a.getMax([])[1]); }
  const raioCabeca = (topo - rep.Head.p.y) / 2, meioCabeca = new Vector3(0, raioCabeca, 0).applyQuaternion(rep.Head.q.clone().invert());

  function ponta(m, nome) { // para onde o osso aponta
    const [parte, L] = nome.split(".");
    if (parte === "UpperArm") return m[`LowerArm.${L}`].p; if (parte === "LowerArm") return mao(m, L);
    if (parte === "UpperLeg") return m[`LowerLeg.${L}`].p; if (parte === "LowerLeg") return m[`Foot.${L}`].p;
  }
  const PONTA_FONTE = { upperarm: "lowerarm", lowerarm: "hand", thigh: "calf", calf: "foot" };

  /** Converte um quadro da biblioteca em giros locais do personagem. "inclina": parte do corpo -> quanto tomba para a frente, em radianos. */
  function converter(fonte, nome, t, ereto = 0, inclina = null) {
    const [esq, trad] = fonte, ref = esq.mundo(), m = esq.mundo(esq.quadro(nome, t)), giro = {};
    for (const [destino, origem] of Object.entries(MAPA)) {
      const o = trad(origem), corrige = new Quaternion(), p = ponta(rep, destino);
      if (p) { const [parte, l] = origem.split("_"); corrige.setFromUnitVectors(p.clone().sub(rep[destino].p).normalize(), ref[trad(`${PONTA_FONTE[parte]}_${l}`)].p.clone().sub(ref[o].p).normalize()); }
      const mudou = m[o].q.clone().multiply(ref[o].q.clone().invert());
      // O kit já nasce curvado: "ereto" desconta parte da inclinação da coluna e mais ainda da cabeça.
      if (/Abdomen|Torso|Shoulder/.test(destino)) mudou.slerp(new Quaternion(), ereto * 0.6); else if (/Neck|Head/.test(destino)) mudou.slerp(new Quaternion(), ereto);
      if (inclina?.[destino.split(".")[0]]) mudou.premultiply(new Quaternion().setFromAxisAngle(new Vector3(1, 0, 0), inclina[destino.split(".")[0]]));
      giro[destino] = mudou.multiply(corrige).multiply(rep[destino].q);
    }
    const quadril = trad("pelvis"), k = altura / ref[quadril].p.y;
    return locais(giro, rep.Body.p.clone().add(m[quadril].p.clone().sub(ref[quadril].p).multiplyScalar(k)));
  }
  /** Giros do mundo → locais, com o pé preso na ponta da perna. */
  function locais(giro, corpo) {
    const r = {}, raiz = rep.Root, w = {};
    for (const o of alvo.nos) {
      const p = o.pai && w[o.pai.nome], qPai = p?.q ?? new Quaternion();
      const q = giro[o.nome] ? qPai.clone().invert().multiply(giro[o.nome]) : base[o.nome]?.q ?? o.q;
      let t = o.nome === "Body" ? corpo.clone().sub(raiz.p) : MAPA[o.nome] ? o.t : base[o.nome]?.t ?? o.t;
      w[o.nome] = { q: qPai.clone().multiply(q), p: p ? t.clone().multiply(p.s).applyQuaternion(p.q).add(p.p) : t.clone(), s: p ? p.s.clone().multiply(o.s) : o.s.clone() };
      r[o.nome] = { q, t };
    }
    for (const L of "LR") {
      const solto = rep[`Foot.${L}`].p.clone().sub(rep[`LowerLeg.${L}`].p).applyQuaternion(rep[`LowerLeg.${L}`].q.clone().invert());
      const perna = w[`LowerLeg.${L}`]; r[`Foot.${L}`].t = solto.applyQuaternion(perna.q).add(perna.p).sub(raiz.p);
    }
    return r;
  }

  /** Dobra braço ou perna para a ponta tocar o alvo. */
  function alcancar(local, L, alvoP, forca, perna = false) {
    const cima = `${perna ? "UpperLeg" : "UpperArm"}.${L}`, baixo = `${perna ? "LowerLeg" : "LowerArm"}.${L}`;
    const m = alvo.mundo(local), S = m[cima].p, E = m[baixo].p, H = perna ? m[`Foot.${L}`].p : mao(m, L), T = H.clone().lerp(alvoP, forca);
    const a = S.distanceTo(E), b = E.distanceTo(H), d = Math.min(S.distanceTo(T), (a + b) * 0.995), n = T.clone().sub(S).normalize();
    const polo = perna ? new Vector3(0, 0.3, 1) : new Vector3(L === "L" ? 0.8 : -0.8, -0.2, -0.6);
    const lado = polo.sub(n.clone().multiplyScalar(polo.dot(n))).normalize(), x = (a * a - b * b + d * d) / (2 * d), y = Math.sqrt(Math.max(0, a * a - x * x));
    const E2 = S.clone().add(n.clone().multiplyScalar(x)).add(lado.multiplyScalar(y)), H2 = S.clone().add(n.multiplyScalar(d));
    const vira = (de, para) => new Quaternion().setFromUnitVectors(de.normalize(), para.normalize());
    const q1 = vira(E.clone().sub(S), E2.clone().sub(S)).multiply(m[cima].q), q2 = vira(H.clone().sub(E), H2.clone().sub(E2)).multiply(m[baixo].q);
    const pai = alvo.por[cima].pai.nome;
    local[cima] = { ...local[cima], q: m[pai].q.clone().invert().multiply(q1) };
    local[baixo] = { ...local[baixo], q: q1.clone().invert().multiply(q2) };
    if (perna) local[`Foot.${L}`] = { ...local[`Foot.${L}`], t: H2.sub(rep.Root.p) };
  }

  function gravar(nome, T, quadro, fps = 30) {
    const buffer = doc.getRoot().listBuffers()[0], n = Math.round(T * fps), quadros = Array.from({ length: n + 1 }, (_, i) => quadro(i / n));
    const tempos = doc.createAccessor().setType("SCALAR").setBuffer(buffer).setArray(new Float32Array(quadros.map((_, i) => (i / n) * T)));
    const anim = doc.createAnimation(nome);
    const canal = (o, tipo, valores) => {
      const s = doc.createAnimationSampler().setInput(tempos).setInterpolation("LINEAR").setOutput(doc.createAccessor().setType(tipo === "rotation" ? "VEC4" : "VEC3").setBuffer(buffer).setArray(new Float32Array(valores.flat())));
      anim.addSampler(s).addChannel(doc.createAnimationChannel().setTargetNode(alvo.por[o].n).setTargetPath(tipo).setSampler(s));
    };
    const animados = new Set(alvo.animacao("Idle").listChannels().map((c) => c.getTargetNode().getName()));
    for (const o of new Set([...animados, ...Object.keys(MAPA)])) {
      let ant; canal(o, "rotation", quadros.map((q) => { const v = q[o].q.clone(); if (ant && ant.dot(v) < 0) v.set(-v.x, -v.y, -v.z, -v.w); ant = v; return v.toArray(); }));
      if (o === "Body" || o.startsWith("Foot")) canal(o, "translation", quadros.map((q) => q[o].t.toArray()));
    }
  }

  /** Copia uma animação inteira, com os pés acertados no chão. */
  function copiar(nome, lib, origem, { de = 0, ate, ciclo = false, chao = true, ereto = 0, baixa = 0 } = {}) {
    const f = fontes[lib - 1 ? 0 : 1], fim = ate ?? f[0].duracao(origem), T = fim - de;
    const N = Math.round(T * 30), qs = Array.from({ length: N + 1 }, (_, i) => converter(f, origem, de + (i / N) * T, ereto));
    if (chao) { const baixo = Math.min(...qs.map((q) => Math.min(q["Foot.L"].t.y, q["Foot.R"].t.y))), sobe = rep["Foot.L"].p.y - baixo; for (const q of qs) for (const o of ["Body", "Foot.L", "Foot.R"]) q[o].t.y += sobe; }
    // Desce o quadril e dobra mais os joelhos, sem tirar os pés do lugar.
    if (baixa) for (const q of qs) {
      const pes = ["L", "R"].map((L) => [L, q[`Foot.${L}`].t.clone().add(rep.Root.p)]);
      q.Body = { ...q.Body, t: q.Body.t.clone().add(new Vector3(0, -baixa, 0)) };
      for (const [L, p] of pes) { q[`Foot.${L}`] = { ...q[`Foot.${L}`], t: q[`Foot.${L}`].t.clone().add(new Vector3(0, -baixa, 0)) }; alcancar(q, L, p, 1, true); }
    }
    if (ciclo) qs[N] = qs[0];
    gravar(nome, T, (k) => qs[Math.round(k * N)]);
  }

  /** Troca esquerda e direita. */
  function espelhar(l) {
    const r = {}, outro = (n) => n.endsWith(".L") ? n.replace(/L$/, "R") : n.endsWith(".R") ? n.replace(/R$/, "L") : n;
    for (const [n, v] of Object.entries(l)) r[outro(n)] = { q: new Quaternion(v.q.x, -v.q.y, -v.q.z, v.q.w), t: new Vector3(-v.t.x, v.t.y, v.t.z) };
    return r;
  }
  /** Sobe ou desce o corpo inteiro. */
  const elevar = (l, y) => { for (const o of ["Body", "Foot.L", "Foot.R"]) l[o] = { ...l[o], t: l[o].t.clone().add(new Vector3(0, y, 0)) }; return l; };

  /**
   * Emenda trechos de animações ("lib": 0 é a biblioteca 2, 1 a primeira, 2 o KayKit). Cada parte ocupa [inicio, fim] em segundos e mostra o clipe de "de" até "ate";
   * onde duas partes se sobrepõem, uma vira a outra aos poucos.
   */
  function sequencia(partes, { ereto = 0, espelho = false, corpoMin = 0, cabeca = false } = {}) {
    const quadro = (p, t) => converter(fontes[p.lib ?? 0], p.clipe, p.de + ((p.ate ?? fontes[p.lib ?? 0][0].duracao(p.clipe)) - p.de) * Math.max(0, Math.min(1, (t - p.inicio) / (p.fim - p.inicio))), ereto);
    return (t) => {
      let l = quadro(partes[0], t);
      partes.forEach((p, i) => { if (i && t > p.inicio) { const passa = partes[i - 1].fim - p.inicio; l = mistura(l, quadro(p, t), passa > 0 ? suave((t - p.inicio) / passa) : 1); } });
      // Nenhum pé abaixo do chão, e o quadril nunca mais baixo que a espessura do corpo.
      const falta = Math.max(0, rep["Foot.L"].p.y - Math.min(l["Foot.L"].t.y, l["Foot.R"].t.y) - rep.Root.p.y);
      elevar(l, falta);
      if (l.Body.t.y < corpoMin) l.Body = { ...l.Body, t: l.Body.t.clone().setY(corpoMin) };
      if (cabeca) { const h = alvo.mundo(l).Head, y = meioCabeca.clone().applyQuaternion(h.q).add(h.p).y; if (y < raioCabeca * 0.92) elevar(l, raioCabeca * 0.92 - y); }
      return espelho ? espelhar(l) : l;
    };
  }
  function compor(nome, partes, opcoes) { const T = partes.at(-1).fim, q = sequencia(partes, opcoes); gravar(nome, T, (k) => q(k * T)); }

  /**
   * Passar por cima de um obstáculo com ClimbUp_1m (mão na borda, pé em cima) e NinjaJump_Land (queda agachada).
   * "z" é o mesmo avanço que o servidor usa (ver TRANSPOR em shared). h: altura do apoio e dist: distância, na escala do modelo.
   */
  function transpor(nome, { T, h, dist, avanco, solta }) {
    const f = fontes[0], SUBIDA = 0.5, QUEDA = 0.6, chaoPe = rep["Foot.L"].p.y - rep.Root.p.y;
    gravar(nome, T, (k) => {
      const c = Math.min(1, k / solta) * 0.75; // quanto do ClimbUp já passou
      const sobe = elevar(converter(f, "ClimbUp_1m", c * 0.667, SUBIDA), c * h);
      const pousa = converter(f, "NinjaJump_Land", 0.02 + Math.max(0, k - solta) * T * 1.15, QUEDA);
      elevar(pousa, Math.max(0, chaoPe - Math.min(pousa["Foot.L"].t.y, pousa["Foot.R"].t.y)));
      let l = mistura(sobe, pousa, suave((k - solta + 0.05) / 0.17));
      const z = (avanco(k) - 0.5) * dist;
      // Os dois pés no topo ou acima dele enquanto o corpo cruza a borda.
      for (const L of "LR") {
        const pe = l[`Foot.${L}`].t, aqui = pe.z + rep.Root.p.z + z, folga = Math.max(0, 1 - Math.abs(aqui) / 0.2), minimo = chaoPe + (h - chaoPe + 0.07) * suave(folga * 1.6);
        if (pe.y < Math.max(chaoPe, minimo)) alcancar(l, L, new Vector3(pe.x, Math.max(chaoPe, minimo) + rep.Root.p.y, pe.z + rep.Root.p.z), 1, true);
      }
      // As mãos seguram o topo: a direita solta primeiro, como no original.
      for (const [L, a, b] of [["L", 0.1, solta * 0.92], ["R", 0.1, solta * 0.6]]) {
        const forca = suave((k - a) / 0.08) * (1 - suave((k - b) / 0.1));
        if (forca > 0) alcancar(l, L, new Vector3((L === "L" ? 1 : -1) * 0.22, h + 0.03, -z), forca);
      }
      if (k < 0.1) l = mistura(base, l, suave(k / 0.1));
      return k > 0.93 ? mistura(l, base, suave((k - 0.93) / 0.07)) : l;
    });
  }
  /**
   * Subir ou descer escada. O tronco e os braços vêm da caminhada; as pernas são refeitas para pisar nos degraus de verdade.
   * Um ciclo são dois passos: cada um vence um degrau, então cada pé pula um. A raiz fica parada; quem toca a animação a faz andar pela
   * altura já vencida, contada a partir do pé (subindo) ou do alto (descendo): fase = altura / (2 × degrau), sem a parte inteira.
   * Medidas em metros, na "escala" do boneco no jogo. "antes" e "depois": quanto o pé pousa à frente do corpo e quanto fica para trás.
   */
  function escada(nome, { lib = 1, clipe = "Walk_Loop", desce = false, degrau = [0.5, 0.3375], escala = 1.08, antes, depois, inclina, ereto = 0, T = 1, folga = 0.05, arrasta = 0, hesita = 0, balanco = 0.05 }) {
    const f = fontes[lib - 1 ? 0 : 1], dura = f[0].duracao(clipe), [fundura, espelho] = degrau, ciclo = 2 * fundura, sobe = desce ? -1 : 1;
    // Quando, na caminhada, o pé esquerdo está mais à frente: é o instante em que ele pousa.
    let pousa = 0, longe = -Infinity;
    for (let i = 0; i < 60; i++) { const m = f[0].mundo(f[0].quadro(clipe, (i / 60) * dura)), d = m[f[1]("foot_l")].p.z - m[f[1]("foot_r")].p.z; if (d > longe) { longe = d; pousa = i / 60; } }
    /** Meio da sola do pé L em relação à raiz, e quanto ele está inclinado, com o corpo a "s" metros do começo da escada. */
    const pisada = (L, s) => {
      const meio = L === "L" ? fundura / 2 : fundura * 1.5, mole = L === "R" ? arrasta : 0, d = (((s - (meio - antes)) % ciclo) + ciclo) % ciclo, apoio = antes + depois;
      // "x": quanto o corpo já passou do meio do degrau pisado. O pé pisa um pouco mais perto da quina, para ter como sair.
      const x = d - antes, beira = desce ? 0.04 : -0.04, y = espelho / 2 - sobe * (espelho / fundura) * x, solta = desce ? 0.6 : 0.34, ponta = desce ? 0.5 : 0;
      // No fim do apoio o calcanhar levanta e a ponta continua no degrau. Descendo, é também a ponta que chega primeiro.
      const pe = (z, y, gira) => ({ z, y: y + PONTA * escala * Math.sin(gira), gira });
      if (d <= apoio) return pe(beira - x, y, Math.max(solta * suave((d / apoio - 0.68) / 0.32), ponta * (1 - suave(d / apoio / 0.3))));
      // No ar, contorna a quina dos dois degraus: [instante, avanço, altura].
      const t = (d - apoio) / (ciclo - apoio), f = folga * (1 - 0.6 * mole), e = espelho;
      const voo = desce ? [[0, 0, 0], [0.2, 0.14, f * 0.4], [0.42, 0.44, -e * 0.05], [0.66, 0.8, -e * 0.8], [0.86, 0.98, -e * 1.5], [1, 1, -2 * e]]
        : [[0, 0, 0], [0.2, -0.05, e * 0.6], [0.4, 0.07, e + f], [0.65, 0.48, 2 * e + f], [0.86, 0.9, 2 * e + f * 0.7], [1, 1, 2 * e]];
      return pe(beira - x + fio(voo, 1, t) * ciclo, y + fio(voo, 2, t), desce ? solta * (1 - suave(t / 0.45)) + ponta * suave((t - 0.45) / 0.55) : solta * (1 - suave(t / (0.45 + 0.3 * mole))));
    };
    const quadro = (fase) => {
      const s = fase * ciclo, relogio = fase - ((fundura / 2 - antes) / ciclo) + pousa, l = converter(f, clipe, (((relogio % 1) + 1) % 1) * dura, ereto, inclina), raiz = rep.Root;
      for (const L of "LR") {
        const p = pisada(L, s), osso = `Foot.${L}`, gira = new Quaternion().setFromAxisAngle(new Vector3(1, 0, 0), p.gira);
        // O osso fica no calcanhar; a sola é medida na pose de descanso.
        const base = new Vector3(rep[osso].p.x, 0, SOLA), alvoP = rep[osso].p.clone().sub(base).applyQuaternion(gira).add(new Vector3(base.x, p.y / escala, p.z / escala));
        l[osso] = { q: raiz.q.clone().invert().multiply(gira).multiply(rep[osso].q), alvo: alvoP };
      }
      return l;
    };
    const N = Math.round(T * 30), qs = Array.from({ length: N + 1 }, (_, i) => quadro(i / N));
    // O quadril fica o mais alto que as duas pernas deixam, e balança o mesmo que na caminhada.
    const perna = rep["UpperLeg.L"].p.distanceTo(rep["LowerLeg.L"].p) + rep["LowerLeg.L"].p.distanceTo(rep["Foot.L"].p);
    const alturas = qs.map((q) => {
      const m = alvo.mundo(q); let teto = Infinity;
      for (const L of "LR") { const c = m[`UpperLeg.${L}`].p, a = q[`Foot.${L}`].alvo, h = Math.hypot(c.x - a.x, c.z - a.z), r = perna * 0.985; teto = Math.min(teto, a.y + Math.sqrt(Math.max(0, r * r - h * h)) - c.y); }
      return teto;
    });
    // O corpo cede quando o pé pousa e se ergue sobre a perna de apoio, sem passar do que as pernas alcançam.
    const livre = alturas.slice(0, N).map((a) => Math.min(a, Math.min(...alturas) + balanco)), roda = (i) => livre[((i % N) + N) % N];
    const macio = livre.map((_, i) => { let v = 0, p = 0; for (let k = -5; k <= 5; k++) { const w = 1 + Math.cos((k / 6) * Math.PI); v += roda(i + k) * w; p += w; } return v / p; });
    const sobra = Math.max(0, ...macio.map((v, i) => v - alturas[i]));
    qs.forEach((q, i) => {
      const cede = hesita * (0.5 + 0.5 * Math.sin(2 * Math.PI * (i / N) + 2)); // um dos passos pesa mais
      q.Body = { ...q.Body, t: q.Body.t.clone().add(new Vector3(0, macio[i % N] - sobra - cede, 0)) };
      for (const L of "LR") {
        // Primeiro o tornozelo no fim da canela, que é de onde se mede a perna; depois ela vai até o pé.
        const { q: giro, alvo: alvoP } = q[`Foot.${L}`], canela = alvo.mundo(q)[`LowerLeg.${L}`], r = rep[`LowerLeg.${L}`];
        q[`Foot.${L}`] = { q: giro, t: rep[`Foot.${L}`].p.clone().sub(r.p).applyQuaternion(canela.q.clone().multiply(r.q.clone().invert())).add(canela.p).sub(rep.Root.p) };
        alcancar(q, L, alvoP, 1, true);
      }
    });
    qs[N] = qs[0];
    gravar(nome, T, (k) => qs[Math.round(k * N)]);
    return { subida: ciclo / fundura * espelho, quadril: [Math.min(...macio), Math.max(...macio)].map((v) => (v - sobra) * escala) };
  }
  return { copiar, transpor, compor, escada };
}
