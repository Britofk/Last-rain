class_name Bracos
extends RefCounted
## Leva as mãos até a arma ou a comida, por cima da animação das pernas. Tudo no espaço do esqueleto: x para a esquerda do corpo,
## y para cima e z para a frente.

## Como cada arma é segurada. "baixa" e "mira": [onde fica o punho, para onde aponta, giro em volta do cano]. "apoio": onde a outra mão segura, no espaço da arma.
## "torcao": quanto o tronco vira ao mirar, com o ombro esquerdo para a frente.
const POSES := {
	arco = { baixa = [Vector3(0.33, 0.44, 0.1), Vector3(0.15, -0.5, 0.8), 0.5], mira = [Vector3(0.05, 0.76, 0.54), Vector3(0, 0, 1), -0.25], torcao = -0.75, canhota = true },
	besta = { baixa = [Vector3(-0.17, 0.5, 0.12), Vector3(0.45, -0.5, 0.75), 0.0], mira = [Vector3(-0.08, 0.7, 0.2), Vector3(0.05, 0, 1), 0.0], apoio = Vector3(0.02, 0.03, 0.22), torcao = -0.45 },
	pistola = { baixa = [Vector3(-0.17, 0.46, 0.22), Vector3(0.2, -0.75, 0.6), 0.0], mira = [Vector3(-0.03, 0.75, 0.35), Vector3(0, 0, 1), 0.0], apoio = Vector3(0.05, -0.02, 0.02), torcao = 0.0 },
	espingarda = { baixa = [Vector3(-0.17, 0.5, 0.12), Vector3(0.5, -0.45, 0.75), 0.0], mira = [Vector3(-0.09, 0.68, 0.18), Vector3(0.05, 0, 1), 0.0], apoio = Vector3(0.02, 0.06, 0.3), torcao = -0.5 },
	rifle = { baixa = [Vector3(-0.17, 0.5, 0.12), Vector3(0.5, -0.45, 0.75), 0.0], mira = [Vector3(-0.09, 0.66, 0.18), Vector3(0.05, 0, 1), 0.0], apoio = Vector3(0.02, 0.05, 0.3), torcao = -0.5 },
}
const TRONCO := Vector3(0, 0.66, -0.16)
const BOCA := Vector3(0, 0.95, 0.25)
## Pontas do arco e da besta, onde a corda prende, no espaço da arma.
const PONTAS := { arco = [Vector3(0, 0.545, -0.215), Vector3(0, -0.545, -0.215)], besta = [Vector3(0.33, 0.08, 0.24), Vector3(-0.33, 0.08, 0.24)] }
const CABO := { besta = Vector3(0, -0.04, 0), pistola = Vector3(0, -0.05, 0.0), espingarda = Vector3(0, -0.03, -0.02), rifle = Vector3(0, -0.06, 0.02) }
const PUXADA := 0.18
## Comidas que se comem com colher, com o pote na outra mão.
const DE_COLHER := ["feijao", "sardinha", "amendoim"]
const BOCADOS := 3

# O que o dono do corpo informa a cada quadro.
var mirando := false
var forca := 0.0
## Fração da recarga já feita, ou -1.
var recarga := -1.0
var carregada := true

var _ossos: Skeleton3D
## Lado -> a mão em repouso: { base (polegar, dedos, normal), ossos }. O corpo não tem osso de pulso: os quatro primeiros ossos dos dedos, juntos, são ele.
var _maos := {}
## Lado -> onde ficou o meio do que a mão segura.
var _palma := {}
## Lado -> polegar, dedos e normal da mão, agora.
var _virada := {}
var _o := {}
## Rotação que a animação deu a cada osso mexido aqui.
var _antes := {}
var _tipo := ""
var _arma: Node3D
var _corda: Array[MeshInstance3D] = []
var _flecha: MeshInstance3D
var _malha: MeshInstance3D
var _come := ""
var _feito := 0.0
var _comida: MeshInstance3D
var _colher: MeshInstance3D
var _peso := 0.0 ## quanto as mãos seguem a arma
var _peso_come := 0.0
var _alto := 0.0 ## 0 arma baixa, 1 apontada
var _puxado := 0.0
var _coice := 0.0
## Giro da arma em relação ao antebraço, para ela acompanhar rolamentos e empurrões.
var _no_braco := Basis.IDENTITY

