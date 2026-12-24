extends RefCounted
## Escadas e andar de cima, num mapa pequeno: 7 x 8 por andar, escada na coluna 3, do bloco z=5 (pé) ao z=2 (alto).
var t: Object
const D := preload("res://testes/rodar.gd")

func casa() -> Mapa:
	var l := []
	for i in 16:
		l.append(".......")
	var m := D.desenho(l)
	m.fundo_andar = 8
	var chao := PackedInt32Array()
	chao.resize(7 * 16)
	chao.fill(1)
	m.camadas.chao = chao
	for a in 2:
		for z in range(2, 6):
			m.degrau[(z + a * 8) * 7 + 3] = 4 # sobe para o norte
	m._subir_andares()
	return m

func corpo(x: float, z: float) -> Estado.Oco:
	var c := Estado.Oco.new()
	c.x = x
	c.z = z
	return c

func teste_sobe_e_desce() -> void:
	var m := casa()
	var c := corpo(3.5, 7.0)
	for i in 65:
		Movimento.mover(m, c, 0, -1, 0.1)
	t.ok(m.andar(c.z) == 1, "chegou em cima")
	t.ok(is_equal_approx(m.altura(c.x, c.z), Regras.ALTURA_ANDAR), "altura do andar")
	for i in 65:
		Movimento.mover(m, c, 0, 1, 0.1)
	t.ok(m.andar(c.z) == 0 and m.altura(c.x, c.z) == 0, "voltou ao térreo")

func teste_lados_barram() -> void:
	var m := casa()
	for z: float in [3.5, 11.5]:
		var c := corpo(1.5, z)
		for i in 40:
			Movimento.mover(m, c, 1, 0, 0.1)
		t.ok(c.x < 3.0, "não entra de lado em z=%s" % z)

func teste_caminho_passa_pela_escada() -> void:
	var m := casa()
	var cam := Caminhos.new(m, {})
	for v: Array in [[Vector2(0.5, 7.5), Vector2(0.5, 14.5)], [Vector2(0.5, 14.5), Vector2(0.5, 7.5)]]:
		var c := corpo(v[0].x, v[0].y)
		for i in 400:
			if m.andar(c.z) == m.andar(v[1].y) and not m.na_escada(c.x, c.z):
				break
			var r := cam.proximo(c.x, c.z, v[1].x, v[1].y)
			if not r:
				break
			var d := Vector2(r.x - c.x, r.z - c.z).normalized()
			Movimento.mover(m, c, d.x, d.y, 0.1)
		t.ok(m.andar(c.z) == m.andar(v[1].y), "de %s para %s parou em %s,%s" % [v[0], v[1], c.x, c.z])

func teste_nao_ve_atraves_do_piso() -> void:
	var m := casa()
	t.ok(not m.visao_livre(1.5, 4.5, 1.5, 12.5), "um embaixo do outro")
	t.ok(m.visao_livre(3.5, 2.5, 3.5, 9.5), "no alto da escada")

# ---------- mapas inteiros, com servidor ----------

## O que cada letra põe no mapa: chão vazio no espaço, parede, porta, janela, armário, mesa e escadas (para onde sobem).
const LETRAS := { "#": "parede", "D": "porta", "W": "janela", "A": "armario", "M": "mesa", "C": "caixa", ">": "escada_l", "<": "escada_o", "v": "escada_s", "^": "escada_n" }
const LADO := 15
var w: Mundo

static func ler(linhas: Array) -> Mapa:
	var tipos: Array = ["piso"] + LETRAS.values()
	var pecas := []
	for i in tipos.size():
		var p := []
		var liga := { parede = ["bloqueia", "fina", "bloqueia_visao"], porta = ["bloqueia", "fina", "bloqueia_visao"], janela = ["bloqueia", "fina"], armario = ["bloqueia"], mesa = ["bloqueia"], caixa = ["bloqueia", "pulavel"] }
		for n: String in liga.get(tipos[i], []):
			p.append({ name = n, value = true })
		if tipos[i] == "armario":
			p.append_array([{ name = "interacao", value = "vasculhar" }, { name = "tabela_de_saque", value = "escritorio" }])
		pecas.append({ id = i, type = tipos[i], properties = p })
	var camadas := { chao = [], paredes = [], moveis = [], natureza = [] }
	for l: String in linhas:
		for c in l:
			var tipo: String = LETRAS.get(c, "")
			var id := float(tipos.find(tipo) + 1)
			camadas.chao.append(0.0 if c == " " else 1.0)
			camadas.paredes.append(id if c in "#DW" else 0.0)
			camadas.moveis.append(id if c in "AMC<>v^" else 0.0)
			camadas.natureza.append(0.0)
	var camadas_do_mapa: Array = camadas.keys().map(func(n: String) -> Dictionary: return { name = n, data = camadas[n] })
	camadas_do_mapa.append({ name = "zonas", objects = [{ name = "Início", type = "inicio", x = 1, y = 12, width = 2, height = 2 }] })
	return Mapa.ler({ width = linhas[0].length(), height = linhas.size(), tilewidth = 1, tilesets = [{ firstgid = 1 }], layers = camadas_do_mapa,
		properties = [{ name = "andar", value = linhas.size() / 2 }] if linhas.size() > LADO else [] }, { tiles = pecas })

