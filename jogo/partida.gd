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
const FAZENDO := ["", "Vasculhando", "Comendo", "Bebendo", "Tratando a ferida", "Fazendo"]

## O que cada corpo tinha da última vez, para notar o que mudou.
class Corpo:
	var boneco: Boneco
	var trilha := Trilha.new()
	var nova := true
	var acao := 0
	var antes := {}
	var pisou := Vector2.ZERO
	var andou := 0.0
	# Jogador
	var etiqueta: Label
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

var _corpos := {}
var _ocos := {}
var _objetos := {}
var _relogio := Trilha.Relogio.new()
var _ultimo := Movimento.Comando.new()
var _enviado_em := 0.0
## O desenho anda um pouco atrás do servidor; animações e sons esperam a mesma hora da posição: [instante, função].
var _agenda := []
var _dica_em := 0.0
var _no_chao := Itens3D.new()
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
	_saque = Itens.recipientes(cenario.mapa)
	_moveis = Movel.listar(cenario.mapa)
	Rede.passou.connect(_ler_estado)
	entrada.pular.connect(func() -> void: _agir("pular"))
	entrada.esquivar.connect(func() -> void: _agir("esquivar"))
	entrada.interagir.connect(_interagir)
	entrada.atacar.connect(_atacar)
	entrada.mochila.connect(_mochila)
	entrada.fechar.connect(_fechar_painel)
	entrada.trocar_arma.connect(_trocar_arma)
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
	de[id].boneco.queue_free()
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
	c.trilha.receber(Rede.estado.tick, j.x, j.y, j.z, j.direcao)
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
		b.segurar(na_mao)
		b.mochila("mochila" in j.tipos())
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
			T.COMER:
				toca.call("come", 1, 8)
				_depois(func() -> void: if c.antes.tarefa == T.COMER: toca.call("come", 0.8, 8), 1.0)
			T.VASCULHAR: toca.call("abre_movel", 1, 10)
			T.BEBER: toca.call("garrafa", 1, 10)
			_: toca.call("pano", 1, 10)
	c.antes.tarefa = j.tarefa
	c.antes.tarefa_em = j.tarefa_em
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
	b.visible = not j.virou

func _ler_oco(c: Corpo, o: Estado.Oco) -> void:
	var b := c.boneco
	var aqui := Vector2(o.x, o.z)
	c.trilha.receber(Rede.estado.tick, o.x, 0, o.z, o.direcao)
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
			_objetos[bloco] = { estado = o.estado, batidas = o.batidas }
			cenario.mudar_objeto(bloco, o.estado)
			continue
		var v: Dictionary = _objetos[bloco]
		if v.batidas != o.batidas:
			v.batidas = o.batidas
			cenario.esquadrias.bater(bloco)
			som.tocar("batida", movel.centro(), 1, 26)
		if v.estado == o.estado:
			continue
		v.estado = o.estado
		cenario.mudar_objeto(bloco, o.estado)
		var nome: String = (["porta_fecha", "porta_abre", "arromba"] if movel.tipo == "porta" else ["janela", "janela", "vidro", "cacos"])[o.estado]
		var forte := o.estado == 2
		_depois(func() -> void: som.tocar(nome, movel.centro(), 1.3 if forte else 0.9, 34.0 if forte else 16.0))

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
		if c.nova:
			c.nova = false
			c.boneco.rotation.y = p.direcao
		c.boneco.virar(p.direcao, dt)
		if j.tarefa and not c.boneco.ocupado():
			c.boneco.tocar("Consumir" if j.tarefa in [T.COMER, T.BEBER] else "Mexer", 0.8)
		c.boneco.animar(dt)
		if id == Rede.eu:
			aqui = Vector2(p.pos.x, p.pos.z)
			olhar = c.boneco.rotation.y
			hud.tarefa(FAZENDO[j.tarefa], clampf((servidor / Regras.PASSO - j.tarefa_em) / maxf(1, j.tarefa_dura), 0, 1))
			palco.mirar(aqui.x, aqui.y, true, _ultimo.anda() and not entrada.arrastando)
			cenario.atualizar(aqui, Vector2(palco.centro.x, palco.centro.z))
			som.ouvir(aqui.x, aqui.y)
		_pisar(c, j)
	cenario.esquadrias.animar(dt)
	palco.atualizar(dt)
	_mostrar_ocos(dt, t, eu, aqui, olhar)
	som.fundo("mata", 1)
	som.fundo("agua", maxf(0, 1 - aqui.distance_to(Vector2(10, 52.5)) / 17))
	for id: String in _corpos: # depois da câmera, para os nomes acompanharem este quadro
		var c: Corpo = _corpos[id]
		var j: Estado.Jogador = Rede.estado.jogadores.get(id)
		c.etiqueta.visible = j != null and j.vida > 0
		c.etiqueta.modulate.a = 1.0 if j and j.conectado else 0.5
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
		var pos := Vector2(p.pos.x, p.pos.z)
		var d := pos.distance_to(aqui)
		# Só se vê o que o personagem veria: nada atrás de parede, e pouco atrás da nuca.
		var vejo := not eu or not eu.vida or (d < VISTA and (d < NUCA or Regras.entre_angulos(atan2(pos.x - aqui.x, pos.y - aqui.y), olhar) < 1.75) and cenario.terreno.visao_livre(aqui.x, aqui.y, pos.x, pos.y))
		c.visto = float(vejo) if c.nova else clampf(c.visto + (dt * 5 if vejo else -dt * 2.5), 0, 1)
		var b := c.boneco
		b.visible = c.visto > 0.02 and pos.distance_to(centro) < VISTA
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
			b.opacidade(c.visto)
			b.virar(p.direcao, dt * 0.5)
			b.animar(dt)

