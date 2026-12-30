extends Node
## R6 — Audio de batalla (paridad GK2, §8).
##
## - Un `AudioStreamPlayer2D` posicional por batallón para los loops atados al
##   movimiento (galope de caballería / marcha de infantería) con fade de 0.2 s.
## - One-shots sincronizados con las acciones: volea, impacto, melee, retirada
##   (rout) y corneta de retirada; trompeta de victoria como SFX global de UI
##   (N1, victoria del jugador).
## - Polifonía máxima 8 voces (loops + one-shots + global); si se llena, se roba
##   la voz más antigua. Pitch aleatorio 0.92–1.08 en cada disparo.
## - Carga condicional: si un OGG aún no existe, se marca como ausente y no se
##   produce ningún error (se reintenta con `reload_streams()`).
##
## Uso: `var audio = R6BattleAudio.new(); add_child(audio)`; la pantalla llama a
## `ensure_listener`, `update_loop`, `play_one_shot`, `play_ui_sound`.

const SFX_DIR := "res://content/tsb/art/audio/sfx/"
const FILES: Dictionary = {
	"cavalry_charge_loop": "cavalry_charge_loop.ogg",
	"infantry_march_loop": "infantry_march_loop.ogg",
	"arrow_volley": "arrow_volley.ogg",
	"arrow_impact": "arrow_impact.ogg",
	"melee": "melee.ogg",
	"rout": "rout.ogg",
	"victory_trumpet": "victory_trumpet.ogg",
	"retreat_horn": "retreat_horn.ogg",
}
const LOOP_NAMES: Array = ["cavalry_charge_loop", "infantry_march_loop"]
const MAX_VOICES: int = 8
const LOOP_FADE: float = 0.2
const PITCH_MIN: float = 0.92
const PITCH_MAX: float = 1.08
const LOOP_TARGET_DB: float = -8.0
const ONESHOT_DB: float = -3.0
const GLOBAL_DB: float = -2.0

var enabled: bool = true

var _streams: Dictionary = {}        # nombre -> AudioStream
var _missing: Array = []
var _oneshots: Array = []            # AudioStreamPlayer (pool de 8)
var _loops: Dictionary = {}          # idx -> {player, kind, active, stopping, tween}
var _global: AudioStreamPlayer = null
var _listener: AudioListener2D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _serial: Dictionary = {}         # instance_id -> serial
var _serial_counter: int = 0
var _started_counts: Dictionary = {}
var _skipped_counts: Dictionary = {}
var _loop_started: int = 0
var _pitch_min: float = 99.0
var _pitch_max: float = 0.0
var _steals: int = 0
var _reload_count: int = 0


func _ready() -> void:
	_rng.randomize()
	_build_pool()
	reload_streams()


func _build_pool() -> void:
	for i in range(MAX_VOICES):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "R6OneShot_%d" % i
		p.volume_db = ONESHOT_DB
		add_child(p)
		_oneshots.append(p)
	_global = AudioStreamPlayer.new()
	_global.name = "R6GlobalSfx"
	_global.volume_db = GLOBAL_DB
	add_child(_global)


## (Re)carga los OGG. Devuelve cuántos hay disponibles de los 8 esperados.
func reload_streams() -> int:
	_reload_count += 1
	_streams.clear()
	_missing.clear()
	for key in FILES.keys():
		var path: String = SFX_DIR + str(FILES[key])
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
		if stream == null and FileAccess.file_exists(path):
			# Fallback sin importación previa del editor.
			var abs_path: String = ProjectSettings.globalize_path(path)
			var ogg: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_file(abs_path)
			if ogg != null:
				stream = ogg
		if stream == null:
			_missing.append(str(key))
			continue
		if key in LOOP_NAMES and stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_streams[key] = stream
	return _streams.size()


func all_loaded() -> bool:
	return _missing.is_empty() and _streams.size() == FILES.size()


func get_loaded_names() -> Array:
	var names: Array = _streams.keys()
	names.sort()
	return names


func get_missing_names() -> Array:
	return _missing.duplicate()


func is_stream_loaded(key: String) -> bool:
	return _streams.has(key)


func get_stream(key: String) -> AudioStream:
	return _streams.get(key, null) as AudioStream


## Crea el oyente 2D (para que los players posicionales atenúen por distancia).
func ensure_listener(viewport: Viewport = null) -> void:
	if _listener != null and is_instance_valid(_listener) and _listener.is_inside_tree():
		return
	var parent: Node = viewport if viewport != null else get_parent()
	if parent == null:
		return
	_listener = AudioListener2D.new()
	_listener.name = "R6AudioListener"
	parent.add_child(_listener)
	_listener.make_current()


