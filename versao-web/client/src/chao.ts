import {
  BufferGeometry, Color, DataTexture, LinearFilter, Mesh, MeshLambertMaterial, PlaneGeometry, RGBAFormat, ShaderMaterial, Vector2, Vector3,
} from "three";
import type { Mapa } from "@uc/shared";
import { mundo, textura } from "./materiais.ts";

const FUNDO_AGUA = -0.6, NIVEL_AGUA = -0.17;
const suave = (a: number, b: number, v: number) => { const t = Math.max(0, Math.min(1, (v - a) / (b - a))); return t * t * (3 - 2 * t); };

/** Chão contínuo: grama, terra, asfalto e piso se misturam pela mesma máscara, tirada do mapa. */
export class Chao {
  readonly material: MeshLambertMaterial;
  private mascara: DataTexture;
  private agua: Float32Array;
  /** Calçada (r), ladrilho (g) e varanda (b). */
  private pisos: DataTexture;

  constructor(private mapa: Mapa) {
    const { largura: L, fundo: F, camadas, pecas } = mapa, d = new Uint8Array(L * F * 4), d2 = new Uint8Array(L * F * 4);
    this.agua = new Float32Array(L * F);
    // Embaixo das paredes de fora o piso para no meio da parede, para não aparecer no jardim.
    const casas = mapa.zonas.filter((z) => z.tipo === "interior"), varandas = mapa.zonas.filter((z) => z.tipo === "varanda");
    camadas.chao.forEach((id, i) => {
      const x = i % L, z = Math.floor(i / L);
      if (mapa.fina[i] && casas.some((c) => x >= c.x && z >= c.z && x < c.x + c.largura && z < c.z + c.fundo && (x === c.x || z === c.z || x === c.x + c.largura - 1 || z === c.z + c.fundo - 1))) return;
      if (varandas.some((c) => x >= c.x && z >= c.z && x < c.x + c.largura && z < c.z + c.fundo)) { d2[i * 4 + 2] = 255; return; }
      const c = ["terra", "asfalto", "piso", "agua"].indexOf(pecas[id]?.tipo ?? "");
      const c2 = ["calcada", "ladrilho"].indexOf(pecas[id]?.tipo ?? "");
      if (c >= 0) d[i * 4 + c] = 255;
      if (c2 >= 0) d2[i * 4 + c2] = 255;
      if (c === 3) this.agua[i] = 1;
    });
    this.mascara = new DataTexture(d, L, F, RGBAFormat);
    this.mascara.minFilter = this.mascara.magFilter = LinearFilter;
    this.mascara.needsUpdate = true;
    this.pisos = new DataTexture(d2, L, F, RGBAFormat);
    this.pisos.minFilter = this.pisos.magFilter = LinearFilter;
    this.pisos.needsUpdate = true;

    this.material = new MeshLambertMaterial();
    const u = { ...mundo, tMascara: { value: this.mascara }, tPisos: { value: this.pisos }, tCimento: { value: textura("reboco") }, uTamanho: { value: new Vector2(L, F) }, tGrama: { value: textura("grama") }, tTerra: { value: textura("terra") }, tAsfalto: { value: textura("asfalto") }, tPiso: { value: textura("assoalho") },
      cGrama: { value: new Color("#66743f") }, cSeca: { value: new Color("#8a8450") }, cTerra: { value: new Color("#8f7453") }, cAsfalto: { value: new Color("#5a5d60") }, cPiso: { value: new Color("#a9794f") }, cLama: { value: new Color("#4d4232") } };
    this.material.onBeforeCompile = (s) => {
      Object.assign(s.uniforms, u);
      s.vertexShader = s.vertexShader.replace("#include <common>", "#include <common>\nvarying vec3 vMundo;").replace("#include <project_vertex>", "#include <project_vertex>\nvMundo = (modelMatrix * vec4(transformed, 1.0)).xyz;");
      s.fragmentShader = s.fragmentShader
        .replace("#include <common>", `#include <common>
          varying vec3 vMundo;
          uniform sampler2D tMascara, tPisos, tCimento, tGrama, tTerra, tAsfalto, tPiso; uniform vec2 uTamanho;
          uniform vec3 cGrama, cSeca, cTerra, cAsfalto, cPiso, cLama;
          const float MEDIA = 0.578; // 200/255 em luz linear`)
        .replace("#include <map_fragment>", `
          vec2 p = vMundo.xz;
          vec4 w = texture2D(tMascara, p / uTamanho);
          float n = (texture2D(tTerra, p * 0.13).g + texture2D(tTerra, p.yx * 0.31).g) / MEDIA - 2.0;
          float grande = texture2D(tGrama, p * 0.021).g / MEDIA + texture2D(tGrama, p.yx * 0.047 + 0.3).g / MEDIA - 2.0;
          vec3 cor = mix(cGrama, cSeca, clamp(0.35 + grande * 1.6, 0.0, 0.85)) * texture2D(tGrama, p * 0.42).rgb / MEDIA;
          vec3 terra = cTerra * texture2D(tTerra, p * 0.36).rgb / MEDIA;
          cor = mix(cor, terra, smoothstep(0.34, 0.62, w.r + n * 0.35));
          vec3 lama = cLama * texture2D(tTerra, p * 0.5).rgb / MEDIA;
          cor = mix(cor, lama, smoothstep(0.02, 0.3, w.a + n * 0.12));
          float beira = w.g + n * 0.16;
          cor = mix(cor, terra * 0.8, smoothstep(0.18, 0.4, beira) * 0.8);
          cor = mix(cor, cAsfalto * texture2D(tAsfalto, p * 0.3).rgb / MEDIA * (0.94 + grande * 0.4), smoothstep(0.4, 0.5, beira));
          vec4 w2 = texture2D(tPisos, p / uTamanho);
          // Calçada em placas de 2 m, com junta e um tom por placa.
          vec2 placa = p / 2.0, junta = abs(fract(placa) - 0.5);
          float tom = fract(sin(dot(floor(placa), vec2(12.99, 78.23))) * 43758.5);
          vec3 cimento = vec3(0.42, 0.41, 0.375) * (0.9 + tom * 0.16) * texture2D(tCimento, p * 0.5).rgb / MEDIA * (0.95 + n * 0.12);
          cimento *= 1.0 - 0.4 * smoothstep(0.484, 0.495, max(junta.x, junta.y));
          cor = mix(cor, cimento, smoothstep(0.46, 0.54, w2.r));
          cor = mix(cor, cPiso * texture2D(tPiso, p.yx * 0.45).rgb / MEDIA, max(step(0.02, w.b), step(0.5, w2.b)));
          vec2 az = p * 2.0, rejunte = abs(fract(az) - 0.5);
          vec3 azulejo = mix(vec3(0.66, 0.68, 0.65), vec3(0.26, 0.34, 0.35), mod(floor(az.x) + floor(az.y), 2.0)) * (0.97 + n * 0.05);
          azulejo *= 1.0 - 0.3 * smoothstep(0.47, 0.49, max(rejunte.x, rejunte.y));
          cor = mix(cor, azulejo, step(0.02, w2.g));
          diffuseColor.rgb = cor;`);
    };
  }

