extends "res://testes/ajuda.gd"
## A Vila do Calado: dá para ir a todo lugar, e nada ficou sem dono ou sem saída.

func teste_plano_aprovado() -> void:
	var m := Mapa.abrir("vila")
	t.igual([m.nome, m.largura, m.fundo, m.fundo_andar], ["vila", 192, 384, 192])
	var nomes := {}
	for z in m.zonas:
		if z.tipo == "interior":
			nomes[z.props.grupo] = true
	t.igual(nomes.keys().filter(func(n: String) -> bool: return n.begins_with("Casa ")).size(), 20)
	for n: String in ["Igreja", "Escola", "Mercado", "Farmácia", "Prefeitura", "Posto de gasolina"]:
		t.ok(nomes.has(n), n)
	var modelos := Geo.ler_modelos("predios")
	for z in m.zonas:
		if z.tipo == "predio":
			t.ok(modelos.has(z.props.modelo) or modelos.has(z.props.modelo + "_cima"), "modelo de " + z.nome)

## Tudo a que se chega a pé desde o início, abrindo portas e usando as escadas de frente. Um valor por bloco; a escada conta só no térreo.
func _alcance(m: Mapa, portas: Dictionary) -> PackedByteArray:
	var ini: Dictionary = m.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "inicio")[0]
	var fila := PackedInt32Array([int(ini.z) * m.largura + int(ini.x)])
	var visto := PackedByteArray()
	visto.resize(m.solido.size())
	var acima := m.fundo_andar * m.largura
	while fila:
		var b := fila[-1]
		fila.resize(fila.size() - 1)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := b + d.x + d.y * m.largura
			var s: Vector2i = Mapa.SOBE[m.degrau[b]]
			if s: # na escada: só para cima ou para baixo
				if d != s and d != -s:
					continue
				if d == s and not m.degrau[n]:
					n += acima
			elif n >= 0 and n < visto.size() and m.degrau[n]:
				var sobe: Vector2i = Mapa.SOBE[m.degrau[n]]
				if d != (sobe if b < acima else -sobe):
					continue
				if b >= acima:
					n -= acima
			if n >= 0 and n < visto.size() and not visto[n] and (not m.solido[n] or portas.has(n)):
				visto[n] = 1
				fila.append(n)
	return visto

func teste_tudo_alcancavel() -> void:
	var m := Mapa.abrir("vila")
	var portas := {}
	for o in Movel.listar(m):
		if o.tipo == "porta":
			portas[o.bloco] = true
	var visto := _alcance(m, portas)
	for c in m.zonas:
		if c.tipo == "interior":
			for z in range(int(c.z), int(c.z + c.fundo)):
				for x in range(int(c.x), int(c.x + c.largura)):
					var i := z * m.largura + x
					t.ok(m.bloco_solido(x, z) or m.degrau[i] > 0 or visto[i] == 1, "%s: não se chega em %d,%d" % [c.nome, x, z])
	for bloco: int in portas:
		t.ok(visto[bloco] == 1, "porta isolada em %d,%d" % [bloco % m.largura, bloco / m.largura])
	for i in m.degrau.size() / 2:
		t.ok(not m.degrau[i] or visto[i] == 1, "não se chega à escada em %d,%d" % [i % m.largura, i / m.largura])

