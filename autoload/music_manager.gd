extends Node
## MusicManager (R7 §1) — música de fondo continua para GK2F.
## Autoload `Music` (project.godot). Una sola instancia de AudioStreamPlayer
## (`BgmPlayer`), AudioStreamOggVorbis en loop y transición con fundido:
## 0.18 s de salida + 0.22 s de entrada = 0.40 s (sin solapar dos pistas).
##
## Seguimiento automático: `_process` consulta cada 0.2 s
## `/root/UI.get_current_screen_id()` (sin editar ui_manager.gd) y el estado de
## batalla de `/root/Military` (`has_active_battle()` / `get_battle()` /
## `get_last_battle()`), y cambia la pista cuando cambia el contexto.
##
## Mapeo (ver TRACK_FOR_SCREEN / resolve_track):
##   intro                                   -> silencio (el video trae su audio)
##   main_menu, new_game, save_load (menú)   -> menu_consort
##   map, council, market, crafts, expedition, build, family, diplomacy,
##   governors, army, armies, recruit, attack, population, army_move, confirm
##                                           -> map_estampie
##   battle                                  -> battle_n3_combat si N3 activa;
##                                              battle_n2_march para N2/N1/informe
##   bulletin, chronicle, year_end           -> year_end
##   campaign_end, end_fanfare               -> end_fanfare (no hay aún pantalla
##                                              de fin de campaña: play_for(..., true))
## save_load abierto desde el HUD en partida conserva la pista actual.
##
## Volumen: 0..100 persistido en `user://settings.cfg` [audio] music_volume
## (por defecto 70). Ganancia = linear_to_db(vol/100) - 5.0 dB:
##   100 % = -5.0 dB, 70 % ≈ -8.1 dB, 0 % = silencio (-80 dB, no detiene el
##   stream para que el slider responda al instante).
## Los OGG son copias literales de TSB (RMS -16.9..-18.2 dBFS, pico ≈ -6 dBFS;
## sin recompresión ni re-normalización). No hay buses extra: el player va a
## Master; el control de volumen de música es el de este manager.
##
## API pública: play_for(screen_id, hold=false), set_volume_0_100(v),
## set_volume_db(db), get_volume_0_100(), get_volume_db(), get_current_track(),
## get_audible_track(), is_playing(), stop(), set_enabled(bool), is_enabled(),
## resolve_track(screen_id, battle_type, battle_active), get_mapping(),
## get_track_for(screen_id), get_track_ids(), get_status().

const SETTINGS_PATH := "user://settings.cfg"
const SETTINGS_SECTION := "audio"
const SETTINGS_VOLUME_KEY := "music_volume"
const SETTINGS_ENABLED_KEY := "music_enabled"
const DEFAULT_VOLUME_0_100 := 70.0
const BASE_TRIM_DB := -5.0
const SILENCE_DB := -80.0
const FADE_OUT_S := 0.18
const FADE_IN_S := 0.22
const POLL_INTERVAL := 0.2
const PLAYER_NAME := "BgmPlayer"

const TRACKS := {
	"menu_consort": {
		"path": "res://content/tsb/art/audio/music/menu_consort.ogg",
		"loop": true,
		"context": "menu",
		"title": "Consort de menú",
	},
	"map_estampie": {
		"path": "res://content/tsb/art/audio/music/map_estampie.ogg",
		"loop": true,
		"context": "map",
		"title": "Estampie del mapa",
	},
	"battle_n2_march": {
		"path": "res://content/tsb/art/audio/music/battle_n2_march.ogg",
		"loop": true,
		"context": "battle_n2",
		"title": "Marcha de batalla N2",
	},
	"battle_n3_combat": {
		"path": "res://content/tsb/art/audio/music/battle_n3_combat.ogg",
		"loop": true,
		"context": "battle_n3",
		"title": "Combate cerrado N3",
	},
	"year_end": {
		"path": "res://content/tsb/art/audio/music/year_end.ogg",
		"loop": true,
		"context": "year_end",
		"title": "Fin de año",
	},
	"end_fanfare": {
		"path": "res://content/tsb/art/audio/music/end_fanfare.ogg",
		"loop": true,
		"context": "end",
		"title": "Fanfarria final",
	},
}

