/**
 * Prepara os modelos e texturas do jogo a partir de assets/originais.
 * Uso: npm run arte
 *
 * - Sobreviventes: braços simétricos e um pouco mais curtos, sem armas, só as animações usadas.
 * - Todos: menos triângulos e compressão meshopt; texturas em WebP.
 */
import { execFile } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { Document, NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS, EXTMeshoptCompression, EXTTextureWebP } from "@gltf-transform/extensions";
import { dedup, mergeDocuments, meshopt, prune, resample, simplify, simplifyPrimitive, textureCompress, unpartition, weld } from "@gltf-transform/functions";
import { MeshoptDecoder, MeshoptEncoder, MeshoptSimplifier } from "meshoptimizer";
import sharp from "sharp";
import { TRANSPOR, avancoTranspor } from "../shared/src/transpor.ts";
import { conversor } from "./animacoes.mjs";
import { MORADORES, VISUAIS, vestir } from "./visual.mjs";

const de = (p) => fileURLToPath(new URL(`./originais/${p}`, import.meta.url));
const para = (p) => fileURLToPath(new URL(`../client/public/${p}`, import.meta.url));
await Promise.all([MeshoptDecoder.ready, MeshoptEncoder.ready, MeshoptSimplifier.ready]);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ "meshopt.decoder": MeshoptDecoder, "meshopt.encoder": MeshoptEncoder });

const triangulos = (doc) => doc.getRoot().listMeshes().flatMap((m) => m.listPrimitives()).reduce((s, p) => s + (p.getIndices()?.getCount() ?? 0) / 3, 0);

/* ---------- braços ---------- */
const TAMANHO_BRACO = 0.88;
const DO_BRACO = /^(Shoulder|UpperArm|LowerArm|Pinky\d|Middle\d|Index\d|Thumb\d)\.R$/;

/** Valor de uma trilha no instante t, com interpolação (esférica para rotações). */
function amostrar(sampler, t, rotacao) {
  const ts = sampler.getInput().getArray(), saida = sampler.getOutput(), a = [], b = [];
  let i = 0;
  while (i < ts.length - 2 && t > ts[i + 1]) i++;
  const j = Math.min(i + 1, ts.length - 1);
  saida.getElement(i, a); saida.getElement(j, b);
  const k = j === i ? 0 : Math.max(0, Math.min(1, (t - ts[i]) / (ts[j] - ts[i])));
  const sinal = rotacao && a.reduce((s, v, n) => s + v * b[n], 0) < 0 ? -1 : 1;
  const r = a.map((v, n) => v + (b[n] * sinal - v) * k);
  if (!rotacao) return r;
  const n = Math.hypot(...r);
  return r.map((v) => v / n);
}

/** O braço esquerdo passa a ser o espelho do direito; andando e correndo, com meio ciclo de diferença. */
function igualarBracos(doc) {
  const raiz = doc.getRoot(), nos = Object.fromEntries(raiz.listNodes().map((n) => [n.getName(), n])), buffer = raiz.listBuffers()[0];
  for (const anim of raiz.listAnimations()) {
    const nome = anim.getName(), ciclo = nome === "Walk" || nome === "Run";
    if (!ciclo && nome !== "Idle") continue;
    const canais = anim.listChannels();
    const T = Math.max(...anim.listSamplers().map((s) => s.getInput().getMax([])[0])), quadros = Math.round(T * 30);
    const tempos = doc.createAccessor().setType("SCALAR").setBuffer(buffer).setArray(new Float32Array(Array.from({ length: quadros + 1 }, (_, i) => (i / quadros) * T)));
    for (const c of canais) {
      const alvo = c.getTargetNode()?.getName() ?? "", tipo = c.getTargetPath();
      if (!DO_BRACO.test(alvo) || tipo === "scale") continue;
      const esquerdo = nos[alvo.replace(/R$/, "L")], rot = tipo === "rotation", valores = [];
      for (let i = 0; i <= quadros; i++) {
        const t = ((i / quadros) * T + (ciclo ? T / 2 : 0)) % T, v = amostrar(c.getSampler(), t, rot);
        valores.push(...(rot ? [v[0], -v[1], -v[2], v[3]] : [-v[0], v[1], v[2]]));
      }
      canais.find((o) => o.getTargetNode() === esquerdo && o.getTargetPath() === tipo)?.dispose();
      const s = doc.createAnimationSampler().setInput(tempos).setInterpolation("LINEAR")
        .setOutput(doc.createAccessor().setType(rot ? "VEC4" : "VEC3").setBuffer(buffer).setArray(new Float32Array(valores)));
      anim.addSampler(s).addChannel(doc.createAnimationChannel().setTargetNode(esquerdo).setTargetPath(tipo).setSampler(s));
    }
  }
  for (const l of "LR") nos[`UpperArm.${l}`].setScale([TAMANHO_BRACO, TAMANHO_BRACO, TAMANHO_BRACO]);
}

/** O kit segura as armas com a mão esquerda; aqui os golpes passam para a direita. */
function espelhar(doc, anim) {
  const nos = Object.fromEntries(doc.getRoot().listNodes().map((n) => [n.getName(), n])), buffer = doc.getRoot().listBuffers()[0];
  for (const c of anim.listChannels()) {
    const alvo = c.getTargetNode()?.getName() ?? "", tipo = c.getTargetPath(), s = c.getSampler();
    const outro = nos[alvo.replace(/\.([LR])$/, (_, l) => (l === "L" ? ".R" : ".L"))];
    if (tipo !== "scale") {
      const v = [...s.getOutput().getArray()], n = tipo === "rotation" ? 4 : 3;
      for (let i = 0; i < v.length; i += n) if (n === 4) { v[i + 1] *= -1; v[i + 2] *= -1; } else v[i] *= -1;
      const novo = doc.createAnimationSampler().setInput(s.getInput()).setInterpolation(s.getInterpolation()).setOutput(doc.createAccessor().setType(n === 4 ? "VEC4" : "VEC3").setBuffer(buffer).setArray(new Float32Array(v)));
      anim.addSampler(novo); c.setSampler(novo);
    }
    c.setTargetNode(outro);
  }
}

