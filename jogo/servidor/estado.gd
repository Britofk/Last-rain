class_name Estado
extends RefCounted
## Tudo o que os jogadores veem do mundo. O servidor altera; os outros recebem só as diferenças (ver "diferenca" e "aplicar").

class Item:
	const CAMPOS := ["tipo", "usos", "x", "z"]
	var tipo := ""
	var usos := 1
	## Só no chão.
	var x := 0.0
	var z := 0.0

class Jogador:
	const CAMPOS := ["nome", "personagem", "x", "y", "z", "direcao", "acao", "conectado", "vida", "vida_maxima", "golpes", "golpe", "feridas", "travessias", "esquivas", "desvio", "gestos",
		"folego", "sangrando", "escondido", "virou", "comida", "agua", "doente", "curando", "mao", "quebras", "tarefa", "tarefa_dura", "tarefa_em", "luz", "itens", "usando", "mirando", "forca", "tiros"]
	var nome := ""
	var personagem := ""
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var direcao := 0.0
	var acao := 0
	var conectado := true
	var vida := 100
	var vida_maxima := 100
	# Contadores: cada aumento toca a animação uma vez.
	var golpes := 0
	## Qual golpe da sequência: 0 e 1 socos, 2 empurrão, 3 corte, 4 estocada.
	var golpe := 0
	var feridas := 0
	var travessias := 0
	var esquivas := 0
	var desvio := 0
	var gestos := 0
	var folego := 100
	var sangrando := false
	## Dentro de uma moita, sem ser visto.
	var escondido := false
	## O corpo já se levantou como Oco.
	var virou := false
	var comida := 100
	var agua := 100
	var doente := false
	var curando := false
	## Chave do item na mão, ou vazio.
	var mao := ""
	var quebras := 0
	var tarefa := 0
	## Duração da tarefa, em tiques, e quando começou.
	var tarefa_dura := 0
	var tarefa_em := 0
	## Tipo do que está comendo ou bebendo.
	var usando := ""
	## Com a arma apontada, e o quanto a corda está puxada ou a mira firme, de 0 a 100.
	var mirando := false
	var forca := 0
	## Contador de tiros, como "golpes".
	var tiros := 0
	## Lanterna acesa.
	var luz := false
	## Chave -> Item, na ordem em que entraram.
	var itens := {}
	func tipos() -> Array:
		return itens.values().map(func(i: Item) -> String: return i.tipo)
	func tipo_na_mao() -> String:
		return itens[mao].tipo if itens.has(mao) else ""

class Oco:
	const CAMPOS := ["tipo", "origem", "x", "z", "direcao", "acao", "vivo", "golpes", "feridas", "gritos", "travessias", "cacando", "flechas"]
	var tipo := 0
	## Personagem que virou este Oco, ou vazio.
	var origem := ""
	var x := 0.0
	var z := 0.0
	var direcao := 0.0
	var acao := 0
	var vivo := true
	var golpes := 0
	var feridas := 0
	var gritos := 0
	var travessias := 0
	## Flechas e virotes cravados.
	var flechas := 0
	## Está atrás de alguém.
	var cacando := false

## Porta ou janela.
class Objeto:
	const CAMPOS := ["estado", "batidas", "tabuas"]
	var estado := 0
	var tabuas := 0
	var batidas := 0

## Móvel já vasculhado. Antes disso, ninguém recebe o que há dentro.
class Recipiente:
	const CAMPOS := ["itens"]
	var itens := {}

class Construcao:
	const CAMPOS := ["tipo", "batidas"]
	var tipo := ""
	var batidas := 0

## Flecha, virote ou bala no ar. Cada jogador desenha o voo sozinho, a partir da saída.
class Disparo:
	const CAMPOS := ["arma", "x", "z", "direcao", "forca", "em", "ate", "bateu"]
	var arma := ""
	var x := 0.0
	var z := 0.0
	var direcao := 0.0
	var forca := 0.0
	## Tique em que saiu.
	var em := 0
	## Metros até onde foi; -1 enquanto voa.
	var ate := -1.0
	## No que bateu: "", "chao", "firme", "vidro" ou "oco".
	var bateu := ""

