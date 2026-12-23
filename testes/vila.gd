extends "res://testes/ajuda.gd"
## A Vila do Calado: dá para ir a todo lugar, e nada ficou sem dono ou sem saída.

func teste_plano_aprovado() -> void:
	var m := Mapa.abrir("vila")
	t.igual([m.nome, m.largura, m.fundo], ["vila", 192, 192])
	var nomes := {}
	for z in m.zonas:
		if z.tipo == "interior":
			nomes[z.props.grupo] = true
	t.igual(nomes.keys().filter(func(n: String) -> bool: return n.begins_with("Casa ")).size(), 20)
	for n: String in ["Igreja", "Escola", "Mercado", "Farmácia"]:
		t.ok(nomes.has(n), n)
	var modelos := Geo.ler_modelos("predios")
	for z in m.zonas:
		if z.tipo == "predio":
			t.ok(modelos.has(z.props.modelo) or modelos.has(z.props.modelo + "_cima"), "modelo de " + z.nome)

func teste_tudo_alcancavel() -> void:
	var m := Mapa.abrir("vila")
	var portas := {}
	for o in Movel.listar(m):
		if o.tipo == "porta":
			portas[o.bloco] = true
	var ini: Dictionary = m.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "inicio")[0]
	var fila := PackedInt32Array([int(ini.z) * m.largura + int(ini.x)])
	var visto := PackedByteArray()
	visto.resize(m.solido.size())
	while fila:
		var b := fila[-1]
		fila.resize(fila.size() - 1)
		for d: int in [1, -1, m.largura, -m.largura]:
			var n := b + d
			if n >= 0 and n < visto.size() and not visto[n] and (not m.solido[n] or portas.has(n)):
				visto[n] = 1
				fila.append(n)
	for c in m.zonas:
		if c.tipo == "interior":
			for z in range(int(c.z), int(c.z + c.fundo)):
				for x in range(int(c.x), int(c.x + c.largura)):
					t.ok(m.bloco_solido(x, z) or visto[z * m.largura + x] == 1, "%s: não se chega em %d,%d" % [c.nome, x, z])
	for bloco: int in portas:
		t.ok(visto[bloco] == 1, "porta isolada em %d,%d" % [bloco % m.largura, bloco / m.largura])

func teste_portas_e_janelas() -> void:
	var m := Mapa.abrir("vila")
	var l := Movel.listar(m)
	for o in l:
		var d := 1 if o.em_x else m.largura
		for i: int in [o.bloco - d, o.bloco + d]:
			t.ok(m.fina[i] == 1 and m.pulavel[i] != 1, "%s %d,%d não está numa parede reta" % [o.tipo, o.x, o.z])
		var k := m.largura if o.em_x else 1
		for i: int in [o.bloco - k, o.bloco + k]:
			t.ok(o.tipo == "janela" or not m.solido[i], "porta %d,%d entupida" % [o.x, o.z])

func teste_moveis() -> void:
	var m := Mapa.abrir("vila")
	var tabelas := {}
	for r in Itens.recipientes(m):
		tabelas[r.tabela] = tabelas.get(r.tabela, 0) + 1
		t.ok(Itens.SAQUE.has(r.tabela) and Itens.NOME_MOVEL.has(r.tipo) and R.diante(m, r) != Vector2.INF, "%s %d,%d sem lugar para vasculhar" % [r.tipo, r.x, r.z])
	print("  móveis com saque: ", tabelas)
	for nome: String in ["mercado", "farmacia", "escola", "igreja", "barraca"]:
		t.ok(tabelas.has(nome), nome)

func teste_mundo_guardado_lembra_do_mapa() -> void:
	var w2 := Mundo.new(Mapa.abrir("vila"))
	t.ok(w2.mapa.cabe(94.5, 185.5))
	var d := w2.guardar()
	t.igual(d.mapa, "vila")
	var quantos := w2.enxame.mentes.size()
	t.ok(quantos > 55 and quantos <= 70, "%d Ocos na vila" % quantos)
	for i in 60:
		w2.passo()

func teste_peso_da_conta() -> void:
	var w2 := Mundo.new(Mapa.abrir("vila"))
	w2.entrar("Ana", "dandara")
	var j: Estado.Jogador = w2.estado.jogadores["1"]
	j.x = 68.5
	j.z = 97.5
	var pior := 0
	var soma := 0
	for i in 200:
		if i % 20 == 0:
			w2.enxame.barulho(j.x, j.z, 60)
		j.vida = 100
		var a := Time.get_ticks_usec()
		w2.passo()
		var g := Time.get_ticks_usec() - a
		pior = maxi(pior, g)
		soma += g
	print("  passo do servidor: média %.1f ms, pior %.1f ms" % [soma / 200000.0, pior / 1000.0])
	t.ok(soma / 200 < 20000, "um passo tem de caber em 50 ms com folga")

## Abrir uma porta só refaz um bloco do mapa de caminhos; o resultado tem de ser igual ao de refazer tudo.
func teste_porta_atualiza_caminhos() -> void:
	var w2 := Mundo.new(Mapa.abrir("vila"))
	w2.entrar("Ana", "caio")
	var c: Caminhos = w2.enxame._caminhos
	c._calcular_custos()
	var mudou := 0
	for o: Movel in w2.moveis.values().slice(0, 60):
		var e: Estado.Objeto = w2.estado.objetos[o.bloco]
		var antes := c._custos.duplicate()
		w2._mudar(o, 1 if e.estado == 0 else 0)
		mudou += int(antes != c._custos)
	var aos_poucos := c._custos.duplicate()
	c._calcular_custos()
	t.ok(mudou > 10, "alguma porta mudou o caminho")
	t.ok(aos_poucos == c._custos, "igual ao mapa refeito por inteiro")
