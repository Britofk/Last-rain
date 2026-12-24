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
	## De quem é o personagem, para devolver a quem volta outro dia.
	var dono := ""
	## O que está fazendo parado; andar, brigar ou apanhar interrompe.
	var pronto := Callable()
	var tarefa_fim := 0
	## Raio do barulho que a tarefa faz a cada segundo.
	var batuque := 0.0
	## Tique em que começou a puxar a corda ou a firmar a mira; 0 sem mirar.
	var mira_em := 0
	## Último aviso de direção da mira.
	var mirou_em := 0
	func ocupado() -> bool:
		return salto != null or travessia != null or esquiva != null

var estado := Estado.new()
var enxame: Enxame
var tiros: Tiros
var mapa: Mapa
var terreno: Mapa
## Portas e janelas deste mundo, por bloco.
var moveis := {}
var controles := {}
## O que cada morto que se levantou carrega.
var bolsos := {}
var _lista_moveis: Array[Movel] = []
var _vidas := {}
## Bloco -> vida de cada tábua, da primeira à última pregada.
var _tabuas := {}
## Tudo o que os Ocos podem derrubar: portas, janelas e construções.
var _quebraveis := {}
## Personagens de quem saiu, à espera: dono -> { jogador, controle }.
var ausentes := {}
## Alguém já jogou aqui? Mundo sem ninguém não vale a pena guardar.
var habitado := false
## Hora exata; o estado leva só os minutos inteiros.
var minutos: float = Regras.RELOGIO.comeca
var _chuva := 0.0
var _chuva_alvo := 0.0
## Quando o tempo muda, em minutos.
var _muda_em := 0.0
var _hora_da_horda := -1
var _luzes: Array[Vector2] = []
var _fogueiras: Array[Vector2] = []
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
		_quebraveis[o.bloco] = o
		var e := Estado.Objeto.new()
		if o.tipo == "porta" and _entre_comodos(o):
			e.estado = Regras.PORTA.aberta # portas entre cômodos começam abertas
		estado.objetos[o.bloco] = e
		_vidas[o.bloco] = Regras.VIDA_OBJETO[o.tipo]
		o.aplicar(terreno, e.estado)
	enxame = Enxame.new(terreno, _quebraveis)
	enxame.criar = _criar_oco
	enxame.remover = _remover_oco
	enxame.morder = _ferir
	enxame.bater = _bater
	enxame.morreu = _oco_morreu
	tiros = Tiros.new(estado, terreno, enxame)
	tiros.derrubar = _derrubar
	tiros.vidro = _estilhacar
	tiros.bater = func(x: float, z: float) -> void: enxame.barulho(x, z, Regras.BARULHO.andar)
	enxame.povoar()
	_muda_em = minutos + randf_range(3, 7) * 60
	for i in mapa.camadas.moveis.size():
		var tipo := mapa.tipo("moveis", i % mapa.largura, i / mapa.largura)
		if tipo in ["poste", "fogueira"]:
			(_luzes if tipo == "poste" else _fogueiras).append(Vector2(i % mapa.largura + 0.5, i / mapa.largura + 0.5))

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
	for i: Estado.Item in l + tiros.soltar(id):
		_derrubar(i, x, z)

# ---------- entrada e saída ----------

## Devolve o número do jogador, ou uma frase dizendo por que não entrou ("!" na frente).
## "dono" identifica a pessoa entre um dia e outro: quem já tem personagem guardado volta com ele.
func entrar(nome: Variant, id_personagem: Variant, dono := "") -> String:
	if not dono:
		dono = dono_de(nome)
	for c: Controle in controles.values():
		if dono and c.dono == dono:
			var id: String = controles.find_key(c)
			if not estado.jogadores[id].conectado: # o jogo dele fechou e abriu de novo
				voltou(id)
				return id
			return "!Já há alguém com esse nome neste mundo. Escolha outro nome."
	if ausentes.has(dono) and estado.jogadores.size() < Regras.MAX_JOGADORES:
		return _acordar(nome, dono)
	var p := Regras.personagem(id_personagem)
	if p.is_empty():
		return "!Escolha um personagem."
	if estado.jogadores.size() >= Regras.MAX_JOGADORES:
		return "!Este mundo já tem quatro jogadores."
	var j := Estado.Jogador.new()
	j.nome = _limpar_nome(nome)
	if j.nome == "":
		j.nome = p.nome
		dono = p.nome.to_lower()
	_vestir(j, p)
	var id := str(_proximo_jogador)
	_proximo_jogador += 1
	estado.jogadores[id] = j
	habitado = true
	controles[id] = _novo_controle(p, dono)
	return id

static func dono_de(nome: Variant) -> String:
	return _limpar_nome(nome).to_lower()