func _init(ossos: Skeleton3D) -> void:
	_ossos = ossos
	for lado: String in ["L", "R"]:
		var onde := func(n: String) -> Vector3: return ossos.get_bone_global_rest(ossos.find_bone(n + "." + lado)).origin
		var dedos: Vector3 = (onde.call("Middle2") - onde.call("Middle1")).normalized()
		var polegar: Vector3 = onde.call("Thumb2") - onde.call("Thumb1")
		polegar = (polegar - dedos * polegar.dot(dedos)).normalized()
		var l := []
		for n: String in ["Index", "Middle", "Pinky", "Thumb"]:
			for k in range(1, 4):
				var osso := ossos.find_bone("%s%d.%s" % [n, k, lado])
				if osso >= 0:
					l.append([osso, n, k, ossos.get_bone_global_rest(osso).basis.get_rotation_quaternion()])
		_maos[lado] = { base = Basis(polegar, dedos, polegar.cross(dedos)), ossos = l }
	for n: String in ["Torso", "Head", "UpperArm.L", "UpperArm.R", "LowerArm.L", "LowerArm.R", "Middle1.L", "Middle1.R"]:
		_o[n] = ossos.find_bone(n)

func atirou() -> void:
	_coice = 1.0
	_puxado = 0.0

static func _peca(tipo: String, pai: Node) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Itens3D.malha(tipo)
	pai.add_child(m)
	return m

## Troca a arma nas mãos. Devolve as malhas novas, para receberem o material do corpo.
func empunhar(tipo: String) -> Array[MeshInstance3D]:
	var r: Array[MeshInstance3D] = []
	if tipo == _tipo:
		return r
	_tipo = tipo
	if _arma:
		_arma.queue_free()
		_arma = null
	_corda.clear()
	_flecha = null
	if not tipo:
		return r
	_arma = Node3D.new()
	_ossos.add_child(_arma)
	_malha = _peca(tipo, _arma)
	r.append(_malha)
	if PONTAS.has(tipo):
		_flecha = _peca("flecha" if tipo == "arco" else "virote", _arma)
		r.append(_flecha)
		for i in 2:
			_corda.append(_peca("corda", _arma))
		r.append_array(_corda)
	return r

func consumir(tipo: String, feito: float) -> Array[MeshInstance3D]:
	var r: Array[MeshInstance3D] = []
	_feito = feito
	if tipo == _come:
		return r
	_come = tipo
	for m: MeshInstance3D in [_comida, _colher]:
		if m:
			m.queue_free()
	_comida = null
	_colher = null
	if tipo:
		_comida = _peca(tipo, _ossos)
		r.append(_comida)
		if tipo in DE_COLHER:
			_colher = _peca("colher", _ossos)
			r.append(_colher)
	return r

func aplicar(dt: float, maos_ocupadas: bool) -> void:
	if not _arma and not _comida and _peso_come <= 0:
		return
	var come := _comida != null and not maos_ocupadas
	_peso_come = move_toward(_peso_come, float(come), dt * 6)
	_peso = move_toward(_peso, float(_arma != null and not maos_ocupadas and not come), dt * 7)
	_alto = move_toward(_alto, float(mirando), dt * (7 if mirando else 4))
	_puxado = move_toward(_puxado, forca if mirando else 0.0, dt * (3.5 if mirando else 12.0))
	_coice = move_toward(_coice, 0.0, dt * 5)
	if _arma:
		_arma.visible = not come
		_segurar()
	if _comida:
		if Itens.ITENS[_come].tipo == "bebida":
			_beber()
		elif _colher:
			_comer_de_colher()
		else:
			_comer()

# ---------- armas ----------

static func _para(onde: Vector3, ao: Vector3, giro: float) -> Transform3D:
	var z := ao.normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z) * Basis(Vector3.BACK, giro), onde)

