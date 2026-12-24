class_name Partida
extends Node3D
## Desenha o que o servidor manda, faz o som e envia os comandos do jogador. Não decide nada.

const A := Regras.Acao
const T := Regras.Tarefa
## Intervalo mínimo entre dois avisos de direção iguais, em segundos.
const REPETIR := 0.1
## Ocos mais longe que isso do centro da tela, em metros, não são desenhados nem animados.
const VISTA := 34.0
## Ocos atrás do personagem só são percebidos até esta distância.
const NUCA := 7.0
const FAZENDO := ["", "Vasculhando", "Comendo", "Bebendo", "Tratando a ferida", "Fazendo", "Pregando a tábua", "Tirando", "Construindo", "Recarregando"]

## O que cada corpo tinha da última vez, para notar o que mudou.
class Corpo:
	var boneco: Boneco
	var trilha := Trilha.new()
	## Onde está no mapa, para as contas. O boneco fica no lugar da cena, na altura do andar.
	var chao := Vector2.ZERO
	var nova := true
	var acao := 0
	var antes := {}
	var pisou := Vector2.ZERO
	var andou := 0.0
	# Jogador
	var etiqueta: Label
	var luz: SpotLight3D
	var olhos: OmniLight3D
	var marteladas := 0
	var personagem := ""
	# Oco
	var voz := 1.0
	var geme_em := 0.0
	var visto := 0.0
	var vivo := true
	## O contador mudou desde a última leitura?
	func mudou(o: Object, campo: String) -> bool:
		var v: Variant = o.get(campo)
		if antes.get(campo, v) == v:
			antes[campo] = v
			return false
		antes[campo] = v
		return true

var palco: Palco
var cenario: Cenario
var entrada: Entrada
var som: Som
var hud: Hud
var tempo: Tempo

var _corpos := {}
var _ocos := {}
var _objetos := {}
var _construcoes := {}
## Hora e chuva do último aviso, ou -1.
var _hora_vista := -1.0
var _chuva_vista := 0
var _dentro := false
var _relogio := Trilha.Relogio.new()
var _ultimo := Movimento.Comando.new()
var _enviado_em := 0.0
## O desenho anda um pouco atrás do servidor; animações e sons esperam a mesma hora da posição: [instante, função].
var _agenda := []
var _dica_em := 0.0
var _no_chao := Itens3D.new()
var _voos := Voos.new()
var _linha := Mira.new()
## Mirando agora, neste jogo: { desde, feridas, puxou }; vazio sem mirar. O servidor confirma um instante depois.
var _mira := {}
var _mirou_em := 0.0
var _saque: Array[Itens.Recipiente] = []
var _moveis: Array[Movel] = []
## Móvel aberto no painel, ou sendo vasculhado para abrir.
var _movel: Itens.Recipiente = null
var _esperando := false
var _pediu_em := 0.0
## A última porta usada continua valendo enquanto a pessoa não sai do lugar: { o, x, z }.
var _mao := {}

func _ready() -> void:
	add_child(_no_chao)
	add_child(_voos)
	add_child(_linha)
	_voos.soar = som.tocar
	_voos.cenario = cenario
	_no_chao.cenario = cenario
	som.mapa = cenario.terreno
	_saque = Itens.recipientes(cenario.mapa)
	_moveis = Movel.listar(cenario.mapa)
	Rede.passou.connect(_ler_estado)
	entrada.pular.connect(func() -> void: _agir("pular"))
	entrada.esquivar.connect(func() -> void: _agir("esquivar"))
	entrada.interagir.connect(_interagir)
	entrada.atacar.connect(_atacar)
	entrada.soltar.connect(_atirar)
	entrada.cancelar.connect(_baixar)
	entrada.recarregar.connect(_recarregar)
	entrada.mochila.connect(_mochila)
	entrada.fechar.connect(_fechar_painel)
	entrada.trocar_arma.connect(_trocar_arma)
	entrada.lanterna.connect(_acender)
	entrada.pregar.connect(func() -> void: _obra("pregar"))
	entrada.despregar.connect(func() -> void: _obra("despregar"))
	tempo.relampejou.connect(func(daqui_a: float) -> void:
		await get_tree().create_timer(daqui_a).timeout
		som.tocar("trovao", som.ouvido() + Vector2.from_angle(randf() * TAU) * 6, 0.6 if _dentro else 1.0, 60, 0.9, _dentro))
	_ler_estado()

func _eu() -> Estado.Jogador:
	return Rede.estado.jogadores.get(Rede.eu)

func _depois(f: Callable, atraso := 0.0) -> void:
	_agenda.append([Rede.estado.tick * Regras.PASSO + atraso, f])

# ---------- o que chegou do servidor ----------

func _ler_estado() -> void:
	var e := Rede.estado
	_relogio.receber(e.tick)
	_ler_objetos(e.objetos)
	_ler_construcoes(e.construcoes)
	_noticiar(e)
	for id: String in e.jogadores:
		var j: Estado.Jogador = e.jogadores[id]
		if _corpos.has(id) and _corpos[id].personagem != j.personagem:
			_remover(_corpos, id)
		if not _corpos.has(id):
			_corpos[id] = _criar(j)
		_ler_jogador(_corpos[id], j, id == Rede.eu)
	for id: String in _corpos.keys():
		if not e.jogadores.has(id):
			_remover(_corpos, id)
	for id: String in e.ocos:
		if not _ocos.has(id):
			_ocos[id] = _criar_oco(id, e.ocos[id])
		_ler_oco(_ocos[id], e.ocos[id])
	for id: String in _ocos.keys():
		if not e.ocos.has(id):
			_remover(_ocos, id)
	_no_chao.atualizar(e.chao)
	_mostrar_itens()
	_informar()

