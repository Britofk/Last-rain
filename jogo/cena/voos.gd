class_name Voos
extends Node3D
## Flechas, virotes e balas no ar, clarão do cano e poeira. Só desenha o que o servidor disse.

## O cano fica à frente do corpo.
const CANO := 0.75
var cenario: Cenario
var _voos := {}
var _bala: StandardMaterial3D
## (nome do som, onde, volume, alcance)
var soar: Callable

func _init() -> void:
	_bala = StandardMaterial3D.new()
	_bala.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bala.albedo_color = Color("#ffe9a8")

## "t": o instante que está na tela, em segundos do servidor.
func atualizar(tiros: Dictionary, t: float) -> void:
	for id: int in tiros:
		var d: Estado.Disparo = tiros[id]
		var a := Tiro.arma(d.arma)
		var foi := t - d.em * Regras.PASSO
		if foi < 0:
			continue
		if not _voos.has(id):
			_voos[id] = { no = _novo(a), fim = false, fica = true, caminho = Tiro.Trajeto.new(cenario.terreno, a, d.forca, d.x, d.z, d.direcao) }
		var v: Dictionary = _voos[id]
		var c: Tiro.Trajeto = v.caminho
		if v.fim:
			v.no.visible = v.fica and _a_vista(c)
			continue
		var longe: float = Tiro.alcance(a, d.forca)
		var ate := d.ate if d.ate >= 0 else longe
		var onde := CANO + foi * Tiro.velocidade(a, d.forca)
		var chegou := d.ate >= 0 and onde >= ate
		onde = minf(onde, ate)
		c.avancar(onde, true)
		var p := c.no_mundo(onde)
		var adiante := c.no_mundo(onde + 0.1) - p
		if a.has("bala") or onde < longe - 0.2:
			v.no.basis = Basis.looking_at(-adiante, Vector3.UP)
		v.no.position = p - v.no.basis.z * (0.3 if not a.has("bala") else 0.5)
		v.no.visible = _a_vista(c)
		if chegou:
			v.fim = true
			v.fica = not a.has("bala") and d.bateu == "firme"
			v.no.visible = v.fica and _a_vista(c)
			if d.bateu in ["firme", "chao"] and not a.has("bala"):
				soar.call("flecha_crava", c.ponto(onde), 0.8 if d.bateu == "firme" else 0.35, 18)
			if a.has("bala") and d.bateu == "firme" and _a_vista(c):
				_poeira(p)
	for id: int in _voos.keys():
		if not tiros.has(id):
			_voos[id].no.queue_free()
			_voos.erase(id)

func _a_vista(c: Tiro.Trajeto) -> bool:
	var p := c.ponto(c.d)
	return cenario.a_vista(p.x, p.y)

func _novo(a: Dictionary) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if a.has("bala"):
		var b := BoxMesh.new()
		b.size = Vector3(0.03, 0.03, 1.1)
		m.mesh = b
		m.material_override = _bala
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		m.mesh = Itens3D.malha(a.municao)
		m.material_override = Boneco.material(null)
		m.scale = Vector3.ONE * Boneco.ESCALA
	add_child(m)
	return m

## Clarão do tiro, por um instante. "de": onde pisa quem atirou, na cena.
func clarao(de: Vector3, direcao: float) -> void:
	var p := de + Vector3(sin(direcao) * 1.15, 0.95, cos(direcao) * 1.15)
	var luz := Tempo.lampada(p, 7.0, 0.0, Color("#ffd58a"), "de_mao")
	luz.light_energy = 3.0
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.13
	s.height = 0.2
	s.radial_segments = 8
	s.rings = 4
	m.mesh = s
	m.material_override = _bala
	m.position = p
	add_child(luz)
	add_child(m)
	var tw := create_tween().set_parallel()
	tw.tween_property(luz, "light_energy", 0.0, 0.12)
	tw.tween_property(m, "scale", Vector3.ONE * 0.05, 0.08)
	tw.chain().tween_callback(func() -> void:
		luz.queue_free()
		m.queue_free())

func _poeira(p: Vector3) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.24
	s.radial_segments = 8
	s.rings = 4
	m.mesh = s
	var t := StandardMaterial3D.new()
	t.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t.albedo_color = Color(0.62, 0.58, 0.5, 0.6)
	m.material_override = t
	m.position = p
	add_child(m)
	var tw := create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * 2.2, 0.3)
	tw.tween_property(t, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(m.queue_free)
