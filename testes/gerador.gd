extends "res://testes/ajuda.gd"
## O mundo sem fim: sempre o mesmo para a mesma semente, e dá para andar nele.

const L := Pedaco.LADO
const SEMENTE := 2026
const VIZINHOS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Pedaços montados numa grade só, para andar por ela.
class Trecho:
	var g: Gerador
	var pedacos := {}

	func _init(gerador: Gerador) -> void:
		g = gerador

	func de(b: Vector2i) -> Pedaco:
		var l := Pedaco.que_tem(b.x, b.y)
		if not pedacos.has(l):
			pedacos[l] = g.gerar(l)
		return pedacos[l]

	func tipo(camada: String, b: Vector2i) -> String:
		return Gerador.tipo_da_peca(de(b).camadas[camada][Pedaco.bloco(b.x, b.y)])

	func passa(b: Vector2i) -> bool:
		var p := de(b)
		var i := Pedaco.bloco(b.x, b.y)
		return ["chao", "paredes", "moveis", "natureza"].all(func(c: String) -> bool:
			return Gerador.tipo_da_peca(p.camadas[c][i]) == "porta" or not Gerador.bloqueia(p.camadas[c][i]))

	## Tudo a que se chega a pé, abrindo portas, sem sair do retângulo.
	func alcance(de_onde: Vector2i, limite: Rect2i) -> Dictionary:
		var visto := { de_onde: true }
		var fila: Array[Vector2i] = [de_onde]
		while fila:
			var b: Vector2i = fila.pop_back()
			for d: Vector2i in VIZINHOS:
				if limite.has_point(b + d) and not visto.has(b + d) and passa(b + d):
					visto[b + d] = true
					fila.append(b + d)
		return visto

func teste_mesma_semente_qualquer_ordem() -> void:
	var lugares: Array[Vector2i] = []
	for z in range(-9, 9, 2):
		for x in range(-9, 9, 2):
			lugares.append(Vector2i(x * 3, z * 3))
	var a := Gerador.new(SEMENTE)
	var b := Gerador.new(SEMENTE)
	var c := Gerador.new(SEMENTE + 1)
	var ida := {}
	for l in lugares:
		ida[l] = a.gerar(l).em_bytes()
	lugares.reverse()
	var diferentes := 0
	for l in lugares:
		t.ok(b.gerar(l).em_bytes() == ida[l], "pedaço %s depende da ordem" % l)
		diferentes += int(c.gerar(l).em_bytes() != ida[l])
	t.ok(diferentes > lugares.size() * 0.9, "só %d pedaços mudam com a semente" % diferentes)

func teste_oito_threads() -> void:
	var g := Gerador.new(SEMENTE)
	var um := Gerador.new(SEMENTE)
	var lugares: Array[Vector2i] = []
	for i in 160:
		lugares.append(Vector2i(i % 16 - 8, i / 16 + 6))
	var saida := []
	saida.resize(lugares.size())
	var tarefa := WorkerThreadPool.add_group_task(func(i: int) -> void: saida[i] = g.gerar(lugares[i]).em_bytes(), lugares.size(), 8)
	WorkerThreadPool.wait_for_group_task_completion(tarefa)
	for i in lugares.size():
		t.ok(saida[i] == um.gerar(lugares[i]).em_bytes(), "pedaço %s muda com threads" % lugares[i])

func teste_cantos_comuns() -> void:
	var g := Gerador.new(SEMENTE)
	var sorteio := RandomNumberGenerator.new()
	sorteio.seed = 5
	for n in 200:
		# A metade perto da Vila, onde há mais coisas para discordar.
		var r := 12 if n % 2 else 90
		var l := Vector2i(sorteio.randi_range(-r, r), sorteio.randi_range(-r, r))
		var a := g.gerar(l).alturas
		var leste := g.gerar(l + Vector2i(1, 0)).alturas
		var sul := g.gerar(l + Vector2i(0, 1)).alturas
		for k in L + 1:
			t.ok(a[k * (L + 1) + L] == leste[k * (L + 1)], "canto a leste de %s, %d" % [l, k])
			t.ok(a[L * (L + 1) + k] == sul[k], "canto ao sul de %s, %d" % [l, k])

func teste_altura_e_a_do_pedaco() -> void:
	var g := Gerador.new(SEMENTE)
	for l: Vector2i in [Vector2i(-3, 3), Vector2i(17, 4), Vector2i(-40, 21)]:
		var p := g.gerar(l)
		t.ok(absf(g.altura_em(l.x * L + 7, l.y * L + 9) - p.alturas[9 * (L + 1) + 7]) < 1e-5, "altura em %s" % l)