## Um som de passo a cada distância andada, conforme o chão.
func _pisar(c: Corpo, j: Estado.Jogador) -> void:
	var pos := Vector2(c.boneco.position.x, c.boneco.position.z)
	var d := pos.distance_to(c.pisou)
	c.pisou = pos
	if not j.vida or d > 1 or not j.acao in [A.ANDAR, A.CORRER, A.ANDAR_AGACHADO]:
		return
	c.andou += d
	var correndo := j.acao == A.CORRER
	if c.andou < (1.35 if correndo else 0.78 if j.acao == A.ANDAR else 0.6):
		return
	c.andou = 0
	var nome: String = { moita = "passo_moita", piso = "passo_casa", terra = "passo_terra", grama = "passo_grama" }.get(cenario.solo(pos.x, pos.y), "passo_rua")
	som.tocar(nome, pos, 0.8 if correndo else 0.4 if j.acao == A.ANDAR else 0.12, 20 if correndo else 12, 1.08 if correndo else 0.95)
	if correndo:
		som.tocar("pano", pos, 0.14)

func _arrastar_pes(c: Corpo, pos: Vector2) -> void:
	c.andou += pos.distance_to(c.pisou)
	c.pisou = pos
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
	if v:
		var j := cenario.esquadrias.obter(v.bloco)
		d.append(["Espaço", "passar por cima" if not j else "pular a janela (os cacos cortam)" if _estado(j) == Regras.JANELA.quebrada else "pular a janela"])
	var a := _alvo(eu)
	if a.has("item"):
		d.append(["E", "pegar " + Itens.ITENS[a.item.tipo].nome.to_lower()])
	elif a.has("movel"):
		var r: Estado.Recipiente = Rede.estado.recipientes.get(a.movel.bloco)
		var nome: String = Itens.NOME_MOVEL.get(a.movel.tipo, "móvel").to_lower()
		if not eu.tarefa:
			d.append(["E", "fechar" if hud.mochila.visible and _movel == a.movel else "vasculhar: " + nome if not r else "abrir: " + nome + ("" if r.itens else " (vazio)")])
	elif a.has("porta"):
		var o: Movel = a.porta
		var e := _estado(o)
		if e == 1 and o.tipo == "porta" and Rede.estado.ocos.values().any(func(n: Estado.Oco) -> bool: return n.vivo and o.centro().distance_to(Vector2(n.x, n.z)) < 0.55):
			d.append(["!", "um Oco está no vão da porta"])
		elif e < 2:
			d.append(["E", ("fechar " if e else "abrir ") + ("a porta" if o.tipo == "porta" else "a janela")])
		if o.tipo == "janela" and e == 0:
			d.append(["F", "quebrar o vidro"])
		if o.tipo == "janela" and e == Regras.JANELA.quebrada:
			d.append(["F", "tirar os cacos"])
	hud.dicas(d)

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
		var d := Vector2(i.x - eu.x, i.z - eu.z).length()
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
	var aqui := Vector2(_corpos[Rede.eu].boneco.position.x, _corpos[Rede.eu].boneco.position.z)
	var alvo := Vector2.INF
	if ponto != Vector2.INF:
		alvo = palco.no_mundo(ponto)
	else:
		var perto: float = Itens.arma(eu.tipo_na_mao()).get("alcance", Regras.SOCO.alcance) + 1
		for id: String in _ocos:
			var p := Vector2(_ocos[id].boneco.position.x, _ocos[id].boneco.position.z)
			if _ocos[id].vivo and p.distance_to(aqui) < perto and cenario.terreno.visao_livre(aqui.x, aqui.y, p.x, p.y):
				perto = p.distance_to(aqui)
				alvo = p
		if alvo == Vector2.INF:
			var o := Movel.perto(cenario.terreno, _moveis, aqui.x, aqui.y, eu.direcao, 1.2)
			if o:
				alvo = o.centro()
	Rede.pedir("atacar", { direcao = eu.direcao if alvo == Vector2.INF else atan2(alvo.x - aqui.x, alvo.y - aqui.y) })

## R: próxima arma da mochila; depois da última, mãos livres.
func _trocar_arma() -> void:
	var eu := _eu()
	if not eu or not eu.vida:
		return
	var armas := eu.itens.keys().filter(func(k: String) -> bool: return not Itens.arma(eu.itens[k].tipo).is_empty())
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
		if r.has("perto") and Itens.perto_de_peca(t, r.perto, eu.x, eu.z):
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
		var usados := Rede.estado.mortos.duplicate()
		for j: Estado.Jogador in Rede.estado.jogadores.values():
			if j.vida:
				usados.append(j.personagem)
		livres = Regras.PERSONAGENS.map(func(p: Dictionary) -> String: return p.id).filter(func(id: String) -> bool: return not id in usados)
	hud.morte(eu, livres)
