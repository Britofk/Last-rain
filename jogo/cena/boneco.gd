class_name Boneco
extends Node3D
## Corpo animado de um jogador ou Oco.

const A := Regras.Acao
## Todos os corpos do kit usam a mesma escala: braços, mãos e tronco ficam no mesmo padrão.
const ESCALA := 1.08
## Lugar da mochila nas costas, no espaço do corpo.
const NAS_COSTAS := Transform3D(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(0, 0.5, -0.42))
const REPETEM := ["Idle", "Walk", "Run", "Run_Arms", "Agachado", "AndarAgachado", "OcoParado", "OcoAndar"]
## Encaixe das armas do kit no osso da mão direita.
static var NA_MAO := Transform3D(Basis(Quaternion(0.43332, -0.55689, -0.43981, 0.55559).normalized()) * Basis(Vector3.BACK, PI), Vector3(-0.0116, 0.1046, -0.0458))
static var _materiais := {}

class Aparencia:
	var modelo: String
	var escala := 1.0
	var tinta := Color.WHITE
	## Animação de base por ação do servidor e a velocidade em que ela toca.
	var base := {}

static func de_jogador(id: String) -> Aparencia:
	var p := Regras.personagem(id)
	var a := Aparencia.new()
	a.modelo = p.modelo
	a.base = { A.PARADO: ["Idle", 1.0], A.ANDAR: ["Walk", p.andar / 1.5], A.CORRER: ["Run", p.correr / 3.9], A.PULAR: ["Jump", 0.55], A.AGACHADO: ["Agachado", 1.0], A.ANDAR_AGACHADO: ["AndarAgachado", 0.85] }
	return a

static func de_oco(tipo: int, origem: String, acaso: float) -> Aparencia:
	var v: float = Regras.OCOS[tipo].velocidade
	var a := Aparencia.new()
	a.modelo = Regras.OCOS[tipo].modelo
	if origem:
		a.modelo = Regras.personagem(origem).get("modelo", "Lis")
		a.tinta = Color("#8fb087")
		a.base = { A.PARADO: ["Idle", 0.7], A.ANDAR: ["Walk", 0.6 * v], A.CORRER: ["Walk", 1.25 * v] }
		return a
	a.base = { A.PARADO: ["OcoParado", 0.8], A.ANDAR: ["OcoAndar", 0.75 * v], A.CORRER: ["OcoAndar", 1.5 * v] }
	if tipo == Regras.Oco.GRITADOR:
		a.escala = 0.98
		a.tinta = Color("#ff9d8c")
		a.base[A.CORRER] = ["Run_Arms", 0.75]
	else:
		a.escala = 0.98 + acaso * 0.12
		a.tinta = Color("#a9c4c9") if tipo == Regras.Oco.ENCHARCADO else Color("#d9dcc0") if acaso < 0.5 else Color("#b9c6a4")
	return a

var _ap: Aparencia
var _anim: AnimationPlayer
var _ossos: Skeleton3D
var _corpo: Node3D
var _malhas: Array[GeometryInstance3D] = []
var _acao := A.PARADO
## Segundos que faltam da animação única; 0 quando só o movimento de base está tocando.
var _resta := 0.0
## Segundos em que a animação única não pode ser cortada por outra menor.
var _presa := 0.0
var _caido := false
var _brilho := 0.0
var _vista := 1.0
## Lugar do corpo -> { tipo, no }.
var _presos := {}

static func material(mapa: Texture2D) -> ShaderMaterial:
	if not _materiais.has(mapa):
		var m := ShaderMaterial.new()
		m.shader = load("res://jogo/cena/boneco.gdshader")
		if mapa:
			var img := mapa.get_image()
			if not img.has_mipmaps():
				img.generate_mipmaps()
			m.set_shader_parameter("mapa", ImageTexture.create_from_image(img))
		else:
			m.set_shader_parameter("cor_nos_vertices", true)
		_materiais[mapa] = m
	return _materiais[mapa]