/* ---------- personagens ---------- */
const [UAL1, UAL2, KAY] = await Promise.all(["AnimationLibrary_Godot_Standard.gltf", "UAL2_Standard_RM.glb", "KayKit_Rogue.glb"].map((f) => io.read(de(`animacoes/${f}`))));
/** Escala dos personagens no jogo (ver client/src/personagens3d.ts). */
const ESCALA = 1.08;

/** Movimentos que o kit não tem, vindos da Universal Animation Library. */
function acrescentar(doc, sobrevivente) {
  const c = conversor(doc, UAL1, UAL2, KAY);
  c.transpor("Transpor", { T: TRANSPOR.duracao, h: TRANSPOR.altura / ESCALA, dist: TRANSPOR.distancia / ESCALA, avanco: avancoTranspor, solta: TRANSPOR.solta });
  // Escada: o tronco vai para a frente ao subir e um pouco para trás ao descer. Os degraus são os da peça "escada".
  const frente = { Body: 0.1, Abdomen: 0.2, Torso: 0.26, Neck: 0.14, Head: 0.08, Shoulder: 0.2, UpperArm: 0.1 }, tras = { Body: -0.08, Abdomen: -0.16, Torso: -0.24, Neck: -0.05, Head: 0.1, Shoulder: -0.2, UpperArm: -0.1 };
  const vezes = (o, k) => Object.fromEntries(Object.entries(o).map(([n, v]) => [n, v * k]));
  const oco = { lib: 2, clipe: "Zombie_Walk_Fwd_Loop", escala: 1.1, ereto: 0.6, arrasta: 1, hesita: 0.02 };
  const lances = [["SubirEscada", { antes: 0.33, depois: 0.19, inclina: frente }], ["DescerEscada", { desce: true, antes: 0.16, depois: 0.36, inclina: tras }]];
  for (const [nome, op] of lances) { const m = c.escada(nome, sobrevivente ? op : { ...oco, ...op, inclina: vezes(op.inclina, nome === "SubirEscada" ? 1.25 : 0.6) }); console.log(`  ${nome}: ${m.subida} m por ciclo, quadril de +${m.quadril.map((v) => v.toFixed(3)).join(" a +")}`); }
  if (sobrevivente) {
    // Sequência de golpes: gancho, gancho com o outro braço e empurrão.
    const gancho = [{ clipe: "Melee_Hook", inicio: 0, fim: 0.47, de: 0, ate: 0.467 }, { clipe: "Melee_Hook_Rec", inicio: 0.45, fim: 1, de: 0, ate: 0.55 }];
    c.compor("Soco", gancho, { ereto: 0.5 });
    c.compor("SocoOutro", gancho, { ereto: 0.5, espelho: true });
    c.compor("Empurrao", [{ clipe: "Shield_Dash", inicio: 0, fim: 1.1, de: 0, ate: 1.1 }], { ereto: 0.4 });
// Rolamento da biblioteca 1; recuo e desvios do KayKit.
    c.compor("Rolar", [{ lib: 1, clipe: "Roll", inicio: 0, fim: 0.7, de: 0.05 }], { cabeca: true, corpoMin: 0.16 });
    for (const [nome, clipe] of [["Recuar", "Dodge_Backward"], ["DesviarEsq", "Dodge_Left"], ["DesviarDir", "Dodge_Right"]]) c.compor(nome, [{ lib: 2, clipe, inicio: 0, fim: 0.7, de: 0 }], {});
    c.copiar("Agachado", 1, "Crouch_Idle_Loop", { ciclo: true, ereto: 0.35, baixa: 0.13 });
    c.copiar("AndarAgachado", 1, "Crouch_Fwd_Loop", { ciclo: true, ereto: 0.35, baixa: 0.13 });
    c.copiar("Mexer", 1, "Interact", { de: 0.2, ate: 1.3 });
    c.copiar("Consumir", 2, "Consume", {});
  } else {
    c.copiar("OcoParado", 2, "Zombie_Idle_Loop", { ciclo: true, ereto: 0.6 });
    c.copiar("OcoAndar", 2, "Zombie_Walk_Fwd_Loop", { ciclo: true, ereto: 0.6 });
    c.copiar("Arranhar", 2, "Zombie_Scratch", { ereto: 0.6 });
    c.copiar("Levantar", 2, "LayToIdle");
    c.compor("Derrubado", [{ clipe: "Hit_Knockback", inicio: 0, fim: 0.8, de: 0.06, ate: 0.833 }, { clipe: "LayToIdle", inicio: 0.65, fim: 2.6, de: 0, ate: 1.533 }], { ereto: 0.4, corpoMin: 0.16 });
  }
}
async function personagem(origem, destino, clipes, proporcao, sobrevivente, visual) {
  const doc = await io.read(de(`zombie-kit/${origem}.gltf`));
  const antes = triangulos(doc);
  for (const a of doc.getRoot().listAnimations()) if (!clipes.includes(a.getName())) a.dispose();
  for (const n of doc.getRoot().listNodes()) if (n.getMesh() && !n.getSkin()) n.dispose(); // armas do kit
  if (visual) await vestir(doc, visual, (f) => io.read(f === "itens" ? para("modelos/itens.glb") : de(`${f}.glb`)));
  if (sobrevivente) { igualarBracos(doc); for (const a of doc.getRoot().listAnimations()) if (/^(Slash|Stab)$/.test(a.getName())) espelhar(doc, a); }
  acrescentar(doc, sobrevivente);
  await doc.transform(resample(), prune(), dedup(), weld(), simplify({ simplifier: MeshoptSimplifier, ratio: proporcao, error: 0.004 }), prune(), meshopt({ encoder: MeshoptEncoder, level: "medium" }));
  await io.write(para(`modelos/${destino}.glb`), doc);
  console.log(`${destino}: ${antes} → ${Math.round(triangulos(doc))} triângulos`);
}

