class_name Movimento
## Andar, pular e passar por cima. "corpo" é qualquer objeto com x, z e direcao (e y, no pulo).

## Quanto o corpo pode estar sobre uma quina e ainda assim contorná-la sozinho.
const FOLGA_QUINA := 0.4
const GRAVIDADE := 13.0
const IMPULSO := 4.4

## Passar por cima de cerca ou janela, apoiando as mãos. A animação foi gerada com estes mesmos números.
## Os Ocos são mais lentos e caem do outro lado.
const TRANSPOR := { altura = 0.8, distancia = 1.2, duracao = 1.05, duracao_oco = 1.7, caido = 1.6 }

class Comando:
	var dx := 0.0
	var dz := 0.0
	var correr := false
	var agachar := false
	func anda() -> bool:
		return dx != 0.0 or dz != 0.0
	func igual(o: Comando) -> bool:
		return dx == o.dx and dz == o.dz and correr == o.correr and agachar == o.agachar

class Salto:
	var vy := IMPULSO
	var dx := 0.0
	var dz := 0.0
	var vel := 0.0

## Uma travessia em andamento. (fx, fz) é quanto o corpo estava fora do ponto de partida: some nos primeiros passos.
class Travessia:
	var x0: float
	var z0: float
	var x1: float
	var z1: float
	var fx: float
	var fz: float
	var t := 0.0
	var duracao: float
	var bloco: int

static func comando(dx := 0.0, dz := 0.0, correr := false, agachar := false) -> Comando:
	var c := Comando.new()
	c.dx = dx; c.dz = dz; c.correr = correr; c.agachar = agachar
	return c

## Limpa o que chega pela rede: nada de números inválidos nem direção maior que 1.
static func validar(o: Variant) -> Comando:
	var c := Comando.new()
	if not o is Dictionary:
		return c
	c.agachar = o.get("agachar") is bool and o.agachar
	var dx: Variant = o.get("dx")
	var dz: Variant = o.get("dz")
	if not (dx is float or dx is int) or not (dz is float or dz is int):
		return c
	var n := Vector2(dx, dz).length()
	if not is_finite(n) or n < 0.01:
		return c
	var k := 1.0 / n if n > 1.0 else 1.0
	c.dx = dx * k
	c.dz = dz * k
	c.correr = o.get("correr") is bool and o.correr and not c.agachar
	return c

## Leva o corpo até este ponto, se couber, trocando de andar no alto da escada.
static func levar(m: Mapa, c: Object, x: float, z: float) -> bool:
	z += m.troca_de_andar(c.x, c.z, x, z)
	if not m.cabe(x, z):
		return false
	c.x = x
	c.z = z
	return true

## Barrado por uma quina: anda de lado, no mesmo ritmo, até o caminho abrir.
static func _contornar(m: Mapa, c: Object, no_x: bool, alvo: float, passo: float) -> void:
	var d := 0.05
	while d <= FOLGA_QUINA + 1e-6:
		for s: float in [1.0, -1.0]:
			var lado := s * minf(d, passo)
			if no_x:
				if m.cabe(alvo, c.z + s * d) and levar(m, c, c.x, c.z + lado):
					return
			elif m.cabe(c.x + s * d, alvo) and levar(m, c, c.x + lado, c.z):
				return
		d += 0.05

## Avança um passo de "passo" metros. Cada eixo é testado separado, para deslizar rente à parede.
static func mover(m: Mapa, c: Object, dx: float, dz: float, passo: float) -> bool:
	if dx == 0.0 and dz == 0.0:
		return false
	var x0: float = c.x
	var z0: float = c.z
	var x := x0 + dx * passo
	if levar(m, c, x, c.z):
		pass
	elif absf(dz) < 0.1:
		_contornar(m, c, true, x, passo)
	var z := z0 + dz * passo + (m.andar(c.z) - m.andar(z0)) * m.fundo_andar
	if levar(m, c, c.x, z):
		pass
	elif absf(dx) < 0.1:
		_contornar(m, c, false, z, passo)
	c.direcao = atan2(dx, dz)
	return c.x != x0 or c.z != z0