func _init(ap: Aparencia) -> void:
	_ap = ap
	_corpo = load("res://arte/modelos/%s.glb" % ap.modelo).instantiate()
	_corpo.scale = Vector3.ONE * ESCALA * ap.escala
	add_child(_corpo)
	_ossos = _corpo.find_children("*", "Skeleton3D", true, false)[0]
	_anim = _corpo.find_children("*", "AnimationPlayer", true, false)[0]
	for m: MeshInstance3D in _corpo.find_children("*", "MeshInstance3D", true, false):
		m.material_override = material((m.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
		_malhas.append(m)
	var t := ap.tinta.srgb_to_linear()
	_ajustar("tinta", Vector3(t.r, t.g, t.b))
	for nome in _anim.get_animation_list():
		_anim.get_animation(nome).loop_mode = Animation.LOOP_LINEAR if nome in REPETEM else Animation.LOOP_NONE
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim.play(ap.base[A.PARADO][0], 0, ap.base[A.PARADO][1])
	_anim.seek(randf() * 2, true)

func _ajustar(nome: String, valor: Variant) -> void:
	for m in _malhas:
		m.set_instance_shader_parameter(nome, valor)

## Movimento contínuo: parado, andar, correr, agachar ou pular.
func acao(n: int) -> void:
	if n == _acao or not _ap.base.has(n):
		return
	var pousou := _acao == A.PULAR
	_acao = n
	if _caido:
		return
	if _resta <= 0:
		_anim.play(_ap.base[n][0], 0.06 if n == A.PULAR else 0.18, _ap.base[n][1])
	if pousou and n in [A.PARADO, A.AGACHADO]:
		tocar("Jump_Land", 1.2)

## Toca uma animação uma vez por cima do movimento e volta.
func tocar(nome: String, ritmo := 1.0, presa := false) -> void:
	if _caido or not _anim.has_animation(nome) or (_presa > 0 and not presa and nome != "Death"):
		return
	var dura := _anim.get_animation(nome).length / ritmo
	_presa = dura - 0.15 if presa else 0.0
	_resta = dura - 0.12
	_anim.play(nome, 0.07, ritmo)
	_anim.seek(0)

func cair() -> void:
	if not _caido:
		tocar("Death", 0.9)
		_caido = true

func ferir() -> void:
	_brilho = 1.0
	tocar("HitReact", 1.5)

func ocupado() -> bool:
	return _resta > 0

## Encerra a animação única e volta ao movimento.
func soltar() -> void:
	if _resta > 0 and _presa <= 0:
		_resta = 0.001

## Item na mão direita, ou nada.
func segurar(tipo: String) -> void:
	_prender("mao", tipo, "Middle1.R", NA_MAO)

func mochila(tem: bool) -> void:
	var osso := _ossos.find_bone("Torso")
	# O modelo do Tonho já traz uma mochila.
	_prender("costas", "mochila" if tem and _ap.modelo != "Shaun" else "", "Torso", _ossos.get_bone_global_rest(osso).affine_inverse() * NAS_COSTAS)

func _prender(lugar: String, tipo: String, osso: String, onde: Transform3D) -> void:
	var p: Dictionary = _presos.get(lugar, {})
	if p.get("tipo", "") == tipo:
		return
	if p:
		_malhas.erase(p.no.get_child(0))
		p.no.queue_free()
		_presos.erase(lugar)
	if not tipo:
		return
	var no := BoneAttachment3D.new()
	no.bone_name = osso
	_ossos.add_child(no)
	var m := MeshInstance3D.new()
	m.mesh = Itens3D.malha(tipo)
	m.material_override = material(null)
	m.transform = onde
	no.add_child(m)
	m.set_instance_shader_parameter("vista", _vista)
	_malhas.append(m)
	_presos[lugar] = { tipo = tipo, no = no }

## Some e aparece aos poucos, quando sai ou entra na vista do jogador.
func opacidade(v: float) -> void:
	if v != _vista:
		_vista = v
		_ajustar("vista", v)

## Vira aos poucos, pelo lado mais curto.
func virar(direcao: float, dt: float) -> void:
	rotation.y += angle_difference(rotation.y, direcao) * (1 - exp(-14 * dt))

func animar(dt: float) -> void:
	if _presa > 0:
		_presa -= dt
	if _resta > 0 and not _caido:
		_resta -= dt
		if _resta <= 0:
			_resta = 0
			_anim.play(_ap.base[_acao][0], 0.14, _ap.base[_acao][1])
	if _brilho > 0:
		_brilho = maxf(0, _brilho - dt * 5)
		_ajustar("brilho", Vector3(0.28, 0.05, 0.03) * _brilho)
	_anim.advance(dt)