/* ---------- natureza ---------- */
/** Máximo de triângulos [tronco ou corpo, folhas]. As peças se repetem centenas de vezes. */
const NATUREZA = { CommonTree_1: [900, 1700], CommonTree_2: [900, 1600], CommonTree_3: [800, 1300], CommonTree_4: [800, 1200], CommonTree_5: [700, 1100], Pine_1: [420, 1500], Pine_2: [420, 1500], Pine_3: [420, 1700], Pine_4: [420, 1500],
  TwistedTree_1: [900, 2200], TwistedTree_3: [900, 2200], DeadTree_5: [800], Bush_Common: [700], Bush_Common_Flowers: [600, 200], Fern_1: [130], Plant_1: [60], Plant_7_Big: [110],
  Flower_3_Group: [150, 45], Grass_Common_Short: [48], Grass_Wispy_Short: [60], Rock_Medium_1: [150], Rock_Medium_2: [150], Rock_Medium_3: [170] };

/** Folhas são cartões soltos: em vez de simplificar, fica um a cada tantos, maior, no mesmo lugar. */
function rarear(prim, maximo) {
  const idx = prim.getIndices().getArray(), pos = prim.getAttribute("POSITION"), n = pos.getCount();
  const pai = Int32Array.from({ length: n }, (_, i) => i), raiz = (i) => { while (pai[i] !== i) i = pai[i] = pai[pai[i]]; return i; };
  for (let i = 0; i < idx.length; i += 3) { pai[raiz(idx[i + 1])] = raiz(idx[i]); pai[raiz(idx[i + 2])] = raiz(idx[i]); }
  const ilhas = new Map();
  for (let i = 0; i < idx.length; i += 3) { const r = raiz(idx[i]); (ilhas.get(r) ?? ilhas.set(r, []).get(r)).push(idx[i], idx[i + 1], idx[i + 2]); }
  const total = idx.length / 3;
  if (total <= maximo || ilhas.size < 4) return total <= maximo;
  const passo = total / maximo, cresce = Math.min(1.75, Math.sqrt(passo)), novo = [], p = [];
  let conta = 0;
  for (const tri of ilhas.values()) {
    if (++conta < passo) continue;
    conta -= passo;
    novo.push(...tri);
    const vs = [...new Set(tri)], c = [0, 0, 0];
    for (const v of vs) { pos.getElement(v, p); for (let k = 0; k < 3; k++) c[k] += p[k] / vs.length; }
    for (const v of vs) { pos.getElement(v, p); pos.setElement(v, p.map((x, k) => c[k] + (x - c[k]) * cresce)); }
  }
  prim.getIndices().setArray(new Uint32Array(novo));
  return true;
}

async function natureza() {
  const tudo = new Document();
  const cena = tudo.createScene("natureza");
  for (const [nome, maximos] of Object.entries(NATUREZA)) {
    const doc = await io.read(de(`natureza/${nome}.gltf`));
    for (const m of doc.getRoot().listMaterials()) m.setNormalTexture(null);
    if (nome === "Bush_Common") { // o arbusto do kit é vermelho; usa a folha verde das árvores
      const verde = (await io.read(de("natureza/CommonTree_1.gltf"))).getRoot().listTextures().find((t) => t.getURI().startsWith("Leaves_NormalTree"));
      doc.getRoot().listTextures()[0].setImage(verde.getImage()).setMimeType(verde.getMimeType());
    }
    if (nome.startsWith("Twisted")) // copa vermelha viva: vira laranja de outono
      for (const t of doc.getRoot().listTextures()) if (/^Leaves/.test(t.getURI())) t.setImage(await sharp(t.getImage()).modulate({ hue: 26, brightness: 1.35, saturation: 0.8 }).png().toBuffer()).setMimeType("image/png");
    const nos = doc.getRoot().listNodes().filter((n) => n.getMesh());
    nos.forEach((n) => n.setName(nome));
    for (const p of doc.getRoot().listMeshes().flatMap((m) => m.listPrimitives())) for (const a of ["COLOR_0", "TANGENT"]) p.setAttribute(a, null); // não usados; atrapalham a redução
    await doc.transform(prune({ keepAttributes: true }), weld());
    doc.getRoot().listMeshes().flatMap((m) => m.listPrimitives()).forEach((p, i) => {
      const n = p.getIndices().getCount() / 3, maximo = maximos[i] ?? n;
      if (n <= maximo) return;
      if (p.getMaterial().getAlphaMode() === "MASK" && !p.getMaterial().getName().startsWith("Bark") && rarear(p, maximo)) return;
      if (p.getMaterial().getName() === "Grass" && rarear(p, maximo)) return;
      simplifyPrimitive(p, { simplifier: MeshoptSimplifier, ratio: maximo / n, error: 0.05 });
      if (p.getIndices().getCount() / 3 > maximo * 1.3) { // galhos com muitas emendas: aceita mudar a topologia
        const [idx] = MeshoptSimplifier.simplifySloppy(new Uint32Array(p.getIndices().getArray()), new Float32Array(p.getAttribute("POSITION").getArray()), 3, null, maximo * 3, 0.2);
        if (idx.length > maximo) p.getIndices().setArray(idx);
      }
    });
    console.log(`${nome}: ${Math.round(triangulos(doc))} triângulos`);
    mergeDocuments(tudo, doc);
  }
  for (const s of tudo.getRoot().listScenes()) if (s !== cena) { s.listChildren().forEach((n) => cena.addChild(n)); s.dispose(); }
  tudo.getRoot().setDefaultScene(cena);
  tudo.createExtension(EXTTextureWebP).setRequired(true);
  await tudo.transform(dedup(), prune(), unpartition(), textureCompress({ encoder: sharp, targetFormat: "webp", resize: [512, 512], quality: 82 }), meshopt({ encoder: MeshoptEncoder, level: "medium" }));
  await io.write(para("modelos/natureza.glb"), tudo);
}

