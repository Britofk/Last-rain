class_name Som
extends Node3D
## Sons do jogo: posição, distância e parede no caminho mudam o que se ouve.

const MAXIMO := 24
## Quanto cada som toca no jogo, de 0 a 1. Os arquivos têm todos o mesmo nível; é aqui que se equilibra.
const NIVEL := {
	oco_geme = 0.22, oco_nota = 0.26, oco_ataca = 0.28, oco_dor = 0.22, oco_morre = 0.26, oco_grita = 0.4,
	passo_grama = 0.3, passo_terra = 0.28, passo_rua = 0.28, passo_casa = 0.3, passo_moita = 0.34, pulo = 0.3, pouso = 0.34, queda = 0.4, apoio = 0.34, pano = 0.3, deslize = 0.42,
	soco = 0.3, acerto = 0.45, mordida = 0.4, vidro = 0.6, cacos = 0.36, porta_abre = 0.36, porta_fecha = 0.4, janela = 0.3, batida = 0.42, arromba = 0.6, abre_movel = 0.3, pega = 0.2, garrafa = 0.24, come = 0.24, quebra_arma = 0.4, mata = 0.16, agua = 0.22,
	chuva = 0.2, grilos = 0.1, trovao = 0.3, martelo = 0.36, lanterna = 0.2,
	arco_puxa = 0.24, arco_solta = 0.4, besta = 0.42, besta_arma = 0.3, flecha_crava = 0.34, tiro_pistola = 0.5, tiro_espingarda = 0.56, tiro_rifle = 0.58, recarrega = 0.3, cartucho = 0.28, bomba = 0.32, vazio = 0.26, gole = 0.3,
}
## Mínimo de segundos entre duas vozes de Ocos do mesmo tipo, para um bando não virar gritaria.
const RESPIRO := { oco_geme = 2.2, oco_nota = 1.5, oco_ataca = 0.7, oco_dor = 0.35 }

var volume: float = Opcoes.ler("volume", 0.6)
## Onde se ouve: as posições dos sons são deste mapa, em qualquer andar.
var mapa: Mapa
var mudo: bool = Opcoes.ler("mudo", false)
var _bancos := {}
var _livres: Array[AudioStreamPlayer3D] = []
var _ultima := {}
var _falou := {}
var _ouvido := Vector2.ZERO
var _fundos := {}

func _ready() -> void:
	var lista: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://arte/sons/lista.json"))
	for nome: String in lista:
		var l: Array[AudioStream] = []
		for i in int(lista[nome]):
			l.append(load("res://arte/sons/%s_%d.ogg" % [nome, i]))
		_bancos[nome] = l
	_canal("Voz", 2600) # vozes sem agudos: de longe não agridem
	_canal("Abafado", 700)
	var teto := AudioEffectCompressor.new()
	teto.threshold = -18
	teto.ratio = 8
	teto.attack_us = 2000
	teto.gain = 1.5
	AudioServer.add_bus_effect(0, teto)
	# O volume e o lado são calculados aqui; do tocador 3D só se usa a direção.
	var ouvinte := AudioListener3D.new()
	add_child(ouvinte)
	ouvinte.make_current()
	for i in MAXIMO:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.attenuation_filter_cutoff_hz = 20500
		p.finished.connect(_livres.append.bind(p))
		add_child(p)
		_livres.append(p)
	_aplicar()

static func _canal(nome: String, corte: float) -> void:
	if AudioServer.get_bus_index(nome) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, nome)
	var f := AudioEffectLowPassFilter.new()
	f.cutoff_hz = corte
	AudioServer.add_bus_effect(i, f)

func _aplicar() -> void:
	AudioServer.set_bus_mute(0, mudo)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, pow(volume, 1.5) * 1.6)))

## Volume geral, de 0 a 1.
func ajustar(v: float) -> void:
	volume = clampf(v, 0, 1)
	Opcoes.guardar("volume", volume)
	_aplicar()

func alternar() -> void:
	mudo = not mudo
	Opcoes.guardar("mudo", mudo)
	_aplicar()

func ouvir(x: float, z: float) -> void:
	_ouvido = Vector2(x, z)

func ouvido() -> Vector2:
	return _ouvido

## "alcance": metros até sumir.
func tocar(nome: String, onde: Vector2, vol := 1.0, alcance := 18.0, ritmo := 1.0, abafado := false) -> void:
	var agora := Time.get_ticks_msec() / 1000.0
	if mudo or _livres.is_empty() or agora - _falou.get(nome, -9.0) < RESPIRO.get(nome, 0.0):
		return
	var d := mapa.rumo(_ouvido.x, _ouvido.y, onde.x, onde.y)
	var longe := mapa.longe(_ouvido.x, _ouvido.y, onde.x, onde.y)
	if longe >= alcance:
		return
	vol *= NIVEL.get(nome, 0.3) * pow(1 - longe / alcance, 1.6)
	if vol < 0.002:
		return
	_falou[nome] = agora
	# Sorteia sem repetir a variação anterior.
	var banco: Array = _bancos[nome]
	var i := randi() % banco.size()
	if banco.size() > 1 and i == _ultima.get(nome):
		i = (i + 1) % banco.size()
	_ultima[nome] = i
	var lado := clampf((d.x - d.y) * sqrt(0.5) / 9, -0.85, 0.85) # direita da tela
	var p: AudioStreamPlayer3D = _livres.pop_back()
	p.stream = banco[i]
	p.pitch_scale = ritmo * randf_range(0.94, 1.06)
	p.volume_db = linear_to_db(vol)
	p.position = Vector3(lado, 0, -sqrt(1 - lado * lado))
	p.bus = &"Abafado" if abafado else &"Voz" if nome.begins_with("oco_") else &"Master"
	p.play()

## Som contínuo de fundo, com o volume mudando aos poucos.
func fundo(nome: String, vol: float) -> void:
	if not _fundos.has(nome):
		if vol <= 0:
			return
		var p := AudioStreamPlayer.new()
		p.stream = _bancos[nome][0]
		p.stream.loop = true
		p.volume_db = -80
		add_child(p)
		p.play()
		_fundos[nome] = { no = p, agora = 0.0, alvo = 0.0 }
	_fundos[nome].alvo = vol * NIVEL[nome]

func _process(dt: float) -> void:
	for f: Dictionary in _fundos.values():
		f.agora += (f.alvo - f.agora) * (1 - exp(-dt / 0.4))
		f.no.volume_db = linear_to_db(maxf(0.0001, f.agora))
