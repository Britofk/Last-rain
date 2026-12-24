class_name Itens
## Catálogo de itens, receitas e saque, e as contas de peso e alcance.

## peso em quilos; comida e agua, de 0 a 100 (negativo dá sede); vida volta aos poucos; doenca em segundos;
## sobra: o que fica depois de usar; usos: nas armas, golpes certeiros até quebrar.
## arma: os mesmos campos do SOCO, mais alvos (quantos pega de uma vez), folego e ponta (estocada).
const ITENS := {
	feijao = { nome = "Feijão em lata", tipo = "comida", peso = 0.5, comida = 34, agua = 4 },
	sardinha = { nome = "Sardinha em lata", tipo = "comida", peso = 0.2, comida = 20, agua = -5 },
	pao = { nome = "Pão amanhecido", tipo = "comida", peso = 0.3, comida = 22, agua = -4 },
	biscoito = { nome = "Biscoito", tipo = "comida", peso = 0.1, comida = 10, agua = -3 },
	chocolate = { nome = "Chocolate", tipo = "comida", peso = 0.1, comida = 14 },
	amendoim = { nome = "Pasta de amendoim", tipo = "comida", peso = 0.4, comida = 14, agua = -3, usos = 3 },
	maca = { nome = "Maçã", tipo = "comida", peso = 0.2, comida = 10, agua = 6 },
	banana = { nome = "Banana", tipo = "comida", peso = 0.2, comida = 12, agua = 3 },
	cenoura = { nome = "Cenoura", tipo = "comida", peso = 0.1, comida = 8, agua = 3 },
	milho = { nome = "Milho", tipo = "comida", peso = 0.3, comida = 14, agua = 2 },
	cogumelo = { nome = "Cogumelo", tipo = "comida", peso = 0.1, comida = 7, agua = 1 },
	agua = { nome = "Garrafa de água", tipo = "bebida", peso = 0.6, agua = 40, sobra = "garrafa" },
	agua_suja = { nome = "Água da torneira", tipo = "bebida", peso = 0.6, agua = 40, doenca = 40, sobra = "garrafa", nota = "Adoece. Ferva antes de beber." },
	refrigerante = { nome = "Refrigerante", tipo = "bebida", peso = 0.35, agua = 22, comida = 4 },
	leite = { nome = "Leite em caixa", tipo = "bebida", peso = 1, agua = 28, comida = 12 },
	pano = { nome = "Tira de pano", tipo = "cura", peso = 0.1, vida = 6, nota = "Estanca o sangue." },
	curativo = { nome = "Curativo", tipo = "cura", peso = 0.1, vida = 22, nota = "Estanca o sangue." },
	kit = { nome = "Kit de primeiros socorros", tipo = "cura", peso = 1, vida = 45, usos = 3, nota = "Estanca o sangue." },
	faca = { nome = "Faca", tipo = "arma", peso = 0.3, usos = 25, arma = { dano = 34, alcance = 1.45, intervalo = 0.55, folego = 3, meia_abertura = 0.7, atraso = 0.2, empurrao = 0.2, quebra = 15, alvos = 1, ponta = true } },
	martelo = { nome = "Martelo", tipo = "arma", peso = 0.9, usos = 45, arma = { dano = 32, alcance = 1.55, intervalo = 0.65, folego = 4, meia_abertura = 0.95, atraso = 0.28, empurrao = 0.5, quebra = 25, alvos = 1 } },
	frigideira = { nome = "Frigideira", tipo = "arma", peso = 1.2, usos = 40, arma = { dano = 28, alcance = 1.55, intervalo = 0.7, folego = 4, meia_abertura = 0.95, atraso = 0.28, empurrao = 0.9, quebra = 25, alvos = 1 } },
	rolo = { nome = "Rolo de massa", tipo = "arma", peso = 0.6, usos = 22, arma = { dano = 26, alcance = 1.55, intervalo = 0.6, folego = 4, meia_abertura = 0.95, atraso = 0.28, empurrao = 0.5, quebra = 25, alvos = 1 } },
	violao = { nome = "Violão", tipo = "arma", peso = 1.8, usos = 8, arma = { dano = 42, alcance = 1.9, intervalo = 0.95, folego = 7, meia_abertura = 0.95, atraso = 0.35, empurrao = 1.2, quebra = 25, alvos = 2 } },
	enxada = { nome = "Enxada", tipo = "arma", peso = 1.7, usos = 32, arma = { dano = 40, alcance = 1.95, intervalo = 0.9, folego = 6, meia_abertura = 0.95, atraso = 0.34, empurrao = 0.5, quebra = 25, alvos = 2 } },
	pa = { nome = "Pá", tipo = "arma", peso = 1.8, usos = 38, arma = { dano = 42, alcance = 1.95, intervalo = 0.95, folego = 6, meia_abertura = 0.95, atraso = 0.35, empurrao = 0.9, quebra = 25, alvos = 2 } },
	machado = { nome = "Machado", tipo = "arma", peso = 2, usos = 45, arma = { dano = 60, alcance = 1.8, intervalo = 0.95, folego = 7, meia_abertura = 0.95, atraso = 0.35, empurrao = 0.5, quebra = 50, alvos = 1 } },
	taco = { nome = "Taco com arame", tipo = "arma", peso = 1.4, usos = 30, arma = { dano = 46, alcance = 1.8, intervalo = 0.8, folego = 5, meia_abertura = 0.95, atraso = 0.32, empurrao = 0.8, quebra = 25, alvos = 2 } },
	serra = { nome = "Taco com serra", tipo = "arma", peso = 2.2, usos = 26, arma = { dano = 62, alcance = 1.85, intervalo = 0.95, folego = 7, meia_abertura = 0.95, atraso = 0.35, empurrao = 0.5, quebra = 35, alvos = 2 } },
	lanca = { nome = "Lança improvisada", tipo = "arma", peso = 1.3, usos = 16, arma = { dano = 50, alcance = 2.3, intervalo = 0.8, folego = 5, meia_abertura = 0.5, atraso = 0.25, empurrao = 0.5, quebra = 15, alvos = 1, ponta = true } },
	arco = { nome = "Arco", tipo = "tiro", peso = 0.9, usos = 70, nota = "Segure o clique para puxar a corda." },
	besta = { nome = "Besta", tipo = "tiro", peso = 2.6, usos = 1, nota = "Forte e silenciosa. Demora a armar." },
	pistola = { nome = "Pistola", tipo = "tiro", peso = 1.0, usos = 12, nota = "O tiro atrai Ocos de longe." },
	espingarda = { nome = "Espingarda", tipo = "tiro", peso = 3.2, usos = 5, nota = "De perto, derruba vários." },
	rifle = { nome = "Rifle", tipo = "tiro", peso = 3.8, usos = 10, nota = "Vai longe e atravessa." },
	flecha = { nome = "Flecha", tipo = "municao", peso = 0.05, nota = "Para o arco. Dá para recolher." },
	virote = { nome = "Virote", tipo = "municao", peso = 0.05, nota = "Para a besta. Dá para recolher." },
	municao_pistola = { nome = "Balas de pistola", tipo = "municao", peso = 0.3, usos = 12 },
	cartucho = { nome = "Cartuchos", tipo = "municao", peso = 0.3, usos = 6 },
	municao_rifle = { nome = "Balas de rifle", tipo = "municao", peso = 0.3, usos = 10 },
	garrafa = { nome = "Garrafa vazia", tipo = "material", peso = 0.1 },
	madeira = { nome = "Madeira", tipo = "material", peso = 1.2 },
	sucata = { nome = "Sucata de metal", tipo = "material", peso = 0.9 },
	pregos = { nome = "Caixa de pregos", tipo = "material", peso = 0.3, usos = 10 },
	lanterna = { nome = "Lanterna", tipo = "luz", peso = 0.4, usos = 100, nota = "Tecla L acende. Os Ocos veem a luz." },
	pilha = { nome = "Pilhas", tipo = "pilha", peso = 0.1, nota = "Enchem a bateria da lanterna." },
	mochila = { nome = "Mochila", tipo = "mochila", peso = 0.8, nota = "Aumenta em 6 kg o que se carrega." },
}