/* ---------- texturas ---------- */
/** Clareia para média alta: a cor final vem da peça; a textura só dá o relevo e as manchas. */
async function textura(origem, destino, { saturacao, contraste }) {
  const base = sharp(de(`texturas/${origem}_Diffuse.jpg`)).resize(512, 512).removeAlpha().modulate({ saturation: saturacao });
  const { data, info } = await base.raw().toBuffer({ resolveWithObject: true });
  const media = [0, 1, 2].map((c) => { let s = 0; for (let i = c; i < data.length; i += 3) s += data[i]; return s / (data.length / 3); });
  for (let i = 0; i < data.length; i++) data[i] = Math.max(0, Math.min(255, 200 + ((data[i] - media[i % 3]) / media[i % 3]) * 200 * contraste));
  await sharp(data, { raw: info }).webp({ quality: 80 }).toFile(para(`texturas/${destino}.webp`));
  if (readdirSync(de("texturas")).includes(`${origem}_nor_gl.jpg`)) await sharp(de(`texturas/${origem}_nor_gl.jpg`)).resize(512, 512).webp({ quality: 85 }).toFile(para(`texturas/${destino}_n.webp`));
}

/* ---------- construção, móveis e rua ---------- */
/**
 * Tudo aqui tem cor chapada por área. A cor vai para os vértices e as texturas saem: um material só desenha todas as peças.
 * Medidas em metros: l (largura), a (altura), f (fundo). Uma medida escala por igual; duas ou mais esticam.
 * Origem: centro da base. A frente olha para +z.
 */
const K = "construcao/", M = "moveis/", C = "cidade/", S = "sobrevivencia/", E = "enfeites/", N = "mata/", F = "comida/", H = "socorros/", W = "zombie-kit/", T = "tiro/", L = "loja/";
const OBJETOS = {
  // Batente e caixilho sem a parede do kit, que é feita com textura no jogo. No kit, a parede corre no eixo z.
  janela_caixilho: { de: [K + "wall-window-square"], semParede: true, semVidro: true, estica: [0.98, 1, 1.3], giro: 90, sobe: 0.1 },
  porta_batente: { de: [K + "wall-doorway-square"], semParede: true, estica: [0.98, 1, 1.25], giro: 90 },
  porta_folha: { de: [K + "door-rotate-square-c"], giro: 90, pivo: true },
  coluna: { de: [K + "column"], a: 2.3, l: 0.26, f: 0.26 },
  tabuas: { de: [K + "barricade-window-b"], giro: 90, l: 1 },
  cama: { de: [M + "bedDouble"], l: 1.7 }, criado: { de: [M + "cabinetBedDrawerTable"], l: 0.55 }, armario: { de: [M + "bookcaseClosedDoors"], a: 1.9 }, estante: { de: [M + "bookcaseOpen"], a: 1.9 },
  sofa: { de: [M + "loungeSofa"], l: 1.9 }, poltrona: { de: [M + "loungeChair"], l: 0.95 }, tv: { de: [M + "cabinetTelevision", M + "televisionModern"], l: 1.25 }, centro: { de: [M + "tableCoffee"], l: 0.95 },
  mesa: { de: [M + "table"], l: 1.6, a: 0.76, f: 1.1 }, cadeira: { de: [M + "chairCushion"], a: 0.95 }, geladeira: { de: [M + "kitchenFridge"], a: 1.85 }, fogao: { de: [M + "kitchenStove"], a: 0.92 }, pia: { de: [M + "kitchenSink"], a: 1.05 },
  balcao: { de: [M + "kitchenCabinet"], a: 0.92 }, banheira: { de: [M + "bathtub"], l: 1.8 }, vaso: { de: [M + "toilet"], a: 0.9 }, lavatorio: { de: [M + "bathroomSink"], a: 1.0 },
  lavadora: { de: [M + "washer"], a: 0.95 }, secadora: { de: [M + "dryer"], a: 0.95 }, planta: { de: [M + "pottedPlant"], a: 1.1 }, caixa: { de: [M + "cardboardBoxClosed"], l: 0.8 },
  carro_0: { de: [C + "car_sedan"], f: 3.9, tinta: [0.42, 0.07, 0.05] }, carro_1: { de: [C + "car_stationwagon"], f: 3.9, tinta: [0.5, 0.42, 0.27] }, carro_2: { de: [C + "car_police"], f: 3.9 },
  hidrante: { de: [C + "firehydrant"], a: 0.8 }, poste: { de: [C + "streetlight"], a: 4.2, giro: 90, pivo: true }, lixeira: { de: [C + "dumpster"], l: 0.98 }, banco: { de: [C + "bench"], l: 1.6 },
  // Kenney Survival Kit e Nature Kit
  barraca: { de: [N + "tent_detailedOpen"], l: 2.3 }, fogueira: { de: [S + "campfire-pit"], l: 0.95 }, barril: { de: [S + "barrel"], a: 0.85 }, caixote: { de: [S + "box"], l: 0.82, a: 0.72, f: 0.82 }, bancada: { de: [S + "workbench"], a: 0.95 }, tora: { de: [S + "tree-log"], f: 1.8 }, lenha: { de: [N + "log_stack"], f: 1.2 },
  placa: { de: [S + "signpost-single"], a: 1.5 }, saco: { de: [S + "bedroll"], f: 1.7 }, toco: { de: [N + "stump_round"], a: 0.45 }, cogumelo: { de: [N + "mushroom_redGroup"], a: 0.24 }, milho: { de: [N + "crops_cornStageC"], a: 1.25 }, abobora: { de: [N + "crop_pumpkin"], a: 0.34 },
  // KayKit Furniture Bits
  tapete: { de: [E + "rug_rectangle_A"], l: 2.6 }, tapete_listras: { de: [E + "rug_rectangle_stripes_B"], l: 2.3 }, tapete_oval: { de: [E + "rug_oval_A"], l: 2.2 }, abajur: { de: [E + "lamp_standing"], a: 1.55 }, quadro: { de: [E + "pictureframe_large_A"], a: 0.7 }, quadro_b: { de: [E + "pictureframe_large_B"], a: 0.7 }, quadro_c: { de: [E + "pictureframe_medium"], a: 0.55 },
  // Loja, escola e igreja: Kenney Furniture Kit e Quaternius (Poly Pizza)
  gondola: { de: [L + "prateleira"], l: 0.98, a: 1.6, f: 0.5 }, geladeira_loja: { de: [L + "geladeira_loja"], a: 1.95 }, mesinha: { de: [L + "mesa_escola"], l: 0.8, a: 0.72, f: 0.5 }, banco_igreja: { de: [L + "banco2"], l: 2.8, a: 0.95, f: 0.6, clareia: 2 },
  // Um lance de quatro blocos, com oito degraus de 33,75 cm por 50 cm, subindo para -z. A base do kit, de 10 cm, fica embaixo do piso.
  escada: { de: [K + "stairs-closed"], l: 0.96, a: 2.7, f: 4, enterra: 0.1, vira: true, madeira: true },
  // Mesa de trabalho para dois blocos, com o computador em cima e a cadeira do lado de quem senta (+z).
  escrivaninha: { de: [M + "desk"], l: 1.7, a: 0.76, f: 0.62, em: [0, 0, -0.17], mais: [{ de: [M + "computerScreen"], l: 0.56, em: [-0.2, 0.76, -0.3] }, { de: [M + "computerKeyboard"], l: 0.44, em: [-0.2, 0.76, 0] }, { de: [M + "chairDesk"], a: 0.98, vira: true, em: [-0.2, 0, 0.32] }] },
  aparador: { de: [M + "bookcaseClosedWide"], l: 1.7, a: 0.95, f: 0.42 },
};
/**
 * Itens. t: maior medida, em metros (um pouco acima do real, para enxergar no chão). cor: pinta a peça toda, mantendo claro e escuro.
 * As armas do kit já vêm com o cabo na origem e a ponta em +z, o que encaixa no osso da mão. "cabo" deixa as outras no mesmo formato:
 * eixo do cabo no modelo, comprimento em metros e, se preciso, giro em volta dele.
 */
