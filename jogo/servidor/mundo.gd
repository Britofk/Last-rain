class_name Mundo
extends RefCounted
## Um mundo em andamento. Só ele decide movimento, zumbis, dano e itens; dos jogadores chegam apenas intenções (ver "receber").

const TPS := Regras.TPS
## Sem notícias do jogador por este tempo, o personagem para.
const TIQUES_SEM_COMANDO := TPS / 2
## Tempo entre a morte e o corpo se levantar como Oco.
const TIQUES_PARA_VIRAR := 4 * TPS
## Itens soltos no mundo e dentro de um móvel. Passando disso, os do chão mais antigos somem.
const MAXIMO := { chao = 250, movel = 40 }

class Esquiva:
	var dx: float
	var dz: float
	var t := 0.0
	var tipo: int

## O que o servidor sabe de um jogador e os outros não veem.
class Controle:
	var comando := Movimento.Comando.new()
	var tick := 0
	var personagem: Dictionary
	var salto: Movimento.Salto = null
	var travessia: Movimento.Travessia = null
	var esquiva: Esquiva = null
	var pode_pular := 0.0
	var golpe_em := 0.0
	var pode_golpear := 0.0
	var ultimo_golpe := -1e9
	## Posição na sequência de três golpes.
	var serie := 0
	var pode_esquivar := 0.0
	var morreu_em := 0
	var caiu_em := 0
	var cansado := false
	var sangra := 0
	## Barulho feito por uma ação, somado ao dos passos no próximo cálculo.
	var estalo := 0.0
	# Valores exatos; o estado leva só o inteiro.
	var folego := 100.0
	var comida := 100.0
	var agua := 100.0
	## Vida que ainda vai voltar pelo curativo.
	var cura := 0
	## Tiques de enjoo pela água suja.
	var doente := 0
	## O que está fazendo parado; andar, brigar ou apanhar interrompe.
	var pronto := Callable()
	var tarefa_fim := 0
	func ocupado() -> bool:
		return salto != null or travessia != null or esquiva != null

var estado := Estado.new()
var enxame: Enxame
var mapa: Mapa
var terreno: Mapa
## Portas e janelas deste mundo, por bloco.
var moveis := {}
var controles := {}
## O que cada morto que se levantou carrega.
var bolsos := {}
var _lista_moveis: Array[Movel] = []
var _vidas := {}
var _saque := {}
var _proximo_item := 0
var _proximo_jogador := 1

func _init(m: Mapa = null) -> void:
	mapa = m if m else Mapa.carregar()
	terreno = mapa.terreno()
	_lista_moveis = Movel.listar(mapa)
	for r in Itens.recipientes(mapa):
		_saque[r.bloco] = r
	for o in _lista_moveis:
		moveis[o.bloco] = o
		var e := Estado.Objeto.new()
		if o.tipo == "porta" and _entre_comodos(o):
			e.estado = Regras.PORTA.aberta # portas entre cômodos começam abertas
		estado.objetos[o.bloco] = e
		_vidas[o.bloco] = Regras.VIDA_OBJETO[o.tipo]
		o.aplicar(terreno, e.estado)
	enxame = Enxame.new(terreno, moveis)
	enxame.criar = _criar_oco
	enxame.remover = _remover_oco
	enxame.morder = _ferir
	enxame.bater = _bater
	enxame.morreu = _oco_morreu
	enxame.povoar()

func _entre_comodos(o: Movel) -> bool:
	for z in mapa.zonas:
		if z.tipo == "interior" and Mapa.dentro_da_zona(z, o.x, o.z):
			return o.x > z.x and o.z > z.z and o.x < z.x + z.largura - 1 and o.z < z.z + z.fundo - 1
	return false

func _criar_oco(id: String) -> Estado.Oco:
	var o := Estado.Oco.new()
	estado.ocos[id] = o
	return o

func _remover_oco(id: String) -> void:
	estado.ocos.erase(id)

func _oco_morreu(id: String, x: float, z: float) -> void:
	var l: Array = bolsos.get(id, [])
	if not bolsos.has(id):
		l = Itens.sortear("bolsos").map(func(t: String) -> Estado.Item: return Estado.novo_item(t))
	bolsos.erase(id)
	for i: Estado.Item in l:
		_derrubar(i, x, z)

