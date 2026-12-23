extends RefCounted
var t: Object
const R := preload("res://testes/regras.gd")
var w: Mundo

func novo(personagens: Array) -> Array:
	w = Mundo.new()
	w.enxame.mentes.clear()
	w.estado.ocos.clear()
	return personagens.map(func(p: String) -> Estado.Jogador: return w.estado.jogadores[w.entrar(p, p)])

func rodar(segundos: float) -> void:
	for i in roundi(segundos * Regras.TPS):
		w.passo()

func dar(j: Estado.Jogador, id: String, tipo: String, usos := -1) -> void:
	j.itens[id] = Estado.novo_item(tipo, usos)

func tipos(d: Dictionary) -> Array:
	var l := d.values().map(func(i: Estado.Item) -> String: return i.tipo)
	l.sort()
	return l

func movel(cond: Callable) -> Itens.Recipiente:
	for r in Itens.recipientes(w.mapa):
		if cond.call(r) and R.diante(w.mapa, r) != Vector2.INF:
			return r
	return null

func levar(j: Estado.Jogador, r: Itens.Recipiente) -> void:
	var p := R.diante(w.mapa, r)
	j.x = p.x
	j.z = p.y