const kit = (no) => ({ de: [W + "Characters_Lis"], no });
const ITENS = {
  feijao: { de: [F + "can"], t: 0.26 }, sardinha: { de: [F + "can-small"], t: 0.22 }, pao: { de: [F + "bread"], t: 0.34 }, biscoito: { de: [F + "cookie"], t: 0.22 }, chocolate: { de: [F + "chocolate"], t: 0.28 }, amendoim: { de: [F + "peanut-butter"], t: 0.26 },
  maca: { de: [F + "apple"], t: 0.2 }, banana: { de: [F + "banana"], t: 0.28 }, cenoura: { de: [F + "carrot"], t: 0.32 }, milho: { de: [F + "corn"], t: 0.34 }, cogumelo: { de: [F + "mushroom"], t: 0.2 },
  agua: { de: [S + "bottle"], t: 0.34, cor: [0.25, 0.62, 0.9] }, agua_suja: { de: [S + "bottle"], t: 0.34, cor: [0.42, 0.44, 0.14] }, garrafa: { de: [S + "bottle"], t: 0.34, cor: [0.72, 0.78, 0.78] }, refrigerante: { de: [F + "soda-can"], t: 0.24 }, leite: { de: [F + "carton"], t: 0.34 },
  pano: { de: [E + "rug_rectangle_A"], l: 0.34, a: 0.05, f: 0.24, cor: [0.8, 0.74, 0.62] }, curativo: { de: [H + "saude"], t: 0.28 }, kit: { de: [H + "kit"], t: 0.42 },
  madeira: { de: [S + "resource-planks"], t: 0.6 }, sucata: { de: [S + "metal-panel-narrow"], t: 0.42, cor: [0.5, 0.54, 0.56] }, mochila: { de: [H + "mochila"], t: 0.5 },
  // De atirar. eixos: linhas que levam o modelo a x (lado), y (cima) e z (cano), já na escala; punho: onde a mão direita segura.
  pistola: { ...kit("Pistol"), eixos: [[-0.0433, 0.5807, -0.2593], [-0.3177, 0.2054, 0.5131], [0.551, 0.1641, 0.2755]], punho: [0, -0.02, 0] },
  espingarda: { ...kit("Shotgun"), eixos: [[-0.0299, 0.7464, -0.3383], [-0.4161, 0.2778, 0.6497], [0.7059, 0.1954, 0.3686]], punho: [0, 0.02, 0.0] },
  rifle: { ...kit("Rifle"), eixos: [[-0.0252, 0.581, -0.2663], [-0.3155, 0.2205, 0.5108], [0.5558, 0.1515, 0.278]], punho: [0, 0, -0.07] },
  besta: { de: ["animacoes/KayKit_Rogue"], no: "2H_Crossbow", eixos: [[0.558, 0.0, 0.0], [0.0, 0.558, 0.0], [0.0, 0.0, 0.558]], punho: [0, -0.02, 0.0] },
  arco: { de: [T + "arco"], sem: "White", eixos: [[0, 0, 0.56], [0, 0.56, 0], [-0.56, 0, 0]], punho: [0, 0, 0], clareia: 3 }, // a corda é desenhada no jogo, porque se move
  flecha: { de: [T + "flecha"], eixos: [[0.5, 0, 0], [0, 0, -0.5], [0, 0.5, 0]], punho: [0, 0, 0], clareia: 2.2 },
  municao_pistola: { de: [T + "mun_pistola"], t: 0.3 }, cartucho: { de: [T + "cartucho"], t: 0.3 }, municao_rifle: { de: [T + "mun_rifle"], t: 0.32 }, colher: { de: [T + "colher"], cabo: ["-z", 0.3] },
  faca: kit("Knife"), machado: kit("Axe"), lanca: kit("Spear"), taco: kit("WoodenBat_Barbed"), serra: kit("WoodenBat_Saw"), violao: kit("Guitar"),
  martelo: { de: [S + "tool-hammer"], cabo: ["y", 0.75, 0.62] }, pa: { de: [S + "tool-shovel"], cabo: ["y", 1.35, 0.8] }, enxada: { de: [S + "tool-hoe"], cabo: ["y", 1.3, 0.7] }, frigideira: { de: [F + "frying-pan"], cabo: ["-z", 0.95] }, rolo: { de: [F + "rollingPin"], cabo: ["x", 0.85] },
};
const NAO_LINEAR = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);

