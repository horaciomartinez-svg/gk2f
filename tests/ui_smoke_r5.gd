extends Node
## UI smoke R5 — intro cinemática «Las Dos Coronas».
##
## Recorre el flujo real de arranque: `scenes/main.tscn` → UIManager.attach →
## pantalla `intro` (VideoStreamPlayer con `intro_final.ogv`) → textos de acto
## desde `content/tsb/text/es.json` (sección `intro`) en sus ventanas exactas →
## hint tras 1 s → skip por teclado / clic → `main_menu`; y el fin natural del
## video → `main_menu`. Guarda capturas 1920×1080 en `docs/qa/evidence/r5/`.
##
## Uso: Godot --path . --resolution 640x360 --position 40,40 res://tests/ui_smoke_r5.tscn
## (la intro se reproduce de verdad; se recomienda `--mode gui`, aunque el
##  VideoStreamTheora también decodifica en headless).

const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r5/"
const TEXT_PATH := "res://content/tsb/text/es.json"
const MANIFEST_PATH := "res://content/tsb/art/manifest.json"
const INTRO_SCRIPT_PATH := "res://ui/screens/intro_screen.gd"
const OGV_PATH := "res://content/tsb/art/video/intro/intro_final.ogv"
const MP4_PATH := "res://content/tsb/art/video/intro/intro_final.mp4"
const MP4_SHA256 := "787087752e3c211f7ccb44bc40288dc602dfac3db97ca79e8dc259b90df9b42b"
const EXPECTED_DURATION := 23.208333
const HINT_DELAY := 1.0

## Textos y ventanas EXACTAS del GDD R5 §2 (deben coincidir con es.json).
const EXPECTED_TEXTS := [
	"1337 — Por la corona de Francia, dos reinos entran en guerra.",
	"1346–1351 — En Crécy cae la caballería; la peste diezma ambos reinos.",
	"Dos coronas exhaustas... un soberano se alza a forjar su destino.",
]
const EXPECTED_HINT := "Pulsa cualquier tecla para continuar"
const WINDOWS := [[0.8, 7.0], [8.8, 14.8], [16.8, 22.4]]

const MIN_CAPTURES := [
	"r5_intro_texto1.png",
	"r5_intro_texto2.png",
	"r5_intro_texto3.png",
	"r5_intro_sin_texto.png",
	"r5_main_menu_tras_skip.png",
	"r5_main_menu_tras_fin.png",
]

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _intro: BaseScreen
var _es_intro: Dictionary = {}
var _manifest: Dictionary = {}
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _captures: Array[String] = []
var _descriptions: Dictionary = {}
var _observed_finish_reason: String = ""


