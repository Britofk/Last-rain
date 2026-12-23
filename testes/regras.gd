extends RefCounted
var t: Object
const D := preload("res://testes/rodar.gd")

class Corpo:
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var direcao := 0.0
	func _init(a: float, b: float) -> void:
		x = a
		z = b

static func grossa(solido: Callable) -> Mapa:
	var m := Mapa.new()
	m.dimensionar(6, 6)
	for i in 36:
		m.solido[i] = int(solido.call(i % 6, i / 6))
	return m

func teste_anda_e_corre_na_velocidade_certa() -> void:
	var m := grossa(func(_x: int, _z: int) -> bool: return false)
	for v: float in [1.6, 4.0]:
		var c := Corpo.new(1, 1)
		for i in 20:
			Movimento.mover(m, c, 1, 0, v * Regras.PASSO)
		t.ok(absf(c.x - 1 - v) < 1e-5)

func teste_nao_atravessa_parede_e_desliza() -> void:
	var m := grossa(func(x: int, _z: int) -> bool: return x == 3)
	var c := Corpo.new(2, 1)
	var k := Movimento.validar({ dx = 1, dz = 1, correr = true })
	for i in 60:
		Movimento.mover(m, c, k.dx, k.dz, 4 * Regras.PASSO)
	t.ok(c.x <= 2.7 and c.z > 4)
	for i in 100:
		Movimento.mover(m, c, -1, 0, 4 * Regras.PASSO)
	t.ok(c.x >= 0.3, "saiu do mapa")

func teste_contorna_quina_e_passa_na_porta() -> void:
	var m := grossa(func(x: int, z: int) -> bool: return z == 3 and x != 2)
	for x: float in [2.1, 2.9]:
		var c := Corpo.new(x, 1.5)
		for i in 40:
			Movimento.mover(m, c, 0, 1, 4 * Regras.PASSO)
			t.ok(m.cabe(c.x, c.z))
		t.ok(c.z > 5)
	var reto := Corpo.new(4.5, 1.5)
	for i in 40:
		Movimento.mover(m, reto, 0, 1, 4 * Regras.PASSO)
	t.ok(reto.z < 2.71 and reto.x == 4.5)

func teste_comando_adulterado() -> void:
	var c := Movimento.validar({ dx = 900, dz = 0, correr = "sim" })
	t.ok(c.dx == 1 and c.dz == 0 and not c.correr and not c.agachar)
	for ruim: Variant in [null, "x", { dx = NAN, dz = 1 }, { dx = INF, dz = 0 }, {}, { dx = [], dz = {} }]:
		t.ok(not Movimento.validar(ruim).anda())

func teste_pulo_nao_passa_da_cerca_mas_a_travessia_passa() -> void:
	var m := D.desenho(["......", "......", "......", "======", "......", "......", "######", "......"])
	for correr: bool in [false, true]:
		var c := Corpo.new(2.5, 2.6)
		var s := Movimento.saltar(Movimento.comando(0, 1, correr), 1.6, 4)
		while not Movimento.passo_salto(m, c, s, Regras.PASSO):
			t.ok(m.cabe(c.x, c.z))
		t.ok(c.z < 3.2)
	for caso: Array in [[2.6, 1.0], [3.1, 1.0], [4.4, -1.0]]:
		var c := Corpo.new(2.3, caso[0])
		var v := Movimento.achar_travessia(m, c.x, c.z, 0, caso[1])
		t.ok(v != null)
		var n := 1
		while not Movimento.passo_travessia(c, v, Regras.PASSO):
			n += 1
		t.ok(absf(n * Regras.PASSO - Movimento.TRANSPOR.duracao) < 0.06)
		t.ok(is_equal_approx(c.x, 2.3) and is_equal_approx((c.z - 3.5) * caso[1], 0.6) and m.cabe(c.x, c.z))
	t.ok(Movimento.achar_travessia(m, 2.5, 1, 0, 1) == null, "longe")
	t.ok(Movimento.achar_travessia(m, 2.5, 5.9, 0, 1) == null, "parede")

func teste_janela_e_porta() -> void:
	var m := D.desenho(["......", "......", "##W#D#", "......", "......"]).terreno()
	var l := Movel.listar(m)
	t.igual([l[0].tipo, l[1].tipo, l[0].em_x], ["janela", "porta", true])
	t.ok(Movimento.achar_travessia(m, 2.7, 1.9, 0, 1) == null)
	l[0].aplicar(m, Regras.JANELA.quebrada)
	t.igual(Movimento.achar_travessia(m, 2.7, 1.9, 0, 1).x1, 2.5)
	t.ok(not m.cabe(2.5, 2.5))
	t.igual([m.visao_livre(2.5, 0.5, 2.5, 4.5), m.visao_livre(4.5, 0.5, 4.5, 4.5), m.visao_livre(0.5, 0.5, 0.5, 4.5)], [true, false, false])
	l[1].aplicar(m, Regras.PORTA.aberta)
	t.igual([m.visao_livre(4.5, 0.5, 4.5, 4.5), m.linha_livre(4.5, 0.5, 4.5, 4.5), m.bloco_solido(4, 2)], [true, true, false])