## quantos: quantas unidades saem, se mais de uma.
## perto: peças do mapa que precisam estar ao lado. constroi: vai para o bloco livre à frente. pregos: quantos gasta. com: ferramenta necessária, que só se desgasta. barulho: raio em metros.
const RECEITAS := [
	{ id = "encher", nome = "Encher na torneira", usa = { garrafa = 1 }, faz = "agua_suja", perto = ["pia", "lavatorio", "banheira"], onde = "ao lado de uma pia ou banheira", segundos = 2 },
	{ id = "ferver", nome = "Ferver a água", usa = { agua_suja = 1 }, faz = "agua", perto = ["fogueira", "fogao"], onde = "ao lado de um fogão ou fogueira", segundos = 5 },
	{ id = "curativo", nome = "Fazer curativo", usa = { pano = 2 }, faz = "curativo", segundos = 3 },
	{ id = "lanca", nome = "Montar lança", usa = { madeira = 1, faca = 1, pano = 1 }, faz = "lanca", segundos = 4 },
	{ id = "serra", nome = "Montar taco com serra", usa = { madeira = 1, sucata = 2, pano = 1 }, faz = "serra", segundos = 5 },
	{ id = "arco", nome = "Fazer um arco", usa = { madeira = 2, pano = 2 }, com = "faca", faz = "arco", segundos = 7 },
	{ id = "flecha", nome = "Fazer 4 flechas", usa = { madeira = 1, sucata = 1 }, com = "faca", faz = "flecha", quantos = 4, segundos = 5 },
	{ id = "virote", nome = "Fazer 4 virotes", usa = { madeira = 1, sucata = 1 }, com = "martelo", faz = "virote", quantos = 4, segundos = 5, barulho = 6 },
	{ id = "pregos", nome = "Fazer pregos", usa = { sucata = 1 }, com = "martelo", faz = "pregos", segundos = 4, barulho = 8 },
	{ id = "cortar", nome = "Cortar madeira", usa = {}, com = "machado", faz = "madeira", perto = ["arvore"], onde = "ao lado de uma árvore", segundos = 6, barulho = 12 },
	{ id = "bau", nome = "Construir um baú", usa = { madeira = 4 }, pregos = 4, com = "martelo", constroi = "bau", onde = "virado para um lugar livre", segundos = 6, barulho = 12 },
	{ id = "fogueira", nome = "Fazer uma fogueira", usa = { madeira = 3 }, constroi = "fogueira", onde = "virado para um lugar livre", segundos = 5 },
]