func _ready() -> void:
	await _run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EVIDENCE_DIR))
	_ui = get_node_or_null("/root/UI") as UIManager
	if _ui == null:
		print("GK2F_R5_UI_SMOKE_FAIL: autoload UI ausente")
		get_tree().quit(1)
		return
	# Este smoke valida el arranque con intro; los smokes R1–R4 la desactivan
	# explícitamente para seguir validando el menú como pantalla inicial.
	_ui.intro_enabled = true
	_load_fixtures()

	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("R5 UI_SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])
	# Ojo: en este proyecto el autoload `Engine` (TurnEngine) oculta al singleton
	# homónimo de Godot, así que la versión se registra vía ProjectSettings.
	_log("Godot features=%s; display driver=%s; audio driver=%s" % [str(ProjectSettings.get_setting("application/config/features", [])), str(DisplayServer.get_name()), str(AudioServer.get_driver_name())])

	# =====================================================================
	# A. Textos de es.json (fuente única) y arranque → intro
	# =====================================================================
	_check(_es_intro.size() >= 4, "es.json: sección 'intro' presente en sections")
	for i in range(3):
		_check_eq(str(_es_intro.get("act_%d" % (i + 1), "")), str(EXPECTED_TEXTS[i]), "es.json intro.act_%d = texto exacto del GDD" % (i + 1))
	_check_eq(str(_es_intro.get("hint", "")), EXPECTED_HINT, "es.json intro.hint = texto exacto")

	_check(_ui.get_current_screen_id() == "intro", "arranque: la primera pantalla es 'intro' (fue '%s')" % _ui.get_current_screen_id())
	_intro = _ui.get_current_screen()
	_check(_intro != null, "pantalla intro instanciada")
	if _intro == null:
		_finish_smoke()
		return
	_check(_intro.get_script() != null and str((_intro.get_script() as Script).resource_path) == INTRO_SCRIPT_PATH, "pantalla intro = ui/screens/intro_screen.gd")
	_check(_intro is BaseScreen, "IntroScreen extiende BaseScreen")
	_check_eq(str(UIManager.SCREEN_PATHS.get("intro", "")), INTRO_SCRIPT_PATH, "UIManager.SCREEN_PATHS['intro'] registrado")
	_check(not _ui.in_game, "intro: fuera de partida (in_game=false)")
	_check(_ui.get_hud() != null and not _ui.get_hud().visible, "intro: HUD oculto")
	for method_name in ["get_elapsed", "get_active_text", "get_hint_visible", "skip", "force_elapsed", "is_finished", "get_video_player"]:
		_check(_intro.has_method(method_name), "intro expone %s() para tests" % method_name)

	# =====================================================================
	# B. Video: VideoStreamTheora con intro_final.ogv, loop=false, reproduciendo
	# =====================================================================
	_check(FileAccess.file_exists(OGV_PATH), "intro_final.ogv presente")
	_check(FileAccess.file_exists(MP4_PATH), "intro_final.mp4 (máster) presente")
	var ogv_abs: String = ProjectSettings.globalize_path(OGV_PATH)
	var mp4_abs: String = ProjectSettings.globalize_path(MP4_PATH)
	var ogv_sha: String = FileAccess.get_sha256(ogv_abs)
	var mp4_sha: String = FileAccess.get_sha256(mp4_abs)
	var ogv_bytes: int = FileAccess.get_file_as_bytes(ogv_abs).size()
	var mp4_bytes: int = FileAccess.get_file_as_bytes(mp4_abs).size()
	_check_eq(mp4_sha, MP4_SHA256, "sha256 del máster intro_final.mp4 = 7870…b42b")
	_log("sha256 ogv=%s bytes=%d; sha256 mp4=%s bytes=%d" % [ogv_sha, ogv_bytes, mp4_sha, mp4_bytes])

	var player: VideoStreamPlayer = _intro.call("get_video_player") as VideoStreamPlayer
	_check(player != null, "intro: VideoStreamPlayer presente (IntroVideo)")
	if player != null:
		_check(player.stream != null, "intro: stream asignado")
		if player.stream != null:
			_check_eq(player.stream.get_class(), "VideoStreamTheora", "intro: stream es VideoStreamTheora (.ogv)")
		_check_eq(player.loop, false, "VideoStreamPlayer.loop = false")
		_check_eq(player.expand, true, "VideoStreamPlayer.expand = true (llena la pantalla)")
		_check_eq(player.autoplay, false, "VideoStreamPlayer.autoplay = false (play explícito)")
		_check(player.is_playing(), "intro: el video ya está reproduciéndose tras el arranque")
		var stream_length: float = player.get_stream_length()
		_check(absf(stream_length - EXPECTED_DURATION) < 0.05, "intro: duración real del stream ≈ 23.208 s (%.3f s)" % stream_length)
		_check(absf(float(_intro.call("get_duration")) - EXPECTED_DURATION) < 0.05, "intro: get_duration() ≈ 23.208 s (%.3f s)" % float(_intro.call("get_duration")))
		_check(player.get_video_texture() != null, "intro: textura de video disponible")
		var pos_a: float = player.get_stream_position()
		await _settle(6)
		var pos_b: float = player.get_stream_position()
		_check(pos_b > pos_a and pos_b < 5.0, "intro: la reproducción avanza (posición %.3f → %.3f s)" % [pos_a, pos_b])

	# =====================================================================
	# C. Manifest: intro_final + intro_playable registrados, approved:true (aprobación del usuario 2026-12-29 17:26)
	# =====================================================================
	var vi_value: Variant = _manifest.get("video_intro", {})
	var vi: Dictionary = vi_value if typeof(vi_value) == TYPE_DICTIONARY else {}
	var vi_assets: Array = vi.get("assets", []) if typeof(vi.get("assets", [])) == TYPE_ARRAY else []
	_check_eq(bool(vi.get("approved", false)), true, "manifest: video_intro.approved = true (aprobado por el usuario)")
	_check_eq(vi_assets.size(), 12, "manifest: video_intro.assets = 10 previos + intro_final + intro_playable")
	_check_eq((_manifest.get("assets", []) as Array).size(), 154, "manifest.assets sigue con 154 entradas")
	_check_eq((_manifest.get("transferred", []) as Array).size(), 264, "manifest.transferred sigue con 264 entradas")
	var by_kind: Dictionary = {}
	var all_approved: bool = true
	for asset in vi_assets:
		if typeof(asset) == TYPE_DICTIONARY:
			var asset_dict: Dictionary = asset
			by_kind[str(asset_dict.get("kind", ""))] = asset_dict
			if not bool(asset_dict.get("approved", false)) or str(asset_dict.get("approval_note", "")).find("Apruebo el video del intro") < 0:
				all_approved = false
	_check(all_approved, "manifest: todos los assets de video_intro están approved:true con approval_note")
	_check(by_kind.has("intro_final"), "manifest: asset kind 'intro_final' registrado")
	_check(by_kind.has("intro_playable"), "manifest: asset kind 'intro_playable' registrado")
	if by_kind.has("intro_final"):
		var af: Dictionary = by_kind["intro_final"]
		var af_params: Dictionary = af.get("parameters", {}) if typeof(af.get("parameters", {})) == TYPE_DICTIONARY else {}
		var music: Dictionary = af_params.get("music", {}) if typeof(af_params.get("music", {})) == TYPE_DICTIONARY else {}
		_check_eq(str(af.get("path", "")), "video/intro/intro_final.mp4", "manifest intro_final.path")
		_check_eq(str(af.get("sha256", "")), mp4_sha, "manifest intro_final.sha256 = sha real del MP4")
		_check_eq(int(af.get("bytes", 0)), mp4_bytes, "manifest intro_final.bytes = bytes reales del MP4")
		_check_eq(bool(af.get("approved", false)), true, "manifest intro_final.approved = true")
		_check(absf(float(af.get("duration_s", 0.0)) - EXPECTED_DURATION) < 0.001, "manifest intro_final.duration_s = 23.208333")
		_check_eq(int(af.get("fps", 0)), 24, "manifest intro_final.fps = 24")
		_check_eq(int(af.get("width", 0)), 854, "manifest intro_final.width = 854")
		_check_eq(int(af.get("height", 0)), 480, "manifest intro_final.height = 480")
		_check(str(music.get("title", "")).contains("Cantiga de Santa María nº100"), "manifest intro_final: música = Cantiga de Santa María nº100")
		_check(str(music.get("attribution", "")).contains("Alfonso X"), "manifest intro_final: atribución Alfonso X el Sabio")
		_check(str(music.get("performer", "")).contains("Magdalen Kadel"), "manifest intro_final: intérprete Magdalen Kadel")
		_check(str(music.get("license", "")).to_lower().contains("dominio público"), "manifest intro_final: música en dominio público vía Wikimedia Commons")
		_check(str(music.get("status", "")).to_lower().contains("provisional") and str(music.get("status", "")).to_lower().contains("cc0"), "manifest intro_final: nota provisional (re-mux con una de las 6 pistas CC0)")
	if by_kind.has("intro_playable"):
		var ap: Dictionary = by_kind["intro_playable"]
		var ap_params: Dictionary = ap.get("parameters", {}) if typeof(ap.get("parameters", {})) == TYPE_DICTIONARY else {}
		var compat: Dictionary = ap_params.get("godot_compat", {}) if typeof(ap_params.get("godot_compat", {})) == TYPE_DICTIONARY else {}
		var transcode: Dictionary = ap_params.get("transcode", {}) if typeof(ap_params.get("transcode", {})) == TYPE_DICTIONARY else {}
		_check_eq(str(ap.get("path", "")), "video/intro/intro_final.ogv", "manifest intro_playable.path")
		_check_eq(str(ap.get("sha256", "")), ogv_sha, "manifest intro_playable.sha256 = sha real del OGV")
		_check_eq(int(ap.get("bytes", 0)), ogv_bytes, "manifest intro_playable.bytes = bytes reales del OGV")
		_check_eq(bool(ap.get("approved", false)), true, "manifest intro_playable.approved = true")
		var tc_note: String = str(compat.get("note", ""))
		_check(tc_note.contains("VideoStreamTheora") and tc_note.contains("VideoStreamMP4"), "manifest intro_playable: documenta la desviación (solo VideoStreamTheora; sin VideoStreamMP4)")
		_check(str(transcode.get("video_codec", "")).to_lower().contains("theora") and str(transcode.get("audio_codec", "")).to_lower().contains("vorbis"), "manifest intro_playable: params transcode Theora/Vorbis")
		_check(str(ap_params.get("derived_from_sha256", "")) == mp4_sha, "manifest intro_playable: derived_from_sha256 = sha del máster")

	# =====================================================================
	# D. Nodos de overlay, estilo y hint real tras 1 s
	# =====================================================================
	var cap: Label = _intro.call("get_caption_label") as Label
	var hint: Label = _intro.call("get_hint_label") as Label
	var band: ColorRect = _intro.call("get_band") as ColorRect
	_check(cap != null and cap.name == "IntroCaption", "overlay: Label IntroCaption presente")
	_check(hint != null and hint.name == "IntroHint", "overlay: Label IntroHint presente")
	_check(band != null and band.name == "IntroBand", "overlay: ColorRect IntroBand presente")
	if cap != null:
		var font: Font = cap.get_theme_font("font")
		_check(font is SystemFont, "caption: fuente SystemFont")
		if font is SystemFont:
			var names: PackedStringArray = (font as SystemFont).font_names
			_check(names.has("Liberation Serif") and names.has("Georgia") and names.has("serif"), "caption: font_names = Liberation Serif → Georgia → serif (fallback)")
			if OS.get_name() == "Windows":
				_log("fuente solicitada: Liberation Serif; fallback del sistema disponible vía Georgia=%s" % str(FileAccess.file_exists("C:/Windows/Fonts/georgia.ttf")))
		_check_eq(cap.get_theme_font_size("font_size"), 36, "caption: tamaño de fuente 36")
		_check_eq(cap.get_theme_color("font_color"), Color("#C9A227"), "caption: dorado #C9A227")
		_check_eq(cap.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "caption: alineación centrada")
		_check_eq(cap.vertical_alignment, VERTICAL_ALIGNMENT_CENTER, "caption: centrado vertical en la banda")
	if band != null:
		_check(absf(band.color.r) < 0.0001 and absf(band.color.g) < 0.0001 and absf(band.color.b) < 0.0001 and absf(band.color.a - 0.4) < 0.0001, "banda: negra al 40 % (alpha=0.4)")
		await _settle(2)
		var band_rect: Rect2 = band.get_global_rect()
		_check(absf(band_rect.position.x) < 1.0 and absf(band_rect.end.x - float(RESOLUTION.x)) < 1.0, "banda: ancho completo (rect=%s)" % str(band_rect))
		_check(absf(band_rect.end.y - float(RESOLUTION.y)) < 1.0, "banda: anclada abajo (rect=%s)" % str(band_rect))
		_check(band_rect.size.y >= 120.0 and band_rect.size.y <= 220.0, "banda: altura legible sin tapar el video (%d px)" % int(band_rect.size.y))

	# Hint real: el reloj de la secuencia (sin forzar) debe llegar a 1.0 s.
	_check(float(_intro.call("get_elapsed")) < HINT_DELAY, "intro: al inicio (%.3f s) el reloj aún no llega a 1 s" % float(_intro.call("get_elapsed")))
	_check_eq(bool(_intro.call("get_hint_visible")), false, "hint oculto antes de 1.0 s")
	var wait_start: int = Time.get_ticks_msec()
	while float(_intro.call("get_elapsed")) < HINT_DELAY + 0.05 and Time.get_ticks_msec() - wait_start < 6000:
		await get_tree().process_frame
	_check(float(_intro.call("get_elapsed")) >= HINT_DELAY, "intro: el reloj real alcanza 1.0 s (%.3f s)" % float(_intro.call("get_elapsed")))
	_check_eq(bool(_intro.call("get_hint_visible")), true, "hint visible tras 1.0 s de reproducción real")
	if hint != null:
		_check_eq(hint.text, EXPECTED_HINT, "hint: texto desde es.json (intro.hint)")
		_check(hint.is_visible_in_tree(), "hint: visible en el árbol")
		_check_eq(hint.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "hint: alineado a la derecha (arriba)")
	_check_eq(str(_intro.call("get_active_text")), str(EXPECTED_TEXTS[0]), "a ~1.05 s el texto activo ya es el acto 1")
	if cap != null:
		_check_eq(cap.text, str(EXPECTED_TEXTS[0]), "Label del caption muestra el acto 1 a ~1.05 s")

	# =====================================================================
	# E. Secuencia de textos: ventanas EXACTAS (inclusivas en ambos extremos)
	# =====================================================================
	await _check_time(0.0, "", false, "inicio: sin texto ni hint")
	await _check_time(0.79, "", false, "0.79 s: aún sin texto")
	await _check_time(0.80, str(EXPECTED_TEXTS[0]), false, "0.80 s: abre ventana 1")
	await _check_time(0.99, str(EXPECTED_TEXTS[0]), false, "0.99 s: texto 1, hint aún oculto")
	await _check_time(1.00, str(EXPECTED_TEXTS[0]), true, "1.00 s: hint visible")
	await _check_time(2.00, str(EXPECTED_TEXTS[0]), true, "2.00 s: texto 1")
	await _capture_intro("r5_intro_texto1.png", "Intro (t≈2.0 s): acto 1 «1337 — Por la corona de Francia, dos reinos entran en guerra.» en dorado sobre banda negra al 40 % y hint arriba a la derecha", 2.0)
	if hint != null and cap != null:
		await _settle(2)
		var hint_rect: Rect2 = hint.get_global_rect()
		var cap_rect: Rect2 = cap.get_global_rect()
		_assert_in_viewport(hint, "hint")
		_assert_in_viewport(cap, "caption (t=2.0)")
		_check(not hint_rect.intersects(cap_rect), "hint no se solapa con el texto de acto (hint=%s; caption=%s)" % [str(hint_rect), str(cap_rect)])
		_check(hint_rect.end.y <= 100.0, "hint arriba (no invade la banda inferior; rect=%s)" % str(hint_rect))
		_check(cap_rect.position.y >= float(RESOLUTION.y) - 180.0 and cap_rect.end.y <= float(RESOLUTION.y) + 1.0, "caption dentro de la banda inferior (rect=%s)" % str(cap_rect))
	await _check_time(7.00, str(EXPECTED_TEXTS[0]), true, "7.00 s: fin inclusivo ventana 1")
	await _check_time(7.01, "", true, "7.01 s: cerrada ventana 1")
	await _check_time(8.79, "", true, "8.79 s: sin texto antes de ventana 2")
	await _check_time(8.80, str(EXPECTED_TEXTS[1]), true, "8.80 s: abre ventana 2")
	await _check_time(10.00, str(EXPECTED_TEXTS[1]), true, "10.00 s: texto 2")
	await _capture_intro("r5_intro_texto2.png", "Intro (t≈10.0 s): acto 2 «1346–1351 — En Crécy cae la caballería; la peste diezma ambos reinos.» sobre el campo de batalla", 10.0)
	await _check_time(14.80, str(EXPECTED_TEXTS[1]), true, "14.80 s: fin inclusivo ventana 2")
	await _check_time(14.81, "", true, "14.81 s: cerrada ventana 2")
	await _check_time(15.50, "", true, "15.50 s: sin texto entre ventanas")
	await _capture_intro("r5_intro_sin_texto.png", "Intro (t≈15.5 s): entre actos no hay texto superpuesto (el video no lleva texto quemado); el hint sigue visible", 15.5)
	await _check_time(16.79, "", true, "16.79 s: sin texto antes de ventana 3")
	await _check_time(16.80, str(EXPECTED_TEXTS[2]), true, "16.80 s: abre ventana 3")
	await _check_time(18.00, str(EXPECTED_TEXTS[2]), true, "18.00 s: texto 3")
	await _capture_intro("r5_intro_texto3.png", "Intro (t≈18.0 s): acto 3 «Dos coronas exhaustas... un soberano se alza a forjar su destino.»", 18.0)
	await _check_time(22.40, str(EXPECTED_TEXTS[2]), true, "22.40 s: fin inclusivo ventana 3")
	await _check_time(22.41, "", true, "22.41 s: cerrada ventana 3 (hint aún visible)")

	# =====================================================================
	# F. Skip por teclado (ESC y una letra cualquiera) → main_menu
	# =====================================================================
	_intro.call("force_elapsed", 3.0)
	await _settle(1)
	await _push_key(KEY_ESCAPE)
	await _settle(4)
	_check(_ui.get_current_screen_id() == "main_menu", "skip por tecla ESC → main_menu (fue '%s')" % _ui.get_current_screen_id())
	_check(_find_node(_ui.get_current_screen(), "NewGameButton") != null, "main_menu construido tras skip por teclado (NewGameButton)")
	_check(_find_node(_scene, "IntroVideo") == null, "la intro se libera al saltar (sin IntroVideo en el árbol)")
	await _capture("r5_main_menu_tras_skip.png", "Menú principal tras saltar la intro con teclado")

	_ui.go_to("intro")
	await _settle(4)
	_intro = _ui.get_current_screen()
	_check(_ui.get_current_screen_id() == "intro" and _intro != null, "go_to('intro') reabre la intro (2.º skip)")
	if _intro != null:
		_intro.call("force_elapsed", 4.0)
		await _settle(1)
		await _push_key(KEY_A)
		await _settle(4)
		_check(_ui.get_current_screen_id() == "main_menu", "skip por teclado con una letra (A) → main_menu")

	# =====================================================================
	# G. Skip por clic de ratón → main_menu
	# =====================================================================
	_ui.go_to("intro")
	await _settle(4)
	_intro = _ui.get_current_screen()
	_check(_ui.get_current_screen_id() == "intro" and _intro != null, "go_to('intro') reabre la intro (skip por clic)")
	if _intro != null:
		await _settle(4)
		_intro.call("force_elapsed", 5.0)
		await _settle(1)
		var still_playing: bool = false
		var click_player: VideoStreamPlayer = _intro.call("get_video_player") as VideoStreamPlayer
		if click_player != null:
			still_playing = click_player.is_playing()
		_check(still_playing, "antes del clic, la intro reabierta está reproduciéndose")
		await _push_mouse(MOUSE_BUTTON_LEFT, Vector2(960.0, 540.0))
		await _settle(4)
		_check(_ui.get_current_screen_id() == "main_menu", "skip por clic izquierdo → main_menu (fue '%s')" % _ui.get_current_screen_id())
		_check(_find_node(_ui.get_current_screen(), "NewGameButton") != null, "main_menu construido tras skip por clic")
		await _capture("r5_main_menu_tras_click.png", "Menú principal tras saltar la intro con un clic")

	# =====================================================================
	# H. Fin natural del video (~23.2 s) → main_menu (señal finished / fallback)
	# =====================================================================
	_ui.go_to("intro")
	await _settle(4)
	_intro = _ui.get_current_screen()
	_check(_ui.get_current_screen_id() == "intro" and _intro != null, "go_to('intro') reabre la intro (fin natural)")
	if _intro != null:
		var end_player: VideoStreamPlayer = _intro.call("get_video_player") as VideoStreamPlayer
		_check(end_player != null and end_player.is_playing(), "intro reabierta: video reproduciéndose para el fin natural")
		# Captura el motivo de fin justo cuando la pantalla sale del árbol.
		var intro_ref: BaseScreen = _intro
		if _intro.has_signal("tree_exiting"):
			_intro.tree_exiting.connect(func() -> void:
				if is_instance_valid(intro_ref) and intro_ref.has_method("get_finish_reason"):
					_observed_finish_reason = str(intro_ref.call("get_finish_reason"))
			)
		var started_ms: int = Time.get_ticks_msec()
		while _ui.get_current_screen_id() == "intro" and Time.get_ticks_msec() - started_ms < 35000:
			if is_instance_valid(_intro) and _intro.has_method("get_finish_reason"):
				var reason_now: String = str(_intro.call("get_finish_reason"))
				if reason_now != "":
					_observed_finish_reason = reason_now
			await get_tree().process_frame
		var elapsed_ms: int = Time.get_ticks_msec() - started_ms
		_check(_ui.get_current_screen_id() == "main_menu", "fin natural del video → main_menu (fue '%s' tras %.2f s)" % [_ui.get_current_screen_id(), float(elapsed_ms) / 1000.0])
		_check(elapsed_ms >= 22000 and elapsed_ms <= 27000, "fin natural dentro de lo esperado: ~23.2 s + margen (medido %.2f s)" % (float(elapsed_ms) / 1000.0))
		_check(_observed_finish_reason == "video_finished" or _observed_finish_reason == "", "fin natural por la señal 'finished' del VideoStreamPlayer (motivo observado='%s')" % _observed_finish_reason)
		_log("fin natural: motivo='%s'; %.2f s" % [_observed_finish_reason, float(elapsed_ms) / 1000.0])
		_check(_find_node(_ui.get_current_screen(), "NewGameButton") != null, "main_menu construido tras el fin natural")
		var new_game_button: Button = _find_node(_ui.get_current_screen(), "NewGameButton") as Button
		_check(new_game_button != null and not new_game_button.disabled and not new_game_button.pressed.get_connections().is_empty(), "el menú tras la intro es funcional (NewGameButton conectado)")
		await _capture("r5_main_menu_tras_fin.png", "Menú principal al terminar la intro de forma natural (~23.2 s)")

	# =====================================================================
	# Cierre: manifest de capturas y resumen
	# =====================================================================
	_write_capture_manifest()
	_check(FileAccess.file_exists(EVIDENCE_DIR + "ui_smoke_r5_manifest.json"), "ui_smoke_r5_manifest.json escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "ui_smoke_r5_SHA256SUMS"), "ui_smoke_r5_SHA256SUMS escrito")
	_check(_captures.size() >= MIN_CAPTURES.size(), "capturas >= %d (%d)" % [MIN_CAPTURES.size(), _captures.size()])
	for fname in MIN_CAPTURES:
		_check(_captures.has(str(fname)), "captura mínima presente: %s" % str(fname))
	_finish_smoke()


func _finish_smoke() -> void:
	await _settle(4)
	print("")
	print("=== R5 UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R5_UI_SMOKE_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R5_UI_SMOKE_OK captures=%d" % _captures.size())
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Secuencia de textos
# ---------------------------------------------------------------------------

func _check_time(t: float, expected_text: String, expected_hint: bool, label: String) -> void:
	_intro.call("force_elapsed", t)
	await _settle(1)
	var actual_text: String = str(_intro.call("get_active_text"))
	var expected_window: int = -1
	for i in range(EXPECTED_TEXTS.size()):
		if str(EXPECTED_TEXTS[i]) == expected_text:
			expected_window = i
	var actual_window: int = int(_intro.call("get_active_window"))
	var cap: Label = _intro.call("get_caption_label") as Label
	var hint: Label = _intro.call("get_hint_label") as Label
	var elapsed: float = float(_intro.call("get_elapsed"))
	_check(absf(elapsed - t) < 0.0001, "%s: get_elapsed() forzado = %.2f s (%.4f)" % [label, t, elapsed])
	_check_eq(actual_window, expected_window, "%s (t=%.2f): ventana activa" % [label, t])
	_check_eq(actual_text, expected_text, "%s (t=%.2f): get_active_text()" % [label, t])
	_check(cap != null and cap.visible == (expected_text != ""), "%s (t=%.2f): caption.visible=%s" % [label, t, str(expected_text != "")])
	if cap != null and expected_text != "":
		_check_eq(cap.text, expected_text, "%s (t=%.2f): texto exacto en el Label" % [label, t])
	_check(hint != null and hint.visible == expected_hint, "%s (t=%.2f): hint.visible=%s" % [label, t, str(expected_hint)])
	if hint != null and expected_hint:
		_check_eq(hint.text, EXPECTED_HINT, "%s (t=%.2f): texto del hint" % [label, t])


# ---------------------------------------------------------------------------
# Entrada sintética (a través del SubViewport real)
# ---------------------------------------------------------------------------

func _push_key(keycode: int) -> void:
	var press: InputEventKey = InputEventKey.new()
	press.keycode = keycode
	press.physical_keycode = keycode
	press.pressed = true
	press.echo = false
	_viewport.push_input(press)
	await _settle(1)
	var release: InputEventKey = InputEventKey.new()
	release.keycode = keycode
	release.physical_keycode = keycode
	release.pressed = false
	release.echo = false
	_viewport.push_input(release)
	await _settle(1)


func _push_mouse(button_index: int, position: Vector2) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = button_index
	press.pressed = true
	press.position = position
	press.global_position = position
	_viewport.push_input(press)
	await _settle(1)
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = button_index
	release.pressed = false
	release.position = position
	release.global_position = position
	_viewport.push_input(release)
	await _settle(1)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _load_fixtures() -> void:
	_es_intro = {}
	_manifest = {}
	if FileAccess.file_exists(TEXT_PATH):
		var es_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH))
		if typeof(es_raw) == TYPE_DICTIONARY:
			var sections: Variant = (es_raw as Dictionary).get("sections", {})
			if typeof(sections) == TYPE_DICTIONARY:
				var intro: Variant = (sections as Dictionary).get("intro", {})
				if typeof(intro) == TYPE_DICTIONARY:
					_es_intro = intro
	if FileAccess.file_exists(MANIFEST_PATH):
		var m_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		if typeof(m_raw) == TYPE_DICTIONARY:
			_manifest = m_raw