  /** Pedaço quadrado do chão, com o leito do açude rebaixado. */
  pedaco(x: number, z: number, lado: number): Mesh {
    const g = new PlaneGeometry(lado, lado, lado * 2, lado * 2).rotateX(-Math.PI / 2).translate(x + lado / 2, 0, z + lado / 2), p = g.attributes.position;
    for (let i = 0; i < p.count; i++) {
      const px = p.getX(i), pz = p.getZ(i), a = this.agueiro(px, pz);
      // Margem irregular: mexe só onde a água encontra a terra.
      const torto = a > 0 && a < 1 ? 0.16 * Math.sin(px * 2.1 + Math.sin(pz * 1.3) * 2) * Math.cos(pz * 1.7) : 0;
      p.setY(i, FUNDO_AGUA * suave(0.05, 0.95, a + torto));
    }
    g.computeVertexNormals();
    const m = new Mesh(g as BufferGeometry, this.material);
    m.receiveShadow = true;
    return m;
  }

  /** Quanto há de água em volta de um ponto, de 0 a 1 (igual à leitura da máscara no desenho). */
  private agueiro(x: number, z: number): number {
    const { largura: L, fundo: F } = this.mapa, fx = x - 0.5, fz = z - 0.5, i = Math.floor(fx), j = Math.floor(fz), u = fx - i, v = fz - j;
    const a = (a: number, b: number) => this.agua[Math.max(0, Math.min(F - 1, b)) * L + Math.max(0, Math.min(L - 1, a))];
    return (a(i, j) * (1 - u) + a(i + 1, j) * u) * (1 - v) + (a(i, j + 1) * (1 - u) + a(i + 1, j + 1) * u) * v;
  }

