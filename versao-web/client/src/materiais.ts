import { DoubleSide, FrontSide, MeshLambertMaterial, RepeatWrapping, SRGBColorSpace, ShaderChunk, TextureLoader, Vector3, Vector4, type Side, type Texture } from "three";

/** Valores que mudam a cada quadro e valem para todos os materiais do cenário. */
export const mundo = {
  uTempo: { value: 0 },
  /** Centro do corpo do jogador. */
  uAlvo: { value: new Vector3(0, -99, 0) },
  /** Direção do jogador para a câmera. */
  uDirecao: { value: new Vector3() },
  /** Casa em que o jogador está: x e z mínimos, x e z máximos. */
  uInterior: { value: new Vector4() },
  uDentro: { value: 0 },
};

const leitor = new TextureLoader();
const lidas = new Map<string, Texture>();
/** Textura repetida, compartilhada. Nomes terminados em _n são relevo, não cor. */
export function textura(nome: string): Texture {
  let t = lidas.get(nome);
  if (!t) {
    t = leitor.load(`${import.meta.env.BASE_URL}texturas/${nome}.webp`);
    t.wrapS = t.wrapT = RepeatWrapping;
    t.anisotropy = 4;
    if (!nome.endsWith("_n")) t.colorSpace = SRGBColorSpace;
    lidas.set(nome, t);
  }
  return t;
}

interface Opcoes {
  mapa?: Texture | null; relevo?: Texture; lado?: Side; corteAlfa?: number;
  /** Repetições por metro, com a textura presa ao mundo (sem emenda entre blocos). */
  porMetro?: number; girada?: boolean;
  /** Fica transparente quando tapa o jogador. */
  alta?: boolean;
  /** Parte de uma casa: com o jogador dentro, as paredes entre ele e a câmera baixam. A geometria traz "aParede". */
  casa?: boolean;
  /** Menor que 1: vidro. */
  opacidade?: number;
  /** Superfície fina: a luz não muda quando se vê o verso. */
  fina?: boolean;
  /** Quanto o topo balança, em metros por metro² de altura. */
  vento?: number; tremor?: number; amassa?: boolean;
  /** Moita: os galhos se afastam de quem entra. */
  abre?: boolean;
}

/**
 * Material do cenário.
 * - Peças altas entre a câmera e o jogador viram uma trama; dentro de casa, as duas paredes da frente baixam.
 * - Com vento, a peça balança mais no alto do que na base.
 */
