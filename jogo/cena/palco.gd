class_name Palco
extends Node3D
## Câmera isométrica, sol e nitidez da imagem.

## Metros visíveis na vertical em cada nível de zoom.
const NIVEIS := [9.0, 14.0, 21.0]
## Até onde dá para arrastar a câmera, em metros.
const PASSEIO := 30.0
const DISTANCIA := 45.0
## 30° de inclinação, na diagonal do mapa.
const PARA_CAMERA := Vector3(0.6123724, 0.5, 0.6123724)
static var PARA_SOL := Vector3(-0.35, 1, 0.55).normalized()

var camera := Camera3D.new()
## Chão no centro da tela.
var centro := Vector3.ZERO
var _sol := DirectionalLight3D.new()
## Altura do chão do jogador: a câmera sobe a escada junto, com suavidade.
var _piso := 0.0
var _piso_alvo := 0.0
var _nivel := 1
var _altura: float = NIVEIS[1]
## Quanto a câmera foi arrastada para longe do jogador, em metros.
var _desvio := Vector2.ZERO
var _voltando := false
## Deslocamento para o lado em que se mira.
var _espia := Vector2.ZERO
var _espia_alvo := Vector2.ZERO
var _tempo := 0.0
var _media := 1.0 / 60
var _folga := 0.0

func _ready() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 1
	camera.far = 110
	camera.environment = ambiente()
	add_child(camera)
	camera.make_current()
	_sol.light_color = Color("#dfe0d2")
	_sol.light_energy = 0.605
	_sol.shadow_enabled = true
	_sol.shadow_bias = 0.04
	_sol.shadow_normal_bias = 1.2
	_sol.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sol.directional_shadow_max_distance = 95
	_sol.directional_shadow_fade_start = 1
	add_child(_sol)
	_sol.look_at_from_position(PARA_SOL, Vector3.ZERO)
	RenderingServer.global_shader_parameter_set("para_camera", PARA_CAMERA)

## Cor e contraste da imagem, usados também nas fotos dos personagens e itens.
static func ambiente(fundo := Environment.BG_COLOR) -> Environment:
	var e := Environment.new()
	e.background_mode = fundo
	e.background_color = Color("#1b2625")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 0.972
	e.tonemap_white = 16
	return e

func iluminar(forca: float, cor: Color) -> void:
	_sol.light_energy = forca
	_sol.light_color = cor
	camera.environment.background_color = Color("#1b2625") * clampf(forca * 2.5, 0.25, 1)

func zoom(passo: int) -> void:
	_nivel = clampi(_nivel + passo, 0, NIVEIS.size() - 1)

## Centraliza a câmera em "p", que está no chão. "jogador" liga o recorte das paredes em volta dele.
func mirar(p: Vector3, jogador: bool, andando := false) -> void:
	if andando:
		_voltando = true
	_piso_alvo = p.y
	centro = Vector3(p.x + _desvio.x + _espia.x, 0.8 + _piso, p.z + _desvio.y + _espia.y)
	RenderingServer.global_shader_parameter_set("alvo", Vector3(p.x, p.y + 0.9 if jogador else -99.0, p.z))

## Mostra mais do lado para onde se aponta. Vector2.ZERO volta ao centro.
func espiar(para: Vector2) -> void:
	_espia_alvo = para.limit_length(5)

## Arrasta o mapa: o chão acompanha o ponteiro.
func arrastar(p: Vector2) -> void:
	_voltando = false
	var m := _altura / get_viewport().get_visible_rect().size.y
	var d := p.x * m * sqrt(0.5)
	var v := p.y * m / PARA_CAMERA.y * sqrt(0.5)
	_desvio = (_desvio + Vector2(-d - v, d - v)).limit_length(PASSEIO)

func soltar() -> void:
	_desvio = Vector2.ZERO

func atualizar(dt: float) -> void:
	if _voltando:
		_desvio *= exp(-5 * dt)
		if _desvio.length_squared() < 0.0004:
			_desvio = Vector2.ZERO
			_voltando = false
	_espia += (_espia_alvo - _espia) * (1 - exp(-4 * dt))
	_piso += (_piso_alvo - _piso) * (1 - exp(-8 * dt))
	_tempo += dt
	RenderingServer.global_shader_parameter_set("tempo", _tempo)
	_aliviar(dt)
	_altura += (NIVEIS[_nivel] - _altura) * (1 - exp(-9 * dt))
	camera.size = _altura
	camera.look_at_from_position(centro + PARA_CAMERA * DISTANCIA, centro)

## Abaixo de 40 quadros por segundo por um tempo, desenha com menos pixels.
func _aliviar(dt: float) -> void:
	if dt <= 0 or dt > 0.09: # engasgo isolado
		return
	_media += (dt - _media) * 0.03
	_folga = _folga + dt if _media > 1.0 / 40 else 0.0
	var tela := get_viewport()
	if _folga < 2 or tela.scaling_3d_scale <= 0.6:
		return
	tela.scaling_3d_scale = maxf(0.6, tela.scaling_3d_scale * 0.8)
	_folga = 0
	_media = 1.0 / 60

## Ponto do mundo, na altura do peito, embaixo de um ponto da tela. "y": outra altura.
func no_mundo(p: Vector2, y := centro.y) -> Vector2:
	var o := camera.project_ray_origin(p)
	o -= PARA_CAMERA * ((o.y - y) / PARA_CAMERA.y)
	return Vector2(o.x, o.z)
