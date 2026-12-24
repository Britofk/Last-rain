class_name Boneco
extends Node3D
## Corpo animado de um jogador ou Oco.

const A := Regras.Acao
## Todos os corpos do kit usam a mesma escala: braços, mãos e tronco ficam no mesmo padrão.
const ESCALA := 1.08
## Lugar da mochila nas costas, no espaço do corpo.
const NAS_COSTAS := Transform3D(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(0, 0.5, -0.42))
## Animações que precisam dos dois braços: enquanto tocam, a mira e a comida soltam as mãos.
const DUAS_MAOS := ["Empurrao", "Transpor", "Rolar", "Recuar", "DesviarEsq", "DesviarDir", "Mexer", "Slash", "Stab", "Soco", "SocoOutro", "Death"]
const REPETEM := ["Idle", "Walk", "Run", "Run_Arms", "Agachado", "AndarAgachado", "OcoParado", "OcoAndar", "SubirEscada", "DescerEscada"]
## Degrau da peça "escada": fundura e altura. Um ciclo de SubirEscada e DescerEscada vence dois.
const DEGRAU := Vector2(0.5, Regras.ALTURA_ANDAR / 8)
## Metros, no começo e no fim da escada, em que o passo dela se mistura com o andar comum.
const EMENDA := 0.4
## Encaixe das armas do kit no osso da mão direita.
static var NA_MAO := Transform3D(Basis(Quaternion(0.43332, -0.55689, -0.43981, 0.55559).normalized()) * Basis(Vector3.BACK, PI), Vector3(-0.0116, 0.1046, -0.0458))
## Quem um Oco comum foi em vida. Só muda a aparência: a força é a mesma.
const MORADORES := ["OcoComum", "OcoFeirante", "OcoPedreiro", "OcoEstudante", "OcoAposentado"]
const TINTAS := [Color("#e6e6d6"), Color("#d9dcc0"), Color("#c3cdb4"), Color("#d8c9b8"), Color("#bcc8cc")]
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
		a.modelo = Regras.personagem(origem).get("modelo", "Caio")
		a.tinta = Color("#8fb087")
		a.base = { A.PARADO: ["Idle", 0.7], A.ANDAR: ["Walk", 0.6 * v], A.CORRER: ["Walk", 1.25 * v] }
		return a
	a.base = { A.PARADO: ["OcoParado", 0.8], A.ANDAR: ["OcoAndar", 0.75 * v], A.CORRER: ["OcoAndar", 1.5 * v] }
	if tipo == Regras.Oco.GRITADOR:
		a.escala = 0.98
		a.tinta = Color("#ff9d8c")
		a.base[A.CORRER] = ["Run_Arms", 0.75]
	else:
		if tipo == Regras.Oco.COMUM:
			a.modelo = MORADORES[int(acaso * 997) % MORADORES.size()]
		a.escala = 0.98 + acaso * 0.12
		a.tinta = Color("#a9c4c9") if tipo == Regras.Oco.ENCHARCADO else TINTAS[int(acaso * 7919) % TINTAS.size()]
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
var _estendido := false
var _brilho := 0.0
var _vista := 1.0
## Lugar do corpo -> { tipo, no }.
var _presos := {}
## Braços guiados: armas de atirar, comida e bebida.
var bracos: Bracos
var _solta_maos := false
## -1 anda de costas.
var _sentido := 1.0
## Para onde sobe a escada em que está, ou zero fora dela; metros já andados nela e o comprimento.
var _rampa := Vector2.ZERO
var _feito := 0.0
var _lance := 0.0
## 1 subindo, -1 descendo.
var _vai := 0.0
## 1 com os dois pés no mesmo degrau, 0 andando.
var _apoio := 0.0
## 1 no passo comum das pontas da escada.
var _costura := 0.0
## 1 estendido sobre os degraus.
var _deitado := 0.0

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
	bracos = Bracos.new(_ossos)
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
	_estendido = n in [A.CAIDO, A.DERRUBADO]
	if n == _acao or not _ap.base.has(n):
		return
	var pousou := _acao == A.PULAR
	_acao = n
	if _caido:
		return
	if _resta <= 0:
		_mover(0.06 if n == A.PULAR else 0.18)
	if pousou and n in [A.PARADO, A.AGACHADO]:
		tocar("Jump_Land", 1.2)

func _mover(mistura: float) -> void:
	var b: Array = _ap.base[_acao]
	_anim.play(b[0], mistura, b[1] * _sentido)

func _anda() -> bool:
	return _acao in [A.ANDAR, A.CORRER, A.ANDAR_AGACHADO]

## Diz em que ponto da escada o corpo está. "sobe": para que lado ela sobe, visto de cima, ou zero fora dela.
func na_escada(sobe: Vector2, feito := 0.0, lance := 0.0) -> void:
	_vai = signf(feito - _feito) if sobe and sobe == _rampa and feito != _feito else _vai if sobe else 0.0
	_rampa = sobe
	_feito = feito
	_lance = lance