static func salao(vazio := false) -> Array:
	var l := []
	for i in LADO:
		l.append((" " if vazio or i == 0 else ".").repeat(LADO))
	return l

static func por(l: Array, x: int, z: int, c: String) -> void:
	l[z] = l[z].substr(0, x) + c + l[z].substr(x + 1)

## Dois salões de 15 x 15 com uma escada no meio, de 4 blocos, subindo para "s" (ver Mapa.SOBE).
static func com_escada(s := 4, larga := 1) -> Mapa:
	var a := salao()
	a[0] = ".".repeat(LADO)
	var b := salao()
	for k in 4:
		for j in larga:
			var p: Vector2i = Vector2i(7, 7) + Mapa.SOBE[s] * (k - 2) + Vector2i(absi(Mapa.SOBE[s].y), absi(Mapa.SOBE[s].x)) * j
			por(a, p.x, p.y, " ><v^"[s])
			por(b, p.x, p.y, " ><v^"[s])
	return ler(a + b)

## Um ponto na linha do meio da escada: "k" blocos a partir do pé (negativo antes dele); de 4 em diante, já em cima.
static func na_linha(s: int, k: float) -> Vector2:
	return Vector2(7.5, 7.5) + Vector2(Mapa.SOBE[s]) * (k - 2.5) + Vector2(0, LADO if k >= 4 else 0)

func abrir(m: Mapa, quantos := 1) -> Array:
	w = Mundo.new(m)
	w.enxame.mentes.clear()
	w.estado.ocos.clear()
	w._muda_em = 1e9
	var l := []
	for i in quantos:
		l.append(w.estado.jogadores[w.entrar("J%d" % i, "caio")])
		l[i].itens.clear()
	return l

func em(c: Object, p: Vector2) -> void:
	c.x = p.x
	c.z = p.y

func rodar(segundos: float, cmd := {}, id := "1") -> void:
	for i in roundi(segundos * Regras.TPS):
		if cmd:
			w.receber(id, "mover", cmd)
		w.passo()

func oco(p: Vector2, tipo := 0) -> Enxame.Mente:
	var m: Enxame.Mente = w.enxame.mentes[w.enxame.por(tipo, p.x, p.y)]
	m.olhos = 1.0
	m.ouvidos = 1.0
	m.decide_em = 1e9
	return m

func cmd(d: Vector2, correr := false, agachar := false) -> Dictionary:
	return { dx = d.x, dz = d.y, correr = correr, agachar = agachar }