func _remover(de: Dictionary, id: String) -> void:
	# Some já, mas só é apagado depois: ainda pode haver animação dele na agenda.
	de[id].boneco.hide()
	get_tree().create_timer(2).timeout.connect(de[id].boneco.queue_free)
	if de[id].etiqueta:
		de[id].etiqueta.queue_free()
	de.erase(id)

func _criar(j: Estado.Jogador) -> Corpo:
	var c := Corpo.new()
	c.boneco = Boneco.new(Boneco.de_jogador(j.personagem))
	c.personagem = j.personagem
	c.pisou = Vector2(j.x, j.z)
	c.etiqueta = hud.etiqueta(j.nome)
	add_child(c.boneco)
	c.luz = SpotLight3D.new()
	c.luz.position = Vector3(0, 1.25, 0.5)
	c.luz.rotation = Vector3(-0.15, PI, 0)
	c.luz.spot_range = 13
	c.luz.spot_angle = 33
	c.luz.spot_attenuation = 0.8
	c.luz.spot_angle_attenuation = 0.7
	c.luz.light_energy = 9
	c.luz.light_specular = 0
	c.luz.light_color = Color("#fff1cf")
	c.luz.shadow_enabled = true
	c.luz.visible = false
	var volta := Tempo.lampada(Vector3(0.0, 0.2, 0.2), 3.2, 0.7, Color("#fff1cf"), "de_mao") # o que rebate em quem segura
	volta.light_energy = 0.7
	c.luz.add_child(volta)
	c.boneco.add_child(c.luz)
	# Os olhos se acostumam ao escuro: um pouco em volta do próprio personagem continua visível.
	c.olhos = Tempo.lampada(Vector3.ZERO, 6.5, 0.0, Color("#a9bfe8"), "de_mao")
	c.olhos.top_level = true # fica do lado da câmera, para clarear o que se vê
	c.boneco.add_child(c.olhos)
	return c

func _criar_oco(id: String, o: Estado.Oco) -> Corpo:
	var acaso := fmod(int(id.substr(1)) * 0.618, 1.0)
	var c := Corpo.new()
	c.boneco = Boneco.new(Boneco.de_oco(o.tipo, o.origem, acaso))
	c.pisou = Vector2(o.x, o.z)
	c.acao = -1
	c.voz = (0.72 if o.tipo == Regras.Oco.ENCHARCADO else 1.15 if o.tipo == Regras.Oco.GRITADOR else 0.85) + acaso * 0.22
	c.geme_em = 1 + acaso * 9
	add_child(c.boneco)
	return c

func _ler_jogador(c: Corpo, j: Estado.Jogador, eu: bool) -> void:
	var b := c.boneco
	var aqui := Vector2(j.x, j.z)
	var toca := func(nome: String, volume := 1.0, alcance := 16.0) -> void: som.tocar(nome, aqui, volume, alcance)
	c.trilha.receber(Rede.estado.tick, cenario.terreno.no_mundo(j.x, j.z) + Vector3.UP * j.y, aqui, j.direcao)
	if c.acao != j.acao:
		var antes := c.acao
		var acao := j.acao
		c.acao = acao
		_depois(func() -> void:
			b.acao(acao)
			if acao == A.PULAR: toca.call("pulo", 0.8)
			if antes == A.PULAR: toca.call("pouso", 0.8))
	if c.mudou(j, "travessias"):
		_depois(func() -> void:
			b.tocar("Transpor", 1, true)
			toca.call("pano", 0.7))
		# Mãos na cerca, pernas por cima, pés no chão.
		for s: Array in [[0.12, "apoio", 0.7], [0.4, "pano", 0.6], [0.62, "pouso", 0.9]]:
			_depois(toca.bind(s[1], s[2]), Movimento.TRANSPOR.duracao * s[0])
	if c.mudou(j, "esquivas"):
		var nome: String = ["Rolar", "Recuar", "DesviarEsq", "DesviarDir"][j.desvio]
		_depois(func() -> void:
			b.tocar(nome, 1, true)
			toca.call("deslize", 0.9))
	var na_mao := j.tipo_na_mao()
	if j.vida or j.virou:
		b.segurar("martelo" if j.tarefa in [T.PREGAR, T.DESPREGAR, T.CONSTRUIR] else na_mao)
		b.mochila("mochila" in j.tipos())
	c.luz.visible = j.luz
	if c.mudou(j, "luz"):
		toca.call("lanterna", 1, 8)
	if c.mudou(j, "quebras"):
		toca.call("quebra_arma")
	var tarefa_nova: bool = c.antes.get("tarefa", 0) != j.tarefa or c.antes.get("tarefa_em", j.tarefa_em) != j.tarefa_em
	var tinha: int = c.antes.get("coisas", j.itens.size())
	c.antes.coisas = j.itens.size()
	if tinha != j.itens.size() and not tarefa_nova:
		toca.call("pega", 1, 8)
	if tarefa_nova:
		match j.tarefa:
			T.NENHUMA: b.soltar()
			T.COMER: # um som a cada mordida
				for i in Bracos.BOCADOS:
					_depois(_se(c, T.COMER, toca.bind("come", 0.9, 8)), (i + 0.45) / Bracos.BOCADOS * Regras.DEMORA.comer)
			T.VASCULHAR: toca.call("abre_movel", 1, 10)
			T.BEBER:
				toca.call("garrafa", 1, 10)
				for i in 4:
					_depois(_se(c, T.BEBER, toca.bind("gole", 0.9, 8)), 0.65 + i * 0.38)
			T.RECARREGAR:
				toca.call({ besta = "besta_arma", espingarda = "cartucho" }.get(na_mao, "recarrega"), 1, 14)
			T.PREGAR, T.CONSTRUIR: c.marteladas = 0
			_: toca.call("pano", 1, 10)
	c.antes.tarefa = j.tarefa
	c.antes.tarefa_em = j.tarefa_em
	if c.mudou(j, "mirando") and j.mirando and na_mao == "arco":
		toca.call("arco_puxa", 0.9, 9)
	if c.mudou(j, "tiros"):
		var arma_de_tiro := na_mao if na_mao else "arco" # o arco pode ter quebrado neste tiro
		var direcao := j.direcao
		_depois(func() -> void:
			b.bracos.atirou()
			toca.call({ arco = "arco_solta", besta = "besta" }.get(arma_de_tiro, "tiro_" + arma_de_tiro), 1, 45 if Tiro.arma(arma_de_tiro).has("bala") else 16)
			if Tiro.arma(arma_de_tiro).has("bala") and cenario.a_vista(aqui.x, aqui.y):
				_voos.clarao(cenario.terreno.no_mundo(aqui.x, aqui.y), direcao))
		if arma_de_tiro == "espingarda":
			_depois(toca.bind("bomba", 0.9, 12), 0.45)
	if c.mudou(j, "gestos"):
		b.tocar("Mexer", 1.9)
	if c.mudou(j, "golpes"):
		# O contato da animação coincide com o do servidor.
		var arma := Itens.arma(na_mao)
		b.tocar(["Soco", "SocoOutro", "Empurrao", "Slash", "Stab"][j.golpe], 1.25 if j.golpe == 2 else 0.78 / arma.intervalo if j.golpe > 2 and arma else 1.35)
		toca.call("soco", 0.7)
	if c.mudou(j, "feridas"):
		if j.vida:
			b.ferir()
		toca.call("mordida", 0.9)
		if eu:
			hud.doer()
	if not j.vida:
		b.cair()