## O passo da escada acompanha a altura já vencida, e não o relógio: o pé cai sempre em cima de um degrau.
func _pisar_degraus(dt: float) -> void:
	var livre := _resta <= 0 and not _caido
	var andando := livre and _rampa and _anda()
	var falta := _lance - _feito if _vai > 0 else _feito
	if andando and falta > EMENDA:
		var sobe := Vector2(sin(rotation.y), cos(rotation.y)).dot(_rampa) >= 0
		var nome := "SubirEscada" if sobe else "DescerEscada"
		if _anim.current_animation != nome:
			_anim.play(nome, 0.3)
		var ciclo := 2 * DEGRAU.x
		_anim.seek(fposmod((_feito if sobe else _lance - _feito) / ciclo - dt, 1.0) * _anim.current_animation_length)
	elif livre and _anim.current_animation in ["SubirEscada", "DescerEscada"]:
		_mover(0.3)
	# Parado, vai para o meio do degrau mais próximo; caído, deita na inclinação da escada.
	_apoio = move_toward(_apoio, float(_rampa != Vector2.ZERO and not _anda() and not _deita()), dt * 6)
	_deitado = move_toward(_deitado, float(_rampa != Vector2.ZERO and _deita()), dt * 4)
	_costura = move_toward(_costura, float(andando and falta <= EMENDA), dt * 6)
	if _apoio <= 0 and _deitado <= 0 and _costura <= 0:
		_corpo.position = Vector3.ZERO
		_corpo.basis = Basis.from_scale(_corpo.scale)
		return
	var degrau := clampf(floorf(_feito / DEGRAU.x), 0, _lance / DEGRAU.x - 1)
	var ao := Vector3(_rampa.x, 0, _rampa.y).rotated(Vector3.UP, -rotation.y)
	var k := smoothstep(0, 1, _apoio)
	var falta_subir := (degrau + 1) * DEGRAU.y - _feito * DEGRAU.y / DEGRAU.x
	# No passo comum das pontas, um pé está neste degrau e o outro no de baixo: o corpo fica no meio.
	k = maxf(k, 0.5 * _costura * smoothstep(0, 0.25, _feito))
	_corpo.position = ao * ((degrau + 0.5) * DEGRAU.x - _feito) * smoothstep(0, 1, _apoio) + Vector3.UP * (falta_subir * k + 0.2 * _deitado)
	var tomba := Basis(ao.cross(Vector3.UP).normalized(), atan2(DEGRAU.y, DEGRAU.x) * _deitado) if _deitado > 0 and ao else Basis.IDENTITY
	_corpo.basis = tomba * Basis.from_scale(_corpo.scale)

func _deita() -> bool:
	return _caido or _estendido

## De costas para onde anda: as pernas vão ao contrário.
func de_costas(sim: bool) -> void:
	var s := -1.0 if sim else 1.0
	if s != _sentido:
		_sentido = s
		if _resta <= 0 and not _caido:
			_mover(0.2)

## Toca uma animação uma vez por cima do movimento e volta.
func tocar(nome: String, ritmo := 1.0, presa := false) -> void:
	if _caido or not _anim.has_animation(nome) or (_presa > 0 and not presa and nome != "Death"):
		return
	var dura := _anim.get_animation(nome).length / ritmo
	_presa = dura - 0.15 if presa else 0.0
	_resta = dura - 0.12
	_solta_maos = nome in DUAS_MAOS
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
	var atira := not Tiro.arma(tipo).is_empty()
	_prender("mao", "" if atira else tipo, "Middle1.R", NA_MAO)
	for m in bracos.empunhar(tipo if atira else ""):
		_vestir(m)

func _vestir(m: MeshInstance3D) -> void:
	m.material_override = material(null)
	m.set_instance_shader_parameter("vista", _vista)

## O que come ou bebe, e quanto já passou, de 0 a 1.
func consumir(tipo: String, feito: float) -> void:
	for m in bracos.consumir(tipo, feito):
		_vestir(m)
	if _presos.has("mao"):
		_presos.mao.no.visible = tipo == ""

## Flechas cravadas no corpo de um Oco.
func cravar(n: int) -> void:
	for i in mini(n, 5):
		if _presos.has("flecha%d" % i):
			continue
		var giro := Basis(Vector3.UP, i * 1.9 + 0.4) * Basis(Vector3.RIGHT, 0.25 - i % 3 * 0.2)
		var osso := _ossos.get_bone_global_rest(_ossos.find_bone("Torso"))
		_prender("flecha%d" % i, "flecha", "Torso", osso.affine_inverse() * Transform3D(giro.scaled(Vector3.ONE * 0.85), Vector3(0, 0.5 + i % 3 * 0.09, -0.1) + giro.z * -0.32))

func mochila(tem: bool) -> void:
	var osso := _ossos.find_bone("Torso")
	_prender("costas", "mochila" if tem else "", "Torso", _ossos.get_bone_global_rest(osso).affine_inverse() * NAS_COSTAS)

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
			_mover(0.14)
	if _brilho > 0:
		_brilho = maxf(0, _brilho - dt * 5)
		_ajustar("brilho", Vector3(0.28, 0.05, 0.03) * _brilho)
	bracos.devolver()
	if _rampa or _apoio > 0 or _deitado > 0 or _costura > 0 or _anim.current_animation in ["SubirEscada", "DescerEscada"]:
		_pisar_degraus(dt)
	_anim.advance(dt)
	bracos.aplicar(dt, _caido or (_resta > 0 and _solta_maos))