func teste_quatro_direcoes_e_duas_larguras() -> void:
	for s in range(1, 5):
		var d := Vector2(Mapa.SOBE[s])
		var lado := Vector2(absf(d.y), absf(d.x))
		for larga in [1, 2]:
			var m := com_escada(s, larga)
			var nome := "sentido %d, largura %d: " % [s, larga]
			for j in larga:
				var c := corpo(0, 0)
				em(c, na_linha(s, -1.0) + lado * j)
				for i in 70:
					Movimento.mover(m, c, d.x, d.y, 0.1)
				t.ok(m.andar(c.z) == 1 and not m.na_escada(c.x, c.z), nome + "sobe")
				for i in 70:
					Movimento.mover(m, c, -d.x, -d.y, 0.1)
				t.ok(m.andar(c.z) == 0 and not m.na_escada(c.x, c.z), nome + "desce")
			for k: float in [0.2, 1.5, 2.5, 3.8]: # pelos lados, embaixo e em cima
				for a: float in [0.0, float(LADO)]:
					for v: float in [-1.0, 1.0]:
						var c := corpo(0, 0)
						em(c, na_linha(s, minf(k, 3.9)) + lado * (v * 2 + (larga - 1) * float(v > 0)) + Vector2(0, a))
						for i in 60:
							Movimento.mover(m, c, -lado.x * v, -lado.y * v, 0.26)
							t.ok(not m.na_escada(c.x, c.z), nome + "entrou de lado em k=%s" % k)
						var fora: Vector2 = na_linha(s, k) + lado * v * (1.4 + (larga - 1) * float(v > 0))
						t.ok(not m.linha_livre(fora.x, fora.y, na_linha(s, k).x, na_linha(s, k).y, 0.05), nome + "golpe pelo lado")
			var cam := Caminhos.new(m, {})
			for v: Array in [[Vector2(1.5, 1.5), Vector2(13.5, 28.5)], [Vector2(13.5, 13.5), Vector2(1.5, 17.5)], [Vector2(1.5, 28.5), Vector2(13.5, 1.5)], [Vector2(13.5, 17.5), Vector2(1.5, 13.5)]]:
				var c := corpo(v[0].x, v[0].y)
				for i in 700:
					var r := cam.proximo(c.x, c.z, v[1].x, v[1].y)
					if not r:
						break
					var ao := Vector2(r.x - c.x, r.z - c.z).normalized()
					Movimento.mover(m, c, ao.x, ao.y, 0.05)
				t.ok(Vector2(c.x, c.z).distance_to(v[1]) < 1, nome + "caminho %s parou em %.2f,%.2f" % [v, c.x, c.z])

func teste_oco_vai_atras_do_barulho_no_outro_andar() -> void:
	for s in range(1, 5):
		for sobe: bool in [true, false]:
			var j: Estado.Jogador = abrir(com_escada(s, 1 + s % 2))[0]
			var de := na_linha(s, 5.5)
			var ate := na_linha(s, -2.0)
			em(j, de if sobe else ate)
			var o := oco(ate if sobe else de)
			o.corpo.direcao = atan2(Mapa.SOBE[s].x, Mapa.SOBE[s].y) + (0.0 if sobe else PI)
			rodar(1)
			t.ok(o.destino == Vector2.INF, "quieto, ninguém percebe pelo piso")
			w.enxame.barulho(j.x, j.z, 20)
			for i in 20 * Regras.TPS:
				w.passo()
				if j.vida < j.vida_maxima:
					break
			t.ok(j.vida < j.vida_maxima and w.mapa.andar(o.corpo.z) == w.mapa.andar(j.z), "sentido %d sobe %s: Oco em %.1f,%.1f" % [s, sobe, o.corpo.x, o.corpo.z])

func teste_piso_abafa_o_som() -> void:
	abrir(com_escada())
	var m := oco(Vector2(2.5, 5.5))
	w.enxame.barulho(2.5, 20.5, 2.9)
	t.ok(m.destino == Vector2.INF, "embaixo, passos leves não chegam")
	w.enxame.barulho(6.5, 20.5, 7.1)
	t.ok(m.destino == Vector2(6.5, 20.5), "4 m de lado e um piso: 7 m")

func teste_nada_de_golpe_ou_mordida_pelo_piso() -> void:
	var j: Estado.Jogador = abrir(com_escada())[0]
	em(j, Vector2(3.5, 21.5))
	var o := oco(Vector2(3.5, 6.0))
	o.alvo = "1"
	for i in 60: # persegue e fica bem embaixo
		o.destino = Vector2(3.5, 6.0)
		o.lembra_ate = 1e9
		w.passo()
	t.igual([o.corpo.golpes, j.vida], [0, 100], "mordeu pelo piso")
	for dir in 8:
		t.igual(w.enxame.golpear(j.x, j.z, dir * PI / 4, Regras.EMPURRAO), 0, "bateu pelo piso")