func set_listener(pos: Vector2) -> void:
	if _listener != null and is_instance_valid(_listener):
		_listener.position = pos


func is_listener_ready() -> bool:
	return _listener != null and is_instance_valid(_listener) and _listener.is_inside_tree()


## Loop posicional de un batallón: arranca/actualiza si se mueve, se desvanece
## (0.2 s) si se detiene. `kind` es "cavalry" o "infantry" (arqueros incluidos).
func update_loop(idx: int, kind: String, pos: Vector2, moving: bool) -> bool:
	if not enabled:
		if _loops.has(idx):
			_stop_loop(idx)
		return false
	if not moving:
		if _loops.has(idx):
			_stop_loop(idx)
		return false
	var loop_name: String = "cavalry_charge_loop" if kind == "cavalry" else "infantry_march_loop"
	var stream: AudioStream = _streams.get(loop_name, null) as AudioStream
	if stream == null:
		_skipped_counts[loop_name] = int(_skipped_counts.get(loop_name, 0)) + 1
		return false
	var st: Dictionary = _loops.get(idx, {})
	if st.is_empty():
		var pl: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
		pl.name = "R6Loop_%d" % idx
		pl.max_distance = 1000.0
		pl.attenuation = 0.7
		pl.panning_strength = 0.55
		pl.volume_db = -50.0
		add_child(pl)
		st = {"player": pl, "kind": "", "active": false, "stopping": false, "tween": null}
		_loops[idx] = st
	var player: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
	if player == null or not is_instance_valid(player):
		_loops.erase(idx)
		return false
	player.position = pos
	if bool(st.get("active", false)) and str(st.get("kind", "")) == loop_name and player.playing:
		return true
	# Hay que arrancar (primera vez, cambio de loop o robo de voz).
	if not player.playing:
		if _count_active() >= MAX_VOICES:
			if not _free_one_voice(player):
				_skipped_counts[loop_name] = int(_skipped_counts.get(loop_name, 0)) + 1
				return false
	elif _count_active() >= MAX_VOICES and str(st.get("kind", "")) != loop_name:
		if not _free_one_voice(player):
			return false
	if st.get("tween", null) != null and (st["tween"] as Tween).is_valid():
		(st["tween"] as Tween).kill()
	player.stream = stream
	player.pitch_scale = _rand_pitch()
	player.volume_db = -46.0
	if not player.playing:
		player.play()
	st["active"] = true
	st["stopping"] = false
	st["kind"] = loop_name
	_serial[player.get_instance_id()] = _next_serial()
	var tw: Tween = create_tween()
	tw.tween_property(player, "volume_db", LOOP_TARGET_DB, LOOP_FADE)
	st["tween"] = tw
	_started_counts[loop_name] = int(_started_counts.get(loop_name, 0)) + 1
	_loop_started += 1
	return true


func _stop_loop(idx: int) -> void:
	var st: Dictionary = _loops.get(idx, {})
	if st.is_empty():
		return
	var player: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
	if player == null or not is_instance_valid(player):
		_loops.erase(idx)
		return
	if bool(st.get("stopping", false)) or (not bool(st.get("active", false)) and not player.playing):
		st["active"] = false
		return
	st["active"] = false
	st["stopping"] = true
	if st.get("tween", null) != null and (st["tween"] as Tween).is_valid():
		(st["tween"] as Tween).kill()
	var tw: Tween = create_tween()
	tw.tween_property(player, "volume_db", -46.0, LOOP_FADE)
	tw.tween_callback(_finish_stop_loop.bind(idx, player))
	st["tween"] = tw


func _finish_stop_loop(idx: int, player: AudioStreamPlayer2D) -> void:
	if not is_instance_valid(player):
		return
	var st: Dictionary = _loops.get(idx, {})
	if st.is_empty() or st.get("player", null) != player:
		return
	if bool(st.get("stopping", false)):
		player.stop()
		st["stopping"] = false
		st["active"] = false
		st["kind"] = ""


func stop_all_loops() -> void:
	for idx in _loops.keys():
		_stop_loop(int(idx))