## Só faz se ele ainda estiver na mesma tarefa.
func _se(c: Corpo, tarefa: int, f: Callable) -> Callable:
	var em: int = Rede.estado.tick
	return func() -> void:
		if c.antes.get("tarefa") == tarefa and c.antes.get("tarefa_em", em) == em or (c.antes.get("tarefa") == tarefa and absi(c.antes.get("tarefa_em", 0) - em) < 3):
			f.call()

func _ler_oco(c: Corpo, o: Estado.Oco) -> void:
	var b := c.boneco
	var aqui := Vector2(o.x, o.z)
	c.trilha.receber(Rede.estado.tick, cenario.terreno.no_mundo(o.x, o.z), aqui, o.direcao)
	if c.acao != o.acao:
		var acao := o.acao
		c.acao = acao
		_depois(func() -> void:
			b.acao(acao)
			if acao == A.DERRUBADO:
				b.tocar("Derrubado", 1, true)
			elif acao == A.CAIDO:
				b.tocar("Levantar", 1.1)
				som.tocar("pouso", aqui))
		if acao == A.DERRUBADO:
			_depois(func() -> void: som.tocar("queda", aqui, 0.9), 0.4)
	if c.mudou(o, "travessias"):
		_depois(func() -> void:
			b.tocar("Transpor", Movimento.TRANSPOR.duracao / Movimento.TRANSPOR.duracao_oco, true)
			som.tocar("apoio", aqui, 0.8))
	if c.mudou(o, "golpes"):
		b.tocar("Punch" if o.origem else "Arranhar", 0.95 if o.origem else 1.5)
		_falar(c, aqui, "oco_ataca", 1, 14)
	if c.mudou(o, "gritos"):
		b.tocar("Wave", 1.6)
		som.tocar("oco_grita", aqui, 1, 40, 1.05)
	if c.mudou(o, "feridas"):
		b.ferir()
		som.tocar("acerto", aqui)
		if o.vivo:
			_falar(c, aqui, "oco_dor", 0.8)
	b.cravar(o.flechas)
	if c.mudou(o, "cacando") and o.cacando:
		_falar(c, aqui, "oco_nota", 1, 16)
		c.geme_em = randf_range(2, 5)
	if c.vivo and not o.vivo:
		c.vivo = false
		b.cair()
		if not c.nova:
			_falar(c, aqui, "oco_morre")

## Voz de um Oco: atrás de parede chega abafada.
func _falar(c: Corpo, onde: Vector2, nome: String, volume := 1.0, alcance := 20.0) -> void:
	var eu := _eu()
	som.tocar(nome, onde, volume, alcance, c.voz, eu != null and not cenario.terreno.visao_livre(eu.x, eu.z, onde.x, onde.y))

func _ler_objetos(objetos: Dictionary) -> void:
	for bloco: int in objetos:
		var o: Estado.Objeto = objetos[bloco]
		var movel := cenario.esquadrias.obter(bloco)
		if not _objetos.has(bloco):
			_objetos[bloco] = { estado = o.estado, batidas = o.batidas, tabuas = o.tabuas }
			cenario.mudar_objeto(bloco, o.estado, o.tabuas)
			continue
		var v: Dictionary = _objetos[bloco]
		if v.batidas != o.batidas:
			v.batidas = o.batidas
			cenario.esquadrias.bater(bloco)
			som.tocar("batida", movel.centro(), 1, 26)
		if v.tabuas != o.tabuas:
			var caiu: bool = v.tabuas > o.tabuas
			v.tabuas = o.tabuas
			cenario.mudar_objeto(bloco, o.estado, o.tabuas)
			som.tocar("arromba" if caiu else "martelo", movel.centro(), 0.8, 22)
		if v.estado == o.estado:
			continue
		v.estado = o.estado
		cenario.mudar_objeto(bloco, o.estado, o.tabuas)
		var nome: String = (["porta_fecha", "porta_abre", "arromba"] if movel.tipo == "porta" else ["janela", "janela", "vidro", "cacos"])[o.estado]
		var forte := o.estado == 2
		_depois(func() -> void: som.tocar(nome, movel.centro(), 1.3 if forte else 0.9, 34.0 if forte else 16.0))

