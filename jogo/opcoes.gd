class_name Opcoes
## Preferências guardadas neste computador.

static var arquivo := "user://opcoes.cfg"

static func ler(nome: String, padrao: Variant) -> Variant:
	var c := ConfigFile.new()
	c.load(arquivo)
	return c.get_value("jogo", nome, padrao)

static func guardar(nome: String, valor: Variant) -> void:
	var c := ConfigFile.new()
	c.load(arquivo)
	c.set_value("jogo", nome, valor)
	c.save(arquivo)