## Devolve o personagem guardado, do jeito e no lugar em que ficou.
func _acordar(nome: Variant, dono: String) -> String:
	var f: Dictionary = ausentes[dono]
	ausentes.erase(dono)
	var j: Estado.Jogador = Estado.de_ficha(Estado.Jogador.new(), f.jogador)
	var c := _novo_controle(Regras.personagem(j.personagem), dono)
	for campo: String in CONTROLE_GUARDADO:
		c.set(campo, f.controle.get(campo, c.get(campo)))
	j.nome = _limpar_nome(nome) if _limpar_nome(nome) else j.nome
	j.conectado = true
	if not terreno.cabe(j.x, j.z):
		var l := _lugar_livre()
		j.x = l.x
		j.z = l.y
	var id := str(_proximo_jogador)
	_proximo_jogador += 1
	estado.jogadores[id] = j
	habitado = true
	controles[id] = c
	return id

const CONTROLE_GUARDADO := ["folego", "comida", "agua", "cura", "doente", "sangra", "cansado"]

func _ficha(j: Estado.Jogador, c: Controle) -> Dictionary:
	var f := { jogador = Estado.em_ficha(j), controle = {} }
	for campo: String in CONTROLE_GUARDADO:
		f.controle[campo] = c.get(campo)
	f.jogador.merge({ y = 0.0, acao = Regras.Acao.PARADO, tarefa = 0, escondido = false, mirando = false, forca = 0, usando = "" }, true)
	if c.travessia: # no meio da cerca: vale o outro lado
		f.jogador.x = c.travessia.x1
		f.jogador.z = c.travessia.z1
	return f

static func _limpar_nome(n: Variant) -> String:
	if not n is String:
		return ""
	var r := ""
	for c: String in n.substr(0, 200):
		if c.unicode_at(0) >= 32 and not c in "<>[]":
			r += c
	return r.strip_edges().substr(0, Regras.MAX_NOME)

func _novo_controle(p: Dictionary, dono: String) -> Controle:
	var c := Controle.new()
	c.dono = dono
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

## O personagem de quem sai fica guardado, com o que carrega.
func sair(id: String) -> void:
	var j: Estado.Jogador = estado.jogadores.get(id)
	if not j:
		return
	if j.vida:
		ausentes[controles[id].dono] = _ficha(j, controles[id])
	elif not j.virou:
		_levantar(j)
	estado.jogadores.erase(id)
	controles.erase(id)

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
	j.mirando = false
	j.forca = 0
	j.luz = false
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

const PEDIDOS := ["mover", "pular", "esquivar", "atacar", "interagir", "vasculhar", "pegar", "largar", "usar", "fabricar", "renascer", "pregar", "despregar", "lanterna", "mirar", "baixar", "atirar", "recarregar"]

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
	if not j.vida or c.ocupado() or estado.tick < c.pode_pular or terreno.junto_da_escada(j.x, j.z):
		return
	var anda := c.comando.anda()
	var v := Movimento.achar_travessia(terreno, j.x, j.z, c.comando.dx if anda else sin(j.direcao), c.comando.dz if anda else cos(j.direcao))
	if v and terreno.junto_da_escada(v.x1, v.z1):
		return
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
	var atira := not Tiro.arma(j.tipo_na_mao()).is_empty()
	c.serie = 2 if atira else (c.serie + 1) % 3 if tick - c.ultimo_golpe <= Regras.SOCO.sequencia * TPS else 0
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
	if o.tabuas or e.estado > Regras.PORTA.aberta: # arrombada ou quebrada não fecha mais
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
		var pente: int = Tiro.arma(t).get("pente", 0)
		novo.itens[_chave()] = Estado.novo_item(t, randi_range(0, pente) if pente else -1) # arma achada raramente está cheia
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
		"arma", "tiro":
			_parar(j, c)
			j.mao = "" if j.mao == id else id
		"comida": _consumir(j, c, Regras.Tarefa.COMER, Regras.DEMORA.comer, id, i)
		"bebida": _consumir(j, c, Regras.Tarefa.BEBER, Regras.DEMORA.beber, id, i)
		"cura":
			if j.vida < j.vida_maxima or c.sangra: # não gasta curativo à toa
				_comecar(j, c, Regras.Tarefa.CURAR, Regras.DEMORA.curar * c.personagem.tratamento, _usou.bind(j, c, id, i))
		"luz": j.luz = not j.luz and i.usos > 0
		"pilha":
			var l := _lanterna(j)
			if l and l.usos < Itens.usos("lanterna"):
				l.usos = Itens.usos("lanterna")
				_tirar(j, id)
				j.gestos = (j.gestos + 1) & 255

func _consumir(j: Estado.Jogador, c: Controle, tarefa: int, segundos: float, id: String, i: Estado.Item) -> void:
	_comecar(j, c, tarefa, segundos, _usou.bind(j, c, id, i))
	j.usando = i.tipo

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
		if dados.get("receita") is String and r.id == dados.receita and _livre(j, c) and _separar(j, r) != null and (not r.has("constroi") or _lugar_vago(j) >= 0):
			_comecar(j, c, Regras.Tarefa.CONSTRUIR if r.has("constroi") else Regras.Tarefa.FABRICAR, r.segundos / (c.personagem.get("constroi", 1.0) if r.has("constroi") else 1.0), _fabricou.bind(j, r), r.get("barulho", 0.0))