func _ler_construcoes(novas: Dictionary) -> void:
	var mudou := false
	for bloco: int in novas:
		var o: Estado.Construcao = novas[bloco]
		if not _construcoes.has(bloco):
			_construcoes[bloco] = { tipo = o.tipo, batidas = o.batidas }
			cenario.mudar_construcao(bloco, o.tipo)
			mudou = true
		elif _construcoes[bloco].batidas != o.batidas:
			_construcoes[bloco].batidas = o.batidas
			som.tocar("batida", _meio(bloco), 0.9, 24)
	for bloco: int in _construcoes.keys():
		if not novas.has(bloco):
			_construcoes.erase(bloco)
			cenario.mudar_construcao(bloco, "")
			som.tocar("arromba", _meio(bloco), 0.8, 24)
			mudou = true
	if not mudou:
		return
	_saque = Itens.recipientes(cenario.mapa)
	for bloco: int in _construcoes:
		if _construcoes[bloco].tipo == "bau":
			_saque.append(Itens.novo_bau(bloco, cenario.mapa.largura))

## Dá para ver um ponto do mapa a partir do outro? De um andar para o outro, só pela escada, pelo vão ou a céu aberto.
func _enxerga(de: Vector2, para: Vector2) -> bool:
	var t := cenario.terreno
	if t.visao_livre(de.x, de.y, para.x, para.y):
		return true
	if t.andar(de.y) == t.andar(para.y):
		return false
	var cima := Vector2(0, t.fundo_andar)
	var baixo := de if t.andar(para.y) else para
	baixo += cima
	return t.tipo("chao", floori(baixo.x), floori(baixo.y)) == "" and t.visao_livre(baixo.x, baixo.y, para.x if baixo.x == de.x else de.x, maxf(de.y, para.y))

func _meio(bloco: int) -> Vector2:
	return Vector2(bloco % cenario.mapa.largura + 0.5, bloco / cenario.mapa.largura + 0.5)

## Avisos do tempo, uma vez cada.
func _noticiar(e: Estado) -> void:
	hud.relogio(e.minutos, e.chuva)
	var antes := _hora_vista
	_hora_vista = e.minutos
	if antes >= 0:
		var passou := func(alvo: float) -> bool: return antes < alvo and e.minutos >= alvo
		var hoje := (Regras.dia(e.minutos) - 1) * 1440.0
		if passou.call(hoje + 18.5 * 60):
			hud.avisar("Está anoitecendo. No escuro os Ocos vêm em bando.")
		elif passou.call(hoje + 6 * 60):
			hud.avisar("Amanheceu. Dia %d." % Regras.dia(e.minutos))
		elif passou.call(Regras.DIAS_DE_ENERGIA * 1440.0):
			hud.avisar("A luz da rua acabou.")
	if e.chuva and not _chuva_vista:
		hud.avisar("Chuva. Os Ocos ficam mais rápidos.")
	_chuva_vista = e.chuva

# ---------- a cada quadro ----------

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	var servidor := _relogio.servidor()
	var t := servidor - Trilha.ATRASO
	var falta := []
	var pronto := []
	for a: Array in _agenda:
		(pronto if a[0] <= t else falta).append(a)
	_agenda = falta
	for a: Array in pronto:
		a[1].call()
	_enviar()
	var eu := _eu()
	var aqui := Vector2.ZERO
	var olhar := 0.0
	for id: String in _corpos:
		var c: Corpo = _corpos[id]
		var j: Estado.Jogador = Rede.estado.jogadores.get(id)
		if not j:
			continue
		var p := c.trilha.em(t)
		c.boneco.position = p.pos
		c.chao = p.chao
		_na_escada(c)
		if id != Rede.eu:
			_aparecer(c, cenario.a_vista(p.chao.x, p.chao.y), dt)
		c.boneco.visible = not j.virou and (id == Rede.eu or c.visto > 0.02)
		if c.nova:
			c.nova = false
			c.boneco.rotation.y = p.direcao
		var meu_alvo: float = _mirar(j, p, dt) if id == Rede.eu else INF
		c.boneco.virar(p.direcao if meu_alvo == INF else meu_alvo, dt * (1.0 if meu_alvo == INF else 1.6))
		_mover_bracos(c, j, servidor, id == Rede.eu)
		if j.tarefa and not c.boneco.ocupado():
			var obra: bool = j.tarefa in [T.PREGAR, T.CONSTRUIR]
			if not obra and not j.tarefa in [T.COMER, T.BEBER, T.RECARREGAR]: c.boneco.tocar("Mexer", 0.8)
		if j.tarefa in [T.PREGAR, T.CONSTRUIR]:
			var n := floori((t / Regras.PASSO - j.tarefa_em) / Regras.TPS * 1.6 + 0.4)
			if n > c.marteladas:
				c.marteladas = n
				c.boneco.tocar("Slash", 1.7)
				som.tocar("martelo", p.chao, 0.9, 24)
		c.boneco.animar(dt)
		if id == Rede.eu:
			aqui = p.chao
			olhar = c.boneco.rotation.y
			hud.tarefa(FAZENDO[j.tarefa], clampf((servidor / Regras.PASSO - j.tarefa_em) / maxf(1, j.tarefa_dura), 0, 1))
			palco.mirar(Vector3(p.pos.x, cenario.terreno.altura(aqui.x, aqui.y), p.pos.z), true, _ultimo.anda() and not entrada.arrastando)
			c.olhos.position = p.pos + Vector3(1.3, 2.2, 1.3)
			c.olhos.light_energy = 0.8 * (1 - Regras.claridade(Rede.estado.minutos))
			_dentro = cenario.atualizar(aqui, Vector2(palco.centro.x, palco.centro.z))
			som.ouvir(aqui.x, aqui.y)
		_pisar(c, j)
	_no_chao.mostrar()
	_voos.atualizar(Rede.estado.tiros, t)
	cenario.esquadrias.animar(dt)
	palco.atualizar(dt)
	_mostrar_ocos(dt, t, eu, aqui, olhar)
	var chuva := Rede.estado.chuva / 100.0
	var dia := Regras.claridade(Rede.estado.minutos)
	tempo.atualizar(dt, Rede.estado.minutos, chuva)
	som.fundo("mata", (0.25 + 0.75 * dia) * (1 - 0.7 * chuva))
	som.fundo("chuva", chuva * (0.45 if _dentro else 1.0))
	som.fundo("grilos", (1 - dia) * (1 - chuva) * (0.35 if _dentro else 1.0))
	som.fundo("agua", maxf(0, 1 - cenario.ate_a_agua(Vector2(palco.centro.x, palco.centro.z)) / 13))
	for id: String in _corpos: # depois da câmera, para os nomes acompanharem este quadro
		var c: Corpo = _corpos[id]
		var j: Estado.Jogador = Rede.estado.jogadores.get(id)
		c.etiqueta.visible = j != null and j.vida > 0
		c.etiqueta.modulate.a = 1.0 if j and j.conectado and (id == Rede.eu or c.visto > 0.5) else 0.5
		c.etiqueta.position = palco.camera.unproject_position(c.boneco.position + Vector3.UP * 2) - Vector2(c.etiqueta.size.x / 2, c.etiqueta.size.y)
	if servidor > _dica_em:
		_dica_em = servidor + 0.12
		_aconselhar()