func teste_escadas() -> void:
	var m := Mapa.abrir("vila")
	var acima := m.fundo_andar * m.largura
	var onde := {}
	for i in acima:
		t.ok(m.degrau[i] == m.degrau[i + acima], "a escada em %d,%d não é a mesma nos dois andares" % [i % m.largura, i / m.largura])
		if not m.degrau[i]:
			continue
		var passo := m._para(m.degrau[i])
		if m.degrau[i - passo] == m.degrau[i]:
			continue
		var n := 1
		while m.degrau[i + passo * n] == m.degrau[i]:
			n += 1
		var x := i % m.largura
		var z := i / m.largura
		var nome := "%d,%d" % [x, z]
		t.igual(n, 4, "blocos da escada em " + nome)
		t.ok(not m.solido[i - passo], "pé entupido em " + nome)
		t.ok(not m.solido[i + passo * n + acima] and m.camadas.chao[i + passo * n + acima] > 0, "alto entupido em " + nome)
		for k in n:
			t.igual(m.camadas.chao[i + passo * k + acima], 0, "o vão não tem piso em " + nome)
		# Sobe e desce de verdade, com o corpo de um jogador.
		var s: Vector2i = Mapa.SOBE[m.degrau[i]]
		var c := Estado.Oco.new()
		c.x = x + 0.5 - s.x
		c.z = z + 0.5 - s.y
		for k in 50:
			Movimento.mover(m, c, s.x, s.y, 0.1)
		t.ok(m.andar(c.z) == 1 and not m.na_escada(c.x, c.z), "ninguém sobe em %s: parou em %.1f,%.1f" % [nome, c.x, c.z])
		for k in 50:
			Movimento.mover(m, c, -s.x, -s.y, 0.1)
		t.ok(m.andar(c.z) == 0 and not m.na_escada(c.x, c.z), "ninguém desce em %s: parou em %.1f,%.1f" % [nome, c.x, c.z])
		for o in m.zonas:
			if o.tipo == "interior" and o.props.get("andar", 0) == 1 and Mapa.dentro_da_zona(o, x + 0.5, z + 0.5 + m.fundo_andar):
				onde.get_or_add(o.props.grupo, []).append("%s sobe para %s" % [nome, ["", "leste", "oeste", "sul", "norte"][m.degrau[i]]])
	print("  escadas: ", onde)
	for nome: String in ["Casa 2", "Casa 4", "Casa 7", "Casa 10", "Casa 13", "Casa 14", "Casa 15", "Casa 19", "Prefeitura"]:
		t.igual(onde.get(nome, []).size(), 2 if nome in ["Casa 4", "Prefeitura"] else 1, "fileiras de escada em " + nome)

## Em cima só há piso dentro das casas que têm andar.
func teste_nada_no_ar() -> void:
	var m := Mapa.abrir("vila")
	var casas := m.zonas.filter(func(z: Dictionary) -> bool: return z.props.get("andar", 0) == 1)
	for i in range(m.fundo_andar * m.largura, m.fundo * m.largura):
		if m.camadas.chao[i] or m.camadas.paredes[i] or m.camadas.moveis[i] or m.camadas.natureza[i]:
			var x := i % m.largura
			var z := i / m.largura
			t.ok(casas.any(func(c: Dictionary) -> bool: return Mapa.dentro_da_zona(c, x + 0.5, z + 0.5)), "algo solto em %d,%d" % [x, z])
	for c: Dictionary in casas:
		t.ok(m.zonas.any(func(z: Dictionary) -> bool: return z.tipo == "interior" and not z.props.has("andar") and z.props.grupo == c.props.grupo), "térreo de " + c.nome)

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
	for nome: String in ["mercado", "farmacia", "escola", "igreja", "barraca", "escritorio"]:
		t.ok(tabelas.has(nome), nome)

func teste_mundo_guardado_lembra_do_mapa() -> void:
	var w2 := Mundo.new(Mapa.abrir("vila"))
	t.ok(w2.mapa.cabe(94.5, 185.5))
	var d := w2.guardar()
	t.igual(d.mapa, "vila")
	var quantos := w2.enxame.mentes.size()
	t.ok(quantos > 55 and quantos <= 75, "%d Ocos na vila" % quantos)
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

## Cada parede só muda o que cabe a 0,1, 0,3, 0,5, 0,7 e 0,9 m do começo do bloco: um ponto entre cada par desses vale por todos.
const AMOSTRAS := [0.05, 0.2, 0.4, 0.6, 0.8, 0.95]

func _amostra(m: Mapa, x: float, z: float) -> int:
	var k := [x, z].map(func(v: float) -> int: return floori(v) * 6 + [0.1, 0.3, 0.5, 0.7, 0.9, 1.0].find_custom(func(f: float) -> bool: return v - floorf(v) < f - 1e-6))
	return k[1] * m.largura * 6 + k[0]

func _ponto(m: Mapa, s: int) -> Vector2:
	var l := m.largura * 6
	return Vector2(s % l / 6 + AMOSTRAS[s % 6], s / l / 6 + AMOSTRAS[s / l % 6])