async function objeto(op) {
  const pos = [], cor = [];
  let empilha = 0;
  for (const origem of op.de) {
    const doc = await io.read(de(origem + ([C, E, W].some((p) => origem.startsWith(p)) ? ".gltf" : ".glb"))), topo = [Infinity, -Infinity], inicio = pos.length;
    for (const no of doc.getRoot().listNodes()) {
      if (!no.getMesh() || (op.no && no.getName() !== op.no)) continue;
      const m = op.no && !op.solto ? [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1] : no.getWorldMatrix();
      for (const p of no.getMesh().listPrimitives()) {
        const mat = p.getMaterial(), tex = mat?.getBaseColorTexture(), fator = mat?.getBaseColorFactor() ?? [1, 1, 1, 1];
        if ((op.semVidro && mat?.getName() === "glass") || (op.sem && mat?.getName() === op.sem)) continue;
        const img = tex && (await sharp(tex.getImage()).removeAlpha().raw().toBuffer({ resolveWithObject: true })), P = p.getAttribute("POSITION"), U = p.getAttribute("TEXCOORD_0"), idx = p.getIndices()?.getArray() ?? Array.from({ length: P.getCount() }, (_, i) => i);
        const cores = (i) => {
          if (!img && !(origem.startsWith(S) || origem.startsWith(N))) return fator.slice(0, 3).map((v) => Math.min(1, v * (op.clareia ?? 1)));
          const rgb = fator.slice(0, 3);
          if (img) {
            const [u, v] = U.getElement(i, []), { width: w, height: h } = img.info, k = (Math.min(h - 1, Math.floor((v - Math.floor(v)) * h)) * w + Math.min(w - 1, Math.floor((u - Math.floor(u)) * w))) * 3;
            for (const c of [0, 1, 2]) rgb[c] = NAO_LINEAR(img.data[k + c] / 255) * fator[c];
          }
          if (op.cor) { const luz = 0.55 + 0.9 * (0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2]); return op.cor.map((v) => v * luz); }
          if (origem.startsWith(S) || origem.startsWith(N)) { // madeira laranja viva destoa da cidade: menos cor e mais escura
            const cinza = 0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2];
            return rgb.map((v, c) => (v + (cinza - v) * 0.42) * [0.74, 0.7, 0.42][c]);
          }
          if (op.madeira) { const luz = 0.4 + 0.75 * (0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2]); return [0.36 * luz, 0.19 * luz, 0.09 * luz]; }
          // Lataria: só a tinta viva muda de cor; vidro, pneu e lanterna ficam.
          return op.tinta && rgb[1] > rgb[0] * 1.5 && rgb[1] > rgb[2] * 1.15 ? op.tinta.map((v) => v * (0.5 + rgb[1])) : rgb;
        };
        for (let i = 0; i < idx.length; i += 3) {
          const tri = [idx[i], idx[i + 1], idx[i + 2]], c = tri.map(cores);
          if (op.semParede && c.every(([r]) => r < 0.55)) continue; // só o batente é quase branco
          const vs = tri.map((n) => { const [x, y, z] = P.getElement(n, []); return [m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13], m[2] * x + m[6] * y + m[10] * z + m[14]]; });
          for (const [x, y, z] of vs) { pos.push(x, y, z); topo[0] = Math.min(topo[0], y); topo[1] = Math.max(topo[1], y); }
          cor.push(...c.flat());
        }
      }
    }
    if (op.de.length > 1) { // móvel sobre móvel: centraliza cada um e apoia no de baixo
      const eixo = (k) => { let a = Infinity, b = -Infinity; for (let i = inicio + k; i < pos.length; i += 3) { a = Math.min(a, pos[i]); b = Math.max(b, pos[i]); } return (a + b) / 2; }, cx = eixo(0), cz = eixo(2);
      for (let i = inicio; i < pos.length; i += 3) { pos[i] -= cx; pos[i + 1] += empilha - topo[0]; pos[i + 2] -= cz; }
      empilha += topo[1] - topo[0];
    }
  }
  if (op.eixos) { // já sai pronto: escala e origem no punho
    for (let i = 0; i < pos.length; i += 3) { const v = pos.slice(i, i + 3); op.eixos.forEach((l, k) => { pos[i + k] = l[0] * v[0] + l[1] * v[1] + l[2] * v[2] - op.punho[k]; }); }
  }
  if (op.giro) for (let i = 0; i < pos.length; i += 3) { const x = pos[i]; pos[i] = pos[i + 2]; pos[i + 2] = -x; } // z do kit vira x
  if (op.cabo) { // cabo em z, lâmina ou cabeça em x
    const [eixo] = op.cabo;
    for (let i = 0; i < pos.length; i += 3) { const [x, y, z] = pos.slice(i, i + 3); [pos[i], pos[i + 1], pos[i + 2]] = eixo === "y" ? [-x, z, y] : eixo === "x" ? [y, z, x] : [y, x, -z]; }
  }
  if (op.enterra) for (let i = 1; i < pos.length; i += 3) pos[i] = Math.max(pos[i], op.enterra);
  if (op.vira) for (let i = 0; i < pos.length; i += 3) { pos[i] *= -1; pos[i + 2] *= -1; } // meia-volta
  const mn = [Infinity, Infinity, Infinity], mx = [-Infinity, -Infinity, -Infinity];
  pos.forEach((v, i) => { mn[i % 3] = Math.min(mn[i % 3], v); mx[i % 3] = Math.max(mx[i % 3], v); });
  const t = mx.map((v, k) => v - mn[k]), fixos = [op.l, op.a, op.cabo ? op.cabo[1] : op.f], um = op.no || op.eixos ? 1 : op.t ? op.t / Math.max(...t) : fixos.filter(Boolean).length === 1 ? fixos.reduce((s, v, k) => s ?? (v && v / t[k]), undefined) : null;
  const e = op.estica ?? [0, 1, 2].map((k) => um ?? (fixos[k] ? fixos[k] / t[k] : 1)).map((v, k) => (op.cabo && k < 2 ? v * (op.cabo[2] ?? 1) : v)), encaixe = op.semParede || op.pivo;
  for (let i = 0; i < pos.length; i++) { const k = i % 3; pos[i] = (pos[i] - (encaixe || op.no || op.eixos ? 0 : op.cabo ? (k === 2 ? mn[2] + t[2] * 0.2 : (mn[k] + mx[k]) / 2) : k === 1 ? mn[1] : (mn[k] + mx[k]) / 2)) * e[k] + (k === 1 ? op.sobe ?? 0 : 0); }
  // Normais por face: as peças do kit são de arestas vivas.
  const nor = [];
  for (let i = 0; i < pos.length; i += 9) {
    const [a, b, c] = [0, 3, 6].map((k) => pos.slice(i + k, i + k + 3)), u = b.map((v, k) => v - a[k]), v = c.map((w, k) => w - a[k]);
    const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]], q = Math.hypot(...n) || 1;
    for (let k = 0; k < 3; k++) nor.push(...n.map((w) => w / q));
  }
  if (op.em) for (let i = 0; i < pos.length; i++) pos[i] += op.em[i % 3];
  for (const outra of op.mais ?? []) { const o = await objeto(outra); pos.push(...o.pos); nor.push(...o.nor); cor.push(...o.cor); }
  return { pos, nor, cor, medidas: t.map((v, k) => (v * e[k]).toFixed(2)).join(" × ") };
}
const objetos = () => gravar("objetos", OBJETOS), itens = () => gravar("itens", ITENS);
async function gravar(arquivo, lista) {
  const doc = new Document(), buffer = doc.createBuffer(), cena = doc.createScene(arquivo), mat = doc.createMaterial("peca");
  for (const [nome, op] of Object.entries(lista)) {
    const { pos, nor, cor, medidas } = await objeto(op), ac = (v) => doc.createAccessor().setType("VEC3").setBuffer(buffer).setArray(new Float32Array(v));
    const prim = doc.createPrimitive().setMaterial(mat).setAttribute("POSITION", ac(pos)).setAttribute("NORMAL", ac(nor)).setAttribute("COLOR_0", ac(cor));
    cena.addChild(doc.createNode(nome).setMesh(doc.createMesh(nome).addPrimitive(prim)));
    console.log(`${nome}: ${medidas} m, ${pos.length / 9} triângulos`);
  }
  await doc.transform(weld(), meshopt({ encoder: MeshoptEncoder, level: "medium" }));
  await io.write(para(`modelos/${arquivo}.glb`), doc);
}