func _mostrar_ocos(dt: float, t: float, eu: Estado.Jogador, aqui: Vector2, olhar: float) -> void:
	var centro := Vector2(palco.centro.x, palco.centro.z)
	for id: String in _ocos:
		var c: Corpo = _ocos[id]
		var o: Estado.Oco = Rede.estado.ocos.get(id)
		if not o:
			continue
		var p := c.trilha.em(t)
		var pos := p.chao
		c.chao = pos
		var rumo := cenario.terreno.rumo(aqui.x, aqui.y, pos.x, pos.y)
		var d := rumo.length()
		# Só se vê o que o personagem veria: nada atrás de parede, e pouco atrás da nuca.
		var vejo := not eu or not eu.vida or (d < VISTA and (d < NUCA or Regras.entre_angulos(atan2(rumo.x, rumo.y), olhar) < 1.75) and _enxerga(aqui, pos))
		_aparecer(c, vejo and cenario.a_vista(pos.x, pos.y), dt)
		var b := c.boneco
		b.visible = c.visto > 0.02 and Vector2(p.pos.x, p.pos.z).distance_to(centro) < VISTA
		b.position = p.pos
		if c.nova:
			c.nova = false
			b.rotation.y = p.direcao
		if c.vivo:
			c.geme_em -= dt
			if c.geme_em <= 0:
				c.geme_em = randf_range(4, 9) if o.cacando else randf_range(12, 32)
				_falar(c, pos, "oco_geme", 1.0 if o.cacando else 0.6, 16.0 if o.cacando else 11.0)
			if d < 14:
				_arrastar_pes(c, pos)
		if b.visible:
			_na_escada(c)
			b.virar(p.direcao, dt * 0.5)
			b.animar(dt)

## Aparece ou some aos poucos.
func _aparecer(c: Corpo, vejo: bool, dt: float) -> void:
	c.visto = float(vejo) if c.nova else clampf(c.visto + (dt * 5 if vejo else -dt * 2.5), 0, 1)
	c.boneco.opacidade(c.visto)

## Conta ao corpo em que ponto da escada ele está, para os pés caírem nos degraus.
func _na_escada(c: Corpo) -> void:
	var m := cenario.terreno
	var k := m.subida(c.chao.x, c.chao.y)
	if k < 0:
		c.boneco.na_escada(Vector2.ZERO)
		return
	var bloco := floori(c.chao.y) * m.largura + floori(c.chao.x)
	var lance := float(m._escadas[bloco][1])
	c.boneco.na_escada(Vector2(Mapa.SOBE[m.degrau[bloco]]), k * lance, lance)

## Um som de passo a cada distância andada, conforme o chão. Na escada, um por degrau.
func _pisar(c: Corpo, j: Estado.Jogador) -> void:
	var pos := Vector2(c.boneco.position.x, c.boneco.position.z)
	var d := pos.distance_to(c.pisou)
	c.pisou = pos
	if not j.vida or d > 1 or not j.acao in [A.ANDAR, A.CORRER, A.ANDAR_AGACHADO]:
		return
	c.andou += d
	var correndo := j.acao == A.CORRER
	var na_escada := cenario.terreno.na_escada(c.chao.x, c.chao.y)
	if c.andou < (Boneco.DEGRAU.x if na_escada else 1.35 if correndo else 0.78 if j.acao == A.ANDAR else 0.6):
		return
	c.andou = 0
	var nome: String = { moita = "passo_moita", piso = "passo_casa", terra = "passo_terra", grama = "passo_grama" }.get(cenario.solo(c.chao.x, c.chao.y), "passo_rua")
	som.tocar(nome, c.chao, 0.8 if correndo else 0.4 if j.acao == A.ANDAR else 0.12, 20 if correndo else 12, 1.08 if correndo else 0.95)
	if correndo:
		som.tocar("pano", c.chao, 0.14)

func _arrastar_pes(c: Corpo, pos: Vector2) -> void:
	var aqui := Vector2(c.boneco.position.x, c.boneco.position.z)
	c.andou += aqui.distance_to(c.pisou)
	c.pisou = aqui
	if c.andou >= 0.7:
		c.andou = 0
		som.tocar({ piso = "passo_casa", asfalto = "passo_terra" }.get(cenario.solo(pos.x, pos.y), "passo_grama"), pos, 0.35, 9, 0.75)

# ---------- o que dá para fazer aqui ----------