func _fabricou(j: Estado.Jogador, r: Dictionary) -> void:
	var gasta: Variant = _separar(j, r)
	if gasta == null:
		return
	if r.has("constroi"):
		var bloco := _lugar_vago(j)
		if bloco < 0:
			return
		_erguer(bloco, r.constroi)
		for i in int(r.get("pregos", 0)):
			_gastar_item(j, _com(j, "pregos"))
	for id: String in gasta:
		_tirar(j, id)
	if r.has("com"):
		_gastar_item(j, _com(j, r.com))
	if r.has("faz"):
		for i: int in r.get("quantos", 1):
			_receber_item(j, r.faz)

func _pedido_renascer(id: String, j: Estado.Jogador, _c: Controle, dados: Dictionary) -> void:
	var p := Regras.personagem(dados.get("personagem"))
	if p.is_empty() or not j.virou:
		return
	_vestir(j, p)
	controles[id] = _novo_controle(p, controles[id].dono)

## Bloco à frente onde cabe uma construção, sem ninguém em cima; ou -1.
func _lugar_vago(j: Estado.Jogador) -> int:
	var bloco := Itens.lugar_para_construir(terreno, j.x, j.z, j.direcao)
	var meio := Vector2(bloco % mapa.largura + 0.5, bloco / mapa.largura + 0.5)
	if bloco < 0 or enxame.ocupa(meio.x, meio.y, 0.9) or estado.jogadores.values().any(func(k: Estado.Jogador) -> bool: return not k.virou and maxf(absf(k.x - meio.x), absf(k.z - meio.y)) < 0.5 + Regras.RAIO_CORPO):
		return -1
	return bloco

func _erguer(bloco: int, tipo: String) -> void:
	var e := Estado.Construcao.new()
	e.tipo = tipo
	estado.construcoes[bloco] = e
	_vidas[bloco] = Regras.VIDA_OBJETO[tipo]
	_montar_construcao(bloco)
	if tipo == "bau":
		estado.recipientes[bloco] = Estado.Recipiente.new()

## O que não vai no estado: colisão, luz e alcance.
func _montar_construcao(bloco: int) -> void:
	var tipo: String = estado.construcoes[bloco].tipo
	var o := Movel.new()
	o.bloco = bloco
	o.x = bloco % mapa.largura
	o.z = bloco / mapa.largura
	o.tipo = tipo
	_quebraveis[bloco] = o
	terreno.construir(bloco, tipo)
	if tipo == "bau":
		_saque[bloco] = Itens.novo_bau(bloco, mapa.largura)
	else:
		_fogueiras.append(o.centro())
	enxame.terreno_mudou(bloco)

## Desmonta ou quebra. O que havia dentro fica no chão.
func _demolir(bloco: int) -> void:
	var o: Movel = _quebraveis[bloco]
	terreno.demolir(bloco)
	_quebraveis.erase(bloco)
	_vidas.erase(bloco)
	_saque.erase(bloco)
	_fogueiras.erase(o.centro())
	estado.construcoes.erase(bloco)
	if estado.recipientes.has(bloco):
		var r: Estado.Recipiente = estado.recipientes[bloco]
		estado.recipientes.erase(bloco)
		for id: String in r.itens:
			_derrubar(r.itens[id], o.x + 0.5, o.z + 0.5, id)
	enxame.terreno_mudou(bloco)

## Prega uma tábua na porta ou janela: gasta madeira e pregos, e precisa de martelo.
func _pedido_pregar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	var o := _ao_lado(j, c, dados)
	if o and _pode_pregar(j, o):
		_comecar(j, c, Regras.Tarefa.PREGAR, Regras.DEMORA.pregar / c.personagem.get("constroi", 1.0), _pregou.bind(j, c, o), Regras.BARULHO.martelo)

func _pregou(j: Estado.Jogador, c: Controle, o: Movel) -> void:
	if not _pode_pregar(j, o) or not _liberar(o):
		return
	_tirar(j, _com(j, "madeira"))
	for i in Regras.TABUAS.pregos:
		_gastar_item(j, _com(j, "pregos"))
	_tabuas.get_or_add(o.bloco, []).append(Regras.TABUAS.vida * c.personagem.get("constroi", 1.0))
	_mudar(o, estado.objetos[o.bloco].estado)

func _pode_pregar(j: Estado.Jogador, o: Movel) -> bool:
	return o.aceita_tabua(estado.objetos[o.bloco].estado) and _com(j, "martelo") and _com(j, "madeira") and _pregos(j) >= Regras.TABUAS.pregos

func _pregos(j: Estado.Jogador) -> int:
	var n := 0
	for i: Estado.Item in j.itens.values():
		n += i.usos if i.tipo == "pregos" else 0
	return n

