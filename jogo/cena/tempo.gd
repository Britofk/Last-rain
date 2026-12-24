class_name Tempo
extends Node3D
## Luz do dia, da noite e da chuva. Só mostra o que o servidor manda.

## Um relâmpago caiu; "daqui_a" segundos chega o trovão.
signal relampejou(daqui_a: float)

const GOTAS := 2600
const NOITE := Vector3(0.115, 0.165, 0.29)
const NUBLADO := Vector3(0.7, 0.77, 0.82)

var _palco: Palco
var _gotas := GPUParticles3D.new()
var _clarao := 0.0
var _raio_em := 20.0
## Força das lâmpadas: segue a noite aos poucos.
var _lampadas := 0.0

func _init(palco: Palco) -> void:
	_palco = palco

func _ready() -> void:
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, 0.6, 22)
	p.direction = Vector3(0.07, -1, 0.03)
	p.spread = 1
	p.initial_velocity_min = 13
	p.initial_velocity_max = 16
	p.gravity = Vector3.ZERO
	var risco := BoxMesh.new()
	risco.size = Vector3(0.014, 0.5, 0.014)
	var m := ShaderMaterial.new()
	m.shader = load("res://jogo/cena/chuva.gdshader")
	risco.material = m
	_gotas.amount = GOTAS
	_gotas.lifetime = 0.62
	_gotas.process_material = p
	_gotas.draw_pass_1 = risco
	_gotas.local_coords = false
	_gotas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gotas.visibility_aabb = AABB(Vector3(-26, -14, -26), Vector3(52, 18, 52))
	_gotas.emitting = false
	add_child(_gotas)

## "chuva" de 0 a 1.
func atualizar(dt: float, minutos: float, chuva: float) -> void:
	var dia := Regras.claridade(minutos)
	var morno := dia * (1 - dia) * 4 # nascer e pôr do sol
	if chuva > 0.6:
		_raio_em -= dt
		if _raio_em <= 0:
			_raio_em = randf_range(25, 70)
			_clarao = 1.0
			relampejou.emit(randf_range(0.8, 2.8))
	_clarao = maxf(0, _clarao - dt * 2.5)
	var ceu := NOITE.lerp(Vector3.ONE, dia) * Vector3.ONE.lerp(NUBLADO, chuva) + Vector3(0.12, 0.02, -0.05) * morno * (1 - chuva)
	ceu += Vector3(0.3, 0.34, 0.42) * _clarao * _clarao * (1 - 0.6 * dia)
	RenderingServer.global_shader_parameter_set("ceu_agora", ceu)
	RenderingServer.global_shader_parameter_set("molhado", chuva)
	var cor := Color("#8ea9de").lerp(Color("#dfe0d2"), dia).lerp(Color("#ffae72"), morno * 0.75)
	_palco.iluminar(lerpf(0.085, 0.605, dia) * lerpf(1, 0.35, chuva), cor)
	_gotas.emitting = chuva > 0.02
	_gotas.amount_ratio = clampf(chuva, 0.05, 1)
	_gotas.position = Vector3(_palco.centro.x, 9.3, _palco.centro.z)
	_lampadas = move_toward(_lampadas, 1.0 if dia < 0.45 else 0.0, dt * 0.8)
	var rede := _lampadas if Regras.tem_energia(minutos) else 0.0
	for l: OmniLight3D in get_tree().get_nodes_in_group("lampada"):
		l.light_energy = l.get_meta("forca") * rede
		l.visible = rede > 0.01
	var t := Time.get_ticks_msec() / 1000.0
	for l: OmniLight3D in get_tree().get_nodes_in_group("fogo"):
		var f := t + l.global_position.x * 1.7
		l.light_energy = l.get_meta("forca") * lerpf(1, 0.45, dia) * (1 + 0.1 * sin(f * 9) + 0.07 * sin(f * 23.3))

## Volta ao dia claro, para o menu.
func limpar() -> void:
	atualizar(9, 12 * 60, 0)

static func lampada(onde: Vector3, alcance: float, forca: float, cor: Color, grupo := "lampada", sombra := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = onde
	l.omni_range = alcance
	l.omni_attenuation = 1.1
	l.light_color = cor
	l.light_energy = 0
	l.light_specular = 0
	l.shadow_enabled = sombra
	l.shadow_bias = 0.08
	l.set_meta("forca", forca)
	l.add_to_group(grupo)
	return l

## Fogo de fogueira: chama e luz.
static func fogo(onde: Vector3) -> Node3D:
	var no := Node3D.new()
	no.position = onde
	no.add_child(lampada(Vector3(0, 0.9, 0), 7.5, 2.6, Color("#ff9a4a"), "fogo"))
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.13
	p.direction = Vector3.UP
	p.spread = 9
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.95
	p.gravity = Vector3(0, 0.5, 0)
	p.angle_max = 180
	var encolhe := Curve.new()
	encolhe.add_point(Vector2(0, 0.7))
	encolhe.add_point(Vector2(0.25, 1))
	encolhe.add_point(Vector2(1, 0.05))
	var ct := CurveTexture.new()
	ct.curve = encolhe
	p.scale_curve = ct
	var g := Gradient.new()
	g.offsets = [0.0, 0.45, 1.0]
	g.colors = [Color("#ffb648"), Color("#f57a22"), Color("#b0300f")]
	var gt := GradientTexture1D.new()
	gt.gradient = g
	p.color_ramp = gt
	var bola := SphereMesh.new()
	bola.radius = 0.12
	bola.height = 0.3
	bola.radial_segments = 6
	bola.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	bola.material = m
	var chama := GPUParticles3D.new()
	chama.amount = 16
	chama.lifetime = 0.75
	chama.process_material = p
	chama.draw_pass_1 = bola
	chama.position.y = 0.16
	chama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	no.add_child(chama)
	return no
