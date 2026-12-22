extends RefCounted
var t: Object
const R := preload("res://testes/regras.gd")
var w: Mundo

func novo(personagens: Array) -> Array:
	w = Mundo.new()
	w.enxame.mentes.clear()
	w.estado.ocos.clear()
	return personagens.map(func(p: String) -> Estado.Jogador: return w.estado.jogadores[w.entrar(p, p)])

func rodar(segundos: float) -> void:
	for i in roundi(segundos * Regras.TPS):
		w.passo()

func dar(j: Estado.Jogador, id: String, tipo: String, usos := -1) -> void:
	j.itens[id] = Estado.novo_item(tipo, usos)

func tipos(d: Dictionary) -> Array:
	var l := d.values().map(func(i: Estado.Item) -> String: return i.tipo)
	l.sort()
	return l

func movel(cond: Callable) -> Itens.Recipiente:
	for r in Itens.recipientes(w.mapa):
		if cond.call(r) and R.diante(w.mapa, r) != Vector2.INF:
			return r
	return null

func levar(j: Estado.Jogador, r: Itens.Recipiente) -> void:
	var p := R.diante(w.mapa, r)
	j.x = p.x
	j.z = p.y

func teste_entrada() -> void:
	novo(["jade"])
	t.ok(w.entrar("B", "jade").contains("já está em uso") and w.entrar("B", "ninguem").contains("Escolha") and w.entrar("B", null).begins_with("!"))
	for p in ["tonho", "dandara", "caio"]:
		t.ok(not w.entrar(p, p).begins_with("!"))
	t.ok(w.entrar("E", "jade").begins_with("!"))
	w.sair("2")
	t.ok(not w.entrar("  <b>Zé[/b]\n ", "tonho").begins_with("!"))
	t.igual(w.estado.jogadores["5"].nome, "bZé/b")

func teste_queda_e_volta() -> void:
	var j: Estado.Jogador = novo(["caio", "jade"])[0]
	w.caiu("1")
	rodar(2)
	t.ok(not j.conectado and w.estado.jogadores.has("1"))
	w.voltou("1")
	rodar(61)
	t.ok(w.estado.jogadores.has("1"))
	w.caiu("1")
	rodar(61)
	t.ok(not w.estado.jogadores.has("1") and w.estado.chao.size() == 4)

func teste_corre_cansa_e_para_sem_comando() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var x0 := j.x
	for i in 24:
		w.receber("1", "mover", { dx = 1.0, dz = 0.0, correr = true })
		w.passo()
	t.ok(j.x > x0 + 3 and j.folego < 97 and j.acao == Regras.Acao.CORRER)
	w.receber("1", "mover", { dx = 1, dz = 0, correr = true, agachar = true })
	w.passo()
	t.igual(j.acao, Regras.Acao.ANDAR_AGACHADO)
	rodar(0.7)
	t.igual(j.acao, Regras.Acao.PARADO)

func teste_janela() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var o: Movel = w.moveis.values().filter(func(k: Movel) -> bool: return k.tipo == "janela" and k.em_x)[0]
	var e: Estado.Objeto = w.estado.objetos[o.bloco]
	w.receber("1", "interagir")
	t.igual(e.estado, 0)
	j.x = o.x + 0.5
	j.z = o.z + 1.1
	w.receber("1", "interagir")
	t.igual(e.estado, 1)
	w.receber("1", "interagir", { bloco = o.bloco })
	t.igual(e.estado, 0)
	w.receber("1", "atacar", { direcao = PI })
	rodar(0.4)
	t.igual(e.estado, 2)
	w.receber("1", "pular")
	rodar(1.2)
	t.ok(j.z < o.z and j.travessias == 1)

func teste_esquiva() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var de := Vector2(j.x, j.z)
	w.receber("1", "mover", { dx = 1, dz = 0 })
	w.receber("1", "esquivar")
	w.receber("1", "esquivar")
	w.receber("1", "mover", { dx = 0, dz = 0 })
	w.passo()
	t.igual([j.acao, j.desvio], [Regras.Acao.ESQUIVAR, Regras.Desvio.ROLAR])
	rodar(0.8)
	t.ok(j.acao == 0 and de.distance_to(Vector2(j.x, j.z)) > 2 and j.esquivas == 1 and j.folego < 97)
	rodar(1.5)
	# Dois toques no espaço: o pulo vira esquiva; parado, recua sem virar as costas.
	j.direcao = 0
	var z0 := j.z
	w.receber("1", "pular")
	w.passo()
	t.igual(j.acao, Regras.Acao.PULAR)
	w.receber("1", "esquivar")
	rodar(0.8)
	t.ok(j.desvio == Regras.Desvio.RECUO and j.z < z0 - 1 and j.direcao == 0 and j.y == 0)
	rodar(1.5)
	w.receber("1", "atacar", { direcao = 0 })
	w.receber("1", "mover", { dx = 1, dz = 0 })
	w.receber("1", "esquivar")
	t.igual(j.desvio, Regras.Desvio.ESQUERDA)