## Tira a última tábua. Se ela ainda presta, volta a ser madeira.
func _pedido_despregar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	var feita: Variant = dados.get("bloco")
	if feita is int and estado.construcoes.has(feita):
		if _livre(j, c) and Itens.alcanca_movel(terreno, PackedInt32Array([feita]), j.x, j.z) != Vector2.INF:
			_comecar(j, c, Regras.Tarefa.DESPREGAR, Regras.DEMORA.despregar, _desmontou.bind(j, feita), Regras.BARULHO.porta)
		return
	var o := _ao_lado(j, c, dados)
	if o and o.tabuas and _com(j, "martelo"):
		_comecar(j, c, Regras.Tarefa.DESPREGAR, Regras.DEMORA.despregar, _despregou.bind(j, o), Regras.BARULHO.porta)

func _desmontou(j: Estado.Jogador, bloco: int) -> void:
	if estado.construcoes.has(bloco):
		var volta := 2 if estado.construcoes[bloco].tipo == "bau" else 1
		_demolir(bloco)
		for i in volta:
			_receber_item(j, "madeira")

func _despregou(j: Estado.Jogador, o: Movel) -> void:
	if not o.tabuas:
		return
	var vida: float = _tabuas[o.bloco].pop_back()
	_mudar(o, estado.objetos[o.bloco].estado)
	if vida >= Regras.TABUAS.vida / 2:
		_receber_item(j, "madeira")

## Porta ou janela do pedido, se a mão chega nela.
func _ao_lado(j: Estado.Jogador, c: Controle, dados: Dictionary) -> Movel:
	var o: Movel = moveis.get(dados.get("bloco"))
	if not o or not _livre(j, c) or not o.alcanca(terreno, j.x, j.z):
		return null
	j.direcao = atan2(o.x + 0.5 - j.x, o.z + 0.5 - j.z)
	return o

func _pedido_lanterna(_id: String, j: Estado.Jogador, _c: Controle, _dados: Dictionary) -> void:
	var l := _lanterna(j)
	j.luz = j.vida > 0 and not j.luz and l != null and l.usos > 0

## A lanterna com mais bateria.
func _lanterna(j: Estado.Jogador) -> Estado.Item:
	var r: Estado.Item = null
	for i: Estado.Item in j.itens.values():
		if i.tipo == "lanterna" and (not r or i.usos > r.usos):
			r = i
	return r

# ---------- atirar ----------

static func _angulo(v: Variant, senao: float) -> float:
	return wrapf(v, -PI, PI) if (v is float or v is int) and is_finite(v) else senao

## Começa a puxar a corda ou a firmar a mira e, daí em diante, só muda a direção.
func _pedido_mirar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	if not j.mirando:
		if not _livre(j, c) or estado.tick < c.pode_golpear or not _pronta(j):
			return
		_parar(j, c)
		j.mirando = true
		j.forca = 0
		c.mira_em = estado.tick
	j.direcao = _angulo(dados.get("direcao"), j.direcao)
	c.mirou_em = estado.tick

func _pedido_baixar(_id: String, j: Estado.Jogador, _c: Controle, _dados: Dictionary) -> void:
	_baixar(j)

func _baixar(j: Estado.Jogador) -> void:
	j.mirando = false
	j.forca = 0

## Há com o que atirar agora?
func _pronta(j: Estado.Jogador) -> bool:
	var a := Tiro.arma(j.tipo_na_mao())
	return not a.is_empty() and (j.itens[j.mao].usos > 0 if a.has("pente") else _com(j, a.municao) != "")

func _pedido_atirar(_id: String, j: Estado.Jogador, c: Controle, dados: Dictionary) -> void:
	if not j.mirando or not _pronta(j):
		return
	var tipo := j.tipo_na_mao()
	var a := Tiro.arma(tipo)
	j.direcao = _angulo(dados.get("direcao"), j.direcao)
	var forca := _forca(j, c)
	_baixar(j)
	if not a.has("pente") and forca < Tiro.MINIMO: # a corda mal saiu do lugar
		return
	if a.has("pente"):
		j.itens[j.mao].usos -= 1
	else:
		_tirar(j, _com(j, a.municao))
		_desgastar(j)
	j.tiros = (j.tiros + 1) & 255
	c.ultimo_golpe = estado.tick
	c.pode_golpear = estado.tick + a.intervalo * TPS
	c.estalo = a.barulho
	enxame.barulho(j.x, j.z, a.barulho)
	tiros.atirar(tipo, j.x, j.z, j.direcao + randf_range(-1, 1) * Tiro.desvio(a, forca, c.comando.anda()), forca)

func _forca(j: Estado.Jogador, c: Controle) -> float:
	return Tiro.forca(Tiro.arma(j.tipo_na_mao()), (estado.tick - c.mira_em) * Regras.PASSO, c.cansado)

func _pedido_recarregar(_id: String, j: Estado.Jogador, c: Controle, _dados: Dictionary) -> void:
	if _livre(j, c) and j.tarefa != Regras.Tarefa.RECARREGAR and estado.tick >= c.pode_golpear:
		_recarregar(j, c)