func _log(message: String) -> void:
	print("[R5_UI_SMOKE] " + message)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: " + message)
	else:
		_failed += 1
		_failures.append(message)
		print("  FAIL: " + message)


func _check_eq(actual: Variant, expected: Variant, message: String) -> void:
	_check(_equal(actual, expected), message + (" (actual=%s esperado=%s)" % [str(actual), str(expected)] if not _equal(actual, expected) else ""))


func _equal(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return is_equal_approx(float(a), float(b))
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var bb: Array = b
		if aa.size() != bb.size():
			return false
		for i in range(aa.size()):
			if not _equal(aa[i], bb[i]):
				return false
		return true
	return a == b


func _fail(message: String) -> void:
	_check(false, message)


func _settle(frames: int = 2) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _find_node(root: Node, node_name: String) -> Node:
	if root == null:
		return null
	if root.name == node_name:
		return root
	for child in root.get_children():
		var found: Node = _find_node(child, node_name)
		if found != null:
			return found
	return null


func _assert_in_viewport(node: Node, label: String) -> void:
	if node == null or not (node is Control):
		_fail("viewport: nodo %s ausente" % label)
		return
	var control: Control = node as Control
	var visible_in_tree: bool = control.is_visible_in_tree()
	var rect: Rect2 = control.get_global_rect()
	var inside: bool = rect.position.x >= -1.0 and rect.position.y >= -1.0 and rect.end.x <= float(RESOLUTION.x) + 1.0 and rect.end.y <= float(RESOLUTION.y) + 1.0
	_check(visible_in_tree and inside and rect.size.x > 4.0 and rect.size.y > 4.0, "viewport: %s visible y dentro de 1920x1080 (rect=%s%s)" % [label, str(rect), "" if visible_in_tree else ", oculto"])


func _capture_intro(filename: String, description: String, t: float) -> void:
	var player: VideoStreamPlayer = _intro.call("get_video_player") as VideoStreamPlayer
	if player != null:
		player.set_stream_position(t)
	_intro.call("force_elapsed", t)
	await _settle(5)
	await _capture(filename, description)


func _capture(filename: String, description: String) -> void:
	await _settle(3)
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	if image == null:
		_fail("captura %s sin imagen" % filename)
		return
	if image.get_width() != RESOLUTION.x or image.get_height() != RESOLUTION.y:
		_fail("captura %s con tamaño %dx%d (se exige 1920x1080)" % [filename, image.get_width(), image.get_height()])
		return
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + filename)
	var err: int = image.save_png(path)
	if err != OK:
		_fail("no se pudo guardar %s (%s)" % [filename, error_string(err)])
		return
	_passed += 1
	_captures.append(filename)
	_descriptions[filename] = description
	print("  CAPTURE: %s (%dx%d)" % [filename, image.get_width(), image.get_height()])