## Quanto maior o número, mais comum. As chaves são o "tabela_de_saque" das peças no Tiled. vazio: chance de não ter nada.
const SAQUE := {
	cozinha = { vazio = 0.15, de = 1, ate = 4, itens = { feijao = 7, sardinha = 6, pao = 4, biscoito = 5, amendoim = 2, maca = 4, banana = 3, cenoura = 3, leite = 3, refrigerante = 4, agua = 6, garrafa = 4, faca = 2, frigideira = 2, rolo = 2, pano = 2, pilha = 1 } },
	quarto = { vazio = 0.3, de = 1, ate = 3, itens = { pano = 9, chocolate = 3, biscoito = 2, curativo = 2, mochila = 2, violao = 1.2, agua = 2, taco = 0.6, lanterna = 1.4, pilha = 2, pistola = 0.35, municao_pistola = 0.6 } },
	sala = { vazio = 0.35, de = 1, ate = 2, itens = { biscoito = 4, chocolate = 4, refrigerante = 4, pano = 4, violao = 1.5, garrafa = 2, taco = 0.6, lanterna = 1, pilha = 2 } },
	banheiro = { vazio = 0.2, de = 1, ate = 3, itens = { curativo = 7, pano = 6, kit = 1.5, garrafa = 2 } },
	lavanderia = { vazio = 0.25, de = 1, ate = 3, itens = { pano = 10, garrafa = 3, martelo = 1 } },
	galpao = { vazio = 0.2, de = 1, ate = 3, itens = { madeira = 9, pregos = 3.5, sucata = 6, pano = 3, martelo = 1.5, enxada = 1.2, pa = 1.2, garrafa = 3, feijao = 2, agua = 1.5, arco = 0.4, flecha = 2, espingarda = 0.25, cartucho = 0.6 } },
	ferramentas = { vazio = 0, de = 2, ate = 4, itens = { martelo = 4, sucata = 6, madeira = 5, pa = 2, enxada = 2, machado = 1.2, pano = 3, serra = 0.6, pregos = 6, lanterna = 1.5 } },
	lenha = { vazio = 0, de = 2, ate = 4, itens = { madeira = 10, machado = 1, cogumelo = 2 } },
	# "sempre": provisório, para testar as armas da etapa 5 no mapa de teste. Na Vila, elas voltam a ser raras.
	acampamento = { vazio = 0, de = 3, ate = 5, sempre = { arco = 1, flecha = 10, besta = 1, virote = 6, pistola = 1, municao_pistola = 2, espingarda = 1, cartucho = 2, rifle = 1, municao_rifle = 1 }, itens = { agua = 5, feijao = 5, sardinha = 4, chocolate = 3, curativo = 3, mochila = 2.5, faca = 2.5, machado = 1.5, kit = 1, lanterna = 3, pilha = 2 } },
	barraca = { vazio = 0, de = 3, ate = 5, itens = { agua = 5, feijao = 5, sardinha = 4, chocolate = 3, curativo = 3, mochila = 2.5, faca = 2.5, machado = 1.5, kit = 1, lanterna = 3, pilha = 2, arco = 1.2, flecha = 3, besta = 0.6, virote = 1.5, rifle = 0.25, municao_rifle = 0.6 } },
	mercado = { vazio = 0.4, de = 1, ate = 3, itens = { feijao = 8, sardinha = 8, biscoito = 6, amendoim = 4, chocolate = 4, pao = 2, maca = 3, banana = 2, cenoura = 3, pilha = 2, pano = 2, garrafa = 2 } },
	bebidas = { vazio = 0.3, de = 1, ate = 3, itens = { agua = 8, refrigerante = 8, leite = 3 } },
	caixa = { vazio = 0.5, de = 1, ate = 2, itens = { chocolate = 5, biscoito = 3, pilha = 4, lanterna = 1.5, taco = 1, pistola = 0.3, municao_pistola = 0.8 } },
	farmacia = { vazio = 0.25, de = 1, ate = 3, itens = { curativo = 10, kit = 3, pano = 4, agua = 1 } },
	escola = { vazio = 0.55, de = 1, ate = 2, itens = { biscoito = 5, maca = 5, garrafa = 4, chocolate = 2, mochila = 1.5, pano = 1 } },
	escritorio = { vazio = 0.35, de = 1, ate = 2, itens = { pilha = 5, lanterna = 2, chocolate = 4, biscoito = 4, agua = 3, curativo = 2, municao_pistola = 0.8, pistola = 0.25 } },
	igreja = { vazio = 0.2, de = 1, ate = 3, itens = { pano = 8, agua = 4, pao = 4, garrafa = 2, lanterna = 1 } },
	carro = { vazio = 0.35, de = 1, ate = 3, itens = { agua = 4, refrigerante = 4, biscoito = 4, pano = 4, kit = 1.5, sucata = 4, martelo = 1.5, taco = 1, mochila = 1, lanterna = 1.5, pilha = 1.5, pistola = 0.2, municao_pistola = 0.5 } },
	lixo = { vazio = 0.3, de = 1, ate = 3, itens = { garrafa = 9, sucata = 6, pano = 4, sardinha = 2, madeira = 3 } },
	bolsos = { vazio = 0.7, de = 1, ate = 1, itens = { pano = 6, biscoito = 3, chocolate = 2, garrafa = 2, curativo = 1.5, faca = 0.8, sucata = 2 } },
}

