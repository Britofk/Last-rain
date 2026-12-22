import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { MeshoptDecoder } from "three/addons/libs/meshopt_decoder.module.js";

const leitor = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder);
export const carregarModelo = (nome: string) => leitor.loadAsync(`${import.meta.env.BASE_URL}modelos/${nome}.glb`);