func teste_vila_igual_ao_tiled() -> void:
	var m := Mapa.abrir("vila")
	var g := Gerador.new(SEMENTE)
	var ipe := Gerador.peca("ipe")
	var quantas := 0
	for pz in 6:
		for px in 6:
			var p := g.gerar(Vector2i(px, pz))
			quantas += p.zonas.size()
			for h in p.alturas:
				t.ok(h == 0, "a Vila é plana")
			for nome: String in Mapa.CAMADAS:
				for i in L * L:
					var b := (pz * L + i / L) * 192 + px * L + i % L
					for andar in 2:
						var quer: int = m.camadas[nome][b + andar * 192 * 192]
						if quer == ipe:
							quer = Gerador.peca("arvore")
						var veio: int = p.camadas[nome][i] if andar == 0 else p.cima[nome][i] if p.cima else 0
						if veio != quer:
							t.ok(false, "%s %d no pedaço %d,%d, andar %d" % [nome, i, px, pz, andar])
	t.igual(quantas, m.zonas.size(), "zonas da Vila")

func teste_sai_da_vila_a_pe() -> void:
	var w2 := Trecho.new(Gerador.new(SEMENTE))
	var visto := w2.alcance(Vector2i(94, 185), Rect2i(-32, -32, 256, 256))
	for b: Vector2i in [Vector2i(94, -30), Vector2i(94, 220), Vector2i(-30, 102), Vector2i(220, 102)]:
		t.ok(visto.has(b), "não se sai da Vila para %s" % b)

## Segue a estrada bloco a bloco: 3 km para cada lado da Vila.
func teste_estradas_por_3_km() -> void:
	var g := Gerador.new(SEMENTE)
	var w2 := Trecho.new(g)
	var pior := 0.0
	var pontes := 0
	for d: Vector2i in VIZINHOS:
		var antes := Vector2i.MAX
		var h := 0.0
		for k in 3000:
			var b := g.meio_da_estrada(d, 100 + k)
			t.ok(antes == Vector2i.MAX or maxi(absi(b.x - antes.x), absi(b.y - antes.y)) <= 2, "salto na estrada em %s" % b)
			var p := w2.de(b)
			var i := Pedaco.bloco(b.x, b.y)
			t.ok(w2.tipo("chao", b) == "asfalto", "sem asfalto em %s: %s" % [b, w2.tipo("chao", b)])
			t.ok(p.agua[i] == 0 or p.ponte[i] == 1, "água sem ponte em %s" % b)
			pontes += p.ponte[i]
			var y := p.altura_no_bloco(i)
			if antes != Vector2i.MAX and b != antes:
				if absf(y - h) > Gerador.ENCOSTA_ESTRADA * Vector2(b - antes).length():
					print("  íngreme em %s: %.2f" % [b, absf(y - h)])
				pior = maxf(pior, absf(y - h) / Vector2(b - antes).length())
			antes = b
			h = y
			for lado: int in [-1, 0, 1]: # um lado ao menos fica livre dos carros largados
				if w2.passa(b + Vector2i(d.y, d.x).abs() * lado * 2):
					break
				t.ok(lado < 1, "estrada tapada em %s" % b)
	print("  encosta mais forte na estrada: %.2f; blocos de ponte: %d" % [pior, pontes])
	t.ok(pior <= Gerador.ENCOSTA_ESTRADA, "estrada íngreme demais: %.2f" % pior)

func teste_portas_dos_povoados() -> void:
	var povoados := 0
	var portas := 0
	var usados := {}
	for semente: int in [SEMENTE, 7]:
		var g := Gerador.new(semente)
		var w2 := Trecho.new(g)
		for j in range(-2, 3):
			for i in range(-2, 3):
				var v := g.povoado(Vector2i(i, j))
				if v.is_empty():
					continue
				povoados += 1
				var visto := w2.alcance(v.centro, v.caixa.grow(12))
				for lote: Dictionary in v.lotes:
					usados[lote.planta.nome] = true
					var r := Rect2i(lote.em, lote.planta.de.size)
					var chega := false
					for z in range(r.position.y, r.end.y):
						for x in range(r.position.x, r.end.x):
							var b := Vector2i(x, z)
							if w2.tipo("paredes", b) == "porta":
								portas += 1
								chega = true
								t.ok(visto.has(b), "porta sem caminho em %s (%s)" % [b, lote.planta.nome])
							var p := w2.de(b)
							t.ok(absf(p.altura_no_bloco(Pedaco.bloco(x, z)) - v.altura) < 0.001, "terreno torto em %s" % b)
							t.ok(p.agua[Pedaco.bloco(x, z)] == 0, "água na casa em %s" % b)
					t.ok(chega or lote.planta.nome in ["Feira", "Caixa-d'água"], "%s sem porta" % lote.planta.nome)
	print("  %d povoados, %d portas; construções: %s" % [povoados, portas, usados.keys()])
	t.ok(povoados >= 8 and usados.size() > 20, "poucos povoados")