# ---------- entrada e saída ----------

## Devolve o número do jogador, ou uma frase dizendo por que não entrou ("!" na frente).
func entrar(nome: Variant, id_personagem: Variant) -> String:
	var p := Regras.personagem(id_personagem)
	if p.is_empty():
		return "!Escolha um personagem."
	if estado.jogadores.size() >= Regras.MAX_JOGADORES:
		return "!Este mundo já tem quatro jogadores."
	if p.id in ocupados():
		return "!%s já está em uso ou morreu neste mundo." % p.nome
	var j := Estado.Jogador.new()
	j.nome = _limpar_nome(nome)
	if j.nome == "":
		j.nome = p.nome
	_vestir(j, p)
	var id := str(_proximo_jogador)
	_proximo_jogador += 1
	estado.jogadores[id] = j
	controles[id] = _novo_controle(p)
	return id

static func _limpar_nome(n: Variant) -> String:
	if not n is String:
		return ""
	var r := ""
	for c: String in n.substr(0, 200):
		if c.unicode_at(0) >= 32 and not c in "<>[]":
			r += c
	return r.strip_edges().substr(0, Regras.MAX_NOME)

func _novo_controle(p: Dictionary) -> Controle:
	var c := Controle.new()
	c.personagem = p
	c.tick = estado.tick
	return c

## A conexão caiu: o personagem fica guardado por um tempo.
func caiu(id: String) -> void:
	if estado.jogadores.has(id):
		estado.jogadores[id].conectado = false
		controles[id].comando = Movimento.Comando.new()
		controles[id].caiu_em = estado.tick

func voltou(id: String) -> void:
	if estado.jogadores.has(id):
		estado.jogadores[id].conectado = true

## Quem sai deixa as coisas no mundo.
func sair(id: String) -> void:
	var j: Estado.Jogador = estado.jogadores.get(id)
	if not j:
		return
	for k: String in j.itens:
		_derrubar(j.itens[k], j.x, j.z, k)
	estado.jogadores.erase(id)
	controles.erase(id)

## Personagens em uso ou mortos.
func ocupados() -> Array:
	var r := estado.mortos.duplicate()
	for j: Estado.Jogador in estado.jogadores.values():
		if j.vida and not j.personagem in r:
			r.append(j.personagem)
	return r

func _vestir(j: Estado.Jogador, p: Dictionary) -> void:
	var l := _lugar_livre()
	j.x = l.x
	j.z = l.y
	j.y = 0.0
	j.direcao = 0.0
	j.personagem = p.id
	j.vida = p.vida
	j.vida_maxima = p.vida
	j.acao = Regras.Acao.PARADO
	j.virou = false
	j.sangrando = false
	j.escondido = false
	j.doente = false
	j.curando = false
	j.folego = 100
	j.comida = 100
	j.agua = 100
	j.itens.clear()
	j.mao = ""
	j.tarefa = 0
	for t: String in Itens.COMECO[p.id]:
		j.itens[_chave()] = Estado.novo_item(t)

func _lugar_livre() -> Vector2:
	var o := { x = 0.0, z = 0.0, largura = mapa.largura, fundo = mapa.fundo }
	for z in mapa.zonas:
		if z.tipo == "inicio":
			o = z
			break
	for z in int(o.fundo):
		for x in int(o.largura):
			var p := Vector2(o.x + x + 0.5, o.z + z + 0.5)
			if mapa.cabe(p.x, p.y) and estado.jogadores.values().all(func(j: Estado.Jogador) -> bool: return Vector2(j.x, j.z).distance_to(p) > 0.9):
				return p
	return Vector2(o.x + 0.5, o.z + 0.5)

# ---------- pedidos dos jogadores ----------

const PEDIDOS := ["mover", "pular", "esquivar", "atacar", "interagir", "vasculhar", "pegar", "largar", "usar", "fabricar", "renascer"]

## Tudo o que vem de um jogador passa por aqui. Nada em "dados" é confiável.
func receber(id: String, pedido: String, dados: Variant = null) -> void:
	var j: Estado.Jogador = estado.jogadores.get(id)
	if not j or not pedido in PEDIDOS:
		return
	call("_pedido_" + pedido, id, j, controles[id], dados if dados is Dictionary else {})