func _recarregar(j: Estado.Jogador, c: Controle) -> void:
	var a := Tiro.arma(j.tipo_na_mao())
	if not a.has("pente") or j.itens[j.mao].usos >= a.pente or not _com(j, a.municao):
		return
	_baixar(j)
	var andando := c.comando
	_comecar(j, c, Regras.Tarefa.RECARREGAR, a.recarga, _recarregou.bind(j, c, j.mao))
	c.comando = andando # recarrega andando

func _recarregou(j: Estado.Jogador, c: Controle, id: String) -> void:
	var i: Estado.Item = j.itens.get(id)
	if not i or j.mao != id:
		return
	var a := Tiro.arma(i.tipo)
	var falta: int = 1 if a.get("uma_a_uma", false) else a.pente - i.usos
	while falta > 0 and _com(j, a.municao):
		_gastar_item(j, _com(j, a.municao))
		i.usos += 1
		falta -= 1
	c.estalo = Regras.BARULHO.vasculhar
	if a.get("uma_a_uma", false):
		_recarregar(j, c)

func _estilhacar(bloco: int) -> void:
	if moveis.has(bloco) and terreno.vidro[bloco]:
		_bater(bloco, Regras.VIDA_OBJETO.janela)

# ---------- passo do mundo ----------

func passo(dt := Regras.PASSO) -> void:
	estado.tick += 1
	_passo_tempo(dt)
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
	_passo_horda(presas)
	tiros.passo(dt)
	enxame.passo(dt, presas)

## Relógio, chuva e o efeito dos dois sobre os Ocos.
func _passo_tempo(dt: float) -> void:
	minutos += Regras.MINUTOS_POR_SEGUNDO * dt
	if minutos >= _muda_em:
		_chuva_alvo = 0.0 if _chuva_alvo else randf_range(0.6, 1)
		var horas: Array = Regras.CLIMA.chuva if _chuva_alvo else Regras.CLIMA.seco
		_muda_em = minutos + randf_range(horas[0], horas[1]) * 60
	_chuva = move_toward(_chuva, _chuva_alvo, dt / Regras.CLIMA.vira)
	estado.minutos = int(minutos)
	estado.chuva = roundi(_chuva * 100)
	var noite := 1 - Regras.claridade(minutos)
	enxame.velocidade = lerpf(1, Regras.NA_CHUVA.velocidade, _chuva) * lerpf(1, Regras.NA_NOITE.velocidade, noite)
	enxame.ouvidos = lerpf(1, Regras.NA_CHUVA.ouvidos, _chuva) * lerpf(1, Regras.NA_NOITE.ouvidos, noite)
	enxame.visao = lerpf(1, Regras.NA_NOITE.visao, noite)
	enxame.bando = lerpf(0.4, Regras.NA_CHUVA.bando, _chuva)

## Três vezes por noite, um bando vem na direção de alguém.
func _passo_horda(presas: Array[Enxame.Presa]) -> void:
	var h := int(Regras.hora(minutos))
	if h == _hora_da_horda:
		return
	var primeira := _hora_da_horda < 0 # o mundo acabou de abrir
	_hora_da_horda = h
	if primeira or not h in Regras.HORDA.horas or presas.is_empty():
		return
	var p: Enxame.Presa = presas.pick_random()
	enxame.horda(mini(Regras.HORDA.maximo, Regras.HORDA.comeca + Regras.HORDA.por_dia * (Regras.dia(minutos) - 1)), p.x, p.z, presas)

## Perto de uma fogueira, ou de um poste enquanto há energia.
func _iluminado(x: float, z: float) -> bool:
	if terreno.subida(x, z) > 0.5: # no alto da escada vale a luz de cima
		z += terreno.fundo_andar
	var perto := func(l: Vector2) -> bool: return l.distance_to(Vector2(x, z)) < Regras.LUZ.poste
	return _fogueiras.any(perto) or (Regras.tem_energia(minutos) and _luzes.any(perto))