/* ---------- sons ---------- */
const executar = promisify(execFile);
/** Nome no jogo → arquivos (variações sorteadas a cada toque). */
const zumbi = (...n) => n.map((i) => `ZombieSFX${String(i).padStart(2, "0")}.wav`), sfx = (...n) => n.map((i) => `sfx100v2_${i}.ogg`), kenney = (n, q = 5) => Array.from({ length: q }, (_, i) => `${n}_00${i}.ogg`);
const SONS = {
  oco_geme: zumbi(5, 6, 7, 10, 11, 12, 13, 14), oco_nota: zumbi(4, 8, 19, 20), oco_dor: zumbi(15, 18), oco_morre: zumbi(9, 16), oco_grita: ["01_zombey.mp3", "03_zombey.mp3"],
  passo_grama: kenney("footstep_grass"), passo_terra: ["gravel.ogg", ...kenney("footstep_grass", 2)], passo_rua: kenney("footstep_concrete"), passo_casa: kenney("footstep_wood"), passo_moita: ["leaves01.ogg", "leaves02.ogg"],
  pouso: kenney("impactSoft_heavy", 3), queda: kenney("impactSoft_heavy"), apoio: kenney("impactWood_light"), pano: ["cloth2.ogg", "cloth4.ogg"], deslize: kenney("footstep_snow"),
  vidro: ["glass_breaking.wav", ...kenney("impactGlass_heavy", 3)], cacos: kenney("impactGlass_light"),
  porta_abre: ["doorOpen_1.ogg", "doorOpen_2.ogg"], porta_fecha: ["doorClose_1.ogg", "doorClose_2.ogg", "doorClose_4.ogg"], janela: ["creak1.ogg", "creak2.ogg"], batida: kenney("impactWood_heavy"), arromba: [...kenney("impactPlank_medium", 3), ...sfx("wood_01")],
  abre_movel: ["cloth-heavy.wav", "cloth.wav"], pega: ["cloth.wav"], garrafa: ["bottle.wav"], come: ["crunch_a.ogg", "crunch_b.ogg"], quebra_arma: ["impactPlank_medium_001.ogg", "impactPlank_medium_002.ogg"],
  mata: ["Forest_Ambience.mp3"], agua: sfx("loop_water_02"), chuva: ["chuva_ylmir_2.ogg"], grilos: ["crickets_1.mp3"], trovao: sfx("thunder_01"), martelo: kenney("impactPlank_medium"), lanterna: sfx("switch_01", "switch_02"),
};
const arma = (n, letras) => [...letras].map((l) => `tiro/${n}_${l}.flac`);
Object.assign(SONS, {
  arco_puxa: arma("arco_puxa", "ab"), arco_solta: arma("arco_solta", "abc"), besta: arma("besta", "abc"), besta_arma: arma("besta_arma", "ab"), flecha_crava: kenney("impactWood_light", 3),
  tiro_pistola: arma("pistola", "ab"), tiro_espingarda: arma("espingarda", "a"), tiro_rifle: arma("rifle", "ab"), recarrega: arma("recarrega", "abc"), cartucho: arma("cartucho", "abc"), bomba: arma("bomba", "a"), vazio: arma("vazio", "a"), gole: arma("gole", "12345"),
});
/** Escolhidos pelo usuário entre cinco opções de cada. */
const op = (n, ...q) => q.map((i) => `escolhidos/${n.replace("#", i)}`);
const ESCOLHIDOS = {
  pulo: op("jumppp#.ogg", 11, 22), soco: op("swosh-#.flac", 29, 33, 36, 37, 43), acerto: op("hit#.flac", 10, 14, 28, 33, 35),
  oco_ataca: op("zombie-#.wav", 5, 6, 7, 13, 24), mordida: op("crunch.#.ogg", 2, 3, 4, 6),
};
Object.assign(SONS, ESCOLHIDOS);
async function sons() {
  mkdirSync(para("sons"), { recursive: true });
  const lista = {};
  await Promise.all(Object.entries(SONS).flatMap(([nome, arquivos]) => {
    lista[nome] = arquivos.length;
    return arquivos.map(async (arq, i) => {
      if (!process.argv.includes("tudo") && existsSync(para(`sons/${nome}_${i}.ogg`))) return; // para refazer todos: npm run arte -- sons tudo
      const entrada = ["-i", de(`sons/${arq}`)], fundo = ["mata", "agua", "chuva", "grilos"].includes(nome), corta = fundo ? "" : `silenceremove=start_periods=1:start_threshold=${nome in ESCOLHIDOS ? -30 : -45}dB,`;
      const { stderr } = await executar("ffmpeg", ["-hide_banner", ...entrada, "-af", "volumedetect", "-f", "null", "-"]);
      const [media, pico] = ["mean", "max"].map((k) => Number(stderr.match(new RegExp(`${k}_volume: (\\S+)`))[1]));
      // Todos os arquivos saem no mesmo nível, com folga de 6 dB no pico. Quanto cada um toca no jogo está em NIVEL (client/src/som.ts).
      const ganho = Math.min(-24 - media, -6 - pico);
      await executar("ffmpeg", ["-hide_banner", "-y", ...entrada, "-af", `volume=${ganho.toFixed(1)}dB,${corta}afade=t=in:d=0.004`, "-map_metadata", "-1", "-ac", "1", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "3", para(`sons/${nome}_${i}.ogg`)]);
    });
  }));
  writeFileSync(para("sons/lista.json"), JSON.stringify(lista));
  console.log(`sons: ${Object.values(lista).reduce((a, b) => a + b)} arquivos`);
}

