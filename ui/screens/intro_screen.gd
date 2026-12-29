extends BaseScreen
## Pantalla de intro cinemática «Las Dos Coronas» (R5).
##
## Reproduce `intro_final.ogv` con `VideoStreamPlayer` (stream de archivo,
## `loop = false`) y superpone los textos de acto, que se leen de
## `content/tsb/text/es.json` (sección `intro`, claves `intro.act_1`,
## `intro.act_2`, `intro.act_3` e `intro.hint`) — nunca quemados en el video.
##
## Nota técnica (R5): Godot 4.7.2 solo incorpora `VideoStreamTheora`; no existe
## `VideoStreamMP4` y `load(".../intro_final.mp4")` devuelve null. El MP4 se
## conserva como máster (con la música) y se reproduce el derivado
## `intro_final.ogv` (transcode Theora/Vorbis, 854x480, 24 fps, 23.208 s).
##
## Flujo: arranque → esta pantalla → (fin natural | skip) → `main_menu`.
## Skip: cualquier tecla (sin eco), clic/botón de ratón o botón de mando.
## El hint «Pulsa cualquier tecla para continuar» aparece a partir de 1.0 s.
##
## Ventanas de texto (segundos, inclusivas en ambos extremos):
##   0.8–7.0   intro.act_1
##   8.8–14.8  intro.act_2
##   16.8–22.4 intro.act_3
##
## Para tests deterministas: `force_elapsed(seconds)` congela el reloj de la
## secuencia (y desactiva el fin automático mientras esté forzado),
## `clear_forced_elapsed()` lo devuelve al reloj real, `get_elapsed()` /
## `get_active_text()` / `get_active_window()` / `get_hint_visible()` /
## `is_finished()` exponen el estado y `skip()` salta al menú.

const VIDEO_PATH := "res://content/tsb/art/video/intro/intro_final.ogv"
const VIDEO_MASTER_PATH := "res://content/tsb/art/video/intro/intro_final.mp4"
const TEXT_PATH := "res://content/tsb/text/es.json"

## Claves de la sección `intro` de es.json y ventanas [inicio, fin] en segundos.
const ACT_KEYS := ["act_1", "act_2", "act_3"]
const ACT_WINDOWS := [[0.8, 7.0], [8.8, 14.8], [16.8, 22.4]]
## Mismas ventanas en milisegundos (enteros): comparar en ms evita el redondeo
## de float32 de Vector2 y hace exactos los límites (p. ej. 0.80 s y 22.40 s).
const ACT_WINDOWS_MS := [[800, 7000], [8800, 14800], [16800, 22400]]
const HINT_KEY := "hint"
const HINT_DELAY := 1.0

## Duración del máster (23.208333 s); se usa si el stream no expone longitud.
const FALLBACK_DURATION := 23.208333
## Margen tras la duración para el fin automático si `finished` no llega.
const END_GRACE := 0.4

const CAPTION_COLOR := Color("#C9A227")
const BAND_COLOR := Color(0.0, 0.0, 0.0, 0.4)
const CAPTION_FONT_NAMES := ["Liberation Serif", "Georgia", "serif"]
const CAPTION_FONT_SIZE := 36
const HINT_FONT_SIZE := 20
const BAND_HEIGHT := 172
const SIDE_MARGIN := 60

var _video: VideoStreamPlayer = null
var _band: ColorRect = null
var _caption: Label = null
var _hint: Label = null

var _texts: Array[String] = ["", "", ""]
var _hint_text: String = ""
var _elapsed: float = 0.0
var _forced_time: float = -1.0
var _duration: float = FALLBACK_DURATION
var _active_window: int = -1
var _finished: bool = false
var _finish_count: int = 0
var _finish_reason: String = ""
var _using_video_clock: bool = false


func _ready() -> void:
	super._ready()
	_update_overlays()
	if not _finished and _video != null and _video.stream != null:
		_video.play()


func get_help_context() -> String:
	return "main_menu"


