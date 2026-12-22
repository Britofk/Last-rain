class_name Itens3D
extends Node3D
## Itens soltos no chão, para todos os jogadores.

const ESCALA := 1.15
static var _modelos: Dictionary[String, ArrayMesh] = {}
var _malhas := {}

static func malha(tipo: String) -> ArrayMesh:
	return modelos()[tipo]

static func modelos() -> Dictionary[String, ArrayMesh]:
	if _modelos.is_empty():
		_modelos = Geo.ler_modelos("itens")
	return _modelos

func atualizar(chao: Dictionary) -> void:
	for id: String in chao:
		if _malhas.has(id):
			continue
		var i: Estado.Item = chao[id]
		var m := MeshInstance3D.new()
		m.mesh = malha(i.tipo)
		m.material_override = Boneco.material(null)
		var b := m.mesh.get_aabb()
		var giro := int(id.substr(1)) * 2.4
		m.scale = Vector3.ONE * ESCALA
		m.rotation.y = giro
		# Armas têm o cabo na origem: centraliza para ficar onde caiu.
		var meio := b.get_center().z * ESCALA
		m.position = Vector3(i.x - sin(giro) * meio, 0.02 - b.position.y * ESCALA, i.z - cos(giro) * meio)
		add_child(m)
		_malhas[id] = m
	for id: String in _malhas.keys():
		if not chao.has(id):
			_malhas[id].queue_free()
			_malhas.erase(id)
