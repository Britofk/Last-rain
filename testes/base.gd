extends "res://testes/ajuda.gd"
## Barricadas, construções, dia e noite, chuva e salvamento.

const N := Regras.JANELA

func _janela() -> Movel:
	return w.moveis.values().filter(func(k: Movel) -> bool: return k.tipo == "janela" and k.em_x)[0]

func _material(j: Estado.Jogador) -> void:
	j.itens.clear()
	dar(j, "mart", "martelo")
	dar(j, "preg", "pregos")
	for i in 5:
		dar(j, "mad%d" % i, "madeira")

func _na_frente(j: Estado.Jogador, o: Movel, lado := 1.1) -> void:
	j.x = o.x + 0.5
	j.z = o.z + 0.5 + lado

func teste_tabuas() -> void:
	var l := novo(["dandara", "caio"])
	var o := _janela()
	for i in 2:
		_material(l[i])
		_na_frente(l[i], o, 0.7 if i else 1.1)
	w.receber("1", "pregar", { bloco = o.bloco })
	t.igual(l[0].tarefa, Regras.Tarefa.PREGAR)
	rodar(3.1)
	t.ok(o.tabuas == 1 and w.estado.objetos[o.bloco].tabuas == 1 and l[0].itens.preg.usos == 8 and l[0].itens.size() == 6)
	w.receber("2", "pregar", { bloco = o.bloco })
	rodar(2.1)
	t.igual(w._tabuas[o.bloco], [80.0, 120.0], "a do Caio aguenta 50% mais")
	w.receber("1", "interagir", { bloco = o.bloco })
	t.igual(w.estado.objetos[o.bloco].estado, 0, "pregada não abre")
	for i in 3:
		w.receber("1", "pregar", { bloco = o.bloco })
		rodar(3.1)
	t.ok(o.tabuas == 4 and not w.terreno.visao_livre(o.x + 0.5, o.z - 0.5, o.x + 0.5, o.z + 1.5), "quatro no máximo, e tapam a vista")
	w.receber("1", "despregar", { bloco = o.bloco })
	rodar(2.1)
	t.ok(o.tabuas == 3 and tipos(l[0].itens).count("madeira") == 3)
	# Sem martelo ou sem pregos, nada feito.
	l[0].itens.erase("mart")
	w.receber("1", "pregar", { bloco = o.bloco })
	t.igual(l[0].tarefa, 0)

func teste_oco_derruba_as_tabuas_antes() -> void:
	var j: Estado.Jogador = novo(["dandara"])[0]
	var o := _janela()
	_material(j)
	_na_frente(j, o)
	w.receber("1", "pregar", { bloco = o.bloco })
	rodar(3.1)
	for i in 15:
		w._bater(o.bloco, 5)
	t.ok(o.tabuas == 1 and w.estado.objetos[o.bloco].estado == N.fechada)
	w._bater(o.bloco, 5)
	t.ok(o.tabuas == 0 and w.estado.objetos[o.bloco].estado == N.fechada, "o vidro ainda está inteiro")
	for i in 4:
		w._bater(o.bloco, 5)
	t.igual(w.estado.objetos[o.bloco].estado, N.quebrada)
	# Também dá para tampar uma janela já quebrada: ninguém mais passa.
	t.igual(w.terreno.pulavel[o.bloco], 1)
	w.receber("1", "pregar", { bloco = o.bloco })
	rodar(3.1)
	t.ok(o.tabuas == 1 and w.terreno.pulavel[o.bloco] == 0)

func teste_bau_e_fogueira() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	_material(j)
	j.direcao = 0
	w.receber("1", "fabricar", { receita = "bau" })
	t.igual(j.tarefa, Regras.Tarefa.CONSTRUIR)
	rodar(6.1)
	t.igual(w.estado.construcoes.size(), 1)
	var bloco: int = w.estado.construcoes.keys()[0]
	t.ok(w.terreno.solido[bloco] == 1 and j.itens.preg.usos == 6 and tipos(j.itens).count("madeira") == 1)
	w.receber("1", "largar", { bloco = bloco, item = "mart" })
	t.ok(w.estado.recipientes[bloco].itens.has("mart"), "guarda no baú")
	w.receber("1", "despregar", { bloco = bloco })
	rodar(2.1)
	t.ok(w.estado.construcoes.is_empty() and w.terreno.solido[bloco] == 0 and w.estado.chao.has("mart") and not w.estado.recipientes.has(bloco))
	_material(j)
	dar(j, "s", "agua_suja")
	w.receber("1", "fabricar", { receita = "fogueira" })
	rodar(5.1)
	w.receber("1", "fabricar", { receita = "ferver" })
	rodar(5.1)
	t.ok("agua" in tipos(j.itens), "ferve na fogueira feita")
	bloco = w.estado.construcoes.keys()[0]
	for i in 12:
		w._bater(bloco, 5)
	t.ok(w.estado.construcoes.is_empty(), "os Ocos podem derrubar")

