class_name Entrada
extends Node
## Teclado e mouse. A direção sai no mundo, já girada para a câmera de 45°.

signal pular
signal esquivar
signal interagir
## Com ponto na tela (clique) ou Vector2.INF (tecla F).
signal atacar(ponto: Vector2)
## O clique esquerdo foi solto, ou a mira foi cancelada.
signal soltar
signal cancelar
signal recarregar
signal zoom(passo: int)
signal arrastar(quanto: Vector2)
signal mudo
signal mochila
signal fechar
signal trocar_arma
signal lanterna
signal pregar
signal despregar

## Dois toques no espaço dentro deste tempo, em segundos, viram esquiva.
const DOIS_TOQUES := 0.32
const DIREITA := [KEY_D, KEY_RIGHT]
const ESQUERDA := [KEY_A, KEY_LEFT]
const CIMA := [KEY_W, KEY_UP]
const BAIXO := [KEY_S, KEY_DOWN]

var ligada := false
## C liga e desliga; correr levanta.
var agachado := false
var arrastando := false
## Ligado pela partida enquanto uma arma está apontada: o botão direito e o Esc baixam a arma.
var mirando := false
## Onde está o ponteiro, na tela.
var ponteiro := Vector2.ZERO
var _teclas := {}
var _espaco_em := -9.0
var _roda_em := -9.0

func _notification(o_que: int) -> void:
	if o_que == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_teclas.clear()
		arrastando = false
		cancelar.emit()

func _input(e: InputEvent) -> void:
	if e is InputEventMouse:
		ponteiro = e.position
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			soltar.emit() # mesmo em cima de um painel
	if not e is InputEventKey:
		return
	var t: Key = e.physical_keycode
	if not e.pressed:
		_teclas.erase(t)
		return
	if t == KEY_F11 and not e.echo:
		var cheia := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if cheia else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if not ligada or e.ctrl_pressed or e.alt_pressed or e.meta_pressed:
		return
	_teclas[t] = true
	get_viewport().set_input_as_handled()
	if e.echo:
		return
	match t:
		KEY_SPACE:
			var agora := Time.get_ticks_msec() / 1000.0
			var dois := agora - _espaco_em < DOIS_TOQUES
			_espaco_em = -9.0 if dois else agora
			if dois: esquivar.emit()
			else: pular.emit()
		KEY_Q: esquivar.emit()
		KEY_F: atacar.emit(Vector2.INF)
		KEY_E: interagir.emit()
		KEY_M: mudo.emit()
		KEY_TAB, KEY_I: mochila.emit()
		KEY_ESCAPE:
			if mirando: cancelar.emit()
			else: fechar.emit()
		KEY_R: trocar_arma.emit()
		KEY_T: recarregar.emit()
		KEY_L: lanterna.emit()
		KEY_B: pregar.emit()
		KEY_X: despregar.emit()
		KEY_C: agachado = not agachado
		KEY_SHIFT: agachado = false
		KEY_EQUAL, KEY_KP_ADD: zoom.emit(-1)
		KEY_MINUS, KEY_KP_SUBTRACT: zoom.emit(1)

## Só chega aqui o que nenhum painel usou.
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE:
		arrastando = ligada and e.pressed
	if not ligada:
		return
	if e is InputEventMouseMotion and arrastando:
		arrastar.emit(e.relative)
	if not e is InputEventMouseButton or not e.pressed:
		return
	match e.button_index:
		MOUSE_BUTTON_LEFT: atacar.emit(e.position)
		MOUSE_BUTTON_RIGHT:
			if mirando: cancelar.emit()
			else: esquivar.emit()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var agora := Time.get_ticks_msec() / 1000.0
			if not arrastando and agora - _roda_em > 0.18:
				_roda_em = agora
				zoom.emit(-1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1)

func _tem(l: Array) -> int:
	return int(l.any(func(t: Key) -> bool: return _teclas.has(t)))

func ler() -> Movimento.Comando:
	if not ligada:
		return Movimento.Comando.new()
	var d := _tem(DIREITA) - _tem(ESQUERDA)
	var c := _tem(CIMA) - _tem(BAIXO)
	var v := Vector2(d - c, -d - c).normalized()
	return Movimento.comando(v.x, v.y, v != Vector2.ZERO and not agachado and _teclas.has(KEY_SHIFT), agachado)