func teste_alto_da_escada_se_alcanca() -> void:
	for s in range(1, 5):
		var d := Vector2(Mapa.SOBE[s])
		var angulo := atan2(d.x, d.y)
		for em_cima: bool in [true, false]:
			var j: Estado.Jogador = abrir(com_escada(s))[0]
			em(j, na_linha(s, 4.3) if em_cima else na_linha(s, 3.4))
			var o := oco(na_linha(s, 3.4) if em_cima else na_linha(s, 4.3))
			o.parado_ate = 1e9
			t.igual(w.enxame.golpear(j.x, j.z, angulo + (PI if em_cima else 0.0), Regras.SOCO), 1, "golpe %d %s" % [s, em_cima])
			t.igual(w.enxame.golpear(j.x, j.z, angulo + (0.0 if em_cima else PI), Regras.SOCO), 0, "de costas")
			o.parado_ate = 0
			rodar(1.5)
			t.ok(j.vida < 100, "mordida %d %s" % [s, em_cima])
	# Empurrado do patamar, rola a escada em vez de pairar sobre o vão.
	var j: Estado.Jogador = abrir(com_escada())[0]
	em(j, na_linha(4, 5.2))
	var o := oco(na_linha(4, 4.3))
	w.enxame.golpear(j.x, j.z, 0, Regras.EMPURRAO.merged({ derruba = true }))
	rodar(0.6)
	t.ok(w.terreno.na_escada(o.corpo.x, o.corpo.z) and w.mapa.andar(o.corpo.z) == 0, "%.2f %.2f" % [o.corpo.x, o.corpo.z])

func teste_velocidade_na_escada() -> void:
	var d := Vector2(Mapa.SOBE[4])
	for caso: Array in [[cmd(d), 1.6], [cmd(d, true), 4.0], [cmd(d, false, true), Regras.AGACHADO_VELOCIDADE]]:
		var j: Estado.Jogador = abrir(com_escada())[0]
		em(j, na_linha(4, 0.6))
		var z := j.z
		rodar(0.5, caso[0])
		t.ok(absf((z - j.z) / 0.5 - caso[1] * 0.6) < 0.01, "%s: %.2f m/s" % [caso[0], (z - j.z) / 0.5])
	var o := oco(na_linha(4, 0.6))
	var z := o.corpo.z
	w.enxame._ir_para(o, na_linha(4, 3.4), 1.0, 1.0, Regras.Acao.ANDAR)
	t.ok(absf(z - o.corpo.z - 0.6 * w.enxame.velocidade) < 0.01, "o Oco também")

func teste_esquiva_sobe_e_desce() -> void:
	for s in range(1, 5):
		var d := Vector2(Mapa.SOBE[s])
		var j: Estado.Jogador = abrir(com_escada(s))[0]
		em(j, na_linha(s, 3.0))
		w.receber("1", "mover", cmd(d))
		w.receber("1", "esquivar")
		rodar(0.8)
		t.ok(w.mapa.andar(j.z) == 1 and j.y == 0, "rola para cima")
		rodar(1)
		w.receber("1", "mover", cmd(-d))
		w.receber("1", "esquivar")
		rodar(0.8)
		t.ok(w.mapa.andar(j.z) == 0 and w.terreno.na_escada(j.x, j.z) and w.terreno.cabe(j.x, j.z), "rola para baixo")

## Correria ao acaso: ninguém pode acabar preso, sobre o vão ou dentro de parede.
func teste_correria_na_escada() -> void:
	seed(3)
	var trocas := 0
	for s in range(1, 5):
		var l := abrir(com_escada(s, 1 + s % 2), 2)
		for i in 5:
			oco(na_linha(s, i * 1.7 - 2)).decide_em = 0
		var pisos := [0, 0]
		for i in 2400:
			for n in 2:
				var id := str(n + 1)
				var j: Estado.Jogador = l[n]
				j.vida = 100
				w.controles[id].folego = 100
				if i % 15 == 0: # quase sempre para o meio, onde está a escada
					var ao := (Vector2(7.5, 7.5) - Vector2(j.x, fmod(j.z, LADO))).normalized().rotated(randf_range(-0.8, 0.8)) if randf() < 0.6 else Vector2.from_angle(randf() * TAU)
					w.receber(id, "mover", cmd(ao, randf() < 0.6))
				else:
					w.controles[id].tick = w.estado.tick
				if randf() < 0.05: w.receber(id, "esquivar")
				if randf() < 0.05: w.receber(id, "pular")
				if randf() < 0.05: w.receber(id, "atacar", { direcao = randf() * TAU })
				if randf() < 0.05: w.tiros.atirar(["arco", "pistola"].pick_random(), j.x, j.z, randf() * TAU, randf())
			w.passo()
			for n in 2:
				trocas += int(pisos[n] != w.mapa.andar(l[n].z))
				pisos[n] = w.mapa.andar(l[n].z)
			for c: Object in l + w.estado.ocos.values():
				if not w.terreno.cabe(c.x, c.z) or (w.mapa.andar(c.z) == 1 and w.terreno.na_escada(c.x, c.z)):
					t.ok(false, "sentido %d, tique %d: %.2f, %.2f" % [s, i, c.x, c.z])
					return
			for k: Estado.Item in w.estado.chao.values():
				if not w.terreno.cabe(k.x, k.z, 0.0) or (w.mapa.andar(k.z) == 1 and w.terreno.na_escada(k.x, k.z)):
					t.ok(false, "item perdido em %.2f, %.2f" % [k.x, k.z])
					return
			if w.enxame.mentes.size() < 5:
				oco(na_linha(s, -2))
	t.ok(trocas > 10, "%d mudanças de andar" % trocas)