func teste_mapa_tudo_alcancavel() -> void:
	var m := Mapa.carregar()
	t.igual([m.largura, m.fundo], [64, 64])
	var portas := {}
	for o in Movel.listar(m):
		if o.tipo == "porta":
			portas[o.bloco] = true
	var ini: Dictionary = m.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "inicio")[0]
	var fila := [Vector2i(int(ini.x), int(ini.z))]
	var visto := { fila[0]: true }
	while fila:
		var b: Vector2i = fila.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := b + d
			if not visto.has(n) and (not m.bloco_solido(n.x, n.y) or portas.has(n.y * m.largura + n.x)):
				visto[n] = true
				fila.append(n)
	for casa in m.zonas:
		if casa.tipo == "interior":
			for z in range(casa.z, casa.z + casa.fundo):
				for x in range(casa.x, casa.x + casa.largura):
					t.ok(m.bloco_solido(x, z) or visto.has(Vector2i(x, z)), "%s %d,%d" % [casa.nome, x, z])

func teste_portas_e_janelas_em_paredes_retas() -> void:
	var m := Mapa.carregar()
	var l := Movel.listar(m)
	t.ok(l.filter(func(o: Movel) -> bool: return o.tipo == "janela").size() > 15)
	for o in l:
		var d := 1 if o.em_x else m.largura
		for i: int in [o.bloco - d, o.bloco + d]:
			t.ok(m.fina[i] == 1 and m.pulavel[i] != 1, "%s %d,%d" % [o.tipo, o.x, o.z])

func teste_portas_alcancam_dos_dois_lados() -> void:
	var m := Mapa.carregar().terreno()
	var l := Movel.listar(m)
	var portas := l.filter(func(o: Movel) -> bool: return o.tipo == "porta")
	for o: Movel in portas:
		for lado: float in [-1.0, 1.0]:
			for d: float in [0.2, 0.35]:
				var s: Vector2 = o.sair_do_vao(o.x + 0.5 + (0.0 if o.em_x else lado * d), o.z + 0.5 + (lado * d if o.em_x else 0.0), 0)
				t.ok(m.cabe(s.x, s.y))
				t.igual(signf(s.y - o.z - 0.5 if o.em_x else s.x - o.x - 0.5), lado)
	for o: Movel in portas:
		o.aplicar(m, Regras.PORTA.aberta)
	var vezes := 0
	for o: Movel in portas:
		for lado: float in [-1.0, 1.0]:
			for d: float in [0.0, 0.3, 0.6, 1.0, 1.4, 1.8, 2.0]:
				var x := o.x + 0.5 + (0.0 if o.em_x else lado * d)
				var z := o.z + 0.5 + (lado * d if o.em_x else 0.0)
				if not m.cabe(x, z):
					continue
				for a in 8:
					vezes += 1
					var p := Movel.perto(m, l, x, z, a * PI / 4)
					t.ok(p != null and p.tipo == "porta", "porta %d, %s m" % [o.bloco, lado * d])
	t.ok(vezes > 900)

func teste_catalogo() -> void:
	var usados := []
	for s: Dictionary in Itens.SAQUE.values():
		usados.append_array(s.itens.keys())
	for r: Dictionary in Itens.RECEITAS:
		usados.append(r.get("faz", "madeira"))
		usados.append_array(r.usa.keys())
	for l: Array in Itens.COMECO.values():
		usados.append_array(l)
	for i: Dictionary in Itens.ITENS.values():
		if i.has("sobra"):
			usados.append(i.sobra)
	t.igual(usados.filter(func(i: String) -> bool: return not Itens.ITENS.has(i)), [])
	var m := Mapa.carregar()
	var moveis := Itens.recipientes(m)
	t.ok(moveis.size() > 20)
	for r in moveis:
		t.ok(Itens.SAQUE.has(r.tabela) and Itens.NOME_MOVEL.has(r.tipo) and diante(m, r) != Vector2.INF, "%s %d,%d" % [r.tipo, r.x, r.z])
	for nome: String in Itens.SAQUE:
		for i in 50:
			for s in Itens.sortear(nome):
				t.ok(Itens.ITENS.has(s))

## Um lugar de onde a mão chega no móvel.
static func diante(m: Mapa, r: Itens.Recipiente) -> Vector2:
	for b in r.blocos:
		for d: Vector2 in [Vector2(0.5, 1.4), Vector2(0.5, -0.4), Vector2(1.4, 0.5), Vector2(-0.4, 0.5)]:
			var p := Vector2(b % m.largura, b / m.largura) + d
			if m.cabe(p.x, p.y) and Itens.alcanca_movel(m, r.blocos, p.x, p.y) != Vector2.INF:
				return p
	return Vector2.INF

func teste_estado_viaja_por_diferencas() -> void:
	var a := Mundo.new()
	var b := Estado.new()
	a.entrar("Ana", "dandara")
	var antes := {}
	for i in 60:
		a.receber("1", "mover", { dx = 1.0, dz = 0.0 })
		if i == 30:
			a.estado.chao["x"] = Estado.novo_item("agua")
		if i == 40:
			a.estado.chao.erase("x")
		a.passo()
		var agora := a.estado.retrato()
		b.aplicar(a.estado.tick, bytes_to_var(var_to_bytes(Estado.diferenca(antes, agora))))
		antes = agora
		if i == 35:
			t.ok(b.chao.has("x"))
	t.igual(b.retrato(), antes)
	t.ok(b.chao.is_empty() and b.jogadores["1"].itens.size() == Itens.COMECO.dandara.size())