const TRACK_FOR_SCREEN := {
	"intro": "",
	"main_menu": "menu_consort",
	"new_game": "menu_consort",
	"save_load": "menu_consort",
	"map": "map_estampie",
	"council": "map_estampie",
	"market": "map_estampie",
	"crafts": "map_estampie",
	"expedition": "map_estampie",
	"build": "map_estampie",
	"family": "map_estampie",
	"diplomacy": "map_estampie",
	"governors": "map_estampie",
	"army": "map_estampie",
	"armies": "map_estampie",
	"recruit": "map_estampie",
	"attack": "map_estampie",
	"population": "map_estampie",
	"army_move": "map_estampie",
	"confirm": "map_estampie",
	"battle": "battle_n2_march",
	"bulletin": "year_end",
	"chronicle": "year_end",
	"year_end": "year_end",
	"campaign_end": "end_fanfare",
	"end_fanfare": "end_fanfare",
}

enum FadeState { IDLE, OUT, IN }

var _player: AudioStreamPlayer = null
var _enabled: bool = true
var _volume_0_100: float = DEFAULT_VOLUME_0_100
var _target_track: String = ""
var _current_track: String = ""
var _fade_state: int = FadeState.IDLE
var _fade_elapsed: float = 0.0
var _fade_from_db: float = SILENCE_DB
var _fade_to_db: float = SILENCE_DB
var _poll_elapsed: float = 0.0
var _last_ui_screen: String = ""
var _manual_stop: bool = false
var _manual_hold: bool = false
var _hold_ui_screen: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_player()
	_load_settings()
	if _player != null:
		_player.volume_db = _gain_db()


func _process(delta: float) -> void:
	_update_fade(delta)
	_poll_elapsed += delta
	if _poll_elapsed >= POLL_INTERVAL:
		_poll_elapsed = 0.0
		_poll_context()


# ---------------------------------------------------------------------------
# API pública
# ---------------------------------------------------------------------------

## Fuerza la pista asociada a `screen_id`. Con `hold=true` el seguimiento
## automático no la cambia hasta que se navegue a otra pantalla (útil para
## contextos sin pantalla propia como `campaign_end`). Devuelve la pista
## elegida ("" = silencio).
func play_for(screen_id: String, hold: bool = false) -> String:
	_manual_stop = false
	_manual_hold = hold
	if not _enabled:
		_apply_target("")
		return ""
	var sid: String = str(screen_id)
	var battle_type: String = ""
	var battle_active: bool = false
	if sid == "battle":
		var info: Dictionary = _battle_info(true)
		battle_active = bool(info.get("active", false))
		battle_type = str(info.get("type", ""))
	var track: String = resolve_track(sid, battle_type, battle_active)
	if hold:
		_hold_ui_screen = _current_ui_screen()
	_apply_target(track)
	return track


## Volumen de música 0..100 (persistido). 0 silencia sin detener el stream.
func set_volume_0_100(value: float) -> void:
	_volume_0_100 = clampf(value, 0.0, 100.0)
	_apply_volume()
	_save_settings()


func get_volume_0_100() -> float:
	return _volume_0_100


## Ganancia efectiva en dB (-80..6). Convierte a 0..100 con la misma fórmula
## (100 % = -5 dB, 70 % ≈ -8.1 dB).
func set_volume_db(db: float) -> void:
	var clamped: float = clampf(db, SILENCE_DB, 6.0)
	if clamped <= -60.0:
		_volume_0_100 = 0.0
	else:
		_volume_0_100 = clampf(db_to_linear(clamped - BASE_TRIM_DB) * 100.0, 0.0, 100.0)
	_apply_volume()
	_save_settings()


func get_volume_db() -> float:
	if _player != null and _fade_state == FadeState.IDLE and is_playing():
		return _player.volume_db
	return _gain_db()


## Pista seleccionada/activa. Durante la transición refleja la pista destino
## (vacío mientras se funde hacia silencio).
func get_current_track() -> String:
	return _target_track


## Pista cuyo stream está realmente cargado en el player (útil en QA durante
## el fundido de salida).
func get_audible_track() -> String:
	return _current_track


func is_playing() -> bool:
	return _player != null and _player.playing


func is_enabled() -> bool:
	return _enabled


## Detiene inmediatamente la música y bloquea el seguimiento automático hasta
## que se llame a play_for(), set_enabled(true) o se cambie de pantalla.
func stop() -> void:
	_manual_stop = true
	_manual_hold = false
	_target_track = ""
	if _player != null:
		_player.stop()
		_player.stream = null
		_player.volume_db = SILENCE_DB
	_current_track = ""
	_fade_state = FadeState.IDLE
	_fade_elapsed = 0.0


## Activa/desactiva la música (persistido en user://settings.cfg).
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		_manual_hold = false
		_apply_target("")
	else:
		_manual_stop = false
		_poll_context()
	_save_settings()