## O que cada um traz no bolso ao entrar no mundo.
const COMECO := {
	dandara = ["agua", "biscoito", "curativo", "curativo", "arco", "flecha", "flecha", "flecha", "flecha", "flecha", "flecha", "flecha", "flecha"],
	caio = ["agua", "biscoito", "martelo", "pregos", "lanterna"],
}


const NOME_MOVEL := {
	bau = "Baú",
	caixa = "Caixa",
	criado = "Criado-mudo",
	armario = "Armário",
	estante = "Estante",
	geladeira = "Geladeira",
	fogao = "Fogão",
	pia = "Pia",
	balcao = "Balcão",
	lavatorio = "Lavatório",
	lavadora = "Lavadora",
	secadora = "Secadora",
	carro = "Carro",
	lixeira = "Lixeira",
	barraca = "Barraca",
	barril = "Barril",
	caixote = "Caixote",
	bancada = "Bancada",
	lenha = "Pilha de lenha",
	prateleira = "Prateleira",
	geladeira_loja = "Geladeira de bebidas",
	balcao_loja = "Caixa da loja",
	carteira = "Carteira escolar",
	altar = "Altar",
	remedio = "Armário de remédios",
	escrivaninha = "Escrivaninha",
	arquivo = "Arquivo",
}

const ALCANCE := 1.6