func teste_oco_cercado_por_baus_ainda_chega() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	var b := Vector2i(floori(j.x), floori(j.z))
	for z in range(-2, 3):
		for x in range(-2, 3):
			if maxi(absi(x), absi(z)) == 2:
				w._erguer((b.y + z) * w.mapa.largura + b.x + x, "bau")
	j.x = b.x + 0.5
	j.z = b.y + 0.5
	w.enxame.por(0, j.x + 6, j.z)
	for i in 90 * Regras.TPS:
		w.enxame.barulho(j.x, j.z, 30)
		w.passo()
		if j.vida < j.vida_maxima:
			break
	t.ok(j.vida < j.vida_maxima and w.estado.construcoes.size() == 15, "sobraram %d" % w.estado.construcoes.size())

func teste_relogio() -> void:
	novo(["caio"])
	t.igual([Regras.dia(w.minutos), int(Regras.hora(w.minutos))], [1, 8])
	w._muda_em = 1e9
	rodar(60)
	t.ok(absf(w.minutos - (8 * 60 + 36)) < 0.1, "um dia em 40 minutos reais")
	t.ok(Regras.claridade(12 * 60) == 1 and Regras.claridade(23 * 60) == 0 and Regras.claridade(3 * 60) == 0)
	w.minutos = 1440 + 23 * 60
	w.passo()
	t.ok(w.enxame.visao < 0.6 and w.enxame.velocidade > 1.05 and Regras.dia(w.estado.minutos) == 2)
	t.ok(Regras.tem_energia(3 * 1440 - 1) and not Regras.tem_energia(3 * 1440))

func teste_chuva_apressa_os_ocos() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	w.minutos = 12 * 60
	var andou := []
	for chove in 2:
		if chove:
			w._muda_em = 0
			w.passo()
			t.ok(w._chuva_alvo > 0 and w._muda_em > w.minutos + 100)
			w._chuva_alvo = 1.0
			rodar(41)
			t.igual(w.estado.chuva, 100)
		else:
			w._muda_em = 1e9
		var id := w.enxame.por(0, j.x, j.z)
		var o: Estado.Oco = w.estado.ocos[id]
		var m: Enxame.Mente = w.enxame.mentes[id]
		var x := o.x
		var z := o.z
		w.enxame._ir_para(m, Vector2(x, z + 3), m.def.velocidade, 0.5, Regras.Acao.CORRER)
		andou.append(Vector2(o.x - x, o.z - z).length())
		w.enxame.mentes.clear()
		w.estado.ocos.clear()
	t.ok(absf(andou[1] / andou[0] - 1.4) < 0.01, "%s" % [andou])

func teste_horda() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	w.minutos = 20 * 60 + 59.9
	w._hora_da_horda = 20
	w._muda_em = 1e9
	w.passo()
	rodar(1)
	var vindo := w.enxame.mentes.values().filter(func(m: Enxame.Mente) -> bool: return m.lembra_ate > w.estado.tick + 60 * Regras.TPS)
	t.ok(vindo.size() >= 2 and vindo.all(func(m: Enxame.Mente) -> bool: return m.destino.distance_to(Vector2(j.x, j.z)) < 6), "%d" % vindo.size())

func teste_lanterna() -> void:
	var j: Estado.Jogador = novo(["caio"])[0]
	w.receber("1", "lanterna")
	t.ok(j.luz)
	rodar(20)
	var l := w._lanterna(j)
	t.igual(l.usos, 98)
	l.usos = 1
	rodar(10)
	t.ok(not j.luz)
	w.receber("1", "lanterna")
	t.ok(not j.luz, "sem bateria")
	dar(j, "p", "pilha")
	w.receber("1", "usar", { item = "p" })
	t.ok(l.usos == 100 and not j.itens.has("p"))