func _segurar() -> void:
	var p: Dictionary = POSES[_tipo]
	var canhota: bool = p.get("canhota", false)
	var u := smoothstep(0, 1, _alto)
	_torcer(p.torcao * u * _peso)
	var desce := _ossos.get_bone_global_pose(_o.Torso).origin - TRONCO # acompanha o balanço e o agachar
	var w := _para(p.baixa[0], p.baixa[1], p.baixa[2]).interpolate_with(_para(p.mira[0], p.mira[1], p.mira[2]), u)
	w.origin += desce
	var c := _coice * _coice
	w = w * Transform3D(Basis(Vector3.RIGHT, -0.35 * c * (0.2 if canhota else 1.0)), Vector3(0, 0, -0.07 * c))
	var mao := w.origin
	var outra := w * Vector3(p.get("apoio", Vector3.ZERO))
	var solta_outra := canhota and u < 0.05 and recarga < 0
	if recarga >= 0:
		var r := _recarregar(w)
		w = r[0]
		mao = r[1]
		outra = r[2]
	elif canhota: # a mão direita vem da aljava e puxa a corda
		var nock := w * Vector3(0, 0, PONTAS.arco[0].z - PUXADA * _puxado)
		outra = nock
	var dono := "L" if canhota else "R"
	_alcancar(dono, mao, _peso)
	var cabo: Vector3 = w.basis * (Vector3.UP if canhota else Vector3(0, 1, 0.3).normalized())
	var no_cabo := w.basis * Vector3(CABO.get(_tipo, Vector3.ZERO)) # a origem da arma fica no alto do cabo
	_agarrar(dono, mao + no_cabo, cabo, 0.02, _peso)
	var u2 := smoothstep(0, 0.6, u)
	if canhota: # três dedos na corda, cotovelo alto
		_agarrar("R", outra, w.basis.y, 0.0, _peso * (0.0 if solta_outra else u2), Vector3(-1, -0.1, -0.7), 1.0)
	elif _tipo == "pistola":
		_agarrar("L", outra, cabo, 0.045, _peso)
	else:
		_agarrar("L", outra, w.basis.z, 0.035, _peso)
	# A arma vai aonde a mão realmente chegou.
	var braco := _ossos.get_bone_global_pose(_o["LowerArm." + dono]).basis.orthonormalized()
	if _peso > 0.95:
		_no_braco = braco.inverse() * w.basis
	var na_mao: Vector3 = _palma[dono] - no_cabo + (w.origin - mao if recarga >= 0 else Vector3.ZERO)
	var solto := Transform3D(braco * _no_braco, na_mao)
	_arma.transform = solto.interpolate_with(Transform3D(w.basis, na_mao), _peso)
	_encordoar(u)

## [arma, mão direita, mão esquerda] durante a recarga.
func _recarregar(w: Transform3D) -> Array:
	var vai := sin(PI * recarga)
	var bolso := Vector3(0.2, 0.42, 0.0)
	if _tipo == "besta": # aponta para o chão e puxa a corda com a mão direita
		var b := _para(Vector3(-0.06, 0.62, 0.16), Vector3(0.1, -0.75, 0.65), 0.0)
		var corda := smoothstep(0.15, 0.6, recarga)
		var onde := b * Vector3(0, 0.1, lerpf(0.24, 0.08, corda))
		if recarga > 0.65: # pega o virote e encaixa
			onde = Vector3(-0.22, 0.45, 0.0).lerp(b * Vector3(0, 0.1, 0.2), smoothstep(0.7, 0.92, recarga))
		return [b, onde, b * Vector3(0.02, 0.0, 0.2)]
	var alvo := Vector3(0.02, -0.06, 0.02) if _tipo == "pistola" else Vector3(0.0, 0.0, 0.22) if _tipo == "espingarda" else Vector3(0.0, -0.08, 0.16)
	w = w * Transform3D(Basis(Vector3.RIGHT, -0.4 * vai) * Basis(Vector3.BACK, 0.5 * vai), Vector3.ZERO)
	var ida := smoothstep(0.35, 0.75, recarga) if recarga < 0.8 else 1.0
	var saida := 1 - smoothstep(0.0, 0.3, recarga)
	return [w, w.origin, bolso.lerp(w * alvo, maxf(ida, saida))]

