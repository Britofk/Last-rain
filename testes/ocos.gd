extends RefCounted
var t: Object
const D := preload("res://testes/rodar.gd")
const CASA := ["..........", "..........", "..######..", "..#....#..", "..#....#..", "..#....#..", "..##.###..", "..........", ".........."]

var e: Enxame
var m: Mapa
var corpos := {}
var mordidas := []
var batidas := []
var objetos: Array[Movel] = []

func preparar(mapa: Mapa, sorte: Callable = func() -> float: return 0.5) -> void:
	corpos.clear(); mordidas.clear(); batidas.clear()
	m = mapa.terreno()
	objetos = Movel.listar(mapa)
	var blocos := {}
	for o in objetos:
		blocos[o.bloco] = o
	e = Enxame.new(m, blocos)
	e.sorte = sorte
	e.criar = func(id: String) -> Estado.Oco:
		corpos[id] = Estado.Oco.new()
		return corpos[id]
	e.remover = func(id: String) -> void: corpos.erase(id)
	e.morder = func(_p: String, d: int) -> void: mordidas.append(d)
	e.bater = func(b: int, _d: float) -> void:
		batidas.append(b)
		if batidas.size() == 4:
			blocos[b].aplicar(m, 2)
			e.terreno_mudou()

func rodar(n: int, presas: Array[Enxame.Presa] = []) -> void:
	for i in n:
		e.passo(Regras.PASSO, presas)

func presa(x: float, z: float, barulho := 0.0, visivel := 1.0, livre := false) -> Array[Enxame.Presa]:
	var p := Enxame.Presa.new()
	p.id = "p"; p.x = x; p.z = z; p.barulho = barulho; p.visivel = visivel; p.livre = livre
	return [p]

func derrubar() -> Dictionary:
	return Regras.EMPURRAO.merged({ derruba = true })

func teste_ouve_da_a_volta_e_morde() -> void:
	preparar(D.desenho(CASA))
	var c: Estado.Oco = corpos[e.por(0, 5.5, 0.5)]
	rodar(400, presa(5.5, 3.5, Regras.BARULHO.correr))
	t.ok(Vector2(c.x - 5.5, c.z - 3.5).length() < 1.4 and mordidas.size() > 0)

func teste_nao_percebe_quieto_atras_da_parede() -> void:
	preparar(D.desenho(CASA))
	var c: Estado.Oco = corpos[e.por(0, 5.5, 0.5)]
	c.direcao = 0
	rodar(20, presa(5.5, 3.5))
	t.ok(c.acao != Regras.Acao.CORRER)

func teste_tres_socos_derrubam_e_o_corpo_some() -> void:
	preparar(D.desenho(CASA))
	var id := e.por(0, 1, 1.9)
	var c: Estado.Oco = corpos[id]
	for i in 3:
		t.igual(e.golpear(c.x, c.z - 1, 0, Regras.SOCO), 1)
	t.ok(not c.vivo)
	t.igual(e.golpear(1, 1, 0, Regras.SOCO), 0)
	rodar(201)
	t.ok(not corpos.has(id))

func teste_soco_nao_pega_atras_nem_atraves_da_parede() -> void:
	preparar(D.desenho(CASA))
	e.por(0, 5.5, 1.6)
	t.igual([e.golpear(5.5, 0.8, PI, Regras.SOCO), e.golpear(5.5, 3.01, PI, Regras.SOCO)], [0, 0])

func teste_arromba_a_porta() -> void:
	preparar(D.desenho(["..........", "..........", "..##D###..", "..#....#..", "..#....#..", "..######..", ".........."]))
	var c: Estado.Oco = corpos[e.por(0, 4.5, 0.6)]
	rodar(500, presa(4.5, 4, Regras.BARULHO.correr))
	t.ok(batidas.size() == 4 and c.z > 2.7)

func teste_passa_a_cerca_e_cai() -> void:
	preparar(D.desenho(["......", "......", "======", "......", "......", "......"]))
	var c: Estado.Oco = corpos[e.por(0, 2.5, 1)]
	var vistas := {}
	for i in 200:
		rodar(1, presa(2.5, 5, Regras.BARULHO.correr))
		vistas[c.acao] = true
	t.ok(c.travessias == 1 and vistas.has(Regras.Acao.TRANSPOR) and vistas.has(Regras.Acao.CAIDO) and c.z > 3)