## One-shot posicional/global (no espacial, misma ganancia). Respeta polifonía.
## opts: {"pitch_random": bool, "gain_db": float, "pitch": float}
func play_one_shot(name: String, opts: Dictionary = {}) -> bool:
	if not enabled:
		_skipped_counts[name] = int(_skipped_counts.get(name, 0)) + 1
		return false
	var stream: AudioStream = _streams.get(name, null) as AudioStream
	if stream == null:
		_skipped_counts[name] = int(_skipped_counts.get(name, 0)) + 1
		return false
	if _count_active() >= MAX_VOICES:
		if not _free_one_voice():
			_skipped_counts[name] = int(_skipped_counts.get(name, 0)) + 1
			return false
	var player: AudioStreamPlayer = null
	for pv in _oneshots:
		var p: AudioStreamPlayer = pv
		if is_instance_valid(p) and not p.playing:
			player = p
			break
	if player == null:
		_skipped_counts[name] = int(_skipped_counts.get(name, 0)) + 1
		return false
	player.stream = stream
	if opts.has("pitch"):
		player.pitch_scale = float(opts.get("pitch", 1.0))
	elif bool(opts.get("pitch_random", true)):
		player.pitch_scale = _rand_pitch()
	else:
		player.pitch_scale = 1.0
	player.volume_db = ONESHOT_DB + float(opts.get("gain_db", 0.0))
	player.play()
	_serial[player.get_instance_id()] = _next_serial()
	_started_counts[name] = int(_started_counts.get(name, 0)) + 1
	return true


## SFX global de UI (trompeta de victoria N1). No posicional.
func play_ui_sound(name: String, opts: Dictionary = {}) -> bool:
	if not enabled:
		_skipped_counts[name] = int(_skipped_counts.get(name, 0)) + 1
		return false
	var stream: AudioStream = _streams.get(name, null) as AudioStream
	if stream == null:
		_skipped_counts[name] = int(_skipped_counts.get(name, 0)) + 1
		return false
	if _global == null or not is_instance_valid(_global):
		return false
	if _global.playing:
		_global.stop()
	elif _count_active() >= MAX_VOICES:
		if not _free_one_voice(_global):
			_skipped_counts[name] = int(_skipped_counts.get(name, 0)) + 1
			return false
	_global.stream = stream
	if opts.has("pitch"):
		_global.pitch_scale = float(opts.get("pitch", 1.0))
	elif bool(opts.get("pitch_random", true)):
		_global.pitch_scale = _rand_pitch()
	else:
		_global.pitch_scale = 1.0
	_global.volume_db = GLOBAL_DB + float(opts.get("gain_db", 0.0))
	_global.play()
	_serial[_global.get_instance_id()] = _next_serial()
	_started_counts[name] = int(_started_counts.get(name, 0)) + 1
	return true


func set_enabled(value: bool) -> void:
	enabled = value
	if not value:
		for pv in _oneshots:
			var p: AudioStreamPlayer = pv
			if is_instance_valid(p):
				p.stop()
		for stv in _loops.values():
			var st: Dictionary = stv
			var pl: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
			if pl != null and is_instance_valid(pl):
				if st.get("tween", null) != null and (st["tween"] as Tween).is_valid():
					(st["tween"] as Tween).kill()
				pl.stop()
			st["active"] = false
			st["stopping"] = false
			st["kind"] = ""
		if _global != null and is_instance_valid(_global):
			_global.stop()
		_serial.clear()


func is_enabled() -> bool:
	return enabled


func _next_serial() -> int:
	_serial_counter += 1
	return _serial_counter


func _rand_pitch() -> float:
	var p: float = clampf(_rng.randf_range(PITCH_MIN, PITCH_MAX), PITCH_MIN, PITCH_MAX)
	_pitch_min = minf(_pitch_min, p)
	_pitch_max = maxf(_pitch_max, p)
	return p


func _count_active() -> int:
	var n: int = 0
	for pv in _oneshots:
		var p: AudioStreamPlayer = pv
		if is_instance_valid(p) and p.playing:
			n += 1
	for stv in _loops.values():
		var st: Dictionary = stv
		var pl: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
		if pl != null and is_instance_valid(pl) and pl.playing:
			n += 1
	if _global != null and is_instance_valid(_global) and _global.playing:
		n += 1
	return n


