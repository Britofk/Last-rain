extends "res://testes/ajuda.gd"

const A := Tiro.ARMAS

func teste_forca_muda_alcance_e_dano() -> void:
	var a: Dictionary = A.arco
	t.ok(Tiro.forca(a, 0) == 0 and Tiro.forca(a, a.puxar) == 1 and Tiro.forca(a, 9, true) == 0.5)
	t.ok(Tiro.alcance(a, 1) > 4 * Tiro.alcance(a, 0.02) and Tiro.velocidade(a, 1) > Tiro.velocidade(a, 0.5))
	t.igual(Tiro.dano(a, 1, 5), 75.0, "dano inteiro de perto")
	t.ok(absf(Tiro.dano(a, 1, 26) - 75 * 0.35) < 0.01 and Tiro.dano(a, 1, 18) < 75, "perde força longe")
	for f: float in [0.2, 0.6, 1.0]:
		t.ok(absf(Tiro.altura(a, f, 0) - Tiro.SAIDA) < 0.01 and Tiro.altura(a, f, Tiro.alcance(a, f)) < 0.01, "sai do peito e termina no chão")
		for i in 20:
			t.ok(Tiro.altura(a, f, Tiro.alcance(a, f) * i / 20.0) < Tiro.CORPO.em_pe, "nunca passa por cima de um Oco em pé")

func teste_paredes_cercas_e_vidro() -> void:
	var m: Mapa = t.desenho(["#########", "#.......#", "#.......#", "#===D=W=#", "#.......#", "#.......#", "#########"])
	m.camadas.merge({ moveis = m.camadas.paredes.duplicate(), natureza = m.camadas.paredes.duplicate(), chao = m.camadas.paredes.duplicate() })
	for c: String in ["moveis", "natureza", "chao"]:
		m.camadas[c].fill(0)
	var r := m.terreno()
	var arco: Dictionary = A.arco
	t.ok(Tiro.ate_onde(r, arco, 1, 2.5, 1.5, 0) > 4.5, "passa por cima da cerca")
	t.ok(Tiro.ate_onde(r, arco, 1, 4.5, 1.5, 0) < 2.1, "a porta para a flecha")
	t.ok(Tiro.ate_onde(r, arco, 1, 6.5, 1.5, 0) < 2.1 and Tiro.trecho(r, arco, 1, 6.5, 1.5, 0, 0, 5)[1] == Tiro.Bate.VIDRO, "o vidro para a flecha")
	var vidros := []
	t.ok(Tiro.trecho(r, A.pistola, 1, 6.5, 1.5, 0, 0, 4, vidros)[0] == 4 and vidros == [3 * 9 + 6], "a bala atravessa o vidro")
	for o in Movel.listar(m):
		o.aplicar(r, 1)
	t.ok(Tiro.ate_onde(r, arco, 1, 6.5, 1.5, 0) > 4.5 and Tiro.ate_onde(r, arco, 1, 4.5, 1.5, 0) > 4.5, "porta e janela abertas deixam passar")
	for o in Movel.listar(m):
		o.aplicar(r, 0, 1)
	t.ok(Tiro.trecho(r, A.pistola, 1, 6.5, 1.5, 0, 0, 4)[1] == Tiro.Bate.FIRME, "tábua para a bala")

## Um jogador num campo aberto, armado e sem Ocos por perto.
func armado(tipo: String, municao := {}) -> Estado.Jogador:
	var j: Estado.Jogador = novo(["caio"])[0]
	w.enxame.mentes.clear()
	w.estado.ocos.clear()
	campo_aberto(j)
	j.itens = { arma = Estado.novo_item(tipo) }
	for m: String in municao:
		for i: int in municao[m]:
			j.itens[m + str(i)] = Estado.novo_item(m)
	j.mao = "arma"
	return j

## Leva o jogador para onde há 16 m livres na direção +x.
func campo_aberto(j: Estado.Jogador) -> void:
	for z in range(2, w.mapa.fundo - 2):
		for x in range(2, w.mapa.largura - 20):
			if w.terreno.linha_livre(x + 0.5, z + 0.5, x + 17.5, z + 0.5, 0.45):
				j.x = x + 0.5
				j.z = z + 0.5
				return
	t.ok(false, "sem campo aberto no mapa")

func mirar_e_atirar(segundos: float) -> void:
	for i in roundi(segundos * 20):
		w.receber("1", "mirar", { direcao = PI / 2 })
		w.passo()
	w.receber("1", "atirar", { direcao = PI / 2 })

func teste_arco() -> void:
	seed(4)
	var j := armado("arco", { flecha = 3 })
	var perto := w.enxame.por(Regras.Oco.COMUM, j.x + 6, j.z)
	w.enxame.mentes[perto].parado_ate = 1e9
	mirar_e_atirar(1.3)
	t.ok(j.tiros == 1 and w.estado.tiros.size() == 1 and j.itens.size() == 3 and j.itens.arma.usos == 69, "gasta uma flecha")
	rodar(0.5)
	t.ok(not w.estado.ocos[perto].vivo, "arco cheio derruba um Oco comum de perto")
	t.igual(w.estado.tiros.values()[0].bateu, "oco")
	rodar(1.5)
	t.igual(w.estado.tiros.size(), 0, "o tiro some")
	mirar_e_atirar(0.05)
	t.ok(j.tiros == 1 and j.itens.size() == 3, "corda quase sem puxar não atira")
	mirar_e_atirar(0.4)
	rodar(1.5)
	t.igual(j.tiros, 2)
	var d: float = w.estado.chao.values().filter(func(i: Estado.Item) -> bool: return i.tipo == "flecha").map(func(i: Estado.Item) -> float: return i.x - j.x).max()
	t.ok(d > 5 and d < 20, "meia força vai menos longe: %.1f m" % d)

