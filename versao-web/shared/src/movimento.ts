import { cabe, type Grade } from "./mapa.ts";

export interface Comando { dx: number; dz: number; correr: boolean; agachar: boolean }
export interface Corpo { x: number; z: number; direcao: number }
export const PARADO: Comando = { dx: 0, dz: 0, correr: false, agachar: false };

/** Limpa o que chega do navegador: nada de números inválidos nem direção maior que 1. */
export function validarComando(c: unknown): Comando {
  const o = (c ?? {}) as Partial<Comando>;
  const dx = Number(o.dx), dz = Number(o.dz);
  const agachar = o.agachar === true, parado = agachar ? { ...PARADO, agachar } : PARADO;
  if (!Number.isFinite(dx) || !Number.isFinite(dz)) return parado;
  const n = Math.hypot(dx, dz);
  if (!Number.isFinite(n) || n < 0.01) return parado;
  const k = n > 1 ? 1 / n : 1;
  return { dx: dx * k, dz: dz * k, correr: o.correr === true && !agachar, agachar };
}

/** Quanto o corpo pode estar sobre uma quina e ainda assim contorná-la sozinho. */
const FOLGA_QUINA = 0.4;

/** Barrado por uma quina: anda de lado, no mesmo ritmo, até o caminho abrir. */
function contornarQuina(m: Grade, c: Corpo, eixo: "x" | "z", alvo: number, passo: number) {
  const livre = (lado: number, frente: number) => (eixo === "x" ? cabe(m, frente, c.z + lado) : cabe(m, c.x + lado, frente));
  for (let d = 0.05; d <= FOLGA_QUINA + 1e-6; d += 0.05) for (const s of [1, -1]) {
    const lado = s * Math.min(d, passo);
    if (!livre(s * d, alvo) || !livre(lado, c[eixo])) continue;
    c[eixo === "x" ? "z" : "x"] += lado;
    return;
  }
}

/** Avança um passo. Cada eixo é testado separado, para deslizar rente à parede. */
export function mover(
  m: Grade, corpo: Corpo, c: Pick<Comando, "dx" | "dz" | "correr">,
  vel: { andar: number; correr: number }, dt: number,
): boolean {
  if (c.dx === 0 && c.dz === 0) return false;
  const passo = (c.correr ? vel.correr : vel.andar) * dt;
  const x0 = corpo.x, z0 = corpo.z;
  const x = x0 + c.dx * passo;
  if (cabe(m, x, corpo.z)) corpo.x = x;
  else if (Math.abs(c.dz) < 0.1) contornarQuina(m, corpo, "x", x, passo);
  const z = z0 + c.dz * passo;
  if (cabe(m, corpo.x, z)) corpo.z = z;
  else if (Math.abs(c.dx) < 0.1) contornarQuina(m, corpo, "z", z, passo);
  corpo.direcao = Math.atan2(c.dx, c.dz);
  return corpo.x !== x0 || corpo.z !== z0;
}

/* ---------- pulo no lugar ---------- */
const GRAVIDADE = 13, IMPULSO = 4.4;
export interface CorpoComAltura extends Corpo { y: number }
export interface Salto { vy: number; dx: number; dz: number; vel: number }

export const iniciarSalto = (cmd: Comando, vel: { andar: number; correr: number }): Salto =>
  ({ vy: IMPULSO, dx: cmd.dx, dz: cmd.dz, vel: cmd.dx || cmd.dz ? (cmd.correr ? vel.correr : vel.andar) : 0 });

/** Avança o pulo. Devolve true quando os pés voltam ao chão. No ar não se atravessa nada. */
export function passoSalto(m: Grade, c: CorpoComAltura, s: Salto, dt: number): boolean {
  s.vy -= GRAVIDADE * dt;
  c.y = Math.max(0, c.y + s.vy * dt);
  const direcao = c.direcao;
  mover(m, c, { dx: s.dx, dz: s.dz, correr: false }, { andar: s.vel, correr: s.vel }, dt);
  if (!s.vel) c.direcao = direcao;
  return c.y === 0;
}
