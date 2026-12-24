class_name Materiais
## Materiais do cenário, criados uma vez e compartilhados. As opções estão explicadas em cenario.gdshaderinc.

static var _prontos := {}
static var _shaders := {}

static func textura(nome: String) -> Texture2D:
	return load("res://arte/texturas/%s.webp" % nome)

## Opções: textura (nome, com o relevo junto), mapa (imagem do modelo), por_metro, dupla (mostra o verso),
## alta, casa, folha, copa, fina, amassa, abre (verdadeiro ou falso); vento, tremor, corte_alfa, opacidade (números).
static func obter(o := {}) -> ShaderMaterial:
	var chave := var_to_str(o) if not o.has("mapa") else var_to_str(o.merged({ mapa = o.mapa.get_rid().get_id() }, true))
	if _prontos.has(chave):
		return _prontos[chave]
	var modo := ["diffuse_lambert", "specular_disabled", "cull_disabled" if o.get("dupla", o.get("alta", false)) else "cull_back"]
	var def: Array[String] = []
	for nome: String in ["alta", "casa", "folha", "copa", "fina", "amassa", "abre"]:
		if o.get(nome, false):
			def.append("#define " + nome.to_upper())
	for nome: String in ["por_metro", "vento", "tremor", "corte_alfa", "opacidade"]:
		if o.get(nome, 0.0):
			def.append("#define %s %.4f" % [nome.to_upper(), o[nome]])
	if o.has("opacidade"):
		modo.append("depth_draw_never")
	if o.has("textura"):
		def.append_array(["#define MAPA", "#define RELEVO", "#define VIRADA"])
	elif o.has("mapa"):
		def.append("#define MAPA")
	var codigo := "shader_type spatial;\nrender_mode %s;\n%s\n#include \"res://jogo/cena/cenario.gdshaderinc\"\n" % [", ".join(modo), "\n".join(def)]
	if not _shaders.has(codigo):
		var s := Shader.new()
		s.code = codigo
		_shaders[codigo] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders[codigo]
	if o.has("textura"):
		m.set_shader_parameter("mapa", textura(o.textura))
		m.set_shader_parameter("relevo", textura(o.textura + "_n"))
	elif o.has("mapa"):
		m.set_shader_parameter("mapa", o.mapa)
	_prontos[chave] = m
	return m