## Mostra as teclas que servem para o que está à frente.
func _aconselhar() -> void:
	var eu := _eu()
	var d := []
	if not eu or not eu.vida or eu.acao in [A.TRANSPOR, A.ESQUIVAR, A.PULAR]:
		hud.dicas(d)
		return
	var c := _ultimo
	var v := Movimento.achar_travessia(cenario.terreno, eu.x, eu.z, c.dx if c.anda() else sin(eu.direcao), c.dz if c.anda() else cos(eu.direcao))
	if v and not cenario.terreno.junto_da_escada(eu.x, eu.z) and not cenario.terreno.junto_da_escada(v.x1, v.z1): # ali o servidor não deixa
		var j := cenario.esquadrias.obter(v.bloco)
		d.append(["Espaço", "passar por cima" if not j else "pular a janela (os cacos cortam)" if _estado(j) == Regras.JANELA.quebrada else "pular a janela"])
	var a := _alvo(eu)
	if a.has("item"):
		d.append(["E", "pegar " + Itens.ITENS[a.item.tipo].nome.to_lower()])
	elif a.has("movel"):
		var r: Estado.Recipiente = Rede.estado.recipientes.get(a.movel.bloco)
		var nome: String = Itens.NOME_MOVEL.get(a.movel.tipo, "móvel").to_lower()
		if not eu.tarefa:
			if a.movel.tipo == "bau":
				d.append(["X", "desmontar"])
			d.append(["E", "fechar" if hud.mochila.visible and _movel == a.movel else "vasculhar: " + nome if not r else "abrir: " + nome + ("" if r.itens else " (vazio)")])
	elif a.has("porta"):
		var o: Movel = a.porta
		var e := _estado(o)
		if e == 1 and o.tipo == "porta" and Rede.estado.ocos.values().any(func(n: Estado.Oco) -> bool: return n.vivo and o.centro().distance_to(Vector2(n.x, n.z)) < 0.55):
			d.append(["!", "um Oco está no vão da porta"])
		elif e < 2 and not o.tabuas:
			d.append(["E", ("fechar " if e else "abrir ") + ("a porta" if o.tipo == "porta" else "a janela")])
		if _pode_pregar(eu) and o.tabuas < Regras.TABUAS.maximo:
			d.append(["B", "pregar tábua (%d de %d)" % [o.tabuas, Regras.TABUAS.maximo]] if o.aceita_tabua(e) else ["B", "feche para pregar tábuas"])
		if o.tabuas and "martelo" in eu.tipos():
			d.append(["X", "tirar uma tábua"])
		if o.tabuas:
			hud.dicas(d)
			return
		if o.tipo == "janela" and e == 0:
			d.append(["F", "quebrar o vidro"])
		if o.tipo == "janela" and e == Regras.JANELA.quebrada:
			d.append(["F", "tirar os cacos"])
	elif _fogueira_perto(eu) >= 0 and not eu.tarefa:
		d.append(["X", "desmanchar a fogueira"])
	var a_mao := Tiro.arma(eu.tipo_na_mao())
	if a_mao and d.size() < 2:
		if _mira:
			d.append_array([["Solte", "atirar"], ["Botão direito", "baixar"]])
		elif a_mao.has("pente") and eu.itens[eu.mao].usos == 0:
			d.append(["T", "recarregar"] if a_mao.municao in eu.tipos() else ["!", "sem " + Itens.ITENS[a_mao.municao].nome.to_lower()])
		else:
			d.append(["Segure o clique", "puxar a corda" if eu.tipo_na_mao() == "arco" else "mirar"])
	hud.dicas(d)

func _pode_pregar(eu: Estado.Jogador) -> bool:
	var pregos := 0
	for i: Estado.Item in eu.itens.values():
		pregos += i.usos if i.tipo == "pregos" else 0
	var tipos := eu.tipos()
	return "martelo" in tipos and "madeira" in tipos and pregos >= Regras.TABUAS.pregos

func _fogueira_perto(eu: Estado.Jogador) -> int:
	for bloco: int in _construcoes:
		if _construcoes[bloco].tipo == "fogueira" and Itens.alcanca_movel(cenario.terreno, PackedInt32Array([bloco]), eu.x, eu.z) != Vector2.INF:
			return bloco
	return -1

func _estado(o: Movel) -> int:
	return _objetos[o.bloco].estado if _objetos.has(o.bloco) else 0

## O que a tecla E usa: { item, id }, { porta } ou { movel }, o que estiver mais à mão.
func _alvo(eu: Estado.Jogador) -> Dictionary:
	var t := cenario.terreno
	var porta := _ao_alcance(eu)
	if porta and _mao.get("o") == porta:
		return { porta = porta }
	var item := {}
	var perto := INF
	for id: String in Rede.estado.chao:
		var i: Estado.Item = Rede.estado.chao[id]
		var d := t.rumo(eu.x, eu.z, i.x, i.z).length()
		if d < perto and Itens.alcanca_chao(t, i.x, i.z, eu.x, eu.z):
			perto = d
			item = { item = i, id = id }
	if perto < 0.8:
		return item
	var r := Itens.recipiente_perto(t, _saque, eu.x, eu.z, eu.direcao)
	if porta and (r.is_empty() or Movel.nota(porta.x + 0.5 - eu.x, porta.z + 0.5 - eu.z, eu.direcao) <= r.nota):
		return { porta = porta }
	return { movel = r.r } if r else item

func _ao_alcance(eu: Estado.Jogador) -> Movel:
	if _mao and Vector2(_mao.x - eu.x, _mao.z - eu.z).length() < 0.7 and _mao.o.alcanca(cenario.terreno, eu.x, eu.z):
		return _mao.o
	_mao = {}
	return Movel.perto(cenario.terreno, _moveis, eu.x, eu.z, eu.direcao)

# ---------- comandos do jogador ----------

