class_name Trilha
extends RefCounted
## Últimas posições recebidas de um corpo. O desenho anda dois passos atrás do servidor, para sempre haver de onde e para onde ir.

const ATRASO := 2 * Regras.PASSO

class Pose:
	var t := 0.0
	var pos := Vector3.ZERO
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

func receber(tick: int, x: float, y: float, z: float, direcao: float) -> void:
	var p := Pose.new()
	p.t = tick * Regras.PASSO
	p.pos = Vector3(x, y, z)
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
			r.pos = p.pos.lerp(q.pos, (t - p.t) / (q.t - p.t))
			r.direcao = q.direcao
			return r
	return _poses[0]