## Corda, curvatura e flecha.
func _encordoar(u: float) -> void:
	if _corda.is_empty():
		return
	var f := _puxado
	var arco := _tipo == "arco"
	if arco: # as pontas vergam para trás
		_malha.scale = Vector3(1, 1 - 0.1 * f, 1 + 0.35 * f)
	var meio := Vector3(0, 0, PONTAS.arco[0].z - PUXADA * f) if arco else Vector3(0, 0.1, 0.24 - (0.16 if carregada and recarga < 0 else 0.16 * smoothstep(0.15, 0.6, recarga)))
	for i in 2:
		var ponta: Vector3 = PONTAS[_tipo][i] * _malha.scale
		var v := meio - ponta
		_corda[i].transform = Transform3D(Basis(Quaternion(Vector3.UP, v.normalized())) * Basis.from_scale(Vector3(1, v.length(), 1)), ponta)
	_flecha.visible = mirando and u > 0.3 if arco else carregada or recarga > 0.7
	_flecha.position = meio + Vector3(0, 0, 0.36 if arco else 0.2)

# ---------- comer e beber ----------

func _comer() -> void:
	var u := fposmod(_feito * BOCADOS, 1.0)
	var sobe := smoothstep(0.08, 0.38, u) * (1 - smoothstep(0.62, 0.9, u))
	var bocado := floori(_feito * BOCADOS) + int(u > 0.5)
	var k := maxf(0.4, 1 - 0.2 * bocado)
	var caixa := _comida.mesh.get_aabb()
	var t := caixa.size * k
	var fatia := t.y < minf(t.x, t.z) * 0.4 # pão, chocolate: os dedos pegam pela beirada
	_torcer(0.45 * sobe * _peso_come)
	_olhar(-0.1 * sobe)
	var onde := Vector3(-0.14, 0.6, 0.27).lerp(BOCA + Vector3(-0.03, -0.12 if fatia else -0.06, 0.07), sobe)
	_agarrar("R", onde, Vector3(0.25, 1, 0.1), (t.y if fatia else minf(t.x, t.z)) / 2, _peso_come, Vector3.ZERO, 1.0 if fatia else 0.35)
	var b := Basis()
	var meio: Vector3 = _palma.R
	if fatia: # em pé, com a ponta livre para cima, do lado da boca
		var v: Basis = _virada.R
		b = Basis(v.x, v.z, v.x.cross(v.z)) if t.x >= t.z else Basis(v.z.cross(v.x), v.z, v.x)
		meio += v.x * maxf(t.x, t.z) * 0.32
	_comida.transform = Transform3D(b.scaled(Vector3.ONE * k), meio - b * caixa.get_center() * k)
	_comida.visible = _feito < 0.97

func _comer_de_colher() -> void:
	var u := fposmod(_feito * BOCADOS, 1.0)
	var sobe := smoothstep(0.25, 0.5, u) * (1 - smoothstep(0.68, 0.92, u))
	var caixa := _comida.mesh.get_aabb()
	var k := 0.85
	_agarrar("L", Vector3(0.1, 0.56, 0.27), Vector3(0, 1, 0), minf(caixa.size.x, caixa.size.z) * k / 2, _peso_come)
	_comida.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), _palma.L - caixa.get_center() * k)
	var boca_do_pote: Vector3 = _palma.L + Vector3(0, caixa.size.y * k * 0.5, 0)
	_olhar(0.18 * (1 - sobe))
	var mexe := Vector3(sin(_feito * 40) * 0.015, 0, 0) * (1 - sobe)
	var ponta := (boca_do_pote + mexe).lerp(BOCA + Vector3(0, -0.01, 0.03), sobe)
	var cabo := ponta + Vector3(-0.17, 0.12, 0.03).lerp(Vector3(-0.17, -0.05, 0.1), sobe)
	_agarrar("R", cabo, ponta - cabo, 0.008, _peso_come, Vector3(-1, -0.5, -0.2), 0.5)
	var ao: Vector3 = (ponta - _palma.R).normalized()
	_colher.transform = Transform3D(_para(Vector3.ZERO, ao, 0).basis, _palma.R - ao * 0.07)