func _passo_jogador(id: String, j: Estado.Jogador, c: Controle, dt: float, presas: Array[Enxame.Presa]) -> void:
	var tick := estado.tick
	if tick - c.tick > TIQUES_SEM_COMANDO:
		c.comando = Movimento.Comando.new()
	if c.pronto.is_valid():
		if c.ocupado() or (c.comando.correr if j.tarefa == Regras.Tarefa.RECARREGAR else c.comando.anda()):
			_parar(j, c)
		elif tick >= c.tarefa_fim:
			var pronto := c.pronto
			_parar(j, c)
			pronto.call()
		elif c.batuque and (tick - j.tarefa_em) % TPS == TPS / 2:
			c.estalo = c.batuque
	if j.mirando:
		if c.ocupado() or tick - c.mirou_em > TPS or not _pronta(j):
			_baixar(j)
		else:
			j.forca = roundi(_forca(j, c) * 100)
	if j.luz:
		var l := _lanterna(j)
		if l and tick % roundi(Regras.LUZ.bateria * TPS) == 0:
			l.usos -= 1
		j.luz = l != null and l.usos > 0
	var barulho := c.estalo
	var gasto: float = -Regras.FOLEGO.parado
	c.estalo = 0.0
	_viver(id, j, c, dt)
	if not j.vida:
		return
	var moita := mapa.na_moita(j.x, j.z)
	var ritmo := Regras.NA_ESCADA if terreno.na_escada(j.x, j.z) else 1.0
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
		Movimento.mover(terreno, j, e.dx, e.dz, Regras.velocidade_esquiva(e.t, e.tipo) * ritmo * dt)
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
		var correr := c.comando.correr and not c.cansado and not golpeando and not j.mirando
		var vel: float = c.personagem.correr * (0.6 if moita else 1.0) if correr else 0.8 if golpeando else Tiro.VELOCIDADE if j.mirando else Regras.AGACHADO_VELOCIDADE if agachar else 1.1 if moita else c.personagem.andar
		var andou := Movimento.mover(terreno, j, c.comando.dx, c.comando.dz, vel * ritmo * dt)
		if golpeando or j.mirando:
			j.direcao = direcao # continua virado para o golpe ou para a mira
		if agachar:
			j.acao = Regras.Acao.ANDAR_AGACHADO if andou else Regras.Acao.AGACHADO
		else:
			j.acao = Regras.Acao.PARADO if not andou else Regras.Acao.CORRER if correr else Regras.Acao.ANDAR
		if andou:
			barulho = maxf(barulho, Regras.BARULHO.agachado if agachar else Regras.BARULHO.correr if correr else Regras.BARULHO.moita if moita else Regras.BARULHO.andar)
			gasto = Regras.FOLEGO.correr if correr else -Regras.FOLEGO.andando
		if j.mirando and j.tipo_na_mao() == "arco": # corda puxada cansa o braço
			gasto = Regras.FOLEGO.segurar if j.forca >= 50 and c.mira_em + Tiro.ARMAS.arco.puxar * TPS < tick else Regras.FOLEGO.puxar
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
	p.iluminada = j.luz or _iluminado(j.x, j.z)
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
	c.mira_em = estado.tick # a dor faz perder a mira: começa a puxar de novo
	if j.vida:
		return
	j.acao = Regras.Acao.PARADO
	j.y = 0.0
	j.escondido = false
	j.sangrando = false
	_baixar(j)
	j.luz = false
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
	if not j.virou and estado.tick - c.morreu_em >= TIQUES_PARA_VIRAR:
		_levantar(j)

func _levantar(j: Estado.Jogador) -> void:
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

func _comecar(j: Estado.Jogador, c: Controle, tarefa: int, segundos: float, pronto: Callable, batuque := 0.0) -> void:
	c.batuque = batuque
	c.comando = Movimento.comando(0, 0, false, c.comando.agachar)
	c.pronto = pronto
	j.tarefa = tarefa
	j.tarefa_dura = roundi(segundos * TPS)
	j.tarefa_em = estado.tick
	c.tarefa_fim = estado.tick + j.tarefa_dura

func _parar(j: Estado.Jogador, c: Controle) -> void:
	c.pronto = Callable()
	j.tarefa = Regras.Tarefa.NENHUMA
	j.usando = ""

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

## Chaves dos itens que a receita gasta (os mais usados primeiro), ou null se falta algum ou o lugar não serve.
func _separar(j: Estado.Jogador, receita: Dictionary) -> Variant:
	var r: Array[String] = []
	if receita.has("perto") and not Itens.perto_de_peca(terreno, receita.perto, j.x, j.z):
		return null
	if (receita.has("com") and not _com(j, receita.com)) or _pregos(j) < receita.get("pregos", 0):
		return null
	for tipo: String in receita.usa:
		var l := j.itens.keys().filter(func(k: String) -> bool: return j.itens[k].tipo == tipo)
		if l.size() < receita.usa[tipo]:
			return null
		l.sort_custom(func(a: String, b: String) -> bool: return j.itens[a].usos < j.itens[b].usos)
		r.append_array(l.slice(0, receita.usa[tipo]))
	return r

## Chave do item mais gasto deste tipo, ou vazio.
func _com(j: Estado.Jogador, tipo: String) -> String:
	var r := ""
	for k: String in j.itens:
		if j.itens[k].tipo == tipo and (not r or j.itens[k].usos < j.itens[r].usos):
			r = k
	return r

## Para a mochila ou, se pesar demais, para o chão.
func _receber_item(j: Estado.Jogador, tipo: String) -> void:
	if _aguenta(j, tipo):
		j.itens[_chave()] = Estado.novo_item(tipo)
	else:
		_derrubar(Estado.novo_item(tipo), j.x, j.z, "", Vector2(j.x, j.z))

func _tirar(j: Estado.Jogador, id: String) -> void:
	j.itens.erase(id)
	if j.mao == id:
		j.mao = ""