func _pedido_mover(_id: String, _j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	c.comando = Movimento.validar(dados)
	c.tick = estado.tick

func _pedido_pular(id: String, j: Estado.Jogador, c: Controle, _dados: Dictionary) -> void:
	if not j.vida or c.ocupado() or estado.tick < c.pode_pular:
		return
	var anda := c.comando.anda()
	var v := Movimento.achar_travessia(terreno, j.x, j.z, c.comando.dx if anda else sin(j.direcao), c.comando.dz if anda else cos(j.direcao))
	if v:
		c.travessia = v
		c.estalo = Regras.BARULHO.transpor
		j.travessias = (j.travessias + 1) & 255
		_gastar(c, Regras.FOLEGO.transpor)
		if moveis.has(v.bloco) and moveis[v.bloco].tipo == "janela" and estado.objetos[v.bloco].estado == Regras.JANELA.quebrada and randf() < Regras.CACOS.chance:
			c.sangra = Regras.CACOS.sangra
			_ferir(id, Regras.CACOS.dano)
	elif c.folego >= Regras.FOLEGO.pular:
		c.salto = Movimento.saltar(c.comando, c.personagem.andar, c.personagem.correr)
		_gastar(c, Regras.FOLEGO.pular)

func _pedido_esquivar(_id: String, j: Estado.Jogador, c: Controle, _dados: Dictionary) -> void:
	var tick := estado.tick
	if not j.vida or c.travessia or c.esquiva or tick < c.pode_esquivar or c.folego < Regras.FOLEGO.esquiva:
		return
	# Dois toques no espaço: o primeiro já virou pulo, e a esquiva toma o lugar dele.
	if c.salto:
		c.salto = null
		j.y = 0.0
		_gastar(c, -Regras.FOLEGO.pular)
	var d := Vector2(c.comando.dx, c.comando.dz).normalized()
	var frente := Vector2(sin(j.direcao), cos(j.direcao))
	# Andando, rola para a frente. Parado, recua. No meio da briga, desvia sem dar as costas.
	var ao := d.dot(frente)
	var lado := d.x * frente.y - d.y * frente.x
	var e := Esquiva.new()
	if d == Vector2.ZERO:
		e.tipo = Regras.Desvio.RECUO
		d = -frente
	elif tick - c.ultimo_golpe > Regras.ESQUIVA.briga * TPS or ao > 0.7:
		e.tipo = Regras.Desvio.ROLAR
	else:
		e.tipo = Regras.Desvio.RECUO if ao < -0.7 else Regras.Desvio.ESQUERDA if lado > 0 else Regras.Desvio.DIREITA
	e.dx = d.x
	e.dz = d.y
	c.esquiva = e
	c.pode_esquivar = tick + Regras.ESQUIVA.intervalo * TPS
	c.golpe_em = 0.0
	c.pode_golpear = 0.0
	c.estalo = Regras.BARULHO.esquiva
	j.desvio = e.tipo
	j.esquivas = (j.esquivas + 1) & 255
	_gastar(c, Regras.FOLEGO.esquiva)

func _pedido_atacar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	var tick := estado.tick
	if not j.vida or c.ocupado() or tick < c.pode_golpear:
		return
	var d: Variant = dados.get("direcao")
	if (d is float or d is int) and is_finite(d):
		j.direcao = wrapf(d, -PI, PI)
	c.serie = (c.serie + 1) % 3 if tick - c.ultimo_golpe <= Regras.SOCO.sequencia * TPS else 0
	j.golpe = c.serie
	j.golpes = (j.golpes + 1) & 255
	var arma := Itens.arma(j.tipo_na_mao())
	if not arma.is_empty() and j.golpe != 2:
		j.golpe = 4 if arma.get("ponta", false) else 3
	var g: Dictionary = Regras.EMPURRAO if j.golpe == 2 else Regras.SOCO if arma.is_empty() else arma
	_parar(j, c)
	c.ultimo_golpe = tick
	c.golpe_em = tick + g.atraso * TPS
	c.pode_golpear = tick + g.intervalo * TPS

func _pedido_interagir(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	if not _livre(j, c):
		return
	var o: Movel = moveis.get(dados.get("bloco"))
	if not o or not o.alcanca(terreno, j.x, j.z):
		o = Movel.perto(terreno, _lista_moveis, j.x, j.z, j.direcao)
	if not o:
		return
	var e: Estado.Objeto = estado.objetos[o.bloco]
	if e.estado > Regras.PORTA.aberta: # arrombada ou quebrada não fecha mais
		return
	if e.estado == Regras.PORTA.aberta and o.tipo == "porta" and not _liberar(o):
		return
	j.direcao = atan2(o.x + 0.5 - j.x, o.z + 0.5 - j.z)
	j.gestos = (j.gestos + 1) & 255
	c.estalo = Regras.BARULHO.porta
	_parar(j, c)
	_mudar(o, 0 if e.estado else 1)

func _pedido_vasculhar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	var r: Itens.Recipiente = _saque.get(dados.get("bloco"))
	if not r or not _livre(j, c) or estado.recipientes.has(r.bloco):
		return
	var a := Itens.alcanca_movel(terreno, r.blocos, j.x, j.z)
	if a == Vector2.INF:
		return
	j.direcao = atan2(a.x - j.x, a.y - j.z)
	_comecar(j, c, Regras.Tarefa.VASCULHAR, Regras.DEMORA.vasculhar, _vasculhou.bind(c, r))

func _vasculhou(c: Controle, r: Itens.Recipiente) -> void:
	c.estalo = Regras.BARULHO.vasculhar
	if estado.recipientes.has(r.bloco): # outra pessoa abriu primeiro
		return
	var novo := Estado.Recipiente.new()
	for t in Itens.sortear(r.tabela):
		novo.itens[_chave()] = Estado.novo_item(t)
	estado.recipientes[r.bloco] = novo

## Do móvel (ou do chão, sem "bloco") para a mochila; sem "item", tudo.
func _pedido_pegar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	if not _livre(j, c):
		return
	var do_movel := dados.has("bloco")
	var r := _aberto(j, dados.bloco) if do_movel else null
	if do_movel and not r:
		return
	var de: Dictionary = r.itens if do_movel else estado.chao
	var pegou := false
	for id: Variant in ([dados.item] if dados.has("item") else de.keys()):
		var i: Estado.Item = de.get(id)
		if not i or (not do_movel and not Itens.alcanca_chao(terreno, i.x, i.z, j.x, j.z)) or not _aguenta(j, i.tipo):
			continue
		de.erase(id)
		j.itens[id] = i
		pegou = true
	if pegou:
		j.gestos = (j.gestos + 1) & 255

## Para o móvel, ou para o chão.
func _pedido_largar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	var i: Estado.Item = j.itens.get(dados.get("item"))
	if not i or not _livre(j, c):
		return
	var id: String = dados.item
	var r: Estado.Recipiente = null
	if dados.has("bloco"):
		r = _aberto(j, dados.bloco)
		if not r or r.itens.size() >= MAXIMO.movel:
			return
	if i.tipo == "mochila": # sem ela, o resto precisa caber nos braços
		var resto := j.tipos()
		resto.erase("mochila")
		if Itens.peso(resto) > Itens.carga(c.personagem, resto):
			return
	_tirar(j, id)
	if r:
		r.itens[id] = i
	else:
		_derrubar(i, j.x + sin(j.direcao) * 0.5, j.z + cos(j.direcao) * 0.5, id, Vector2(j.x, j.z))
	j.gestos = (j.gestos + 1) & 255

## Come, bebe, trata a ferida ou empunha.
func _pedido_usar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	var i: Estado.Item = j.itens.get(dados.get("item"))
	if not i or not _livre(j, c):
		return
	var id: String = dados.item
	match Itens.ITENS[i.tipo].tipo:
		"arma": j.mao = "" if j.mao == id else id
		"comida": _comecar(j, c, Regras.Tarefa.COMER, Regras.DEMORA.comer, _usou.bind(j, c, id, i))
		"bebida": _comecar(j, c, Regras.Tarefa.BEBER, Regras.DEMORA.beber, _usou.bind(j, c, id, i))
		"cura":
			if j.vida < j.vida_maxima or c.sangra: # não gasta curativo à toa
				_comecar(j, c, Regras.Tarefa.CURAR, Regras.DEMORA.curar * c.personagem.tratamento, _usou.bind(j, c, id, i))

func _usou(j: Estado.Jogador, c: Controle, id: String, i: Estado.Item) -> void:
	if j.itens.get(id) != i:
		return
	var d: Dictionary = Itens.ITENS[i.tipo]
	c.comida = clampf(c.comida + d.get("comida", 0), 0, 100)
	c.agua = clampf(c.agua + d.get("agua", 0), 0, 100)
	if d.has("vida"):
		c.cura = maxi(c.cura, d.vida)
		c.sangra = 0
	if d.has("doenca"):
		c.doente = d.doenca * TPS
	if i.usos > 1:
		i.usos -= 1
		return
	_tirar(j, id)
	if d.has("sobra"):
		j.itens[_chave()] = Estado.novo_item(d.sobra)

func _pedido_fabricar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	for r: Dictionary in Itens.RECEITAS:
		if dados.get("receita") is String and r.id == dados.receita and _livre(j, c) and not _separar(j, r).is_empty():
			_comecar(j, c, Regras.Tarefa.FABRICAR, r.segundos, _fabricou.bind(j, r))

func _fabricou(j: Estado.Jogador, r: Dictionary) -> void:
	var gasta := _separar(j, r)
	if gasta.is_empty():
		return
	for id in gasta:
		_tirar(j, id)
	if _aguenta(j, r.faz):
		j.itens[_chave()] = Estado.novo_item(r.faz)
	else:
		_derrubar(Estado.novo_item(r.faz), j.x, j.z, "", Vector2(j.x, j.z))

func _pedido_renascer(id: String, j: Estado.Jogador, _c: Controle, dados: Dictionary) -> void:
	var p := Regras.personagem(dados.get("personagem"))
	if p.is_empty() or not j.virou or p.id in ocupados():
		return
	_vestir(j, p)
	controles[id] = _novo_controle(p)

# ---------- passo do mundo ----------

func passo(dt := Regras.PASSO) -> void:
	estado.tick += 1
	var presas: Array[Enxame.Presa] = []
	for id: String in estado.jogadores.keys():
		var j: Estado.Jogador = estado.jogadores[id]
		var c: Controle = controles[id]
		if not j.conectado and estado.tick - c.caiu_em > Regras.SEGUNDOS_PARA_RECONECTAR * TPS:
			sair(id)
		elif j.vida:
			_passo_jogador(id, j, c, dt, presas)
		else:
			_apodrecer(j, c)
	enxame.passo(dt, presas)

func _passo_jogador(id: String, j: Estado.Jogador, c: Controle, dt: float, presas: Array[Enxame.Presa]) -> void:
	var tick := estado.tick
	if tick - c.tick > TIQUES_SEM_COMANDO:
		c.comando = Movimento.Comando.new()
	if c.pronto.is_valid():
		if c.comando.anda() or c.ocupado():
			_parar(j, c)
		elif tick >= c.tarefa_fim:
			var pronto := c.pronto
			_parar(j, c)
			pronto.call()
	var barulho := c.estalo
	var gasto: float = -Regras.FOLEGO.parado
	c.estalo = 0.0
	_viver(id, j, c, dt)
	if not j.vida:
		return
	var moita := mapa.na_moita(j.x, j.z)
	if c.travessia:
		j.acao = Regras.Acao.TRANSPOR
		gasto = 0.0
		if Movimento.passo_travessia(j, c.travessia, dt):
			c.travessia = null
			c.pode_pular = tick + 2
	elif c.esquiva:
		var e := c.esquiva
		var olhar := j.direcao
		j.acao = Regras.Acao.ESQUIVAR
		gasto = 0.0
		Movimento.mover(terreno, j, e.dx, e.dz, Regras.velocidade_esquiva(e.t, e.tipo) * dt)
		j.direcao = atan2(e.dx, e.dz) if e.tipo == Regras.Desvio.ROLAR else olhar
		e.t += dt
		var fim: bool = e.t >= Regras.ESQUIVA.duracao - 1e-6
		j.y = 0.0 if fim or e.tipo == Regras.Desvio.ROLAR else 0.2 * maxf(0.0, sin(PI * e.t / 0.45))
		if fim:
			c.esquiva = null
	elif c.salto:
		j.acao = Regras.Acao.PULAR
		gasto = 0.0
		if Movimento.passo_salto(terreno, j, c.salto, dt):
			c.salto = null
			c.pode_pular = tick + 4
			barulho = Regras.BARULHO.pular
	else:
		var golpeando := tick < c.pode_golpear - 3
		var direcao := j.direcao
		var agachar := c.comando.agachar
		var correr := c.comando.correr and not c.cansado and not golpeando
		var vel: float = c.personagem.correr * (0.6 if moita else 1.0) if correr else 0.8 if golpeando else Regras.AGACHADO_VELOCIDADE if agachar else 1.1 if moita else c.personagem.andar
		var andou := Movimento.mover(terreno, j, c.comando.dx, c.comando.dz, vel * dt)
		if golpeando:
			j.direcao = direcao # continua virado para o golpe
		if agachar:
			j.acao = Regras.Acao.ANDAR_AGACHADO if andou else Regras.Acao.AGACHADO
		else:
			j.acao = Regras.Acao.PARADO if not andou else Regras.Acao.CORRER if correr else Regras.Acao.ANDAR
		if andou:
			barulho = maxf(barulho, Regras.BARULHO.agachado if agachar else Regras.BARULHO.correr if correr else Regras.BARULHO.moita if moita else Regras.BARULHO.andar)
			gasto = Regras.FOLEGO.correr if correr else -Regras.FOLEGO.andando
	if c.golpe_em and tick >= c.golpe_em:
		c.golpe_em = 0.0
		_golpear(j, c)
		barulho = maxf(barulho, Regras.BARULHO.golpe)
	if c.comida < Regras.CORPO.baixo or c.agua < Regras.CORPO.baixo:
		gasto *= 0.5 if gasto < 0 else 1.3
	_gastar(c, gasto * dt)
	j.folego = roundi(c.folego)
	j.escondido = moita and j.acao in [Regras.Acao.PARADO, Regras.Acao.AGACHADO, Regras.Acao.ANDAR_AGACHADO] and tick >= c.pode_golpear
	if c.sangra and tick % TPS == 0:
		c.sangra -= 1
		_perder(id, j, 1)
		if not j.vida:
			return
	j.sangrando = c.sangra > 0
	var p := Enxame.Presa.new()
	p.id = id
	p.x = j.x
	p.z = j.z
	p.y = j.y
	p.livre = c.esquiva != null and c.esquiva.t <= Regras.ESQUIVA.livre
	p.barulho = barulho * c.personagem.barulho
	p.visivel = Regras.VISIVEL.na_moita if j.escondido else Regras.VISIVEL.agachado if c.comando.agachar or moita else Regras.VISIVEL.em_pe
	presas.append(p)

func _golpear(j: Estado.Jogador, c: Controle) -> void:
	var forca := 0.5 + 0.5 * minf(1.0, c.folego / 50.0) # cansado, bate mais fraco
	var arma := Itens.arma(j.tipo_na_mao()) if j.golpe > 2 else {}
	_gastar(c, arma.get("folego", Regras.FOLEGO.golpe))
	var g: Dictionary = (Regras.EMPURRAO if j.golpe == 2 else Regras.SOCO if arma.is_empty() else arma).duplicate()
	g.derruba = j.golpe == 2
	g.dano *= forca
	var acertou := enxame.golpear(j.x, j.z, j.direcao, g) > 0 or _quebrar(j, arma.get("quebra", Regras.SOCO.quebra))
	if not arma.is_empty() and acertou:
		_desgastar(j)

## Perde vida aos poucos, sem a reação de um golpe, a não ser que morra.
func _perder(id: String, j: Estado.Jogador, quanto: int) -> void:
	if j.vida <= quanto:
		_ferir(id, quanto)
	else:
		j.vida -= quanto

func _ferir(id: String, dano: int) -> void:
	var j: Estado.Jogador = estado.jogadores.get(id)
	if not j or not j.vida:
		return
	var c: Controle = controles[id]
	j.vida = maxi(0, j.vida - dano)
	j.feridas = (j.feridas + 1) & 255
	_parar(j, c)
	if j.vida:
		return
	j.acao = Regras.Acao.PARADO
	j.y = 0.0
	j.escondido = false
	j.sangrando = false
	c.salto = null
	c.esquiva = null
	c.sangra = 0
	if c.travessia: # morreu em cima da cerca: cai do lado mais perto
		var v := c.travessia
		var fim := v.t > v.duracao / 2
		j.x = v.x1 if fim else v.x0
		j.z = v.z1 if fim else v.z0
		c.travessia = null
	c.morreu_em = estado.tick
	# A morte é permanente. Se todos os personagens já caíram, a lista recomeça para ninguém ficar de fora.
	if not j.personagem in estado.mortos:
		estado.mortos.append(j.personagem)
	if ocupados().size() >= Regras.PERSONAGENS.size():
		estado.mortos.clear()

## Fome, sede, enjoo e curativo.
func _viver(id: String, j: Estado.Jogador, c: Controle, dt: float) -> void:
	var corpo := Regras.CORPO
	var esforco: float = corpo.correndo if j.acao == Regras.Acao.CORRER else 1.0
	c.comida = maxf(0.0, c.comida - corpo.fome * esforco * dt)
	c.agua = maxf(0.0, c.agua - corpo.sede * esforco * dt)
	j.comida = ceili(c.comida)
	j.agua = ceili(c.agua)
	var perde := 0
	if c.doente:
		c.doente -= 1
		perde += int(_cada(corpo.doente))
	perde += int(c.comida == 0.0 and _cada(corpo.sem_comida))
	perde += int(c.agua == 0.0 and _cada(corpo.sem_agua))
	if perde:
		_perder(id, j, perde)
	if not j.vida:
		return
	if j.vida >= j.vida_maxima:
		c.cura = 0
	elif c.cura > 0:
		if _cada(corpo.cura):
			j.vida += 1
			c.cura -= 1
	elif not c.doente and not c.sangra and c.comida > corpo.bem and c.agua > corpo.bem and _cada(corpo.volta):
		j.vida += 1
	j.doente = c.doente > 0
	j.curando = c.cura > 0

func _cada(segundos: float) -> bool:
	return estado.tick % roundi(segundos * TPS) == 0

## O corpo de quem morreu se levanta como Oco, com a mesma aparência e os mesmos itens.
func _apodrecer(j: Estado.Jogador, c: Controle) -> void:
	if j.virou or estado.tick - c.morreu_em < TIQUES_PARA_VIRAR:
		return
	j.virou = true
	var id := enxame.por(Regras.Oco.COMUM, j.x, j.z, j.personagem)
	bolsos[id] = j.itens.values()
	j.itens.clear()
	j.mao = ""

func _gastar(c: Controle, quanto: float) -> void:
	c.folego = clampf(c.folego - quanto, 0, 100)
	if c.folego <= 0:
		c.cansado = true
	elif c.folego >= Regras.FOLEGO.recuperado:
		c.cansado = false

# ---------- tarefas e itens ----------

## Vivo e com as mãos livres.
func _livre(j: Estado.Jogador, c: Controle) -> bool:
	return j.vida > 0 and not c.ocupado()

func _comecar(j: Estado.Jogador, c: Controle, tarefa: int, segundos: float, pronto: Callable) -> void:
	c.comando = Movimento.comando(0, 0, false, c.comando.agachar)
	c.pronto = pronto
	j.tarefa = tarefa
	j.tarefa_dura = roundi(segundos * TPS)
	j.tarefa_em = estado.tick
	c.tarefa_fim = estado.tick + j.tarefa_dura

func _parar(j: Estado.Jogador, c: Controle) -> void:
	c.pronto = Callable()
	j.tarefa = Regras.Tarefa.NENHUMA

func _chave() -> String:
	_proximo_item += 1
	return "i%d" % _proximo_item

func _aguenta(j: Estado.Jogador, tipo: String) -> bool:
	var l := j.tipos() + [tipo]
	return Itens.peso(l) <= Itens.carga(Regras.personagem(j.personagem), l)

## Móvel já vasculhado, se a mão chega nele.
func _aberto(j: Estado.Jogador, bloco: Variant) -> Estado.Recipiente:
	var r: Itens.Recipiente = _saque.get(bloco)
	return estado.recipientes.get(r.bloco) if r and Itens.alcanca_movel(terreno, r.blocos, j.x, j.z) != Vector2.INF else null

## Chaves dos itens que a receita gasta (os mais usados primeiro), ou nada se falta algum ou o lugar não serve.
func _separar(j: Estado.Jogador, receita: Dictionary) -> Array[String]:
	var r: Array[String] = []
	if receita.has("perto") and not Itens.perto_de_peca(terreno, receita.perto, j.x, j.z):
		return r
	for tipo: String in receita.usa:
		var l := j.itens.keys().filter(func(k: String) -> bool: return j.itens[k].tipo == tipo)
		if l.size() < receita.usa[tipo]:
			return []
		l.sort_custom(func(a: String, b: String) -> bool: return j.itens[a].usos < j.itens[b].usos)
		r.append_array(l.slice(0, receita.usa[tipo]))
	return r

func _tirar(j: Estado.Jogador, id: String) -> void:
	j.itens.erase(id)
	if j.mao == id:
		j.mao = ""

## Põe um item no chão, sem atravessar parede. "de": quem larga; precisa continuar ao alcance dele.
func _derrubar(i: Estado.Item, x: float, z: float, id := "", de := Vector2.INF) -> void:
	var serve := func(p: Vector2) -> bool: return terreno.cabe(p.x, p.y, 0.1) and (de == Vector2.INF or Itens.alcanca_chao(terreno, p.x, p.y, de.x, de.y))
	var p := Vector2(x, z) + Vector2.from_angle(randf() * TAU) * 0.3
	if not serve.call(p):
		p = Vector2(x, z)
		if de != Vector2.INF and not serve.call(p):
			p = de
	i.x = p.x
	i.z = p.y
	estado.chao[id if id else _chave()] = i
	if estado.chao.size() > MAXIMO.chao:
		estado.chao.erase(estado.chao.keys()[0])

func _desgastar(j: Estado.Jogador) -> void:
	var i: Estado.Item = j.itens.get(j.mao)
	if not i:
		return
	if i.usos > 1:
		i.usos -= 1
		return
	_tirar(j, j.mao)
	j.quebras = (j.quebras + 1) & 255

# ---------- portas e janelas ----------

## Antes de fechar a porta, quem está no vão dá um passo para o lado. Um Oco no vão não deixa fechar.
func _liberar(o: Movel) -> bool:
	if enxame.ocupa(o.x + 0.5, o.z + 0.5, 0.55):
		return false
	var saidas := []
	for id: String in estado.jogadores:
		var j: Estado.Jogador = estado.jogadores[id]
		var s := Vector2.INF if j.virou else o.sair_do_vao(j.x, j.z, j.direcao)
		if s == Vector2.INF:
			continue
		if not _livre(j, controles[id]) or not terreno.cabe(s.x, s.y):
			return false
		saidas.append([j, s])
	for s: Array in saidas:
		s[0].x = s[1].x
		s[0].z = s[1].y
	return true

func _mudar(o: Movel, novo: int) -> void:
	estado.objetos[o.bloco].estado = novo
	o.aplicar(terreno, novo)
	enxame.terreno_mudou()

## Pancada em porta ou janela fechada, de jogador ou de Oco.
func _bater(bloco: int, dano: float) -> void:
	var o: Movel = moveis.get(bloco)
	if not o or estado.objetos[bloco].estado != 0:
		return
	_vidas[bloco] -= dano
	var quebrou: bool = _vidas[bloco] <= 0
	var e: Estado.Objeto = estado.objetos[bloco]
	e.batidas = (e.batidas + 1) & 255
	if quebrou:
		_mudar(o, Regras.PORTA.arrombada if o.tipo == "porta" else Regras.JANELA.quebrada)
	enxame.barulho(o.x + 0.5, o.z + 0.5, Regras.BARULHO.vidro if quebrou and o.tipo == "janela" else Regras.BARULHO.batida)

## Golpe que não acertou ninguém: quebra o vidro, tira os cacos ou bate na porta.
func _quebrar(j: Estado.Jogador, forca: float) -> bool:
	var o := Movel.perto(terreno, _lista_moveis, j.x, j.z, j.direcao, 1.2)
	if not o or Regras.entre_angulos(atan2(o.x + 0.5 - j.x, o.z + 0.5 - j.z), j.direcao) > 1:
		return false
	var e: Estado.Objeto = estado.objetos[o.bloco]
	if o.tipo == "janela" and e.estado == Regras.JANELA.quebrada:
		_mudar(o, Regras.JANELA.limpa)
		enxame.barulho(j.x, j.z, Regras.BARULHO.cacos)
	elif e.estado == 0:
		_bater(o.bloco, forca)
	else:
		return false
	return true