func _write_capture_manifest() -> void:
	var entries: Array = []
	var sums: Array = []
	for fname in _captures:
		var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + fname)
		if not FileAccess.file_exists(path):
			continue
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		var sha: String = FileAccess.get_sha256(path)
		entries.append({
			"file": fname,
			"description": str(_descriptions.get(fname, "")),
			"width": RESOLUTION.x,
			"height": RESOLUTION.y,
			"bytes": bytes.size(),
			"sha256": sha,
		})
		sums.append("%s  %s" % [sha, fname])
	entries.sort_custom(func(a: Variant, b: Variant) -> bool: return str((a as Dictionary).get("file", "")) < str((b as Dictionary).get("file", "")))
	sums.sort()
	var ogv_abs: String = ProjectSettings.globalize_path(OGV_PATH)
	var mp4_abs: String = ProjectSettings.globalize_path(MP4_PATH)
	var utc_now: String = Time.get_datetime_string_from_system(true) + "Z"
	var local_now: String = Time.get_datetime_string_from_system(false)
	var manifest: Dictionary = {
		"phase": "R5",
		"scope": "intro cinemática: arranque → intro → textos/hint/skip → main_menu → fin natural",
		"captured_by": "tests/ui_smoke_r5.gd (SubViewport 1920x1080 del árbol real de escena y autoloads)",
		"timestamp_utc": utc_now,
		"timestamp_local": local_now,
		"godot_features": ProjectSettings.get_setting("application/config/features", []),
		"display_driver": DisplayServer.get_name(),
		"audio_driver": AudioServer.get_driver_name(),
		# Recuento en el momento de escribir el manifest; el total final
		# (incluye las comprobaciones de existencia de este archivo) está en
		# el resumen del log: "=== R5 UI SMOKE SUMMARY ===".
		"checks_passed_before_manifest": _passed,
		"checks_failed_before_manifest": _failed,
		"startup_screen": "intro",
		"video": {
			"playable_path": OGV_PATH,
			"playable_sha256": FileAccess.get_sha256(ogv_abs),
			"playable_bytes": FileAccess.get_file_as_bytes(ogv_abs).size(),
			"stream_class": "VideoStreamTheora",
			"master_path": MP4_PATH,
			"master_sha256": FileAccess.get_sha256(mp4_abs),
			"master_bytes": FileAccess.get_file_as_bytes(mp4_abs).size(),
			"duration_s": EXPECTED_DURATION,
			"natural_finish_observed_reason": _observed_finish_reason,
		},
		"texts_source": "content/tsb/text/es.json → sections.intro.{act_1,act_2,act_3,hint}",
		"text_windows_s": WINDOWS,
		"hint_delay_s": HINT_DELAY,
		"count": entries.size(),
		"screenshots": entries,
	}
	var manifest_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "ui_smoke_r5_manifest.json")
	var mf: FileAccess = FileAccess.open(manifest_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	var sums_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "ui_smoke_r5_SHA256SUMS")
	var sf: FileAccess = FileAccess.open(sums_path, FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(sums) + "\n")
		sf.close()
	print("[R5_UI_SMOKE] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