func teste_so_mira_quem_pode() -> void:
	var j := armado("arco")
	w.receber("1", "mirar", { direcao = 0 })
	t.ok(not j.mirando, "sem flecha")
	j.itens.f = Estado.novo_item("flecha")
	w.receber("1", "mirar", { direcao = "x" })
	t.ok(j.mirando)
	w.receber("1", "mover", { dx = -1.0, dz = 0.0, correr = true })
	var x := j.x
	w.receber("1", "mirar", { direcao = PI / 2 })
	rodar(0.4)
	t.ok(j.x < x and j.x > x - 0.6 and absf(j.direcao - PI / 2) < 0.01, "recua devagar sem virar as costas")
	w.receber("1", "baixar")
	t.ok(not j.mirando and j.itens.size() == 2)
	w.receber("1", "mirar", { direcao = 0 })
	rodar(1.4)
	t.ok(not j.mirando, "sem notícias, baixa a arma")
	w.receber("1", "atirar", { direcao = NAN })
	t.igual(j.tiros, 0)

func teste_pistola_recarrega_e_faz_barulho() -> void:
	var j := armado("pistola", { municao_pistola = 1 })
	var longe := w.enxame.por(Regras.Oco.COMUM, j.x, j.z)
	var m: Enxame.Mente = w.enxame.mentes[longe]
	m.corpo.x = j.x + 16
	m.ouvidos = 1.0
	m.olhos = 0.0
	j.itens.arma.usos = 1
	mirar_e_atirar(0.1)
	t.ok(j.itens.arma.usos == 0 and m.destino != Vector2.INF, "o tiro chama")
	w.receber("1", "mirar", { direcao = 0 })
	t.ok(not j.mirando, "vazia")
	rodar(0.4)
	w.receber("1", "recarregar")
	t.igual(j.tarefa, Regras.Tarefa.RECARREGAR)
	for i in 40:
		w.receber("1", "mover", { dx = 0.0, dz = 1.0 })
		w.passo()
	t.ok(j.itens.arma.usos == 12 and j.itens.size() == 1, "recarrega andando e gasta a caixa")

func teste_espingarda() -> void:
	seed(2)
	var j := armado("espingarda", { cartucho = 1 })
	var ids := [-0.4, 0.0, 0.4].map(func(z: float) -> String: return w.enxame.por(Regras.Oco.COMUM, j.x + 2, j.z + z))
	mirar_e_atirar(0.7)
	t.igual(w.estado.tiros.size(), 6)
	rodar(0.2)
	t.ok(ids.filter(func(id: String) -> bool: return w.estado.ocos[id].feridas > 0).size() >= 2, "pega mais de um")
	j.itens.arma.usos = 2
	w.enxame.mentes.clear()
	rodar(1)
	w.receber("1", "recarregar")
	rodar(1.6)
	t.igual(j.itens.arma.usos, 4, "um cartucho por vez")
	rodar(2)
	t.ok(j.itens.arma.usos == 5 and j.itens.cartucho0.usos == 3 and not j.tarefa)

func teste_besta_e_rifle() -> void:
	var j := armado("besta", { virote = 2 })
	mirar_e_atirar(0.8)
	t.ok(j.itens.arma.usos == 0 and j.itens.size() == 3)
	rodar(0.5)
	w.receber("1", "recarregar")
	rodar(2.5)
	t.ok(j.itens.arma.usos == 1 and j.itens.size() == 2, "arma um virote")
	j = armado("rifle")
	var ids := [4, 5, 6].map(func(x: int) -> String: return w.enxame.por(Regras.Oco.COMUM, j.x + x, j.z))
	mirar_e_atirar(1)
	rodar(0.2)
	t.igual(ids.filter(func(id: String) -> bool: return not w.estado.ocos[id].vivo).size(), 3, "o rifle atravessa dois corpos e fica no terceiro")

func teste_vidro_quebra_no_mundo() -> void:
	armado("pistola")
	var o: Movel = w.moveis.values().filter(func(k: Movel) -> bool: return k.tipo == "janela" and k.em_x)[0]
	w.tiros.atirar("pistola", o.x + 0.5, o.z + 2.0, PI, 1)
	rodar(0.1)
	t.igual(w.estado.objetos[o.bloco].estado, Regras.JANELA.quebrada)

func teste_flechas_cravadas_voltam() -> void:
	seed(1)
	var j := armado("arco")
	var id := w.enxame.por(Regras.Oco.ENCHARCADO, j.x + 3, j.z)
	for i in 6:
		w.tiros.atirar("arco", j.x, j.z, PI / 2, 0.15)
		rodar(0.3)
		if w.estado.ocos[id].flechas:
			break
	var n: int = w.estado.ocos[id].flechas
	var tinha := w.estado.chao.size()
	w.enxame.alvejar(id, j.x, j.z, { dano = 999.0, empurrao = 0.0 })
	t.ok(n > 0 and w.estado.chao.size() >= tinha + n, "caem com o corpo")

func teste_comer_mostra_o_que_e() -> void:
	var j := armado("arco")
	j.itens.p = Estado.novo_item("maca")
	w.receber("1", "usar", { item = "p" })
	t.ok(j.usando == "maca" and j.tarefa == Regras.Tarefa.COMER)
	rodar(3.1)
	t.ok(j.usando == "" and not j.itens.has("p"))

func teste_fabricar_flechas() -> void:
	var j := armado("faca", { madeira = 1, sucata = 1 })
	w.receber("1", "fabricar", { receita = "flecha" })
	rodar(5.2)
	t.igual(j.tipos().count("flecha"), 4)