func atirar(arma: String, de: Vector2, direcao: float, forca := 1.0) -> Estado.Disparo:
	w.tiros.atirar(arma, de.x, de.y, direcao, forca)
	var tiro: Estado.Disparo = w.estado.tiros.values()[-1]
	tiro.direcao = direcao
	w.tiros._voos.values()[-1].caminho.direcao = direcao
	rodar(0.9)
	return tiro

func teste_tiro_entre_andares() -> void:
	for s in range(1, 5):
		var d := Vector2(Mapa.SOBE[s])
		var sobe := atan2(d.x, d.y)
		var lado := Vector2(absf(d.y), absf(d.x))
		var nome := "sentido %d: " % s
		abrir(com_escada(s))
		var o := oco(Vector2(2.5, 3.5))
		o.parado_ate = 1e9
		atirar("rifle", Vector2(2.5, 26.5), PI)
		t.igual(o.corpo.feridas, 0, nome + "de cima, não acerta quem está embaixo do piso")
		em(o.corpo, Vector2(2.5, 18.5))
		atirar("rifle", Vector2(2.5, 11.5), PI)
		t.igual(o.corpo.feridas, 0, nome + "nem de baixo quem está em cima")
		# Pela escada, o tiro sobe e desce com ela.
		for caso: Array in [[-1.5, 2.5, 0.0], [-1.5, 5.3, 0.0], [5.5, 1.5, PI], [6.0, -1.0, PI], [3.5, 0.6, PI], [1.0, 4.5, 0.0]]:
			var m := oco(na_linha(s, caso[1]), 1)
			m.parado_ate = 1e9
			atirar("besta", na_linha(s, caso[0]), sobe + caso[2])
			t.igual(m.corpo.feridas, 1, nome + "de %s em %s" % [caso[0], caso[1]])
			w.enxame.mentes.erase(m.id)
			w.estado.ocos.erase(m.id)
		# Por cima do vão, de lado: passa reto e acerta do outro lado, mas não quem está no começo da escada.
		var meio := na_linha(s, 1.0)
		var baixo := oco(meio)
		baixo.parado_ate = 1e9
		var longe := oco(meio + lado * 3 + Vector2(0, LADO))
		longe.parado_ate = 1e9
		atirar("besta", meio - lado * 3 + Vector2(0, LADO), atan2(lado.x, lado.y))
		t.igual([baixo.corpo.feridas, longe.corpo.feridas], [0, 1], nome + "sobre o vão")
		# No térreo, a parte alta da escada para o tiro.
		var alto := na_linha(s, 3.4)
		var tiro := atirar("besta", alto - lado * 3, atan2(lado.x, lado.y))
		t.ok(tiro.bateu == "firme" and tiro.ate < 3, nome + "lado da escada: %s %.1f" % [tiro.bateu, tiro.ate])