  /** Superfície da água: ondas que correm em dois sentidos, reflexo do sol e espuma na margem. */
  superficie(paraSol: Vector3, paraCamera: Vector3): Mesh | null {
    const { largura: L } = this.mapa, xs: number[] = [], zs: number[] = [];
    this.agua.forEach((a, i) => { if (a) { xs.push(i % L); zs.push(Math.floor(i / L)); } });
    if (!xs.length) return null;
    const x0 = Math.min(...xs) - 1, x1 = Math.max(...xs) + 2, z0 = Math.min(...zs) - 1, z1 = Math.max(...zs) + 2;
    const g = new PlaneGeometry(x1 - x0, z1 - z0).rotateX(-Math.PI / 2).translate((x0 + x1) / 2, NIVEL_AGUA, (z0 + z1) / 2);
    const m = new Mesh(g, new ShaderMaterial({
      transparent: true, depthWrite: false,
      uniforms: { uTempo: mundo.uTempo, tMascara: { value: this.mascara }, uTamanho: { value: new Vector2(L, this.mapa.fundo) }, tOndas: { value: textura("agua_n") },
        uMeio: { value: paraSol.clone().add(paraCamera).normalize() }, cRasa: { value: new Color("#5f8a7c") }, cFunda: { value: new Color("#1f474d") }, cCeu: { value: new Color("#a9c0c2") } },
      vertexShader: "varying vec3 vMundo; void main() { vMundo = (modelMatrix * vec4(position, 1.0)).xyz; gl_Position = projectionMatrix * viewMatrix * vec4(vMundo, 1.0); }",
      fragmentShader: `
        varying vec3 vMundo; uniform float uTempo; uniform sampler2D tMascara, tOndas; uniform vec2 uTamanho; uniform vec3 uMeio, cRasa, cFunda, cCeu;
        void main() {
          vec2 p = vMundo.xz;
          float a = texture2D(tMascara, p / uTamanho).a;
          if (a < 0.03) discard;
          vec3 o1 = texture2D(tOndas, p * 0.16 + uTempo * vec2(0.018, 0.011)).xyz, o2 = texture2D(tOndas, p.yx * 0.31 - uTempo * vec2(0.014, 0.021)).xyz;
          vec2 o = (o1.xy + o2.xy) - 1.0;
          vec3 n = normalize(vec3(o.x * 0.9, 1.0, o.y * 0.9));
          float fundura = smoothstep(0.3, 1.0, a + o.x * 0.08);
          vec3 cor = mix(cRasa, cFunda, fundura);
          cor = mix(cor, cCeu, clamp(0.16 + (o.x + o.y) * 0.55, 0.0, 0.6));
          cor += vec3(1.0, 0.95, 0.82) * pow(max(dot(n, uMeio), 0.0), 220.0) * 0.9;
          float margem = 1.0 - smoothstep(0.0, 0.3, abs(a - 0.46 - 0.07 * sin(uTempo * 0.9 + p.x * 0.8 + p.y * 0.6)));
          float espuma = smoothstep(0.5, 1.0, margem * (0.15 + o1.x * 0.9 + o2.y * 0.55));
          cor = mix(cor, vec3(0.80, 0.84, 0.80), espuma * 0.5);
          gl_FragColor = vec4(cor, max(mix(0.5, 0.93, fundura), espuma * 0.6));
          #include <tonemapping_fragment>
          #include <colorspace_fragment>
        }`,
    }));
    m.renderOrder = 1;
    return m;
  }
}