func _enviar(ja := false) -> void:
	var c := entrada.ler()
	var agora := Rede.agora()
	if ja or not c.igual(_ultimo) or (c.anda() and agora - _enviado_em >= REPETIR):
		Rede.pedir("mover", { dx = c.dx, dz = c.dz, correr = c.correr, agachar = c.agachar })
		_ultimo = c
		_enviado_em = agora

func _agir(pedido: String) -> void:
	_enviar()
	Rede.pedir(pedido)

func _interagir() -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		return
	var a := _alvo(eu)
	if a.has("item"):
		Rede.pedir("pegar", { item = a.id })
	elif a.has("movel"):
		if hud.mochila.visible and _movel == a.movel:
			_fechar_painel()
		elif not eu.tarefa:
			_movel = a.movel
			if Rede.estado.recipientes.has(_movel.bloco):
				hud.mochila.show()
				som.tocar("abre_movel", Vector2(eu.x, eu.z), 0.7)
				_mostrar_itens()
			else:
				_esperando = true
				_pediu_em = Rede.agora()
				Rede.pedir("vasculhar", { bloco = _movel.bloco })
	elif a.has("porta"):
		_mao = { o = a.porta, x = eu.x, z = eu.z }
		Rede.pedir("interagir", { bloco = a.porta.bloco })

## Clique: golpeia na direção do ponteiro. Tecla F: no Oco mais próximo, na janela ou porta ao lado, ou para a frente.
func _atacar(ponto: Vector2) -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		return
	if ponto != Vector2.INF and Tiro.arma(eu.tipo_na_mao()):
		_apontar(eu)
		return
	var aqui: Vector2 = _corpos[Rede.eu].chao
	var direcao := eu.direcao
	if ponto != Vector2.INF:
		var ao := _apontado(ponto)
		direcao = atan2(ao.x - _corpos[Rede.eu].boneco.position.x, ao.y - _corpos[Rede.eu].boneco.position.z)
	else:
		var t := cenario.terreno
		var alvo := Vector2.INF
		var perto: float = Itens.arma(eu.tipo_na_mao()).get("alcance", Regras.SOCO.alcance) + 1
		for id: String in _ocos:
			var p: Vector2 = _ocos[id].chao
			var d := t.rumo(aqui.x, aqui.y, p.x, p.y).length()
			if _ocos[id].vivo and d < perto and t.visao_livre(aqui.x, aqui.y, p.x, p.y):
				perto = d
				alvo = p
		if alvo == Vector2.INF:
			var o := Movel.perto(cenario.terreno, _moveis, aqui.x, aqui.y, eu.direcao, 1.2)
			if o:
				alvo = o.centro()
		if alvo != Vector2.INF:
			direcao = t.angulo(aqui.x, aqui.y, alvo.x, alvo.y)
	Rede.pedir("atacar", { direcao = direcao })

# ---------- atirar ----------

## Clique com arma de atirar: começa a puxar a corda ou a mirar. Vazia, recarrega.
func _apontar(eu: Estado.Jogador) -> void:
	var a := Tiro.arma(eu.tipo_na_mao())
	if a.has("pente") and eu.itens[eu.mao].usos == 0:
		som.tocar("vazio", Vector2(eu.x, eu.z))
		_recarregar()
	elif not a.has("pente") and not a.municao in eu.tipos():
		hud.avisar("Acabaram as flechas. Recolha as que caíram ou faça mais com madeira e sucata.")
	elif not eu.acao in [A.TRANSPOR, A.ESQUIVAR, A.PULAR]:
		_mira = { desde = Rede.agora(), feridas = eu.feridas, arma = eu.mao, valeu = false }
		entrada.mirando = true
		_mirou_em = 0.0

func _recarregar() -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		return
	var a := Tiro.arma(eu.tipo_na_mao())
	if not a.has("pente"):
		return
	_baixar()
	if not a.municao in eu.tipos():
		hud.avisar("Sem %s." % Itens.ITENS[a.municao].nome.to_lower())
	else:
		Rede.pedir("recarregar")

func _baixar() -> void:
	if _mira:
		Rede.pedir("baixar")
		_soltar_mira()

func _soltar_mira() -> void:
	_mira = {}
	entrada.mirando = false
	_linha.hide()
	hud.medidor.hide()
	palco.espiar(Vector2.ZERO)

func _atirar() -> void:
	if _mira:
		Rede.pedir("atirar", { direcao = _direcao_do_ponteiro() })
		_soltar_mira()

## O lugar da cena para onde se aponta: o piso de cima, se ele está à vista, o degrau ou o chão, o que vier primeiro.
func _apontado(ponto: Vector2) -> Vector2:
	var t := cenario.terreno
	if t.fundo_andar:
		for i in range(27, 0, -1):
			var p := palco.no_mundo(ponto, 0.8 + i * 0.1)
			var cima := p.y + t.fundo_andar
			if t.altura(p.x, cima if cenario.a_vista(p.x, cima) else p.y) > i * 0.1 - 0.05:
				return p
	return palco.no_mundo(ponto, 0.8)

func _direcao_do_ponteiro() -> float:
	var b: Boneco = _corpos[Rede.eu].boneco
	var p := _apontado(entrada.ponteiro)
	return atan2(p.x - b.position.x, p.y - b.position.z)

