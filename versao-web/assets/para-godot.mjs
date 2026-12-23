/** Copia os modelos prontos para o projeto Godot, sem a compressão que ele não lê. Uso: npm run arte:godot */
import { readdirSync, mkdirSync, copyFileSync } from "node:fs";
import { NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS, EXTMeshoptCompression, KHRMeshQuantization } from "@gltf-transform/extensions";
import { dequantize } from "@gltf-transform/functions";
import { MeshoptDecoder } from "meshoptimizer";
import sharp from "sharp";

// Os quatro corpos originais só são usados pela versão web antiga.
const de = new URL("../client/public/modelos/", import.meta.url), para = new URL("../../arte/modelos/", import.meta.url);
mkdirSync(para, { recursive: true });
await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ "meshopt.decoder": MeshoptDecoder });
await Promise.all(readdirSync(de).filter((n) => n.endsWith(".glb") && !/^(Lis|Matt|Sam|Shaun)\./.test(n)).map(async (n) => {
  const d = await io.read(decodeURIComponent(new URL(n, de).pathname).replace(/^\/([A-Z]:)/, "$1"));
  await d.transform(dequantize());
  // Pesos e ossos não passam pelo dequantize de posições; as animações também voltam a números comuns.
  for (const a of d.getRoot().listAccessors()) if (a.getNormalized()) {
    const v = new Float32Array(a.getCount() * a.getElementSize()), e = [];
    for (let i = 0; i < a.getCount(); i++) { a.getElement(i, e); v.set(e, i * a.getElementSize()); }
    a.setNormalized(false).setArray(v);
  }
  for (const t of d.getRoot().listTextures()) if (t.getMimeType() !== "image/png") t.setImage(new Uint8Array(await sharp(t.getImage()).png().toBuffer())).setMimeType("image/png");
  for (const e of d.getRoot().listExtensionsUsed()) if ([EXTMeshoptCompression.EXTENSION_NAME, KHRMeshQuantization.EXTENSION_NAME, "EXT_texture_webp"].includes(e.extensionName)) e.dispose();
  await io.write(decodeURIComponent(new URL(n, para).pathname).replace(/^\/([A-Z]:)/, "$1"), d);
  console.log(n, d.getRoot().listNodes().length, "nós;", d.getRoot().listAnimations().map((a) => a.getName()).join(" ") || d.getRoot().listNodes().map((k) => k.getName()).join(" "), "|", d.getRoot().listExtensionsUsed().map((e) => e.extensionName).join());
}));
for (const t of ["texturas", "sons"]) for (const n of readdirSync(new URL(`../client/public/${t}/`, import.meta.url))) copyFileSync(new URL(`../client/public/${t}/${n}`, import.meta.url), new URL(`../../arte/${t}/${n}`, import.meta.url));