func _beber() -> void:
	var sobe := smoothstep(0.06, 0.24, _feito) * (1 - smoothstep(0.86, 0.98, _feito))
	var vira := smoothstep(0.2, 0.75, _feito) # quanto mais vazia, mais inclinada
	var gole := maxf(0, sin(_feito * TAU * 5)) * sobe
	_torcer(0.55 * _peso_come * sobe)
	_olhar(-0.38 * sobe - 0.04 * gole)
	var caixa := _comida.mesh.get_aabb()
	var giro := Basis(Vector3.RIGHT, -lerpf(0.9, 1.75, vira) * sobe)
	var pega := caixa.size.y * 0.42 # altura da mão na garrafa
	var bico := BOCA + Vector3(0, 0.02, 0.0)
	_agarrar("R", Vector3(-0.14, 0.58, 0.27).lerp(bico - giro.y * (caixa.size.y - pega), sobe), giro.y, minf(caixa.size.x, caixa.size.z) / 2, _peso_come)
	_comida.transform = Transform3D(giro, _palma.R - giro * Vector3(caixa.get_center().x, caixa.position.y + pega, caixa.get_center().z))

# ---------- ossos ----------

func _mao(lado: String) -> Vector3:
	return _ossos.get_bone_global_pose(_o["Middle1." + lado]).origin

## Vira o tronco; a cabeça continua olhando para a frente.
func _torcer(angulo: float) -> void:
	if absf(angulo) < 0.001:
		return
	_girar(_o.Torso, Quaternion(Vector3.UP, angulo))
	_girar(_o.Head, Quaternion(Vector3.UP, -angulo))

func _olhar(angulo: float) -> void:
	_girar(_o.Head, Quaternion(Vector3.RIGHT, angulo * _peso_come))

## Gira um osso no espaço do corpo. Só a rotação muda: mexer na posição ou no tamanho esticaria o braço um pouco a cada quadro.
func _girar(osso: int, q: Quaternion) -> void:
	var pai := _ossos.get_bone_global_pose(_ossos.get_bone_parent(osso)).basis.get_rotation_quaternion()
	_rodar(osso, (pai.inverse() * q * pai * _ossos.get_bone_pose_rotation(osso)).normalized())

func _rodar(osso: int, q: Quaternion) -> void:
	if not _antes.has(osso):
		_antes[osso] = _ossos.get_bone_pose_rotation(osso)
	_ossos.set_bone_pose_rotation(osso, q)

## Devolve os ossos à animação, antes de ela avançar.
func devolver() -> void:
	for i: int in _antes:
		_ossos.set_bone_pose_rotation(i, _antes[i])
	_antes.clear()

## Do pulso ao meio da palma, e a grossura da mão.
const PALMA := 0.115
const CARNE := 0.022