const VIVO = ["Idle", "Walk", "Run", "Jump", "Jump_Idle", "Jump_Land", "Punch", "HitReact", "Death", "Slash", "Stab"];
const OCO = ["Idle", "Walk", "Run_Arms", "Punch", "Wave", "HitReact", "Death"];
const PARTES = {
  personagens: () => Promise.all([
    ...["Lis", "Matt", "Sam", "Shaun"].map((n) => personagem(`Characters_${n}`, n, VIVO, 0.6, true)),
    personagem("Zombie_Basic", "OcoComum", OCO, 0.4, false),
    personagem("Zombie_Chubby", "OcoEncharcado", OCO, 0.5, false),
  ]),
  visuais: () => Promise.all(Object.entries(VISUAIS).map(([n, v]) => personagem(`Characters_${v.corpo}`, n, VIVO, 0.6, true, v))),
  ocos: () => Promise.all(Object.entries(MORADORES).map(([n, v]) => personagem(`Characters_${v.corpo}`, n, OCO, 0.4, false, v))),
  natureza,
  objetos,
  itens,
  sons,
  texturas: () => Promise.all([
    textura("painted_plaster_wall", "reboco", { saturacao: 0.3, contraste: 1.5 }),
    textura("RoofingTiles003", "telha", { saturacao: 0.4, contraste: 0.9 }),
    textura("WoodSiding009", "tabuado", { saturacao: 0.2, contraste: 1 }),
    textura("Bricks097", "tijolo", { saturacao: 1, contraste: 0.9 }),
    textura("weathered_brown_planks", "madeira", { saturacao: 0.5, contraste: 0.9 }),
    textura("wood_floor_worn", "assoalho", { saturacao: 0.5, contraste: 0.8 }),
    textura("asphalt_02", "asfalto", { saturacao: 0.4, contraste: 0.8 }),
    textura("dirt_floor", "terra", { saturacao: 0.7, contraste: 0.8 }),
    textura("leafy_grass", "grama", { saturacao: 0.6, contraste: 0.6 }),
    sharp(de("texturas/waternormals.jpg")).resize(512, 512).webp({ quality: 88 }).toFile(para("texturas/agua_n.webp")),
  ]),
};
/** npm run arte -- natureza texturas   refaz só essas partes */
const pedidas = process.argv.slice(2);
await Promise.all(Object.entries(PARTES).filter(([n]) => !pedidas.length || pedidas.includes(n)).map(([, f]) => f()));