## Pista que corresponde a una pantalla. `battle` se resuelve con el tipo/estado
## de batalla: N3 (o batalla activa sin tipo) -> battle_n3_combat; N2/N1 o
## informe sin batalla activa -> battle_n2_march.
func resolve_track(screen_id: String, battle_type: String = "", battle_active: bool = false) -> String:
	var sid: String = str(screen_id)
	if sid == "battle" or battle_active:
		var btype: String = str(battle_type).to_upper()
		if battle_active and btype == "":
			btype = "N3"
		if btype == "N3" or (battle_active and btype == "N3"):
			return "battle_n3_combat"
		return "battle_n2_march"
	return str(TRACK_FOR_SCREEN.get(sid, ""))


func get_track_for(screen_id: String) -> String:
	return str(TRACK_FOR_SCREEN.get(str(screen_id), ""))


func get_mapping() -> Dictionary:
	return TRACK_FOR_SCREEN.duplicate(true)


func get_track_ids() -> Array:
	return TRACKS.keys()


func get_track_info(track_id: String) -> Dictionary:
	if not TRACKS.has(track_id):
		return {}
	return (TRACKS[track_id] as Dictionary).duplicate(true)


func get_player() -> AudioStreamPlayer:
	return _player


## Número de reproductores AudioStreamPlayer bajo el autoload (siempre 1).
func get_player_count() -> int:
	var n: int = 0
	for child in get_children():
		if child is AudioStreamPlayer:
			n += 1
	return n


func get_status() -> Dictionary:
	return {
		"enabled": _enabled,
		"current_track": get_current_track(),
		"audible_track": _current_track,
		"is_playing": is_playing(),
		"volume_0_100": _volume_0_100,
		"volume_db": get_volume_db(),
		"target_db": _gain_db(),
		"fade_state": _fade_state,
		"fade_out_s": FADE_OUT_S,
		"fade_in_s": FADE_IN_S,
		"players": get_player_count(),
		"driver": AudioServer.get_driver_name(),
	}


# ---------------------------------------------------------------------------
# Seguimiento de pantalla / batalla
# ---------------------------------------------------------------------------

func _poll_context() -> void:
	if not _enabled or _manual_stop:
		return
	var sid: String = _current_ui_screen()
	if sid == "":
		return
	if _manual_hold:
		if sid == _hold_ui_screen:
			return
		_manual_hold = false
	if sid != _last_ui_screen:
		_last_ui_screen = sid
	# save_load es una superposición: desde el menú suena menu_consort; desde
	# el HUD (en partida) conserva la pista actual sin reiniciar el fundido.
	if sid == "save_load":
		var ui_node: Node = get_node_or_null("/root/UI")
		if ui_node != null and bool(ui_node.get("in_game")):
			return
	var target: String = ""
	if sid == "battle":
		var info: Dictionary = _battle_info(true)
		target = resolve_track(sid, str(info.get("type", "")), bool(info.get("active", false)))
	else:
		var info2: Dictionary = _battle_info(false)
		if bool(info2.get("active", false)):
			target = resolve_track(sid, str(info2.get("type", "")), true)
		else:
			target = resolve_track(sid, "", false)
	if target != _target_track:
		_apply_target(target)
	elif target != "" and not is_playing() and _fade_state == FadeState.IDLE:
		_start_track(target)


func _battle_info(for_battle_screen: bool) -> Dictionary:
	var out: Dictionary = {"type": "", "active": false}
	var mil: Node = get_node_or_null("/root/Military")
	if mil == null:
		return out
	if mil.has_method("has_active_battle"):
		out["active"] = bool(mil.call("has_active_battle"))
	if bool(out["active"]) and mil.has_method("get_battle"):
		var battle: Variant = mil.call("get_battle")
		if typeof(battle) == TYPE_DICTIONARY:
			var b: Dictionary = battle
			out["type"] = str(b.get("type", b.get("battle_type", "")))
	elif for_battle_screen and mil.has_method("get_last_battle"):
		var last: Variant = mil.call("get_last_battle")
		if typeof(last) == TYPE_DICTIONARY:
			var lb: Dictionary = last
			out["type"] = str(lb.get("battle_type", lb.get("type", "")))
	return out


func _current_ui_screen() -> String:
	var ui_node: Node = get_node_or_null("/root/UI")
	if ui_node == null or not ui_node.has_method("get_current_screen_id"):
		return ""
	return str(ui_node.call("get_current_screen_id"))