## Todo ponto a que um jogador chega, andando ou passando por cima de cercas e janelas, nos dois andares.
## "folgado": blocos sem nada em volta, onde o corpo sempre cabe.
func _onde_se_anda(m: Mapa, inicio: Vector2, folgado: PackedByteArray) -> PackedInt32Array:
	var l := m.largura * 6
	var visto := PackedByteArray()
	visto.resize(l * m.fundo * 6)
	var fila := PackedInt32Array([_amostra(m, inicio.x, inicio.y)])
	visto[fila[0]] = 1
	var n := 0
	while n < fila.size():
		var s := fila[n]
		n += 1
		var b := s / l / 6 * m.largura + s % l / 6
		var p := _ponto(m, s)
		for d: int in [1, -1, l, -l]:
			var k := s + d
			if visto[k]:
				continue
			if not folgado[k / l / 6 * m.largura + k % l / 6]:
				var q := _ponto(m, k)
				var sobe := int(m.troca_de_andar(p.x, p.y, q.x, q.y))
				k += sobe * 6 * l
				if visto[k] or not m.cabe(q.x, q.y + sobe):
					continue
			visto[k] = 1
			fila.append(k)
		if folgado[b] or m.junto_da_escada(p.x, p.y):
			continue
		for d: Vector2i in Mapa.SOBE.slice(1):
			if not m.pulavel[b] and not m.pulavel[b + d.x + d.y * m.largura]:
				continue
			var v := Movimento.achar_travessia(m, p.x, p.y, d.x, d.y)
			if v and not m.junto_da_escada(v.x1, v.z1):
				var k := _amostra(m, v.x1 - d.x * 0.01, v.z1 - d.y * 0.01) # cai bem na divisa entre duas amostras
				if not visto[k]:
					visto[k] = 1
					fila.append(k)
	return fila

## Nenhum lugar seguro: onde quer que um jogador se meta, um Oco vindo de fora o morde, e um Oco que esteja ali sai atrás de quem está fora.
## Em bloco livre com o meio dele à vista, o caminho por blocos já garante isso; os outros pontos são perseguidos de verdade.
func teste_nenhum_lugar_seguro() -> void:
	var o: Object = load("res://testes/ocos.gd").new()
	o.t = t
	o.preparar(Mapa.abrir("vila"))
	var m: Mapa = o.m
	for x: Movel in o.objetos:
		x.aplicar(m, Regras.PORTA.aberta if x.tipo == "porta" else Regras.JANELA.limpa)
	o.e.terreno_mudou()
	var cam: Caminhos = o.e._caminhos
	var ini: Dictionary = m.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "inicio")[0]
	var chega := cam.alcancaveis(Vector2i(ini.x, ini.z))
	var folgado := PackedByteArray()
	folgado.resize(m.solido.size())
	for i in range(m.largura + 1, m.solido.size() - m.largura - 1):
		folgado[i] = int([0, 1, -1, m.largura, -m.largura, m.largura + 1, m.largura - 1, 1 - m.largura, -1 - m.largura].all(func(d: int) -> bool: return not m.solido[i + d] and not m.degrau[i + d]))
	var pontos := _onde_se_anda(m, Vector2(ini.x + 0.5, ini.z + 0.5), folgado)
	var l := m.largura * 6
	var casos := {} # um de cada bloco
	var fora_do_mapa := 0
	for s in pontos:
		var bloco := s / l / 6 * m.largura + s % l / 6
		if folgado[bloco] or m.degrau[bloco] or casos.has(bloco):
			continue
		var p := _ponto(m, s)
		var b := m.bloco_livre(p.x, p.y)
		var solido := m.bloco_solido(b.x, b.y)
		fora_do_mapa += int(solido)
		if not solido:
			t.ok(chega[cam._na_borda(b.y * m.largura + b.x)] == 1, "não há caminho até %s" % p)
		if solido or not m.linha_livre(b.x + 0.5, b.y + 0.5, p.x, p.y):
			casos[bloco] = p
	var seguros := []
	var presos := []
	for p: Vector2 in casos.values():
		var fora := m.lugar_perto(p.x, p.y, func(x: int, z: int) -> bool:
			return chega[cam._na_borda(z * m.largura + x)] == 1 and not m.bloco_solido(x, z) and not m.degrau[z * m.largura + x] and Vector2(x + 0.5, z + 0.5).distance_to(p) > 3)
		if o.cacar(fora, p) < 0: seguros.append(p)
		if o.cacar(p, fora) < 0: presos.append(p)
	print("  %d pontos a pé, %d blocos sem bloco livre, %d perseguições; seguros: %d, de onde o Oco não sai: %d" % [pontos.size(), fora_do_mapa, casos.size() * 2, seguros.size(), presos.size()])
	t.igual(seguros, [], "lugares seguros")
	t.igual(presos, [], "Ocos presos")

## A quina da Casa 13 em que um jogador ficou a salvo, com o Oco dentro do muro vizinho.
func teste_quina_da_casa_13() -> void:
	var o: Object = load("res://testes/ocos.gd").new()
	o.t = t
	o.preparar(Mapa.abrir("vila"))
	for de: Vector2 in [Vector2(36.9, 80.5), Vector2(36.9, 81.2), Vector2(37.5, 82), Vector2(34, 76), Vector2(39, 73), Vector2(45, 75)]:
		t.ok(o.cacar(de, Vector2(36.96, 74.96)) >= 0, "de %s" % de)