export function material(o: Opcoes): MeshLambertMaterial {
  const m = new MeshLambertMaterial({ vertexColors: true, map: o.mapa ?? null, normalMap: o.relevo ?? null, side: o.lado ?? (o.alta ? DoubleSide : FrontSide), alphaTest: o.corteAlfa ?? 0, transparent: (o.opacidade ?? 1) < 1, opacity: o.opacidade ?? 1, depthWrite: (o.opacidade ?? 1) === 1 });
  m.customProgramCacheKey = () => JSON.stringify({ ...o, mapa: !!o.mapa, relevo: !!o.relevo });
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, mundo);
    s.vertexShader = s.vertexShader
      .replace("#include <common>", `#include <common>\nvarying vec3 vMundo;\nuniform float uTempo; uniform vec3 uAlvo;${o.casa ? "attribute vec3 aParede; varying float vCorte; uniform vec4 uInterior; uniform float uDentro;" : ""}`)
      .replace("#include <begin_vertex>", `#include <begin_vertex>
        ${o.vento ? `{
          vec3 base = instanceMatrix[3].xyz;
          float h = max(0.0, transformed.y), fase = base.x * 0.35 + base.z * 0.27;
          float rajada = 0.6 + 0.4 * sin(uTempo * 0.37 + fase * 0.4);
          transformed.x += (sin(uTempo * 1.25 + fase) + 0.45 * sin(uTempo * 2.7 + fase * 1.7)) * ${o.vento.toFixed(4)} * h * h * rajada;
          transformed.z += sin(uTempo * 1.05 + fase * 1.3) * ${(o.vento * 0.6).toFixed(4)} * h * h * rajada;
          ${o.tremor ? `transformed += sin(uTempo * vec3(3.1, 3.7, 2.9) + position.zxy * 4.0 + fase) * ${o.tremor.toFixed(4)};` : ""}
          ${o.amassa ? `{
            vec3 fora = (instanceMatrix * vec4(transformed, 1.0)).xyz - uAlvo;
            float perto = 1.0 - smoothstep(0.25, 0.8, length(fora.xz));
            transformed.y *= 1.0 - 0.75 * perto;
          }` : ""}
          ${o.abre ? `{
            vec3 fora = (instanceMatrix * vec4(transformed, 1.0)).xyz - uAlvo;
            float perto = 1.0 - smoothstep(0.2, 1.1, length(fora.xz));
            transformed.xz += normalize(transformed.xz + 0.001) * perto * 0.16;
            transformed.y *= 1.0 - 0.22 * perto;
          }` : ""}
        }` : ""}`)
      .replace("#include <project_vertex>", `#include <project_vertex>
        vec4 pMundo = vec4(transformed, 1.0);
        vec3 nMundo = objectNormal;
        #ifdef USE_INSTANCING
          pMundo = instanceMatrix * pMundo;
          nMundo = mat3(instanceMatrix) * nMundo;
        #endif
        vMundo = (modelMatrix * pMundo).xyz;
        ${o.casa ? `vCorte = uDentro > 0.5 && all(greaterThan(aParede.xy, uInterior.xy)) && all(lessThan(aParede.xy, uInterior.zw))
          && (aParede.z < 0.5 ? aParede.y > uAlvo.z : aParede.x > uAlvo.x) ? 1.0 : 0.0;` : ""}
        ${o.porMetro ? `{
          vec3 n = abs(nMundo);
          vec2 uvM = n.y > 0.6 ? vMundo.xz : n.x > n.z ? vMundo.zy : vMundo.xy;
          uvM = ${o.girada ? "uvM.yx" : "uvM"} * ${o.porMetro.toFixed(3)};
          #ifdef USE_MAP
            vMapUv = uvM;
          #endif
          #ifdef USE_NORMALMAP
            vNormalMapUv = uvM;
          #endif
        }` : ""}`);
    if (o.fina)
      s.fragmentShader = s.fragmentShader.replace("#include <normal_fragment_begin>", ShaderChunk.normal_fragment_begin.replace("gl_FrontFacing ? 1.0 : - 1.0", "1.0"));
    if (o.alta) s.fragmentShader = s.fragmentShader
      .replace("#include <common>", `#include <common>
        varying vec3 vMundo;
        uniform vec3 uAlvo; uniform vec3 uDirecao;${o.casa ? " varying float vCorte;" : ""}`)
      .replace("#include <clipping_planes_fragment>", `#include <clipping_planes_fragment>
        bool cortada = ${o.casa ? "vCorte > 0.5" : "false"};
        if (cortada && vMundo.y > 0.4005) discard;
        if (!cortada) {
          vec3 d = vMundo - uAlvo;
          float frente = dot(d.xz, vec2(${Math.SQRT1_2}));
          float raio = length(d - uDirecao * dot(d, uDirecao));
          if (frente > 0.25 && raio < 2.3) {
            float trama = fract(52.9829189 * fract(dot(floor(gl_FragCoord.xy), vec2(0.06711056, 0.00583715))));
            if (${o.vento ? "" : "!gl_FrontFacing || "}trama > mix(0.14, 1.0, smoothstep(1.5, 2.3, raio))) discard;
          }
        }`)
      .replace("#include <opaque_fragment>", `if (cortada && !gl_FrontFacing) outgoingLight = vec3(0.10, 0.085, 0.07);
        #include <opaque_fragment>`);
  };
  return m;
}