func teste_tiro_nao_sai_do_andar_de_cima() -> void:
	var a := salao()
	a[0] = ".".repeat(LADO)
	var b := salao(true)
	for z in range(3, 12):
		b[z] = "   " + ("###W#####" if z in [3, 11] else "#.......#") + "   "
	for m: Array in [a, b]:
		for z in range(5, 9):
			por(m, 9, z, "^")
	seed(5)
	var j: Estado.Jogador = abrir(ler(a + b))[0]
	em(j, Vector2(6.5, 22.5))
	var vidro: int = (LADO + 3) * LADO + 6
	for i in 60:
		var tiro := atirar(["arco", "pistola", "besta"][i % 3], Vector2(j.x, j.z), PI if i < 30 else randf() * TAU)
		var fim := w.tiros._voos.values()[-1].caminho.ponto(tiro.ate) as Vector2 if w.tiros._voos else Vector2(j.x, j.z)
		t.ok(fim.x > 2.5 and fim.x < 12.5 and tiro.ate < 9, "parou em %s" % fim)
	t.igual(w.estado.objetos[vidro].estado, Regras.JANELA.quebrada)
	t.ok(w.estado.chao.size() > 10, "%d flechas" % w.estado.chao.size())
	for k: Estado.Item in w.estado.chao.values():
		var perto := w.terreno.lugar_perto(k.x, k.z, func(x: int, z: int) -> bool: return w.terreno.cabe(x + 0.5, z + 0.5))
		t.ok(Itens.alcanca_chao(w.terreno, k.x, k.z, perto.x, perto.y) and Rect2(3.5, 18.5, 8, 8).has_point(Vector2(k.x, k.z)), "flecha fora de alcance em %.2f, %.2f" % [k.x, k.z])

func teste_itens_portas_e_moveis_nao_passam_pelo_piso() -> void:
	var a := salao()
	a[0] = ".".repeat(LADO)
	var b := salao()
	for m: Array in [a, b]:
		for z in range(5, 9):
			por(m, 7, z, "^")
	por(a, 2, 7, "A")
	por(b, 2, 9, "A")
	for x in LADO:
		por(b, x, 12, "D" if x == 4 else "#")
		por(a, x, 12, "#" if x != 10 else "D")
	por(a, 8, 5, "A") # encostados no alto da escada, embaixo
	por(a, 8, 6, "D")
	var j: Estado.Jogador = abrir(ler(a + b))[0]
	em(j, Vector2(3.5, 7.5))
	w._derrubar(Estado.novo_item("faca"), 3.5, 22.5)
	w.receber("1", "pegar")
	t.ok(j.itens.is_empty(), "item de cima")
	em(j, Vector2(3.5, 22.5))
	w.receber("1", "pegar")
	t.igual(j.itens.size(), 1)
	w.receber("1", "largar", { item = j.itens.keys()[0] })
	t.ok(w.estado.chao.size() == 1 and w.mapa.andar(w.estado.chao.values()[0].z) == 1, "larga em cima")
	w.estado.chao.clear()
	em(j, Vector2(2.5, 21.5)) # em cima do armário de baixo
	w.receber("1", "vasculhar", { bloco = 7 * LADO + 2 })
	t.igual(j.tarefa, 0, "armário de baixo")
	em(j, Vector2(2.5, 25.4))
	w.receber("1", "vasculhar", { bloco = 24 * LADO + 2 })
	t.igual(j.tarefa, Regras.Tarefa.VASCULHAR, "o de cima abre")
	rodar(2)
	t.ok(w.estado.recipientes.has(24 * LADO + 2))
	em(j, Vector2(4.5, 11.3)) # embaixo da porta de cima
	w.receber("1", "interagir", { bloco = 27 * LADO + 4 })
	t.igual(w.estado.objetos[27 * LADO + 4].estado, 0)
	em(j, Vector2(4.5, 26.3))
	w.receber("1", "interagir", { bloco = 27 * LADO + 4 })
	t.igual(w.estado.objetos[27 * LADO + 4].estado, 1, "porta de cima, estando em cima")
	em(j, Vector2(7.5, 5.4)) # no alto da escada
	w.receber("1", "vasculhar", { bloco = 5 * LADO + 8 })
	t.igual(j.tarefa, 0, "móvel do térreo, do alto da escada")
	w.receber("1", "interagir", { bloco = 6 * LADO + 8 })
	t.igual(w.estado.objetos[6 * LADO + 8].estado, 0, "porta do térreo, do alto da escada")
	j.itens["f"] = Estado.novo_item("faca")
	j.direcao = PI
	w.receber("1", "largar", { item = "f" })
	em(j, Vector2(7.5, 4.6 + LADO))
	w.receber("1", "pegar")
	t.ok(j.itens.has("f"), "o que caiu no alto da escada se pega do patamar")
	em(j, Vector2(8.5, 4.4))
	w.estado.chao["alto"] = Estado.novo_item("faca")
	em(w.estado.chao["alto"], Vector2(7.5, 5.4))
	w.receber("1", "pegar", { item = "alto" })
	t.ok(not j.itens.has("alto"), "do térreo não se alcança o alto da escada")

