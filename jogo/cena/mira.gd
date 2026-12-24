class_name Mira
extends Node3D
## Linha pontilhada do tiro: por onde ele vai, onde perde força e onde para. Usa as contas de Tiro, as mesmas do servidor.

const ESPACO := 0.55
const PRIMEIRO := 0.75
const MAXIMO := 80
const FORTE := Color("#5fd43a")
const MEIO := Color("#ffb400")
const FRACO := Color("#ff2a12")

var _pontos := MultiMeshInstance3D.new()
var _fim := MeshInstance3D.new()
var _tempo := 0.0

func _ready() -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	var bola := SphereMesh.new()
	bola.radius = 0.5
	bola.height = 1.0
	bola.radial_segments = 10
	bola.rings = 5
	m.mesh = bola
	m.instance_count = MAXIMO
	_pontos.multimesh = m
	_pontos.material_override = _tinta(true)
	var anel := TorusMesh.new()
	anel.inner_radius = 0.24
	anel.outer_radius = 0.31
	anel.rings = 24
	anel.ring_segments = 5
	_fim.mesh = anel
	_fim.scale = Vector3(1, 0.25, 1)
	_fim.material_override = _tinta(false)
	for n: GeometryInstance3D in [_pontos, _fim]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.extra_cull_margin = 40
		add_child(n)
	hide()

static func _tinta(por_ponto: bool) -> StandardMaterial3D:
	var t := StandardMaterial3D.new()
	t.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t.vertex_color_use_as_albedo = por_ponto
	t.vertex_color_is_srgb = true
	t.no_depth_test = true # grama e móveis baixos não escondem a linha
	t.render_priority = 5
	return t

static func cor(sobra: float, resto: float) -> Color:
	var u := (sobra - resto) / maxf(0.01, 1 - resto)
	return MEIO.lerp(FORTE, u * 2 - 1) if u > 0.5 else FRACO.lerp(MEIO, u * 2)

## Redesenha. "corpos": posições dos Ocos à vista, no mapa. Devolve { metros, dano }: até onde vai e o dano no fim, de 0 a 1.
func mostrar(mapa: Mapa, tipo: String, forca: float, x: float, z: float, direcao: float, andando: bool, corpos: Array, dt: float) -> Dictionary:
	_tempo += dt
	var a := Tiro.arma(tipo)
	var abre: float = Tiro.desvio(a, forca, andando) + a.get("espalha", 0.0) if a.has("bala") or tipo == "besta" else 0.0
	var linhas := [[direcao, 1.0]]
	if abre > 0.02: # sem firmeza, o tiro pode sair em qualquer lugar deste leque
		linhas.append_array([[direcao - abre, 0.45], [direcao + abre, 0.45]])
	var n := 0
	var volta := {}
	for l: Array in linhas:
		var caminho := Tiro.Trajeto.new(mapa, a, forca, x, z, l[0])
		caminho.avancar(Tiro.alcance(a, forca))
		var fim := caminho.d
		var pegou := false
		for c: Vector2 in corpos:
			var d := caminho.acerta(c.x, c.y)
			if d >= fim:
				continue
			var h := caminho.altura_em(d) - mapa.altura(c.x, c.y)
			if h > -0.3 and h < Tiro.CORPO.em_pe:
				fim = d
				pegou = true
		var d := PRIMEIRO + fmod(_tempo * 0.9, 1.0) * ESPACO # os pontos correm devagar no sentido do tiro
		while d < fim and n < MAXIMO:
			var s := Tiro.sobra(a, forca, d)
			var k := cor(s, a.resto)
			k.a = l[1] * clampf((d - PRIMEIRO) * 2 + 0.3, 0, 1) * (0.55 + 0.4 * s)
			_pontos.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(0.05, 0.12, s) * (1.0 if l[1] == 1 else 0.7)), caminho.no_mundo(d)))
			_pontos.multimesh.set_instance_color(n, k)
			n += 1
			d += ESPACO
		if l[1] == 1.0:
			var s := Tiro.sobra(a, forca, fim)
			_fim.position = caminho.no_mundo(fim) + Vector3.UP * ((0.06 if not pegou else 0.12) - Tiro.altura(a, forca, fim))
			_fim.scale = Vector3(1, 0.25, 1) * (1.5 if pegou else 1.0)
			_fim.material_override.albedo_color = Color(cor(s, a.resto), 0.95 if pegou else 0.75)
			volta = { metros = fim, dano = s, pegou = pegou }
	_pontos.multimesh.visible_instance_count = n
	show()
	return volta