func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_texts()

	# Fondo negro: la intro ocupa toda la pantalla.
	var background: ColorRect = ColorRect.new()
	background.name = "IntroBackground"
	background.color = Color.BLACK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Video: stream de archivo (.ogv → VideoStreamTheora), sin loop, con audio.
	_video = VideoStreamPlayer.new()
	_video.name = "IntroVideo"
	_video.expand = true
	_video.loop = false
	_video.autoplay = false
	_video.volume_db = 0.0
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_video)
	_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stream: VideoStream = _load_video_stream()
	if stream != null:
		_video.stream = stream
		var length: float = _video.get_stream_length()
		if length > 0.0:
			_duration = length
	else:
		push_error("IntroScreen: no se pudo cargar el video de intro: %s" % VIDEO_PATH)
	_video.finished.connect(_on_video_finished)

	# Banda negra al 40 % anclada abajo; el texto va centrado dentro.
	_band = ColorRect.new()
	_band.name = "IntroBand"
	_band.color = BAND_COLOR
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)
	_band.anchor_left = 0.0
	_band.anchor_right = 1.0
	_band.anchor_top = 1.0
	_band.anchor_bottom = 1.0
	_band.offset_left = 0.0
	_band.offset_right = 0.0
	_band.offset_top = -float(BAND_HEIGHT)
	_band.offset_bottom = 0.0

	_caption = Label.new()
	_caption.name = "IntroCaption"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_override("font", _make_font())
	_caption.add_theme_font_size_override("font_size", CAPTION_FONT_SIZE)
	_caption.add_theme_color_override("font_color", CAPTION_COLOR)
	_caption.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_caption.add_theme_constant_override("shadow_offset_x", 1)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.visible = false
	_band.add_child(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.offset_left = float(SIDE_MARGIN)
	_caption.offset_right = -float(SIDE_MARGIN)
	_caption.offset_top = 8.0
	_caption.offset_bottom = -8.0

	# Hint discreto arriba a la derecha; no pisa la banda de texto.
	_hint = Label.new()
	_hint.name = "IntroHint"
	_hint.text = _hint_text
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.add_theme_font_override("font", _make_font())
	_hint.add_theme_font_size_override("font_size", HINT_FONT_SIZE)
	_hint.add_theme_color_override("font_color", Color(CAPTION_COLOR, 0.92))
	_hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_hint.add_theme_constant_override("shadow_offset_x", 1)
	_hint.add_theme_constant_override("shadow_offset_y", 1)
	_hint.visible = false
	add_child(_hint)
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.0
	_hint.anchor_bottom = 0.0
	_hint.offset_left = 36.0
	_hint.offset_right = -36.0
	_hint.offset_top = 26.0
	_hint.offset_bottom = 62.0


func _process(delta: float) -> void:
	if _finished:
		return
	if _forced_time >= 0.0:
		_elapsed = _forced_time
	elif _video != null and _video.is_playing():
		# El reloj de la secuencia sigue al video para no desfasarse si el
		# arranque del decodificador tarda; nunca retrocede.
		var position: float = _video.get_stream_position()
		_elapsed = maxf(_elapsed, position)
		_using_video_clock = true
	else:
		_elapsed += delta
	_update_overlays()
	if _forced_time < 0.0 and _elapsed >= _duration + END_GRACE:
		_finish("timeout_fallback")


func _input(event: InputEvent) -> void:
	if _finished:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			accept_event()
			skip()
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed:
			accept_event()
			skip()
		return
	if event is InputEventJoypadButton:
		var joy_event: InputEventJoypadButton = event as InputEventJoypadButton
		if joy_event.pressed:
			accept_event()
			skip()


func _exit_tree() -> void:
	if _video != null and _video.is_playing():
		_video.stop()


# ---------------------------------------------------------------------------
# API observable para tests y flujo
# ---------------------------------------------------------------------------

## Segundos transcurridos de la secuencia (reloj real o forzado).
func get_elapsed() -> float:
	return _elapsed


## Índice de la ventana de texto activa (0–2) o -1 si ninguna.
func get_active_window() -> int:
	var now_ms: int = roundi(_elapsed * 1000.0)
	for i in range(ACT_WINDOWS_MS.size()):
		var window: Array = ACT_WINDOWS_MS[i]
		if now_ms >= int(window[0]) and now_ms <= int(window[1]):
			return i
	return -1


## Texto actualmente mostrado, o "" fuera de las ventanas.
func get_active_text() -> String:
	var index: int = get_active_window()
	if index < 0 or index >= _texts.size():
		return ""
	return _texts[index]


## true si el hint ya debe verse (a partir de 1.0 s y mientras no termine).
func get_hint_visible() -> bool:
	return _hint != null and _hint.visible


## Duración de la intro en segundos (longitud real del stream si la expone).
func get_duration() -> float:
	return _duration


func is_finished() -> bool:
	return _finished


## Contador de finalizaciones (1 tras el primer skip/fin; sirve para comprobar
## que no se dispara dos veces).
func get_finish_count() -> int:
	return _finish_count


## Motivo del fin: "skip", "video_finished" o "timeout_fallback" ("" si sigue).
func get_finish_reason() -> String:
	return _finish_reason


func get_video_player() -> VideoStreamPlayer:
	return _video


func get_caption_label() -> Label:
	return _caption


func get_hint_label() -> Label:
	return _hint


func get_band() -> ColorRect:
	return _band


## Salta la intro y navega al menú principal (idempotente).
func skip() -> void:
	_finish("skip")


## Fuerza el tiempo de la secuencia para tests deterministas. Mientras esté
## forzado, `_process` no avanza el reloj ni dispara el fin automático.
func force_elapsed(seconds: float) -> void:
	_forced_time = maxf(0.0, seconds)
	_elapsed = _forced_time
	_update_overlays()


## Devuelve la secuencia al reloj real (video / delta).
func clear_forced_elapsed() -> void:
	_forced_time = -1.0
	if _video != null and _video.is_playing():
		_elapsed = _video.get_stream_position()
	else:
		_elapsed = 0.0
	_update_overlays()


# ---------------------------------------------------------------------------
# Interno
# ---------------------------------------------------------------------------

func _update_overlays() -> void:
	var index: int = get_active_window()
	_active_window = index
	if _caption != null:
		if index >= 0 and index < _texts.size():
			_caption.text = _texts[index]
			_caption.visible = true
			_caption.modulate.a = 1.0
		else:
			_caption.visible = false
			_caption.modulate.a = 0.0
	if _hint != null:
		_hint.visible = _elapsed >= HINT_DELAY and not _finished


func _on_video_finished() -> void:
	# Con el tiempo forzado (tests) no se navega: la secuencia queda congelada.
	if _forced_time >= 0.0:
		return
	_finish("video_finished")


func _finish(reason: String = "skip") -> void:
	if _finished:
		return
	_finished = true
	_finish_count += 1
	if _finish_reason == "":
		_finish_reason = reason
	if _video != null:
		_video.stop()
	if _caption != null:
		_caption.visible = false
	if _hint != null:
		_hint.visible = false
	if ui != null:
		ui.go_to("main_menu")


func _make_font() -> SystemFont:
	# Liberation Serif si está instalada; si no, Georgia / serif del sistema.
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(CAPTION_FONT_NAMES)
	font.allow_system_fallback = true
	return font


func _load_texts() -> void:
	_texts = ["", "", ""]
	_hint_text = ""
	if not FileAccess.file_exists(TEXT_PATH):
		push_error("IntroScreen: falta %s" % TEXT_PATH)
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("IntroScreen: JSON inválido en %s" % TEXT_PATH)
		return
	var sections: Variant = (raw as Dictionary).get("sections", {})
	if typeof(sections) != TYPE_DICTIONARY:
		push_error("IntroScreen: falta 'sections' en %s" % TEXT_PATH)
		return
	var intro: Variant = (sections as Dictionary).get("intro", {})
	if typeof(intro) != TYPE_DICTIONARY:
		push_error("IntroScreen: falta la sección 'intro' en %s" % TEXT_PATH)
		return
	var intro_dict: Dictionary = intro
	for i in range(ACT_KEYS.size()):
		_texts[i] = str(intro_dict.get(str(ACT_KEYS[i]), ""))
		if _texts[i] == "":
			push_error("IntroScreen: falta intro.%s en %s" % [str(ACT_KEYS[i]), TEXT_PATH])
	_hint_text = str(intro_dict.get(HINT_KEY, ""))
	if _hint_text == "":
		push_error("IntroScreen: falta intro.%s en %s" % [HINT_KEY, TEXT_PATH])


func _load_video_stream() -> VideoStream:
	if ResourceLoader.exists(VIDEO_PATH):
		var resource: Resource = load(VIDEO_PATH)
		if resource is VideoStream:
			return resource as VideoStream
	if FileAccess.file_exists(VIDEO_PATH):
		# Fallback: stream de archivo explícito (VideoStreamTheora.file).
		var stream: VideoStreamTheora = VideoStreamTheora.new()
		stream.file = VIDEO_PATH
		return stream
	push_error("IntroScreen: no existe %s (máster MP4: %s)" % [VIDEO_PATH, VIDEO_MASTER_PATH])
	return null