func teste_biomas_em_3_km() -> void:
	for semente: int in [1, 2, 3, SEMENTE, 99991]:
		var g := Gerador.new(semente)
		var conta := {}
		var lugares := {}
		for z in range(-3000, 3001, 60):
			for x in range(-3000, 3001, 60):
				if x * x + z * z <= 9000000:
					var b := g.bioma_em(x, z)
					conta[b] = conta.get(b, 0) + 1
					lugares[b] = Vector2(x, z)
		print("  semente %d: %s" % [semente, conta])
		t.igual(conta.size(), Gerador.BIOMAS.size(), "biomas da semente %d" % semente)
		for b: String in lugares:
			t.igual(g.gerar(Pedaco.que_tem(lugares[b].x, lugares[b].y)).camadas.size(), 4)

## Peças que existem, móveis inteiros, zonas no pedaço certo e nada de ipê.
func teste_pecas_e_zonas() -> void:
	var g := Gerador.new(SEMENTE)
	var ipe := Gerador.peca("ipe")
	var grupos := {}
	for z in range(-30, 30):
		for x in range(-6, 14):
			var p := g.gerar(Vector2i(x, z))
			for andar: Dictionary in [p.camadas, p.cima]:
				for nome: String in andar:
					for id: int in andar[nome]:
						if id and (id == ipe or Gerador.tipo_da_peca(id) == ""):
							t.ok(false, "peça %d em %s" % [id, p.lugar])
			for o in p.zonas:
				t.ok(o.x >= 0 and o.z >= 0 and o.x < L and o.z < L, "zona %s fora do pedaço %s" % [o.nome, p.lugar])
				if o.tipo == "predio" and o.props.has("grupo"):
					t.ok(not grupos.has(o.props.grupo), "grupo repetido: " + str(o.props.grupo))
					grupos[o.props.grupo] = true
	print("  %d construções em 60 x 20 pedaços" % grupos.size())

func teste_agua() -> void:
	var g := Gerador.new(SEMENTE)
	var corrente := 0
	var parada := 0
	for z in range(-40, 40, 3):
		for x in range(-40, 40, 3):
			var p := g.gerar(Vector2i(x, z))
			for i in L * L:
				if Gerador.tipo_da_peca(p.camadas.chao[i]) == "agua":
					t.ok(p.agua[i] > 0, "água rasa demais em %s" % p.lugar)
					if p.correnteza[i] == Vector2.ZERO: parada += 1
					else: corrente += 1
				elif p.agua[i] > 0:
					t.ok(p.ponte[i] == 1 or p.agua[i] <= Gerador.VAU, "água funda sob o chão em %s" % p.lugar)
	print("  blocos de rio: %d; de lago: %d" % [corrente, parada])
	t.ok(corrente > 2000 and parada > 2000, "falta água")

func teste_clima() -> void:
	var g := Gerador.new(SEMENTE)
	var soma := {}
	for z in range(-3000, 3000, 250):
		for x in range(-3000, 3000, 250):
			var s: Dictionary = soma.get_or_add(g.bioma_em(x, z), { chuva = 0.0, neblina = 0.0, neve = 0.0, sol = 0.0, n = 0 })
			for h in range(0, 240, 5):
				var c := g.clima_em(x, z, h)
				for k: String in c:
					t.ok(c[k] >= 0 and c[k] <= 1, "%s fora de 0 a 1" % k)
					s[k] += c[k]
				s.n += 1
	for b: String in soma:
		print("  %s: chuva %.2f, neblina %.2f, neve %.2f, sol %.2f" % [b, soma[b].chuva / soma[b].n, soma[b].neblina / soma[b].n, soma[b].neve / soma[b].n, soma[b].sol / soma[b].n])
	t.ok(soma.sertao.chuva / soma.sertao.n < soma.brejo.chuva / soma.brejo.n, "chove menos no sertão")
	t.ok(soma.serra.neve > 0 and soma.campo.neve / soma.campo.n < 0.02, "neva só na serra")
	t.igual(g.clima_em(500, 500, 30), Gerador.new(SEMENTE).clima_em(500, 500, 30), "clima repete")

func teste_tempo() -> void:
	var g := Gerador.new(77)
	var tempos: Array[int] = []
	for z in range(-15, 15):
		for x in range(-15, 15):
			var a := Time.get_ticks_usec()
			g.gerar(Vector2i(x, z))
			tempos.append(Time.get_ticks_usec() - a)
	tempos.sort()
	var soma := 0
	for x in tempos:
		soma += x
	print("  gerar: média %.1f ms, 99%% até %.1f ms, pior %.1f ms" % [soma / 1000.0 / tempos.size(), tempos[tempos.size() * 99 / 100] / 1000.0, tempos[-1] / 1000.0])
	t.ok(soma / tempos.size() < 15000, "passou de 15 ms por pedaço")