## De todo lugar em volta, chega a todo canto do quintal: nem quina, nem emenda, nem fileira dupla de cercas pode prender.
func teste_nenhuma_cerca_prende() -> void:
	const QUINTAIS := [
		["..........", "..........", "..======..", "..=....=..", "..=....=..", "..======..", "..........", ".........."],
		["..........", "..........", "..======..", "..=..=.=..", "..=..=.=..", "..======..", "..........", ".........."],
		["..........", "...====...", "..======..", "..=....=..", "..=....=..", "..======..", "..........", ".........."],
		["..........", "..........", "..##W###..", "..#....W..", "..#....#..", "..======..", "..........", ".........."]]
	for q in QUINTAIS.size():
		for de: Vector2 in [Vector2(0.5, 0.5), Vector2(2.7, 1.1), Vector2(1.4, 2.2), Vector2(9.3, 3.9), Vector2(7.2, 6.7), Vector2(5.0, 7.5), Vector2(1.5, 5.8)]:
			for ate: Vector2 in [Vector2(3.5, 3.5), Vector2(6.5, 4.5), Vector2(4.1, 4.4)]:
				preparar(D.desenho(QUINTAIS[q]))
				for o in objetos:
					o.aplicar(m, Regras.JANELA.limpa)
				e.terreno_mudou()
				var c: Estado.Oco = corpos[e.por(0, de.x, de.y)]
				var mente: Enxame.Mente = e.mentes.values()[0]
				for i in 1200:
					mente.destino = ate
					mente.lembra_ate = 1e9
					rodar(1)
					if Vector2(c.x, c.z).distance_to(ate) <= 0.75:
						break
				t.ok(Vector2(c.x, c.z).distance_to(ate) <= 0.75, "quintal %d, de %s a %s: parou em %.2f, %.2f" % [q, de, ate, c.x, c.z])

## Já no bloco de quem procura, mas com um móvel entre os dois.
func teste_quina_no_ultimo_passo() -> void:
	preparar(D.campo(6))
	m.solido[2 * 6 + 3] = 1
	e.terreno_mudou()
	var c: Estado.Oco = corpos[e.por(0, 2.95, 3.31)]
	e.barulho(2.0, 3.0, 5)
	var perto := INF
	for i in 60:
		rodar(1)
		perto = minf(perto, Vector2(c.x - 2.0, c.z - 3.0).length())
	t.ok(perto < 0.75, "chegou a %.2f m" % perto)

func teste_moita_esconde_menos_de_quem_viu_entrar() -> void:
	for seguia: int in [0, 20]:
		preparar(D.campo(12))
		var c: Estado.Oco = corpos[e.por(0, 6, 2)]
		c.direcao = 0
		rodar(seguia, presa(6, 7))
		rodar(160, presa(6, 7, 0, Regras.VISIVEL.na_moita))
		t.igual(Vector2(c.x - 6, c.z - 7).length() < 2.5, seguia > 0)

func teste_vidro_e_grito_chamam() -> void:
	preparar(D.campo(24))
	var c: Estado.Oco = corpos[e.por(0, 3, 12)]
	e.barulho(15, 12, Regras.BARULHO.vidro)
	rodar(100)
	t.ok(c.x > 5)
	preparar(D.campo(24))
	var g: Estado.Oco = corpos[e.por(Regras.Oco.GRITADOR, 12, 12)]
	var longe: Estado.Oco = corpos[e.por(0, 1, 12)]
	g.direcao = 0
	rodar(50, presa(12, 16))
	t.ok(g.gritos == 1 and longe.x > 1.8)