## Põe um item no chão, sem atravessar parede. "de": quem larga; precisa continuar ao alcance dele.
## Na escada e na entrada dela, cai aos pés, para não ir parar do outro lado nem no outro andar.
func _derrubar(i: Estado.Item, x: float, z: float, id := "", de := Vector2.INF) -> void:
	var serve := func(p: Vector2) -> bool: return terreno.cabe(p.x, p.y, 0.1) and (de == Vector2.INF or Itens.alcanca_chao(terreno, p.x, p.y, de.x, de.y))
	var p := Vector2(x, z) + Vector2.from_angle(randf() * TAU) * 0.3
	if not serve.call(p):
		p = Vector2(x, z)
		if de != Vector2.INF and not serve.call(p):
			p = de
	var origem := Vector2(x, z) if de == Vector2.INF else de
	if terreno.junto_da_escada(origem.x, origem.y) or terreno.na_escada(p.x, p.y):
		p = terreno.assentar(origem.x, origem.y)
	i.x = p.x
	i.z = p.y
	estado.chao[id if id else _chave()] = i
	if estado.chao.size() > MAXIMO.chao:
		estado.chao.erase(estado.chao.keys()[0])

func _desgastar(j: Estado.Jogador) -> void:
	if j.itens.has(j.mao):
		_gastar_item(j, j.mao)

## Um uso a menos. No último, a arma quebra e o resto acaba.
func _gastar_item(j: Estado.Jogador, id: String) -> void:
	var i: Estado.Item = j.itens[id]
	if i.usos > 1:
		i.usos -= 1
		return
	_tirar(j, id)
	if Itens.empunha(i.tipo):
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
	var e: Estado.Objeto = estado.objetos[o.bloco]
	e.estado = novo
	e.tabuas = _tabuas.get(o.bloco, []).size()
	o.aplicar(terreno, novo, e.tabuas)
	enxame.terreno_mudou(o.bloco)

## Pancada em porta ou janela fechada, de jogador ou de Oco. As tábuas aguentam primeiro.
func _bater(bloco: int, dano: float) -> void:
	if estado.construcoes.has(bloco):
		_vidas[bloco] -= dano
		estado.construcoes[bloco].batidas = (estado.construcoes[bloco].batidas + 1) & 255
		if _vidas[bloco] <= 0:
			_demolir(bloco)
		enxame.barulho(bloco % mapa.largura + 0.5, bloco / mapa.largura + 0.5, Regras.BARULHO.batida)
		return
	var o: Movel = moveis.get(bloco)
	if not o:
		return
	if o.tabuas:
		var l: Array = _tabuas[bloco]
		l[-1] -= dano
		estado.objetos[bloco].batidas = (estado.objetos[bloco].batidas + 1) & 255
		if l[-1] <= 0:
			l.pop_back()
			_mudar(o, estado.objetos[bloco].estado)
		enxame.barulho(o.x + 0.5, o.z + 0.5, Regras.BARULHO.batida)
		return
	if estado.objetos[bloco].estado != 0:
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
	if o.tabuas:
		_bater(o.bloco, forca)
	elif o.tipo == "janela" and e.estado == Regras.JANELA.quebrada:
		_mudar(o, Regras.JANELA.limpa)
		enxame.barulho(j.x, j.z, Regras.BARULHO.cacos)
	elif e.estado == 0:
		_bater(o.bloco, forca)
	else:
		return false
	return true

# ---------- salvar e restaurar ----------

const VERSAO_SALVA := 1

## Alguém morreu agora e ainda vai se levantar: espere para salvar.
func alguem_caindo() -> bool:
	return estado.jogadores.values().any(func(j: Estado.Jogador) -> bool: return not j.vida and not j.virou)

## O mundo inteiro em dados simples. Quem está jogando vai como ausente: ao abrir de novo, cada um recebe o seu.
func guardar() -> Dictionary:
	for j: Estado.Jogador in estado.jogadores.values():
		if not j.vida and not j.virou:
			_levantar(j)
	var fora := ausentes.duplicate()
	for id: String in estado.jogadores:
		if estado.jogadores[id].vida:
			fora[controles[id].dono] = _ficha(estado.jogadores[id], controles[id])
	var d := { versao = VERSAO_SALVA, mapa = mapa.nome, planta = hash(mapa.camadas), minutos = minutos, chuva = _chuva, chuva_alvo = _chuva_alvo, muda_em = _muda_em, hora_da_horda = _hora_da_horda, ausentes = fora.duplicate(true),
		vidas = _vidas.duplicate(), tabuas = _tabuas.duplicate(true), proximo_item = _proximo_item, enxame = enxame.guardar(), bolsos = {}, cravadas = tiros.cravadas.duplicate(true) }
	for id: String in bolsos:
		d.bolsos[id] = bolsos[id].map(func(i: Estado.Item) -> Array: return [i.tipo, i.usos])
	for nome: String in ["ocos", "objetos", "recipientes", "chao", "construcoes"]:
		d[nome] = {}
		for id: Variant in estado.get(nome):
			d[nome][id] = Estado.em_ficha(estado.get(nome)[id])
	return d