## Móvel com tabela de saque. "blocos": todos os que ele ocupa.
class Recipiente:
	var bloco: int
	var x: int
	var z: int
	var tipo: String
	var tabela: String
	var blocos := PackedInt32Array()

static func novo_bau(bloco: int, largura: int) -> Recipiente:
	var r := Recipiente.new()
	r.bloco = bloco
	r.x = bloco % largura
	r.z = bloco / largura
	r.tipo = "bau"
	r.blocos.append(bloco)
	return r

## Bloco livre à frente de quem quer construir, ou -1. Não vale na água, ao lado de porta nem na entrada de uma escada, para ninguém ficar preso.
static func lugar_para_construir(m: Mapa, x: float, z: float, direcao: float) -> int:
	if m.na_escada(x, z):
		return -1
	for d: float in [0.9, 1.3]:
		var bx := floori(x + sin(direcao) * d)
		var bz := floori(z + cos(direcao) * d)
		if (bx == floori(x) and bz == floori(z)) or not aceita_construcao(m, bx, bz):
			continue
		if m.visao_livre(x, z, bx + 0.5, bz + 0.5):
			return bz * m.largura + bx
	return -1

## Pode haver um baú ou fogueira neste bloco?
static func aceita_construcao(m: Mapa, bx: int, bz: int) -> bool:
	if m.bloco_solido(bx, bz) or m.tipo("moveis", bx, bz) or m.tipo("natureza", bx, bz) or m.tipo("paredes", bx, bz) or m.tipo("chao", bx, bz) == "agua" or m.junto_da_escada(bx + 0.5, bz + 0.5):
		return false
	return not [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].any(func(v: Vector2i) -> bool: return m.tipo("paredes", bx + v.x, bz + v.y) == "porta")

static func sortear(tabela: String, sorte: Callable = randf) -> Array[String]:
	var r: Array[String] = []
	var t: Dictionary = SAQUE.get(tabela, {})
	for id: String in t.get("sempre", {}):
		for i in t.sempre[id]:
			r.append(id)
	if t.is_empty() or sorte.call() < t.vazio:
		return r
	var total := 0.0
	for p: float in t.itens.values():
		total += p
	for i in int(t.de) + floori(sorte.call() * (t.ate - t.de + 1)):
		var n: float = sorte.call() * total
		for id: String in t.itens:
			n -= t.itens[id]
			if n < 0:
				r.append(id)
				break
	return r

static func usos(tipo: String) -> int:
	return ITENS[tipo].get("usos", 1)

static func arma(tipo: String) -> Dictionary:
	return ITENS[tipo].get("arma", {}) if ITENS.has(tipo) else {}