func teste_sequencia_de_golpes() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var vistos := []
	for n in 3:
		w.receber("1", "atacar", { direcao = 0 })
		vistos.append(j.golpe)
		rodar(0.6)
	rodar(1.3)
	w.receber("1", "atacar", { direcao = 0 })
	t.igual(vistos + [j.golpe, j.golpes], [0, 1, 2, 0, 4])

func teste_vasculhar_e_dividir() -> void:
	var l := novo(["caio", "jade"])
	var a: Estado.Jogador = l[0]
	var b: Estado.Jogador = l[1]
	var r := movel(func(k: Itens.Recipiente) -> bool: return k.tabela == "cozinha")
	w.receber("1", "vasculhar", { bloco = r.bloco })
	t.igual(a.tarefa, 0, "longe demais")
	levar(a, r)
	levar(b, r)
	w.receber("1", "vasculhar", { bloco = r.bloco })
	t.ok(a.tarefa == 1 and not w.estado.recipientes.has(r.bloco))
	w.receber("1", "mover", { dx = 1, dz = 0 })
	w.passo()
	t.igual(a.tarefa, 0, "andar interrompe")
	w.receber("1", "mover", { dx = 0, dz = 0 })
	rodar(2)
	t.ok(w.estado.recipientes.is_empty())
	levar(a, r)
	w.receber("1", "vasculhar", { bloco = r.bloco })
	rodar(1.7)
	var itens: Dictionary = w.estado.recipientes[r.bloco].itens
	itens.clear()
	itens["x1"] = Estado.novo_item("feijao")
	itens["x2"] = Estado.novo_item("agua")
	w.receber("1", "pegar", { bloco = r.bloco, item = "x1" })
	w.receber("2", "pegar", { bloco = r.bloco, item = "x1" })
	t.ok(a.itens.has("x1") and not b.itens.has("x1") and itens.size() == 1)
	w.receber("1", "largar", { bloco = r.bloco, item = "x1" })
	w.receber("2", "pegar", { bloco = r.bloco })
	t.ok(b.itens.has("x1") and b.itens.has("x2") and itens.is_empty())

func teste_chao_peso_e_mochila() -> void:
	var l := novo(["dandara", "tonho"])
	var a: Estado.Jogador = l[0]
	var b: Estado.Jogador = l[1]
	a.itens.clear()
	b.itens.clear()
	dar(a, "k", "faca")
	w.receber("1", "largar", { item = "k" })
	t.igual(w.estado.chao.size(), 1)
	b.x = a.x
	b.z = a.z
	w.receber("2", "pegar", { item = "k" })
	t.ok(b.itens.has("k") and w.estado.chao.is_empty())
	for i in 5:
		dar(a, "m%d" % i, "pa") # 9 kg
	dar(b, "p", "serra")
	w.receber("2", "largar", { item = "p" })
	w.receber("1", "pegar")
	t.igual(a.itens.size(), 5, "11,2 kg passa dos 11 da Dandara")
	dar(a, "mo", "mochila")
	w.receber("1", "pegar")
	t.ok(a.itens.has("p"))
	w.receber("1", "largar", { item = "mo" })
	t.ok(a.itens.has("mo"), "sem ela, o resto não cabe")

func teste_comer_beber_adoecer() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var c: Mundo.Controle = w.controles["1"]
	j.itens.clear()
	c.comida = 40
	c.agua = 30
	dar(j, "f", "feijao")
	dar(j, "s", "agua_suja")
	w.receber("1", "usar", { item = "f" })
	rodar(2.1)
	w.receber("1", "usar", { item = "s" })
	rodar(1.7)
	t.ok(j.comida > 70 and j.agua > 65 and j.doente)
	t.igual(tipos(j.itens), ["garrafa"])
	rodar(5)
	t.ok(j.vida < 100)