func teste_empurrao() -> void:
	preparar(D.campo(9))
	var c: Estado.Oco = corpos[e.por(0, 4.5, 4.5)]
	t.igual(e.golpear(4.5, 3.6, 0, derrubar()), 1)
	rodar(12)
	t.ok(c.acao == Regras.Acao.DERRUBADO and c.z > 4.5 + Regras.EMPURRAO.longe * 0.8 and is_equal_approx(absf(c.direcao), PI))
	rodar(30, presa(c.x, c.z - 0.8))
	t.igual(mordidas, [])
	rodar(40, presa(c.x, c.z - 0.8))
	t.ok(mordidas.size() > 0)
	preparar(D.desenho(["......", "......", "......", "######", "......"]))
	c = corpos[e.por(0, 2.5, 2.5)]
	e.golpear(2.5, 1.6, 0, derrubar())
	rodar(20)
	t.ok(c.z < 3.4, "atravessou a parede")

func teste_esquivando_nao_e_mordido() -> void:
	for livre: bool in [true, false]:
		preparar(D.campo(9))
		e.por(0, 4.5, 4.5)
		rodar(30, presa(4.5, 5.3, 5, 1, livre))
		t.igual(mordidas.size() > 0, not livre)

func teste_trinta_perseguindo_cabem_no_tempo() -> void:
	var sorteio := RandomNumberGenerator.new()
	sorteio.seed = 7
	preparar(Mapa.carregar(), sorteio.randf)
	e.povoar()
	t.igual(corpos.size(), 30)
	var pior := 0
	var inicio := Time.get_ticks_usec()
	for i in 600:
		var a := Time.get_ticks_usec()
		rodar(1, presa(32 + sin(i / 40.0) * 8, 32.5, 99))
		pior = maxi(pior, Time.get_ticks_usec() - a)
	var media := (Time.get_ticks_usec() - inicio) / 600000.0
	print("  média por passo: %.2f ms, pior: %.1f ms (limite do jogo: 50)" % [media, pior / 1000.0])
	t.ok(media < 12)
	for c: Estado.Oco in corpos.values():
		t.ok(c.acao == Regras.Acao.TRANSPOR or m.cabe(c.x, c.z))

## Persegue quem está em "ate" até morder. Devolve em quantos passos, ou -1.
func cacar(de: Vector2, ate: Vector2, passos := 900) -> int:
	e.mentes.clear(); mordidas.clear()
	e.por(0, de.x, de.y)
	for i in passos:
		rodar(1, presa(ate.x, ate.y, 99))
		if mordidas:
			return i
	return -1

## Entre a parede da casa e a cerca vizinha há frestas de 20 cm em que nenhum caminho chega: não se pula para lá,
## e um Oco de mundo antigo que esteja numa delas sai por cima da cerca, não pela parede.
func teste_fresta_atras_da_cerca() -> void:
	preparar(D.desenho([".........", "..###=...", "....#=...", "....#=...", "..###=...", ".........", "........."]))
	for z: float in [1.9, 2.0, 2.05, 2.95, 3.0, 4.0]:
		t.ok(Movimento.achar_travessia(m, 6.2, z, -1, 0) == null, "pulou para a fresta em %.2f" % z)
		for x: float in [4.9, 4.95, 5.05]:
			t.ok(cacar(Vector2(x, z), Vector2(8, 3), 120) >= 0, "preso em %.2f, %.2f" % [x, z])
	t.ok(Movimento.achar_travessia(m, 4.95, 2.0, 1, 0) != null, "um jogador de mundo antigo sai dela pulando")
	t.ok(m.cabe(6.0, 2.0) and m.cabe(5.95, 2.0) and m.cabe(4.0, 3.0) and m.cabe(5.0, 5.0), "encostado na cerca ou na parede continua cabendo")

## Quem ficou dentro de uma cerca, onde o corpo não cabe, sai dela.
func teste_sai_de_dentro_da_cerca() -> void:
	preparar(D.desenho([".......", ".......", "..===..", ".......", "......."]))
	for de: Vector2 in [Vector2(3, 2.5), Vector2(3.9, 2.5), Vector2(2.5, 2.3), Vector2(4.4, 2.8)]:
		for ate: Vector2 in [Vector2(3, 0.5), Vector2(3, 4.5)]:
			t.ok(not m.cabe(de.x, de.y) and cacar(de, ate) >= 0, "preso em %s" % de)