## O mapa mudou desde que este mundo foi guardado: o que ficou dentro de parede, móvel ou escada, ou sem saída,
## vai para o bloco livre mais próximo. Nenhum item se perde.
func _acomodar(construcoes: Array) -> void:
	var inicio := _lugar_livre()
	var chega := enxame._caminhos.alcancaveis(Vector2i(inicio))
	var chega_em := func(bx: int, bz: int) -> bool: return chega[enxame._caminhos._na_borda(bz * mapa.largura + bx)] == 1
	var livre := func(bx: int, bz: int) -> bool:
		return chega_em.call(bx, bz) and not mapa.tipo("paredes", bx, bz) and not terreno.junto_da_escada(bx, bz) and terreno.cabe(bx + 0.5, bz + 0.5)
	var lugar := func(x: float, z: float, raio: float) -> Vector2:
		var b := terreno.bloco_livre(x, z)
		if terreno.cabe(x, z, raio) and not terreno.na_escada(x, z) and not terreno.bloco_solido(b.x, b.y) and chega_em.call(b.x, b.y):
			return Vector2(x, z)
		var p := terreno.lugar_perto(x, z, livre)
		return p if p != Vector2.INF else inicio
	for bloco: int in construcoes:
		var p := terreno.lugar_perto(bloco % mapa.largura + 0.5, bloco / mapa.largura + 0.5, func(bx: int, bz: int) -> bool:
			return livre.call(bx, bz) and Itens.aceita_construcao(terreno, bx, bz))
		var c: Estado.Construcao = estado.construcoes[bloco]
		estado.construcoes.erase(bloco)
		var vida: float = _vidas[bloco]
		_vidas.erase(bloco)
		if p == Vector2.INF: # o baú se desfaz; o que havia nele vai para o chão, logo abaixo
			continue
		var novo := floori(p.y) * mapa.largura + floori(p.x)
		estado.construcoes[novo] = c
		_vidas[novo] = vida
		if estado.recipientes.has(bloco):
			estado.recipientes[novo] = estado.recipientes[bloco]
			estado.recipientes.erase(bloco)
		_montar_construcao(novo)
	for bloco: int in estado.recipientes.keys():
		if _saque.has(bloco):
			continue
		var itens: Dictionary = estado.recipientes[bloco].itens # o móvel não existe mais
		estado.recipientes.erase(bloco)
		for id: String in itens:
			itens[id].x = bloco % mapa.largura + 0.5
			itens[id].z = bloco / mapa.largura + 0.5
			estado.chao[id] = itens[id]
	for i: Estado.Item in estado.chao.values():
		var p: Vector2 = lugar.call(i.x, i.z, 0.1)
		i.x = p.x
		i.z = p.y
	for o: Estado.Oco in estado.ocos.values():
		var p: Vector2 = lugar.call(o.x, o.z, Regras.RAIO_CORPO)
		o.x = p.x
		o.z = p.y
	for f: Dictionary in ausentes.values():
		var p: Vector2 = lugar.call(f.jogador.x, f.jogador.z, Regras.RAIO_CORPO)
		f.jogador.x = p.x
		f.jogador.z = p.y

## Troca este mundo recém-criado pelo que foi guardado.
func restaurar(d: Dictionary) -> void:
	minutos = d.minutos
	_chuva = d.chuva
	_chuva_alvo = d.chuva_alvo
	_muda_em = d.muda_em
	_hora_da_horda = d.hora_da_horda
	_proximo_item = d.proximo_item
	habitado = true
	ausentes = d.ausentes.duplicate(true)
	for nome: String in ["ocos", "recipientes", "chao", "construcoes"]:
		var em: Dictionary = estado.get(nome)
		em.clear()
		for id: Variant in d[nome]:
			em[id] = Estado.de_ficha(Estado.COLECOES[nome].new(), d[nome][id])
	for bloco: int in d.objetos: # o mapa pode ter mudado desde então
		if not moveis.has(bloco):
			continue
		Estado.de_ficha(estado.objetos[bloco], d.objetos[bloco])
		_vidas[bloco] = d.vidas[bloco]
		if d.tabuas.has(bloco):
			_tabuas[bloco] = d.tabuas[bloco].duplicate()
		_mudar(moveis[bloco], estado.objetos[bloco].estado)
	var mudou: bool = mapa.fundo > mapa.fundo_andar and d.get("planta") != hash(mapa.camadas)
	var sem_lugar := []
	for bloco: int in estado.construcoes:
		_vidas[bloco] = d.vidas[bloco]
		if mudou and not Itens.aceita_construcao(terreno, bloco % mapa.largura, bloco / mapa.largura):
			sem_lugar.append(bloco)
		else:
			_montar_construcao(bloco)
	for id: String in d.bolsos:
		bolsos[id] = d.bolsos[id].map(func(i: Array) -> Estado.Item: return Estado.novo_item(i[0], i[1]))
	enxame.restaurar(d.enxame, estado.ocos)
	if mudou:
		_acomodar(sem_lugar)
	tiros.cravadas = d.get("cravadas", {}).duplicate(true)
	_passo_tempo(0)
