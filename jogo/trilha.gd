class_name Trilha
extends RefCounted
## Últimas posições recebidas de um corpo. O desenho anda dois passos atrás do servidor, para sempre haver de onde e para onde ir.

const ATRASO := 2 * Regras.PASSO

class Pose:
	var t := 0.0
	## Na cena, já com a altura da escada e do pulo.
	var pos := Vector3.ZERO
	## No mapa, com o andar de cima mais ao sul: é o que serve para as contas.
	var chao := Vector2.ZERO
	var direcao := 0.0

## Converte o relógio do servidor para o deste computador, absorvendo atrasos da rede.
class Relogio:
	var _diferenca := INF
	func receber(tick: int) -> void:
		var d := Rede.agora() - tick * Regras.PASSO
		_diferenca = d if _diferenca == INF or absf(d - _diferenca) > 1 else _diferenca + (d - _diferenca) * 0.05
	func servidor() -> float:
		return 0.0 if _diferenca == INF else Rede.agora() - _diferenca

var _poses: Array[Pose] = []

func receber(tick: int, pos: Vector3, chao: Vector2, direcao: float) -> void:
	var p := Pose.new()
	p.t = tick * Regras.PASSO
	p.pos = pos
	p.chao = chao
	p.direcao = direcao
	if _poses and p.t <= _poses[-1].t:
		return
	_poses.append(p)
	if _poses.size() > 12:
		_poses.pop_front()

func em(t: float) -> Pose:
	for i in range(_poses.size() - 1, 0, -1):
		var p := _poses[i - 1]
		var q := _poses[i]
		if t >= q.t:
			return q
		if t >= p.t:
			var r := Pose.new()
			r.t = t
			var u := (t - p.t) / (q.t - p.t)
			r.pos = p.pos.lerp(q.pos, u)
			var no := p if u < 0.5 else q # em que andar está, se trocou no meio do caminho
			r.chao = Vector2(r.pos.x, r.pos.z + no.chao.y - no.pos.z)
			r.direcao = q.direcao
			return r
	return _poses[0]