static func saltar(cmd: Comando, andar: float, correr: float) -> Salto:
	var s := Salto.new()
	s.dx = cmd.dx
	s.dz = cmd.dz
	s.vel = (correr if cmd.correr else andar) if cmd.anda() else 0.0
	return s

## Avança o pulo. Devolve true quando os pés voltam ao chão. No ar não se atravessa nada, e na escada se pousa.
static func passo_salto(m: Mapa, c: Object, s: Salto, dt: float) -> bool:
	s.vy -= GRAVIDADE * dt
	c.y = maxf(0.0, c.y + s.vy * dt)
	mover(m, c, s.dx, s.dz, s.vel * dt)
	if m.na_escada(c.x, c.z):
		c.y = 0.0
	return c.y == 0.0

## Quanto do caminho já foi feito (0 a 1) quando passou esta fração do tempo.
static func avanco_transpor(k: float) -> float:
	if k <= 0.48:
		return 0.8 * maxf(k, 0.0) / 0.48
	if k <= 0.64:
		return 0.8 + 0.18 * (k - 0.48) / 0.16
	return 0.98 + 0.02 * minf(1.0, (k - 0.64) / 0.36)

## Procura uma cerca ou janela aberta logo à frente. Só passa em linha reta, e se houver lugar do outro lado.
static func achar_travessia(m: Mapa, x: float, z: float, dx: float, dz: float, duracao: float = TRANSPOR.duracao) -> Travessia:
	var n := Vector2(dx, dz).length()
	if n == 0.0:
		return null
	var em_x := absf(dx) > absf(dz)
	# Na diagonal, tenta os dois eixos, começando pelo mais forte.
	for eixo_x: bool in ([em_x, not em_x] if minf(absf(dx), absf(dz)) / n > 0.35 else [em_x]):
		var s := signf(dx if eixo_x else dz)
		for d: float in [0.3, 0.6, 0.95]:
			var bx := floori(x + (s * d if eixo_x else 0.0))
			var bz := floori(z + (0.0 if eixo_x else s * d))
			if bx < 0 or bz < 0 or bx >= m.largura or bz >= m.fundo:
				break
			if not m.bloco_solido(bx, bz):
				continue
			var i := bz * m.largura + bx
			var centro := (bx if eixo_x else bz) + 0.5
			var falta := (centro - (x if eixo_x else z)) * s
			if m.pulavel[i] != 1 or falta < 0.0:
				break
			var meia: float = TRANSPOR.distancia / 2.0 if m.fina[i] else 0.9
			# Alinha com o meio do vão nas janelas.
			var lado := (bz if eixo_x else bx) + 0.5 if m.opaco[i] == 2 else (z if eixo_x else x)
			var ini := centro - s * meia
			var fim := centro + s * meia
			var v := Travessia.new()
			v.x0 = ini if eixo_x else lado
			v.z0 = lado if eixo_x else ini
			v.x1 = fim if eixo_x else lado
			v.z1 = lado if eixo_x else fim
			if falta > meia + 0.7 or not m.cabe(v.x1, v.z1) or m.na_escada(x, z) or m.na_escada(v.x1, v.z1):
				break
			v.duracao = duracao
			v.bloco = i
			v.fx = x - v.x0
			v.fz = z - v.z0
			return v
	return null

## Avança a travessia; o corpo olha para a frente. Devolve true no fim.
static func passo_travessia(c: Object, v: Travessia, dt: float) -> bool:
	v.t += dt
	var k := avanco_transpor(minf(1.0, v.t / v.duracao))
	var sobra := maxf(0.0, 1.0 - v.t / v.duracao / 0.2)
	c.x = v.x0 + (v.x1 - v.x0) * k + v.fx * sobra
	c.z = v.z0 + (v.z1 - v.z0) * k + v.fz * sobra
	c.direcao = atan2(v.x1 - v.x0, v.z1 - v.z0)
	return v.t >= v.duracao