## Roba la voz más antigua (prefiere one-shots) para no superar MAX_VOICES.
func _free_one_voice(protect: Node = null) -> bool:
	var candidates: Array = []
	for pv in _oneshots:
		var p: AudioStreamPlayer = pv
		if is_instance_valid(p) and p.playing and p != protect:
			candidates.append(p)
	if candidates.is_empty():
		for stv in _loops.values():
			var st: Dictionary = stv
			var pl: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
			if pl != null and is_instance_valid(pl) and pl.playing and pl != protect:
				candidates.append(pl)
	if candidates.is_empty() and _global != null and is_instance_valid(_global) and _global.playing and _global != protect:
		candidates.append(_global)
	if candidates.is_empty():
		return false
	var oldest: Node = candidates[0]
	var oldest_serial: int = int(_serial.get(oldest.get_instance_id(), 0))
	for cv in candidates:
		var c: Node = cv
		var sid: int = int(_serial.get(c.get_instance_id(), 0))
		if sid < oldest_serial:
			oldest = c
			oldest_serial = sid
	oldest.stop()
	oldest_serial = -1
	for idx_v in _loops.keys():
		var st2: Dictionary = _loops[idx_v]
		if st2.get("player", null) == oldest:
			if st2.get("tween", null) != null and (st2["tween"] as Tween).is_valid():
				(st2["tween"] as Tween).kill()
			st2["active"] = false
			st2["stopping"] = false
			st2["kind"] = ""
	_steals += 1
	return true


# ---------------------------------------------------------------------------
# QA / métricas
# ---------------------------------------------------------------------------

func get_active_voice_count() -> int:
	return _count_active()


func get_active_oneshot_count() -> int:
	var n: int = 0
	for pv in _oneshots:
		var p: AudioStreamPlayer = pv
		if is_instance_valid(p) and p.playing:
			n += 1
	return n


func get_active_loop_count() -> int:
	var n: int = 0
	for stv in _loops.values():
		var st: Dictionary = stv
		var pl: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
		if pl != null and is_instance_valid(pl) and pl.playing:
			n += 1
	return n


func is_loop_playing(idx: int) -> bool:
	if not _loops.has(idx):
		return false
	var st: Dictionary = _loops[idx]
	var pl: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
	return pl != null and is_instance_valid(pl) and pl.playing and bool(st.get("active", false))


func get_loop_kind(idx: int) -> String:
	if _loops.has(idx):
		return str((_loops[idx] as Dictionary).get("kind", ""))
	return ""


func get_active_loops_report() -> Array:
	var out: Array = []
	for idx_v in _loops.keys():
		var st: Dictionary = _loops[idx_v]
		var pl: AudioStreamPlayer2D = st.get("player", null) as AudioStreamPlayer2D
		out.append({
			"idx": int(idx_v), "kind": str(st.get("kind", "")), "active": bool(st.get("active", false)),
			"stopping": bool(st.get("stopping", false)),
			"playing": pl != null and is_instance_valid(pl) and pl.playing,
			"volume_db": pl.volume_db if pl != null and is_instance_valid(pl) else -99.0,
			"pitch_scale": pl.pitch_scale if pl != null and is_instance_valid(pl) else 0.0,
			"position": [pl.position.x, pl.position.y] if pl != null and is_instance_valid(pl) else [0.0, 0.0],
			"stream_class": pl.stream.get_class() if pl != null and is_instance_valid(pl) and pl.stream != null else "",
		})
	out.sort_custom(func(a: Variant, b: Variant) -> bool: return int((a as Dictionary).get("idx", 0)) < int((b as Dictionary).get("idx", 0)))
	return out


func get_started_counts() -> Dictionary:
	return _started_counts.duplicate()


func get_skipped_counts() -> Dictionary:
	return _skipped_counts.duplicate()


func count_started(name: String) -> int:
	return int(_started_counts.get(name, 0))


func get_started(name: String) -> int:
	return count_started(name)


func get_pitch_range_seen() -> Array:
	return [_pitch_min, _pitch_max]


func get_audio_report() -> Dictionary:
	var classes: Dictionary = {}
	for k in _streams.keys():
		classes[str(k)] = (_streams[k] as AudioStream).get_class()
	var listener_ok: bool = is_listener_ready()
	var loop_report: Array = get_active_loops_report()
	return {
		"enabled": enabled,
		"expected": FILES.size(),
		"loaded_count": _streams.size(),
		"loaded": get_loaded_names(),
		"missing": get_missing_names(),
		"all_loaded": all_loaded(),
		"stream_classes": classes,
		"max_voices": MAX_VOICES,
		"active_voices": _count_active(),
		"active_loops": get_active_loop_count(),
		"active_oneshots": get_active_oneshot_count(),
		"loop_fade_seconds": LOOP_FADE,
		"pitch_min": PITCH_MIN,
		"pitch_max": PITCH_MAX,
		"pitch_range_seen": get_pitch_range_seen(),
		"started_counts": get_started_counts(),
		"skipped_counts": get_skipped_counts(),
		"loop_started": _loop_started,
		"voice_steals": _steals,
		"listener_ready": listener_ok,
		"loops": loop_report,
		"reload_count": _reload_count,
		"sfx_dir": SFX_DIR,
	}
