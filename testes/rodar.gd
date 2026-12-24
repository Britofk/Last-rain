extends SceneTree
## Testes das regras e do servidor. Uso: godot --headless --path . -s testes/rodar.gd [-- parte do nome]

var falhas := 0
var total := 0
var _nome := ""

func _initialize() -> void:
	var filtro: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	for arquivo in ["regras", "ocos", "mundo", "base", "tiro", "andares", "vila", "gerador"]:
		var s: GDScript = load("res://testes/%s.gd" % arquivo)
		for m in s.get_script_method_list():
			var nome: String = m.name
			if not nome.begins_with("teste_") or (filtro and not filtro in arquivo + "." + nome):
				continue
			_nome = arquivo + "." + nome
			total += 1
			var antes := falhas
			var t: Object = s.new()
			t.t = self
			var inicio := Time.get_ticks_msec()
			t.call(nome)
			print("%s %s (%d ms)" % ["ok   " if falhas == antes else "FALHA", _nome, Time.get_ticks_msec() - inicio])
	print("%d testes, %d falhas" % [total, falhas])
	quit(1 if falhas or not total else 0)

func ok(v: bool, o_que := "") -> void:
	if not v:
		falhas += 1
		print("  falhou: %s %s (linha %d)" % [_nome, o_que, get_stack()[1].line if get_stack().size() > 1 else 0])

func igual(a: Variant, b: Variant, o_que := "") -> void:
	ok(a == b, "%s: veio %s, esperado %s" % [o_que, a, b])

## Mapa de texto: # parede, = cerca, D porta, W janela, . livre. Paredes finas, como no jogo.
static func desenho(l: Array) -> Mapa:
	var m := Mapa.new()
	m.dimensionar(l[0].length(), l.size())
	m.pecas = { 1: { tipo = "parede" }, 2: { tipo = "porta" }, 3: { tipo = "janela" }, 4: { tipo = "cerca" } }
	var paredes := PackedInt32Array()
	for i in m.largura * m.fundo:
		var c: String = l[i / m.largura][i % m.largura]
		paredes.append(".#DW=".find(c))
		m.solido[i] = int(c != ".")
		m.fina[i] = int(c != ".")
		m.pulavel[i] = int(c == "=")
		m.opaco[i] = int(c in "#D")
	m.camadas = { paredes = paredes }
	return m

static func campo(n: int) -> Mapa:
	var l := []
	for i in n:
		l.append(".".repeat(n))
	return desenho(l)