## A regra da etapa: o mundo volta igual depois de fechar.
func teste_salvar_e_voltar() -> void:
	seed(1) # sem isto, de vez em quando um Oco mata alguém durante a espera
	w = Mundo.new()
	var a: Estado.Jogador = w.estado.jogadores[w.entrar("Ana", "caio")]
	var b: Estado.Jogador = w.estado.jogadores[w.entrar("Beto", "dandara")]
	var o := _janela()
	_material(a)
	_na_frente(a, o)
	w.receber("1", "pregar", { bloco = o.bloco })
	rodar(3.1)
	var porta: Movel = w.moveis.values().filter(func(k: Movel) -> bool: return k.tipo == "porta")[0]
	w._mudar(porta, Regras.PORTA.arrombada)
	var r := movel(func(k: Itens.Recipiente) -> bool: return k.tabela == "acampamento")
	levar(b, r)
	w.receber("2", "vasculhar", { bloco = r.bloco })
	rodar(3)
	w._erguer(Itens.lugar_para_construir(w.terreno, b.x, b.z, 0.7), "bau")
	w._derrubar(Estado.novo_item("violao", 7), a.x, a.z)
	w._vidas[porta.bloco] = 33.0
	b.vida = 61
	w.controles["2"].agua = 40.5
	w.controles["1"].sangra = 9
	w.minutos = 1440 + 20 * 60
	w._chuva_alvo = 0.8
	w.receber("1", "mover", { dx = 1, dz = 0, correr = true })
	rodar(20)
	Salvos.pasta = "user://teste_mundos"
	var inicio := Time.get_ticks_msec()
	t.ok(Salvos.gravar("m", { nome = "Mundo de Ana", salvo_em = 1.0, mundo = w.guardar() }) and Salvos.gravar("m", { nome = "Mundo de Ana", salvo_em = 1.0, mundo = w.guardar() }))
	print("  salvar duas vezes: %d ms, %d KB" % [Time.get_ticks_msec() - inicio, FileAccess.get_file_as_bytes(Salvos._caminho("m")).size() / 1024])
	var antes := w.estado.retrato()
	var guardado := w.guardar()
	var lista := Salvos.listar()
	t.ok(lista.size() == 1 and lista[0].donos == { ana = "caio", beto = "dandara" }, "%s" % [lista])
	w = Mundo.new()
	w.restaurar(Salvos.ler("m").mundo)
	var de_novo := w.guardar()
	for d: Dictionary in [guardado, de_novo]: # quem pulava uma cerca volta já do outro lado, parado
		for id: String in d.ocos:
			for campo: String in ["acao", "x", "z"]:
				d.ocos[id].erase(campo)
	for parte: String in guardado:
		t.ok(var_to_str(de_novo[parte]) == var_to_str(guardado[parte]), "salvar de novo dá o mesmo: " + parte)
	var depois := w.estado.retrato()
	for nome: String in ["objetos", "recipientes", "chao", "construcoes", "minutos", "chuva"]:
		t.igual(depois[nome], antes[nome], nome)
	t.igual(depois.ocos.size(), antes.ocos.size())
	t.ok(w.moveis[o.bloco].tabuas == 1 and w.terreno.solido[porta.bloco] == 0 and w._vidas[porta.bloco] == 33.0)
	var ids := [w.entrar("ana", "caio"), w.entrar("Beto", "caio")]
	for i in 2:
		var velho: Array = antes.jogadores[str(i + 1)]
		var novo_j: Array = w.estado.retrato().jogadores[ids[i]]
		for campo: String in ["personagem", "x", "z", "direcao", "vida", "folego", "comida", "agua", "itens", "mao", "sangrando"]:
			var n := Estado.Jogador.CAMPOS.find(campo)
			t.igual(novo_j[n], velho[n], campo)
	t.igual(w.entrar("Caio", "caio"), "3")
	rodar(30)
	# Arquivo estragado: volta a gravação anterior.
	var f := FileAccess.open(Salvos._caminho("m"), FileAccess.WRITE)
	f.store_string("lixo que não é um mundo")
	f.close()
	t.ok(not Salvos.ler("m").is_empty(), "usa a cópia anterior")
	for n in DirAccess.get_files_at(Salvos.pasta):
		DirAccess.remove_absolute(Salvos.pasta.path_join(n))
	DirAccess.remove_absolute(Salvos.pasta)
