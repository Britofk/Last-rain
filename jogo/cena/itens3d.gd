class_name Itens3D
extends Node3D
## Itens soltos no chão, para todos os jogadores.

const ESCALA := 1.15
static var _modelos: Dictionary[String, ArrayMesh] = {}
var cenario: Cenario
var _malhas := {}
## Os do andar de cima somem com ele: id -> ponto do mapa.
var _de_cima := {}

static func malha(tipo: String) -> ArrayMesh:
	return modelos()[tipo]

static func modelos() -> Dictionary[String, ArrayMesh]:
	if _modelos.is_empty():
		_modelos = Geo.ler_modelos("itens")
		_modelos.merge(_da_casa())
	return _modelos

## Peças pequenas que faltavam nos kits.
static func _da_casa() -> Dictionary[String, ArrayMesh]:
	var aco := Color("#9aa2a6")
	var pregos := Geo.new().caixa(0, 0, 0, 0.26, 0.13, 0.18, Color("#a9543c")).caixa(0, 0.035, 0, 0.264, 0.055, 0.184, Color("#e6d9b8"))
	for i in 7:
		var p := Basis(Vector3.UP, i * 2.1) * Basis(Vector3.RIGHT, 1.1 + i * 0.13)
		pregos.bloco(0.014, 0.13, 0.014, sin(i * 2.4) * 0.07, 0.15 + i % 3 * 0.012, cos(i * 1.9) * 0.05, aco, p)
		pregos.bloco(0.034, 0.01, 0.034, sin(i * 2.4) * 0.07 + (p * Vector3(0, 0.066, 0)).x, 0.15 + i % 3 * 0.012 + (p * Vector3(0, 0.066, 0)).y, cos(i * 1.9) * 0.05 + (p * Vector3(0, 0.066, 0)).z, aco, p)
	var lanterna := Geo.new()
	var pilha := Geo.new()
	for i in 2: # dois quadrados cruzados parecem um tubo
		var giro := Basis(Vector3.BACK, i * PI / 4)
		lanterna.bloco(0.085, 0.085, 0.27, 0, 0.075, -0.04, Color("#2f4a52"), giro).bloco(0.135, 0.135, 0.09, 0, 0.075, 0.13, Color("#e0a83a"), giro).bloco(0.1, 0.1, 0.012, 0, 0.075, 0.178, Color("#fff4cf"), giro)
		for x: float in [-0.06, 0.06]:
			pilha.bloco(0.075, 0.15, 0.075, x, 0.075, 0, Color("#2b2f33"), Basis(Vector3.UP, i * PI / 4)).bloco(0.076, 0.045, 0.076, x, 0.13, 0, Color("#cf8a34"), Basis(Vector3.UP, i * PI / 4)).bloco(0.03, 0.02, 0.03, x, 0.16, 0, aco)
	lanterna.bloco(0.03, 0.02, 0.06, 0, 0.13, 0.0, Color("#c9402f"))
	# A corda é o único pedaço do arco e da besta feito aqui, porque ela se move. O virote é a flecha da biblioteca, mais curta e grossa.
	var corda := Geo.new().caixa(0, 0, 0, 0.012, 1, 0.012, Color("#d9cfb4"))
	return { corda = corda.malha(), virote = _escalar(_modelos.flecha, Vector3(1.15, 1.15, 0.55)), pregos = pregos.malha(), lanterna = lanterna.malha(), pilha = pilha.malha() }

static func _escalar(m: ArrayMesh, k: Vector3) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] *= k
	a[Mesh.ARRAY_VERTEX] = v
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return r

func atualizar(chao: Dictionary) -> void:
	for id: String in chao:
		if _malhas.has(id):
			continue
		var i: Estado.Item = chao[id]
		var m := MeshInstance3D.new()
		m.mesh = malha(i.tipo)
		m.material_override = Boneco.material(null)
		var b := m.mesh.get_aabb()
		var giro := int(id.substr(1)) * 2.4
		m.scale = Vector3.ONE * ESCALA
		m.rotation.y = giro
		var onde := cenario.mapa.no_mundo(i.x, i.z)
		if cenario.mapa.na_escada(i.x, i.z): # em cima do degrau, não da inclinação
			onde.y = minf(floorf(onde.y / Boneco.DEGRAU.y) + 1, 8) * Boneco.DEGRAU.y
		elif onde.y:
			_de_cima[id] = Vector2(i.x, i.z)
		# Armas têm o cabo na origem: centraliza para ficar onde caiu.
		var meio := b.get_center().z * ESCALA
		m.position = onde + Vector3(-sin(giro) * meio, 0.02 - b.position.y * ESCALA, -cos(giro) * meio)
		if i.tipo in ["flecha", "virote"]: # fincada no chão
			m.basis = Basis(Vector3.UP, giro) * Basis(Vector3.RIGHT, 0.55) * Basis.from_scale(Vector3.ONE * ESCALA)
			m.position = onde - m.basis.z * (b.end.z - 0.07) # a ponta entra um pouco
		add_child(m)
		_malhas[id] = m
	for id: String in _malhas.keys():
		if not chao.has(id):
			_malhas[id].queue_free()
			_malhas.erase(id)
			_de_cima.erase(id)

func mostrar() -> void:
	for id: String in _de_cima:
		_malhas[id].visible = cenario.a_vista(_de_cima[id].x, _de_cima[id].y)