# ---------------------------------------------------------------------------
# Reproducción y fundidos (un solo player, sin solapamiento)
# ---------------------------------------------------------------------------

func _ensure_player() -> void:
	if is_instance_valid(_player):
		return
	_player = get_node_or_null(PLAYER_NAME) as AudioStreamPlayer
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.name = PLAYER_NAME
		add_child(_player)
	_player.bus = "Master"
	_player.volume_db = SILENCE_DB


func _apply_target(track_id: String) -> void:
	if track_id == "":
		_fade_out_and_stop()
		return
	if not TRACKS.has(track_id):
		push_warning("Music: pista desconocida '%s'" % track_id)
		_fade_out_and_stop()
		return
	if track_id == _target_track and _fade_state != FadeState.OUT:
		if not is_playing():
			_start_track(track_id)
		return
	_target_track = track_id
	if is_playing() and _current_track != "":
		_fade_state = FadeState.OUT
		_fade_elapsed = 0.0
		_fade_from_db = _player.volume_db
		_fade_to_db = SILENCE_DB
	else:
		_start_track(track_id)


func _start_track(track_id: String) -> void:
	if _player == null or not TRACKS.has(track_id):
		return
	var info: Dictionary = TRACKS[track_id]
	var path: String = str(info.get("path", ""))
	var stream: AudioStream = load(path) as AudioStream
	if stream == null:
		push_error("Music: no se pudo cargar '%s'" % path)
		_player.stop()
		_player.stream = null
		_current_track = ""
		_target_track = ""
		_fade_state = FadeState.IDLE
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = bool(info.get("loop", true))
	_player.stream = stream
	_player.volume_db = SILENCE_DB
	_player.play()
	_current_track = track_id
	_fade_state = FadeState.IN
	_fade_elapsed = 0.0
	_fade_from_db = SILENCE_DB
	_fade_to_db = _gain_db()


func _fade_out_and_stop() -> void:
	_target_track = ""
	if _player == null or not is_playing():
		_current_track = ""
		_fade_state = FadeState.IDLE
		return
	if _fade_state == FadeState.OUT:
		return
	_fade_state = FadeState.OUT
	_fade_elapsed = 0.0
	_fade_from_db = _player.volume_db
	_fade_to_db = SILENCE_DB


func _update_fade(delta: float) -> void:
	if _player == null or _fade_state == FadeState.IDLE:
		return
	_fade_elapsed += delta
	if _fade_state == FadeState.OUT:
		var t: float = clampf(_fade_elapsed / FADE_OUT_S, 0.0, 1.0)
		_player.volume_db = lerpf(_fade_from_db, SILENCE_DB, t)
		if t >= 1.0:
			if _target_track != "" and _enabled and not _manual_stop:
				_start_track(_target_track)
			else:
				_player.stop()
				_player.stream = null
				_player.volume_db = SILENCE_DB
				_current_track = ""
				_target_track = ""
				_fade_state = FadeState.IDLE
	else:
		var t2: float = clampf(_fade_elapsed / FADE_IN_S, 0.0, 1.0)
		_player.volume_db = lerpf(_fade_from_db, _gain_db(), t2)
		if t2 >= 1.0:
			_player.volume_db = _gain_db()
			_fade_state = FadeState.IDLE


# ---------------------------------------------------------------------------
# Volumen y persistencia
# ---------------------------------------------------------------------------

func _gain_db() -> float:
	if _volume_0_100 <= 0.0:
		return SILENCE_DB
	return linear_to_db(_volume_0_100 / 100.0) + BASE_TRIM_DB


func _apply_volume() -> void:
	if _player == null:
		return
	var gain: float = _gain_db()
	if _fade_state == FadeState.IN:
		_fade_to_db = gain
	elif _fade_state == FadeState.IDLE:
		_player.volume_db = gain
	# OUT: el fundido termina en silencio; la ganancia nueva se aplica al
	# arrancar la pista destino.


func _load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	_volume_0_100 = clampf(float(cfg.get_value(SETTINGS_SECTION, SETTINGS_VOLUME_KEY, DEFAULT_VOLUME_0_100)), 0.0, 100.0)
	_enabled = bool(cfg.get_value(SETTINGS_SECTION, SETTINGS_ENABLED_KEY, true))


func _save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SETTINGS_SECTION, SETTINGS_VOLUME_KEY, _volume_0_100)
	cfg.set_value(SETTINGS_SECTION, SETTINGS_ENABLED_KEY, _enabled)
	var err: int = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("Music: no se pudo guardar %s (error %d)" % [SETTINGS_PATH, err])