## A cada quadro com a arma apontada: linha pontilhada, medidor e câmera. Devolve para onde olhar, ou INF sem mirar.
func _mirar(j: Estado.Jogador, p: Trilha.Pose, dt: float) -> float:
	if _mira.is_empty():
		return INF
	var passou := Rede.agora() - float(_mira.desde)
	_mira.valeu = _mira.valeu or j.mirando
	# O servidor não aceitou ou baixou a arma: morreu, trocou de arma, rolou.
	if not j.vida or j.mao != _mira.arma or (not j.mirando and (_mira.valeu or passou > 1.0)):
		_soltar_mira()
		return INF
	if j.feridas != _mira.feridas: # a mordida faz perder a força
		_mira.feridas = j.feridas
		_mira.desde = Rede.agora()
		passou = 0.0
	var direcao := _direcao_do_ponteiro()
	if Rede.agora() - _mirou_em > 0.08:
		_mirou_em = Rede.agora()
		Rede.pedir("mirar", { direcao = direcao })
	var tipo := j.tipo_na_mao()
	var cansado: bool = j.folego < Regras.FOLEGO.recuperado and j.forca <= 50 and passou > Tiro.arma(tipo).puxar
	var forca := Tiro.forca(Tiro.arma(tipo), passou, cansado)
	_mira.forca = forca
	var corpos := []
	for id: String in _ocos:
		if _ocos[id].vivo and _ocos[id].visto > 0.5:
			corpos.append(_ocos[id].chao)
	var fim := _linha.mostrar(cenario.terreno, tipo, forca, p.chao.x, p.chao.y, direcao, _ultimo.anda(), corpos, dt)
	hud.medidor.mostrar(entrada.ponteiro, tipo == "arco", forca, fim.metros, cansado)
	palco.espiar((palco.no_mundo(entrada.ponteiro) - Vector2(palco.centro.x, palco.centro.z)) * 0.6)
	return direcao

## Conta ao corpo o que as mãos fazem: mirar, recarregar, comer ou beber.
func _mover_bracos(c: Corpo, j: Estado.Jogador, servidor: float, eu: bool) -> void:
	var b := c.boneco
	var feito := clampf((servidor / Regras.PASSO - j.tarefa_em) / maxf(1, j.tarefa_dura), 0, 1)
	b.bracos.mirando = not _mira.is_empty() if eu else j.mirando
	b.bracos.forca = _mira.get("forca", 0.0) if eu else j.forca / 100.0
	b.bracos.recarga = feito if j.tarefa == T.RECARREGAR else -1.0
	b.bracos.carregada = j.itens.has(j.mao) and j.itens[j.mao].usos > 0
	b.consumir(j.usando if j.tarefa in [T.COMER, T.BEBER] else "", feito)
	var anda := Vector2(b.position.x, b.position.z) - c.pisou
	b.de_costas(b.bracos.mirando and anda.dot(Vector2(sin(b.rotation.y), cos(b.rotation.y))) < -0.002)

func _acender() -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		return
	if not eu.itens.values().any(func(i: Estado.Item) -> bool: return i.tipo == "lanterna" and i.usos > 0):
		hud.avisar("A bateria acabou. Procure pilhas." if "lanterna" in eu.tipos() else "Você não tem lanterna.")
	else:
		Rede.pedir("lanterna")

## Prega ou tira uma tábua do que está à frente; tirar também desmonta baú e fogueira.
func _obra(pedido: String) -> void:
	var eu := _eu()
	if not eu or not eu.vida or eu.tarefa:
		return
	var a := _alvo(eu)
	if a.has("porta"):
		if pedido == "pregar" and not _pode_pregar(eu):
			hud.avisar("Para pregar uma tábua: martelo, 1 madeira e %d pregos." % Regras.TABUAS.pregos)
		else:
			Rede.pedir(pedido, { bloco = a.porta.bloco })
	elif pedido == "despregar":
		var bloco: int = a.movel.bloco if a.has("movel") and a.movel.tipo == "bau" else _fogueira_perto(eu)
		if bloco >= 0:
			Rede.pedir(pedido, { bloco = bloco })

## R: próxima arma da mochila; depois da última, mãos livres.
func _trocar_arma() -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		return
	var armas := eu.itens.keys().filter(func(k: String) -> bool: return Itens.empunha(eu.itens[k].tipo))
	var i := armas.find(eu.mao) + 1
	var qual: String = armas[i] if i < armas.size() else eu.mao
	if qual:
		Rede.pedir("usar", { item = qual })

func _mochila() -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		return
	if hud.mochila.visible:
		_fechar_painel()
	else:
		hud.mochila.show()
		_mostrar_itens()

func _fechar_painel() -> void:
	hud.mochila.hide()
	_movel = null

# ---------- telas ----------

## Atualiza o painel; o móvel fecha sozinho quando se sai de perto.
func _mostrar_itens() -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		_fechar_painel()
		return
	var t := cenario.terreno
	var aberto: Estado.Recipiente = Rede.estado.recipientes.get(_movel.bloco) if _movel else null
	if _movel:
		if Itens.alcanca_movel(t, _movel.blocos, eu.x, eu.z) == Vector2.INF:
			_movel = null
			if aberto:
				hud.mochila.hide()
				aberto = null
		elif aberto and _esperando:
			_esperando = false
			hud.mochila.show()
		elif not aberto and not eu.tarefa and Rede.agora() - _pediu_em > 0.6: # interrompido
			_movel = null
			_esperando = false
	if not hud.mochila.visible:
		return
	var chao := {}
	for id: String in Rede.estado.chao:
		var i: Estado.Item = Rede.estado.chao[id]
		if Itens.alcanca_chao(t, i.x, i.z, eu.x, eu.z):
			chao[id] = i
	var perto := []
	for r: Dictionary in Itens.RECEITAS:
		if Itens.lugar_para_construir(t, eu.x, eu.z, eu.direcao) >= 0 if r.has("constroi") else r.has("perto") and Itens.perto_de_peca(t, r.perto, eu.x, eu.z):
			perto.append(r.id)
	hud.mochila.atualizar(eu, chao, _movel if aberto else null, aberto.itens if aberto else {}, perto)

func _informar() -> void:
	var eu := _eu()
	if not eu:
		return
	hud.corpo(eu)
	hud.lista(Rede.estado.jogadores, Rede.eu)
	var livres := []
	if eu.virou:
		livres = Regras.PERSONAGENS.map(func(p: Dictionary) -> String: return p.id)
	hud.morte(eu, livres)