## Dá para empunhar: arma de mão ou de atirar.
static func empunha(tipo: String) -> bool:
	return ITENS.has(tipo) and ITENS[tipo].tipo in ["arma", "tiro"]

## "tipos": nomes dos itens carregados.
static func peso(tipos: Array) -> float:
	var s := 0.0
	for t: String in tipos:
		s += ITENS[t].peso
	return snappedf(s, 0.01)

## Uma mochila só: a segunda não soma.
static func carga(p: Dictionary, tipos: Array) -> float:
	return p.carga + (6.0 if "mochila" in tipos else 0.0)

## Os blocos "resto" encostados fazem parte do móvel.
static func recipientes(m: Mapa) -> Array[Recipiente]:
	var l: Array[Recipiente] = []
	var camada: PackedInt32Array = m.camadas.moveis
	for bloco in camada.size():
		if not camada[bloco]:
			continue
		var p: Dictionary = m.pecas[camada[bloco]]
		if p.interacao != "vasculhar" or p.tabela_de_saque == "":
			continue
		var r := Recipiente.new()
		r.bloco = bloco
		r.x = bloco % m.largura
		r.z = bloco / m.largura
		r.tipo = p.tipo
		r.tabela = p.tabela_de_saque
		r.blocos.append(bloco)
		var i := 0
		while i < r.blocos.size():
			for d: int in [1, -1, m.largura, -m.largura]:
				var b := r.blocos[i] + d
				var bx := posmod(b, m.largura)
				var bz := floori(float(b) / m.largura)
				if bx >= r.x and bz >= r.z and bx < r.x + 4 and bz < r.z + 4 and m.tipo("moveis", bx, bz) == "resto" and not b in r.blocos:
					r.blocos.append(b)
			i += 1
		l.append(r)
	return l

## Centro do bloco mais próximo do móvel, ou Vector2.INF se há parede no meio ou está longe demais.
static func alcanca_movel(m: Mapa, blocos: PackedInt32Array, x: float, z: float) -> Vector2:
	var melhor := Vector2.INF
	var menor := INF
	for b in blocos:
		var bx := b % m.largura
		var bz := b / m.largura
		var d := Vector2(maxf(maxf(bx - x, 0.0), x - bx - 1), maxf(maxf(bz - z, 0.0), z - bz - 1)).length()
		if d <= 0.95 and d < menor and m.mesma_altura(x, z, bx + 0.5, bz + 0.5) and m.visao_livre(x, z, bx + 0.5, bz + 0.5):
			menor = d
			melhor = Vector2(bx + 0.5, bz + 0.5)
	return melhor

## { r, nota } do móvel mais à mão, ou {}.
static func recipiente_perto(m: Mapa, lista: Array[Recipiente], x: float, z: float, direcao: float) -> Dictionary:
	var melhor := {}
	for r in lista:
		if absf(r.x - x) > 6 or absf(r.z - z) > 6:
			continue
		var a := alcanca_movel(m, r.blocos, x, z)
		if a == Vector2.INF:
			continue
		var nota := Movel.nota(a.x - x, a.y - z, direcao)
		if melhor.is_empty() or nota < melhor.nota:
			melhor = { r = r, nota = nota }
	return melhor

## Há uma destas peças ao lado?
static func perto_de_peca(m: Mapa, tipos: Array, x: float, z: float) -> bool:
	for bz in range(floori(z) - 2, floori(z) + 3):
		for bx in range(floori(x) - 2, floori(x) + 3):
			if (m.tipo("moveis", bx, bz) in tipos or m.tipo("natureza", bx, bz) in tipos) and alcanca_movel(m, PackedInt32Array([bz * m.largura + bx]), x, z) != Vector2.INF:
				return true
	return false

## Item no chão: perto, sem parede nem piso no meio. No alto da escada, vale de um andar para o outro.
static func alcanca_chao(m: Mapa, ix: float, iz: float, x: float, z: float) -> bool:
	return m.rumo(x, z, ix, iz).length() <= ALCANCE and m.mesma_altura(x, z, ix, iz) and m.visao_livre(x, z, ix, iz)