## Fecha a mão em volta de um cabo: "meio" é o centro dele, "eixo" o lado para onde o polegar aponta, "raio" a grossura.
## "fundo" leva o cabo da palma (0) para as pontas dos dedos (1).
func _agarrar(lado: String, meio: Vector3, eixo: Vector3, raio: float, peso: float, cotovelo := Vector3.ZERO, fundo := 0.0) -> void:
	_palma[lado] = meio
	_virada[lado] = Basis()
	if peso <= 0.001:
		return
	var s := 1.0 if lado == "R" else -1.0 # a palma do lado esquerdo é o espelho
	var c := eixo.normalized()
	var ombro := _ossos.get_bone_global_pose(_o["UpperArm." + lado]).origin
	var pulso_antes := _mao(lado)
	var alvo := Basis()
	var ao := meio - ombro
	var fica := meio
	for i in 3: # o antebraço muda com o pulso, e o pulso com o antebraço
		var dedos := (ao - c * ao.dot(c)).normalized()
		alvo = Basis(c, dedos, c.cross(dedos))
		fica = meio - dedos * (PALMA + fundo * 0.06) - alvo.z * s * (raio + CARNE)
		_alcancar(lado, fica, 1.0, cotovelo)
		ao = _mao(lado) - _ossos.get_bone_global_pose(_o["LowerArm." + lado]).origin
	if peso < 1:
		fica = pulso_antes.lerp(fica, smoothstep(0, 1, peso))
		_alcancar(lado, fica, 1.0, cotovelo)
	_palma[lado] = meio + _mao(lado) - fica
	_virada[lado] = alvo
	var mao: Dictionary = _maos[lado]
	var gira: Quaternion = (alvo * mao.base.inverse()).get_rotation_quaternion()
	# O antebraço gira no próprio eixo e leva parte da virada da mão.
	var braco: int = _o["LowerArm." + lado]
	var agora := _ossos.get_bone_global_pose(braco).basis.get_rotation_quaternion()
	var falta := gira * _ossos.get_bone_global_rest(braco).basis.get_rotation_quaternion() * agora.inverse()
	var no_eixo := Vector3(falta.x, falta.y, falta.z).project(ao.normalized())
	var torce := Quaternion(no_eixo.x, no_eixo.y, no_eixo.z, falta.w).normalized() if no_eixo.length() + absf(falta.w) > 0.01 else Quaternion.IDENTITY
	_girar(braco, Quaternion.IDENTITY.slerp(torce, 0.7 * peso))
	var fecha := lerpf(1.45, 0.75, clampf(raio / 0.09, 0, 1))
	for l: Array in mao.ossos:
		var q: Quaternion = gira * l[3]
		if l[1] == "Thumb":
			q = Quaternion(alvo.y, -s * ([0.75, 1.5][mini(l[2], 2) - 1] - raio * 4)) * q
		else:
			q = Quaternion(c * s, [0.12, fecha, fecha * 2][l[2] - 1]) * q
		var pai := _ossos.get_bone_global_pose(_ossos.get_bone_parent(l[0])).basis.get_rotation_quaternion()
		_rodar(l[0], _ossos.get_bone_pose_rotation(l[0]).slerp((pai.inverse() * q).normalized(), peso))

## Dobra o braço para a mão chegar em "alvo".
func _alcancar(lado: String, alvo: Vector3, peso: float, para := Vector3.ZERO) -> void:
	if peso <= 0.001:
		return
	var de_cima: int = _o["UpperArm." + lado]
	var de_baixo: int = _o["LowerArm." + lado]
	var cima := _ossos.get_bone_global_pose(de_cima)
	var ombro := cima.origin
	var cotovelo := _ossos.get_bone_global_pose(de_baixo).origin
	var mao := _mao(lado)
	alvo = mao.lerp(alvo, smoothstep(0, 1, peso))
	var a := ombro.distance_to(cotovelo)
	var b := cotovelo.distance_to(mao)
	var d := clampf(ombro.distance_to(alvo), absf(a - b) + 0.02, a + b - 0.004)
	var ao := (alvo - ombro).normalized()
	var ao_longo := (a * a - b * b + d * d) / (2 * d)
	# O cotovelo cai para fora e para baixo.
	if para == Vector3.ZERO:
		para = Vector3(0.7 if lado == "L" else -0.7, -1, -0.25)
	var dobra := (cotovelo - ombro).lerp(para * a, peso)
	dobra = (dobra - ao * dobra.dot(ao)).normalized()
	var novo := ombro + ao * ao_longo + dobra * sqrt(maxf(0, a * a - ao_longo * ao_longo))
	_girar(de_cima, _arco(cotovelo - ombro, novo - ombro))
	var baixo := _ossos.get_bone_global_pose(de_baixo)
	_girar(de_baixo, _arco(_mao(lado) - baixo.origin, ombro + ao * d - baixo.origin))

static func _arco(de: Vector3, para: Vector3) -> Quaternion:
	return Quaternion(de.normalized(), para.normalized())