func teste_escada_fica_livre() -> void:
	for s in range(1, 5):
		var d := Vector2(Mapa.SOBE[s])
		var j: Estado.Jogador = abrir(com_escada(s, 2))[0]
		for i in 4:
			j.itens["m%d" % i] = Estado.novo_item("madeira")
		for caso: Array in [[-1.6, d], [5.6, -d], [1.5, d], [1.5, -d], [4.5, -d], [-0.5, d]]:
			em(j, na_linha(s, caso[0]))
			j.direcao = atan2(caso[1].x, caso[1].y)
			w.receber("1", "fabricar", { receita = "fogueira" })
			t.igual(j.tarefa, 0, "sentido %d: construiu de %s" % [s, caso[0]])
		for k: float in [-0.5, 1.5, 4.5]:
			em(j, na_linha(s, k))
			w.receber("1", "pular")
			t.ok(w.controles["1"].salto == null, "pulou em %s" % k)
		em(j, na_linha(s, 6.5))
		j.direcao = atan2(d.x, d.y)
		w.receber("1", "fabricar", { receita = "fogueira" })
		t.igual(j.tarefa, Regras.Tarefa.CONSTRUIR, "longe dela, constrói em cima")
		rodar(5.2)
		var bloco: int = w.estado.construcoes.keys()[0]
		t.ok(w.mapa.andar(bloco / LADO) == 1 and w._iluminado(j.x, j.z) and not w._iluminado(j.x, j.z - LADO), "fogo só ilumina o andar dele")
		em(j, na_linha(s, -1.6)) # salto que alcança a escada termina nela
		w.controles["1"].folego = 100
		rodar(0.1, cmd(d, true))
		w.receber("1", "pular")
		t.ok(w.controles["1"].salto != null)
		for i in 20:
			w.receber("1", "mover", cmd(d, true))
			w.passo()
			t.ok(j.y == 0 or not w.terreno.na_escada(j.x, j.z), "no ar sobre a escada")

func teste_janela_ao_lado_da_escada_nao_deixa_passar() -> void:
	var a := salao()
	a[0] = ".".repeat(LADO)
	var b := salao()
	for m: Array in [a, b]:
		for z in range(5, 9):
			por(m, 7, z, "^")
	for z in LADO:
		por(a, 6, z, "W" if z == 7 else "C" if z == 6 else "#")
	var j: Estado.Jogador = abrir(ler(a + b))[0]
	w._mudar(w.moveis[7 * LADO + 6], Regras.JANELA.limpa)
	for z: float in [6.5, 7.5]: # por cima de uma caixa e pela janela
		em(j, Vector2(5.5, z))
		j.direcao = PI / 2
		w.receber("1", "pular")
		t.ok(w.controles["1"].travessia == null, "z = %s" % z)
		w.controles["1"].salto = null

func teste_morto_se_levanta_no_andar_dele() -> void:
	for p: Vector2 in [Vector2(3.5, 21.5), Vector2(7.5, 6.5)]:
		var j: Estado.Jogador = abrir(com_escada())[0]
		em(j, p)
		j.itens["f"] = Estado.novo_item("faca")
		w._ferir("1", 999)
		rodar(4.2)
		var o: Estado.Oco = w.estado.ocos.values()[0]
		t.ok(Vector2(o.x, o.z).distance_to(p) < 0.5, "%s" % Vector2(o.x, o.z))
		w.enxame.alvejar(w.estado.ocos.keys()[0], o.x, o.z, { dano = 999.0, empurrao = 0.0 })
		t.igual(w.estado.chao.size(), 1)
		em(j, p)
		t.ok(Itens.alcanca_chao(w.terreno, w.estado.chao.values()[0].x, w.estado.chao.values()[0].z, p.x, p.y), "os itens dele ficam ali")