const GERAIS := ["minutos", "chuva"]
const COLECOES := { construcoes = Construcao, jogadores = Jogador, ocos = Oco, objetos = Objeto, recipientes = Recipiente, chao = Item, tiros = Disparo }

var tick := 0
var jogadores := {}
var ocos := {}
## Portas, janelas e móveis usam o número do bloco como chave.
var objetos := {}
var recipientes := {}
var chao := {}
## Baús e fogueiras feitos pelos jogadores, por bloco.
var construcoes := {}
var tiros := {}
## Minutos do jogo desde a meia-noite do dia 1.
var minutos: int = Regras.RELOGIO.comeca
## Força da chuva, de 0 a 100.
var chuva := 0

## Os valores de agora, em listas simples, para comparar e enviar.
func retrato() -> Dictionary:
	var r := { minutos = minutos, chuva = chuva }
	for nome: String in COLECOES:
		var de: Dictionary = get(nome)
		var para := {}
		for id: Variant in de:
			var o: Object = de[id]
			var l := []
			for c: String in o.CAMPOS:
				var v: Variant = o.get(c)
				if v is float:
					v = snappedf(v, 0.00390625) # 4 mm: cabe em menos bytes
				elif v is Dictionary:
					v = _itens_em_lista(v)
				l.append(v)
			para[id] = l
		r[nome] = para
	return r

static func _itens_em_lista(itens: Dictionary) -> Array:
	var l := []
	for id: String in itens:
		l.append_array([id, itens[id].tipo, itens[id].usos])
	return l

## O que mudou de um retrato para o outro. Novo: lista completa. Alterado: { posição: valor }. Removido: null.
static func diferenca(antes: Dictionary, agora: Dictionary) -> Dictionary:
	var d := {}
	for g: String in GERAIS:
		if antes.get(g) != agora[g]:
			d[g] = agora[g]
	for nome: String in COLECOES:
		var a: Dictionary = antes.get(nome, {})
		var b: Dictionary = agora[nome]
		var m := {}
		for id: Variant in b:
			if not a.has(id):
				m[id] = b[id]
				continue
			var velho: Array = a[id]
			var novo: Array = b[id]
			if velho == novo:
				continue
			var campos := {}
			for i in novo.size():
				if velho[i] != novo[i]:
					campos[i] = novo[i]
			m[id] = campos
		for id: Variant in a:
			if not b.has(id):
				m[id] = null
		if not m.is_empty():
			d[nome] = m
	return d

## Do lado de quem recebe: traz este estado para o tique dado.
func aplicar(novo_tick: int, d: Dictionary) -> void:
	tick = novo_tick
	for g: String in GERAIS:
		if d.has(g):
			set(g, d[g])
	for nome: String in COLECOES:
		var em: Dictionary = get(nome)
		var mudou: Dictionary = d.get(nome, {})
		for id: Variant in mudou:
			var v: Variant = mudou[id]
			if v == null:
				em.erase(id)
				continue
			if v is Array:
				em[id] = COLECOES[nome].new()
			var o: Object = em[id]
			for i: int in (v.size() if v is Array else v.keys()):
				var campo: String = o.CAMPOS[i]
				o.set(campo, _lista_em_itens(v[i]) if campo == "itens" else v[i])

static func _lista_em_itens(l: Array) -> Dictionary:
	var r := {}
	for i in range(0, l.size(), 3):
		r[l[i]] = novo_item(l[i + 1], l[i + 2])
	return r

# ---------- para salvar: cada campo pelo nome, para versões futuras do jogo ainda lerem ----------

static func em_ficha(o: Object) -> Dictionary:
	var r := {}
	for c: String in o.CAMPOS:
		r[c] = _itens_em_lista(o.get(c)) if c == "itens" else o.get(c)
	return r

static func de_ficha(o: Object, f: Dictionary) -> Object:
	for c: String in o.CAMPOS:
		if f.has(c):
			o.set(c, _lista_em_itens(f[c]) if c == "itens" else f[c])
	return o

static func novo_item(tipo: String, usos := -1) -> Item:
	var i := Item.new()
	i.tipo = tipo
	i.usos = Itens.usos(tipo) if usos < 0 else usos
	return i