func teste_sede_mata_e_fome_nao_cura() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var c: Mundo.Controle = w.controles["1"]
	j.vida = 50
	c.agua = 0
	rodar(6)
	t.igual(j.vida, 49)
	c.agua = 40
	rodar(9)
	t.igual(j.vida, 49)
	c.agua = 90
	rodar(8)
	t.igual(j.vida, 50)

func teste_curativo() -> void:
	var l := novo(["dandara", "caio"])
	for i in 2:
		l[i].itens.clear()
		l[i].vida = 50
		w.controles[str(i + 1)].sangra = 200
		dar(l[i], "c", "curativo")
		w.receber(str(i + 1), "usar", { item = "c" })
	rodar(1.9)
	t.ok(not l[0].itens.has("c") and l[1].itens.has("c") and w.controles["1"].sangra == 0)
	var v: int = l[0].vida
	rodar(2.5)
	t.ok(l[0].vida >= v + 5 and not l[1].itens.has("c"))

func teste_fabricar() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	j.itens.clear()
	dar(j, "1", "madeira")
	dar(j, "2", "faca")
	w.receber("1", "fabricar", { receita = "lanca" })
	t.igual(j.tarefa, 0)
	dar(j, "3", "pano")
	dar(j, "4", "agua_suja")
	w.receber("1", "fabricar", { receita = "ferver" })
	t.igual(j.tarefa, 0, "só ao lado do fogo")
	w.receber("1", "fabricar", { receita = "lanca" })
	rodar(4.1)
	t.igual(tipos(j.itens), ["agua_suja", "lanca"])
	levar(j, movel(func(k: Itens.Recipiente) -> bool: return k.tipo == "fogao"))
	w.receber("1", "fabricar", { receita = "ferver" })
	rodar(5.1)
	t.igual(tipos(j.itens), ["agua", "lanca"])

func teste_arma_gasta_e_quebra() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	j.itens.clear()
	dar(j, "m", "machado", 2)
	w.receber("1", "usar", { item = "m" })
	t.igual(j.mao, "m")
	for n in 2:
		var m: Enxame.Mente = w.enxame.mentes[w.enxame.por(1, j.x + 1, j.z)]
		w.receber("1", "atacar", { direcao = PI / 2 })
		t.igual(j.golpe, 3)
		rodar(0.45)
		t.ok(m.vida <= 40, "vida %s" % m.vida)
		w.enxame.mentes.clear()
		w.estado.ocos.clear()
		rodar(1.7)
	t.ok(j.mao == "" and j.itens.is_empty() and j.quebras == 1)
	dar(j, "f", "faca")
	w.receber("1", "usar", { item = "f" })
	w.receber("1", "largar", { item = "f" })
	t.igual(j.mao, "")

func teste_morto_vira_oco_com_os_itens() -> void:
	var j: Estado.Jogador = novo(["caio", "jade"])[0]
	j.itens.clear()
	dar(j, "g", "kit")
	dar(j, "h", "violao", 5)
	w._ferir("1", 255)
	w.receber("1", "renascer", { personagem = "tonho" })
	t.igual(j.vida, 0, "só depois de virar")
	rodar(4.1)
	t.ok(j.virou and j.itens.is_empty() and w.estado.mortos == ["caio"])
	var m: Enxame.Mente = w.enxame.mentes[w.bolsos.keys()[0]]
	m.vida = 1
	w.enxame.golpear(m.corpo.x, m.corpo.z, 0, { dano = 10, alcance = 1, meia_abertura = 4, empurrao = 0 })
	t.igual(tipos(w.estado.chao), ["kit", "violao"])
	w.receber("1", "renascer", { personagem = "caio" })
	t.igual(j.vida, 0, "a morte é permanente")
	w.receber("1", "renascer", { personagem = "tonho" })
	t.igual([j.vida, j.personagem], [100, "tonho"])

func teste_pedidos_invalidos() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var n := j.itens.size()
	for p: String in Mundo.PEDIDOS + ["_init", "passo", ""]:
		for d: Variant in [null, 3, "x", [], {}, { bloco = "x" }, { bloco = 1e30, item = 3 }, { item = {} }, { bloco = [], item = [] }, { receita = 1 }, { direcao = NAN, personagem = 4 }]:
			if p in ["pegar", "largar", "usar", "fabricar", "vasculhar", "renascer", "mover", "atacar", "_init", "passo", ""]:
				w.receber("1", p, d)
				w.receber("99", p, d)
	rodar(1)
	t.ok(j.itens.size() == n and j.vida == 100 and w.estado.tick == 20)