## Um mundo guardado quando a casa era só um terreno abre com a casa nova, sem ninguém preso e sem perder nada.
func teste_mundo_antigo_em_mapa_novo() -> void:
	var antes := salao()
	antes[0] = ".".repeat(LADO)
	por(antes, 11, 2, "A")
	por(antes, 12, 10, "D")
	por(antes, 11, 10, "#")
	por(antes, 13, 10, "#")
	var l := abrir(ler(antes), 4)
	var lugares := [Vector2(3.5, 5.5), Vector2(7.5, 7.5), Vector2(5.5, 6.5), Vector2(13.5, 13.5)] # parede, escada, dentro da caixa fechada, livre
	for i in 4:
		em(l[i], lugares[i])
		l[i].itens["g%d" % i] = Estado.novo_item("kit", 2)
		oco(lugares[i])
	for b: Vector2i in [Vector2i(3, 6), Vector2i(7, 9), Vector2i(12, 13)]: # parede, pé da escada, livre
		w._erguer(b.y * LADO + b.x, "bau")
		w.estado.recipientes[b.y * LADO + b.x].itens["b%d" % b.x] = Estado.novo_item("violao", 3)
	w._erguer(8 * LADO + 7, "fogueira")
	var velho := Estado.Recipiente.new()
	velho.itens["armario"] = Estado.novo_item("machado", 9)
	w.estado.recipientes[2 * LADO + 11] = velho
	for i in 4:
		var k := Estado.novo_item("faca", i + 1)
		em(k, lugares[i])
		w.estado.chao["c%d" % i] = k
	var d: Dictionary = bytes_to_var(var_to_bytes(w.guardar()))
	d.erase("planta") # como nos arquivos de antes
	var terreo := salao()
	terreo[0] = ".".repeat(LADO)
	var cima := salao(true)
	for z in range(4, 11):
		terreo[z] = "...#######....." if z in [4, 10] else "...#..#..#....."
		cima[z] = terreo[z].replace(".....", "     ").replace("...#", "   #")
	por(terreo, 9, 9, "D")
	for m: Array in [terreo, cima]:
		for z in range(5, 9):
			por(m, 7, z, "^")
	for z in range(5, 10): # a escada encosta no fim: o patamar é a fileira 4, aberta em cima
		por(cima, 8, z, ".")
	por(cima, 7, 4, ".")
	por(cima, 8, 4, ".")
	w = Mundo.new(ler(terreo + cima))
	w.restaurar(d)
	var chega := w.enxame._caminhos.alcancaveis(Vector2i(1, 12))
	var bom := func(x: float, z: float, raio: float) -> bool:
		var b := w.terreno.bloco_livre(x, z)
		return w.terreno.cabe(x, z, raio) and not w.terreno.na_escada(x, z) and chega[w.enxame._caminhos._na_borda(b.y * LADO + b.x)] == 1
	for f: Dictionary in w.ausentes.values():
		t.ok(bom.call(f.jogador.x, f.jogador.z, 0.3), "jogador em %.1f, %.1f" % [f.jogador.x, f.jogador.z])
	t.ok(w.ausentes["j3"].jogador.x == 13.5 and w.ausentes["j3"].jogador.z == 13.5, "quem estava livre não sai do lugar")
	t.igual(w.estado.ocos.size(), 4)
	for o: Estado.Oco in w.estado.ocos.values():
		t.ok(bom.call(o.x, o.z, 0.3), "Oco em %.1f, %.1f" % [o.x, o.z])
	for id: String in w.estado.chao:
		t.ok(bom.call(w.estado.chao[id].x, w.estado.chao[id].z, 0.1), "item %s" % id)
	t.ok(w.estado.chao.size() == 5 and w.estado.chao["armario"].usos == 9, "%s" % [w.estado.chao.keys()])
	t.igual([w.estado.construcoes.size(), w.estado.recipientes.size(), w._fogueiras.size()], [4, 3, 1])
	var no_bau := []
	for b: int in w.estado.construcoes:
		t.ok(w.terreno.solido[b] == 1 and w._vidas.has(b) and not w.terreno._acessos.has(b) and not w.mapa.solido[b] and not w.mapa.degrau[b])
		if w.estado.construcoes[b].tipo == "bau":
			no_bau.append_array(w.estado.recipientes[b].itens.keys())
	no_bau.sort()
	t.igual(no_bau, ["b12", "b3", "b7"])
	for i in 4:
		var j: Estado.Jogador = w.estado.jogadores[w.entrar("J%d" % i, "caio")]
		t.ok(j.itens.has("g%d" % i) and j.itens["g%d" % i].usos == 2, "itens de quem volta")
	# Guardar e abrir de novo no mesmo mapa não mexe em mais nada.
	d = bytes_to_var(var_to_bytes(w.guardar()))
	w = Mundo.new(ler(terreo + cima))
	w.restaurar(d)
	var de_novo := w.guardar()
	for parte: String in ["ausentes", "chao", "ocos", "construcoes", "recipientes", "vidas"]:
		t.ok(var_to_str(d[parte]) == var_to_str(de_novo[parte]), "mudou de novo: " + parte)
	rodar(2)
