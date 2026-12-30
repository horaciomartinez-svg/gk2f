extends SceneTree
## Harness R7 §1 — música de fondo.
## Verifica: 6 OGG Vorbis 44.1 kHz mono copiados literalmente de TSB (SHA-256 y
## bytes idénticos), duración >= 20 s, bloque manifest.music + schema, autoload
## Music, mapeo pantalla→pista (las 6 pistas usadas), batalla N2/N3, play_for
## sin solapamiento (un solo AudioStreamPlayer), loop=true, volumen 0..100,
## silencio a 0, set_volume_db, stop, set_enabled y persistencia en
## user://settings.cfg. Reproduce en headless con driver Dummy.
## Uso: godot --headless --path . --script res://tests/r7/r7_music_test.gd
## Solo lee los OGG de TSB (no escribe en C:\Proyectos\TSB); restaura el
## volumen/estado previos de user://settings.cfg al terminar.

const MUSIC_DIR := "res://content/tsb/art/audio/music/"
const MANIFEST_PATH := "res://content/tsb/art/manifest.json"
const SCHEMA_PATH := "res://content/tsb/schema/art_manifest.schema.json"
const TSB_MUSIC_DIR := "C:/Proyectos/TSB/sovereigns-blood/assets/audio/music/"
const TSB_MANIFEST := "C:/Proyectos/TSB/sovereigns-blood/assets/audio/music/manifest.json"
const SETTINGS_PATH := "user://settings.cfg"
const MIN_DURATION := 20.0
const DURATION_TOL := 0.08
const EXPECTED_SR := 44100
const EXPECTED_CH := 1

const EXPECTED := [
	{"id": "menu_consort", "file": "menu_consort.ogg", "duration_s": 80.0, "bytes": 744564,
		"sha256": "d2e4870a4f922b5b440462bad0f51b10d1f96b39ea7c2c523ecde1bb82d8e493"},
	{"id": "map_estampie", "file": "map_estampie.ogg", "duration_s": 72.0, "bytes": 620796,
		"sha256": "1e34a2c4acc60295ae754e90ca716791c8261d0102e216169e40c40804777148"},
	{"id": "battle_n2_march", "file": "battle_n2_march.ogg", "duration_s": 64.286, "bytes": 715905,
		"sha256": "9fee71bb7e26151da20ac8fb910b62fdb74f344af838f89d759bd83044b9e7cb"},
	{"id": "battle_n3_combat", "file": "battle_n3_combat.ogg", "duration_s": 65.455, "bytes": 763060,
		"sha256": "f694b834590804c24c27acdeb1335547785dc4ab641a60a966557cc9abc32b42"},
	{"id": "year_end", "file": "year_end.ogg", "duration_s": 43.636, "bytes": 377047,
		"sha256": "6610faa53fe767009d89fe9a894d13ba15d27784fb6372cf383fc52b3a6e0945"},
	{"id": "end_fanfare", "file": "end_fanfare.ogg", "duration_s": 36.0, "bytes": 382227,
		"sha256": "f40d98d93e162ec1dd77be653485136d85f1a0264095fc6b23a782ea739e7986"},
]

const MANAGEMENT_SCREENS := [
	"council", "market", "crafts", "expedition", "build", "family", "diplomacy",
	"governors", "army", "armies", "recruit", "attack", "population", "army_move",
	"confirm",
]

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _music: Node = null


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R7 MUSIC TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R7-MUS-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R7-MUS-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String, detail: String = "") -> void:
	_emit(condition, name, detail)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(actual == expected, name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_between(actual: float, minimum: float, maximum: float, name: String) -> void:
	_emit(actual >= minimum and actual <= maximum, name, "banda=[%.3f, %.3f] actual=%.3f" % [minimum, maximum, actual])


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _exec(cmd: String, args: Array) -> Dictionary:
	var out: Array = []
	var code: int = OS.execute(cmd, args, out, true)
	var parts: Array = []
	for o in out:
		parts.append(str(o))
	return {"code": code, "text": "\n".join(parts)}


func _probe_audio(path: String) -> Dictionary:
	var r: Dictionary = _exec("ffprobe", ["-v", "error", "-select_streams", "a:0", "-show_entries",
		"stream=codec_name,sample_rate,channels:format=duration,format_name,size", "-of", "json", path])
	var res: Dictionary = {"code": r["code"], "ok": false}
	if int(r["code"]) != 0:
		res["error"] = str(r["text"]).substr(0, 300)
		return res
	var parsed: Variant = JSON.parse_string(str(r["text"]))
	if typeof(parsed) != TYPE_DICTIONARY:
		res["error"] = "ffprobe sin JSON"
		return res
	var d: Dictionary = parsed
	var streams: Array = d.get("streams", [])
	var fmt: Dictionary = d.get("format", {})
	if streams.is_empty():
		res["error"] = "sin stream de audio"
		return res
	var st: Dictionary = streams[0]
	res["codec"] = str(st.get("codec_name", ""))
	res["sample_rate"] = int(str(st.get("sample_rate", "0")))
	res["channels"] = int(st.get("channels", 0))
	res["duration"] = float(str(fmt.get("duration", "0")))
	res["format"] = str(fmt.get("format_name", ""))
	res["ok"] = true
	return res


func _file_bytes(path: String) -> int:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var n: int = f.get_length()
	f.close()
	return n


func _count_playing_players() -> int:
	var n: int = 0
	for child in _music.get_children():
		if child is AudioStreamPlayer and (child as AudioStreamPlayer).playing:
			n += 1
	return n


func _find_asset(assets: Array, id: String) -> Dictionary:
	for a in assets:
		if typeof(a) == TYPE_DICTIONARY and str((a as Dictionary).get("id", "")) == id:
			return a
	return {}


func _track_path_for(track_id: String) -> String:
	return MUSIC_DIR + track_id + ".ogg"


func _run() -> void:
	var old_volume: float = 70.0
	var old_enabled: bool = true
	_music = root.get_node_or_null("Music")
	if _music != null:
		old_volume = float(_music.call("get_volume_0_100"))
		old_enabled = bool(_music.call("is_enabled"))

	# =====================================================================
	# A · archivos, origen TSB, manifest, schema y ffprobe
	# =====================================================================
	_begin("A · archivos OGG, origen TSB, manifest y schema")
	_check(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(MUSIC_DIR)), "existe content/tsb/art/audio/music/")
	var files: Array = []
	var dir: DirAccess = DirAccess.open(MUSIC_DIR)
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".ogg"):
				files.append(f)
	files.sort()
	_check_eq(files.size(), 6, "hay exactamente 6 OGG en content/tsb/art/audio/music/")
	var manifest_raw: Variant = _read_json(MANIFEST_PATH)
	var schema_raw: Variant = _read_json(SCHEMA_PATH)
	var manifest: Dictionary = manifest_raw if typeof(manifest_raw) == TYPE_DICTIONARY else {}
	var schema: Dictionary = schema_raw if typeof(schema_raw) == TYPE_DICTIONARY else {}
	_check(not manifest.is_empty(), "manifest.json de arte carga como JSON")
	_check(not schema.is_empty(), "art_manifest.schema.json carga como JSON")
	var music_block: Dictionary = manifest.get("music", {}) if typeof(manifest.get("music", {})) == TYPE_DICTIONARY else {}
	_check(not music_block.is_empty(), "manifest.json tiene bloque nuevo music")
	_check_eq(str(music_block.get("campaign_id", "")), "dos_coronas_1337", "music.campaign_id = dos_coronas_1337")
	_check(typeof(music_block.get("approved", null)) == TYPE_BOOL, "music.approved es booleano")
	_check(str(music_block.get("approval_note", "")).length() >= 20, "music.approval_note documenta el estado de aprobación")
	_check(str(music_block.get("license", "")) == "CC0", "music.license = CC0")
	_check(str(music_block.get("source_manifest_path", "")).contains("assets/audio/music/manifest.json"), "music cita el manifest de TSB")
	var assets: Array = music_block.get("assets", []) if typeof(music_block.get("assets", [])) == TYPE_ARRAY else []
	_check_eq(assets.size(), 6, "music.assets tiene las 6 pistas")

	var schema_music: Dictionary = schema.get("properties", {}).get("music", {}) if typeof(schema.get("properties", {})) == TYPE_DICTIONARY else {}
	_check(not schema_music.is_empty(), "schema.properties.music existe")
	_check_eq(bool(schema_music.get("additionalProperties", true)), false, "schema music.additionalProperties = false")
	var schema_req: Array = schema_music.get("required", [])
	_check(schema_req.has("approved") and schema_req.has("approval_note") and schema_req.has("assets"), "schema music.required incluye approved/approval_note/assets")
	var item_schema: Dictionary = {}
	if typeof(schema_music.get("properties", {})) == TYPE_DICTIONARY:
		var assets_schema: Dictionary = (schema_music.get("properties", {}) as Dictionary).get("assets", {})
		if typeof(assets_schema.get("items", {})) == TYPE_DICTIONARY:
			item_schema = assets_schema.get("items", {})
	_check(not item_schema.is_empty(), "schema music.assets.items existe")
	if not item_schema.is_empty():
		var ip: Dictionary = item_schema.get("properties", {})
		_check_eq(str(ip.get("kind", {}).get("const", "")), "music_bgm", "schema: kind const = music_bgm")
		_check_eq(bool(ip.get("loop", {}).get("const", false)), true, "schema: loop const = true")
		_check_eq(int(ip.get("sample_rate", {}).get("const", 0)), EXPECTED_SR, "schema: sample_rate const = 44100")
		_check_eq(str(ip.get("license", {}).get("const", "")), "CC0", "schema: license const = CC0")
		_check_eq(str(ip.get("author", {}).get("const", "")), "TSB original (KIMI)", "schema: author const = TSB original (KIMI)")
		var ireq: Array = item_schema.get("required", [])
		var missing_keys: Array = []
		for k in ["id", "kind", "path", "sha256", "bytes", "duration_s", "sample_rate", "channels", "loop", "source_path", "source_sha256", "license", "author", "approved"]:
			if not ireq.has(k):
				missing_keys.append(k)
		_check(missing_keys.is_empty(), "schema: item.required incluye todos los campos del contrato", str(missing_keys))

	var tsb_available: bool = DirAccess.dir_exists_absolute(TSB_MUSIC_DIR)
	_check(tsb_available, "TSB (solo lectura) accesible en %s" % TSB_MUSIC_DIR)
	var tsb_manifest: Dictionary = {}
	var tsb_manifest_raw: Variant = _read_json(TSB_MANIFEST) if tsb_available else null
	if typeof(tsb_manifest_raw) == TYPE_DICTIONARY:
		tsb_manifest = tsb_manifest_raw
	var tsb_tracks: Array = tsb_manifest.get("tracks", []) if typeof(tsb_manifest.get("tracks", [])) == TYPE_ARRAY else []

	var all_ok: bool = true
	for exp in EXPECTED:
		var sid: String = str(exp["id"])
		var file_name: String = str(exp["file"])
		var res_path: String = MUSIC_DIR + file_name
		var abs_res: String = ProjectSettings.globalize_path(res_path)
		var exists: bool = FileAccess.file_exists(res_path)
		_check(exists, "%s: existe %s" % [sid, res_path])
		if not exists:
			all_ok = false
			continue
		var sha: String = FileAccess.get_sha256(abs_res)
		var nbytes: int = _file_bytes(abs_res)
		_check_eq(sha, str(exp["sha256"]), "%s: SHA-256 idéntico a TSB (%s…)" % [sid, str(exp["sha256"]).substr(0, 16)])
		_check_eq(nbytes, int(exp["bytes"]), "%s: bytes idénticos a TSB (%d)" % [sid, int(exp["bytes"])])
		# manifest gk2f
		var a: Dictionary = _find_asset(assets, sid)
		_check(not a.is_empty(), "%s: registrada en manifest.music.assets" % sid)
		if a.is_empty():
			all_ok = false
			continue
		_check_eq(str(a.get("kind", "")), "music_bgm", "%s: kind = music_bgm" % sid)
		_check_eq(str(a.get("path", "")), "audio/music/" + file_name, "%s: path = audio/music/%s" % [sid, file_name])
		_check_eq(str(a.get("sha256", "")), sha, "%s: manifest.sha256 = SHA-256 del archivo" % sid)
		_check_eq(int(a.get("bytes", -1)), nbytes, "%s: manifest.bytes = tamaño real" % sid)
		_check_eq(float(a.get("duration_s", -1.0)), float(exp["duration_s"]), "%s: duration_s de TSB (%.3f s)" % [sid, float(exp["duration_s"])])
		_check_eq(int(a.get("sample_rate", 0)), EXPECTED_SR, "%s: sample_rate = 44100" % sid)
		_check_eq(int(a.get("channels", 0)), EXPECTED_CH, "%s: channels = 1 (mono)" % sid)
		_check_eq(bool(a.get("loop", false)), true, "%s: loop = true (música de fondo continua)" % sid)
		_check_eq(str(a.get("license", "")), "CC0", "%s: license = CC0" % sid)
		_check_eq(str(a.get("author", "")), "TSB original (KIMI)", "%s: author = TSB original (KIMI)" % sid)
		_check(str(a.get("source_path", "")).ends_with(file_name), "%s: source_path cita el OGG de TSB" % sid)
		_check_eq(str(a.get("source_sha256", "")), sha, "%s: source_sha256 = sha256" % sid)
		_check(typeof(a.get("approved", null)) == TYPE_BOOL and typeof(a.get("approval_note", null)) == TYPE_STRING, "%s: approved booleano + approval_note" % sid)
		if not bool(music_block.get("approved", false)):
			_check_eq(bool(a.get("approved", true)), false, "%s: approved=false coherente con el bloque (pendiente de preview)" % sid)
		# TSB origen (solo lectura)
		if tsb_available:
			var tsb_path: String = TSB_MUSIC_DIR + file_name
			_check(FileAccess.file_exists(tsb_path), "%s: existe en TSB (solo lectura)" % sid)
			_check_eq(FileAccess.get_sha256(tsb_path), sha, "%s: hash del OGG de TSB = hash copiado" % sid)
			var tsrc: Dictionary = {}
			for t in tsb_tracks:
				if typeof(t) == TYPE_DICTIONARY and str((t as Dictionary).get("track", "")) == file_name:
					tsrc = t
			_check(not tsrc.is_empty(), "%s: figura en el manifest de TSB" % sid)
			if not tsrc.is_empty():
				_check_eq(str(tsrc.get("sha256", "")), sha, "%s: SHA-256 del manifest de TSB coincide" % sid)
				_check(str(tsrc.get("license", "")).contains("CC0"), "%s: licencia de TSB = Original TSB (CC0)" % sid)
				_check_eq(int(tsrc.get("sample_rate", 0)), EXPECTED_SR, "%s: TSB declara 44100 Hz" % sid)
		# ffprobe
		var probe: Dictionary = _probe_audio(abs_res)
		_check(bool(probe.get("ok", false)), "%s: ffprobe responde JSON válido" % sid, str(probe.get("error", "")))
		if bool(probe.get("ok", false)):
			_check_eq(str(probe.get("codec", "")), "vorbis", "%s: códec OGG Vorbis" % sid)
			_check_eq(int(probe.get("sample_rate", 0)), EXPECTED_SR, "%s: ffprobe sample_rate = 44100 Hz" % sid)
			_check_eq(int(probe.get("channels", 0)), EXPECTED_CH, "%s: ffprobe channels = 1" % sid)
			_check_between(float(probe.get("duration", 0.0)), float(exp["duration_s"]) - DURATION_TOL, float(exp["duration_s"]) + DURATION_TOL, "%s: duración ffprobe ≈ %.3f s" % [sid, float(exp["duration_s"])])
			_check(float(probe.get("duration", 0.0)) >= MIN_DURATION, "%s: duración ≥ %.0f s" % [sid, MIN_DURATION])
		# carga Godot
		var s: Variant = load(res_path) if ResourceLoader.exists(res_path) else null
		var is_ogg: bool = s != null and s is AudioStreamOggVorbis
		_check(is_ogg, "%s: Godot load() -> AudioStreamOggVorbis" % sid)
		if is_ogg:
			var stream: AudioStreamOggVorbis = s as AudioStreamOggVorbis
			_check_eq(bool(stream.loop), true, "%s: stream.loop = true" % sid)
			var glen: float = stream.get_length()
			_check_between(glen, float(exp["duration_s"]) - 0.15, float(exp["duration_s"]) + 0.15, "%s: get_length() de Godot ≈ %.3f s" % [sid, glen])
			_check(glen >= MIN_DURATION, "%s: get_length() ≥ %.0f s" % [sid, MIN_DURATION])
		else:
			all_ok = false
	_check(all_ok, "las 6 pistas existen, son copia literal válida de TSB y cargan en Godot")

	# =====================================================================
	# B · autoload Music y mapeo pantalla → pista
	# =====================================================================
	_begin("B · autoload Music, mapeo de pantallas y batalla N2/N3")
	_check(_music != null, "autoload Music presente en /root/Music")
	if _music == null:
		_finish()
		return
	for method in ["play_for", "set_volume_0_100", "set_volume_db", "get_current_track", "is_playing", "stop", "set_enabled", "resolve_track", "get_mapping"]:
		_check(_music.has_method(method), "Music.%s() expuesto" % method)
	_check_eq(int(_music.call("get_player_count")), 1, "Music tiene exactamente 1 AudioStreamPlayer (BgmPlayer)")
	var tplayer: AudioStreamPlayer = _music.call("get_player") as AudioStreamPlayer
	_check(tplayer != null and tplayer.name == "BgmPlayer", "el reproductor es BgmPlayer (AudioStreamPlayer)")
	var mapping: Dictionary = _music.call("get_mapping") if _music.has_method("get_mapping") else {}
	_check(not mapping.is_empty(), "Music.get_mapping() devuelve el mapeo")
	_check_eq(str(mapping.get("main_menu", "")), "menu_consort", "main_menu → menu_consort")
	_check_eq(str(mapping.get("new_game", "")), "menu_consort", "new_game → menu_consort")
	_check_eq(str(mapping.get("map", "")), "map_estampie", "map → map_estampie")
	for sid in MANAGEMENT_SCREENS:
		_check_eq(str(mapping.get(str(sid), "")), "map_estampie", "gestión: %s → map_estampie" % str(sid))
	for sid in ["bulletin", "chronicle", "year_end"]:
		_check_eq(str(mapping.get(str(sid), "")), "year_end", "%s → year_end" % str(sid))
	_check_eq(str(mapping.get("campaign_end", "")), "end_fanfare", "campaign_end → end_fanfare")
	_check_eq(str(mapping.get("intro", "x")), "", "intro → silencio (el video trae su propia pista)")
	_check_eq(str(mapping.get("battle", "")), "battle_n2_march", "battle (por defecto/N2) → battle_n2_march")
	_check_eq(str(_music.call("resolve_track", "battle", "N2", false)), "battle_n2_march", "resolve_track(battle,N2,false) = battle_n2_march")
	_check_eq(str(_music.call("resolve_track", "battle", "N1", false)), "battle_n2_march", "resolve_track(battle,N1,false) = battle_n2_march")
	_check_eq(str(_music.call("resolve_track", "battle", "N3", true)), "battle_n3_combat", "resolve_track(battle,N3,true) = battle_n3_combat")
	_check_eq(str(_music.call("resolve_track", "battle", "", true)), "battle_n3_combat", "resolve_track(battle,'',activa) = battle_n3_combat")
	_check_eq(str(_music.call("resolve_track", "map", "N3", true)), "battle_n3_combat", "batalla activa N3 manda aunque la pantalla sea map")
	_check_eq(str(_music.call("resolve_track", "map", "N2", true)), "battle_n2_march", "batalla activa N2 manda aunque la pantalla sea map")
	# cobertura: las 6 pistas aparecen en algún mapeo/resolución
	var used: Dictionary = {}
	for k in mapping.keys():
		var v: String = str(mapping[k])
		if v != "":
			used[v] = true
	used[str(_music.call("resolve_track", "battle", "N2", false))] = true
	used[str(_music.call("resolve_track", "battle", "N3", true))] = true
	var missing_tracks: Array = []
	for exp in EXPECTED:
		if not used.has(str(exp["id"])):
			missing_tracks.append(str(exp["id"]))
	_check(missing_tracks.is_empty(), "las 6 pistas están usadas en algún mapeo (pantalla o batalla)", str(missing_tracks))
	_check_eq((_music.call("get_track_ids") as Array).size(), 6, "Music.get_track_ids() = 6 pistas")

	# =====================================================================
	# C · reproducción headless (driver Dummy), transición y loop
	# =====================================================================
	_begin("C · reproducción headless, play_for, transición, loop y un solo player")
	var driver: String = AudioServer.get_driver_name()
	_check_eq(driver, "Dummy", "headless con driver de audio Dummy")
	_music.call("stop")
	_music.call("set_enabled", true)
	_music.call("set_volume_0_100", 70.0)
	var got: String = str(_music.call("play_for", "main_menu"))
	_check_eq(got, "menu_consort", "play_for(main_menu) devuelve menu_consort")
	_check_eq(str(_music.call("get_current_track")), "menu_consort", "get_current_track() = menu_consort tras play_for")
	await create_timer(0.65).timeout
	_check(bool(_music.call("is_playing")), "is_playing() = true tras el fundido de entrada (0.4 s)")
	_check_eq(str(_music.call("get_audible_track")), "menu_consort", "get_audible_track() = menu_consort reproducible")
	_check_eq(_count_playing_players(), 1, "exactamente 1 AudioStreamPlayer en playing (sin solapamiento)")
	_check(tplayer.stream != null and tplayer.stream is AudioStreamOggVorbis, "BgmPlayer.stream es AudioStreamOggVorbis")
	if tplayer.stream is AudioStreamOggVorbis:
		_check_eq(bool((tplayer.stream as AudioStreamOggVorbis).loop), true, "stream.loop = true en reproducción")
		_check_between((tplayer.stream as AudioStreamOggVorbis).get_length(), 79.85, 80.15, "longitud del stream en reproducción ≈ 80 s (menu_consort)")
	var pos0: float = tplayer.get_playback_position()
	_check(pos0 >= 0.0, "get_playback_position() válido en headless (%.4f)" % pos0)

	# cambio de pista: play_for(map) → map_estampie, sin solapamientos
	got = str(_music.call("play_for", "map"))
	_check_eq(got, "map_estampie", "play_for(map) devuelve map_estampie")
	_check_eq(str(_music.call("get_current_track")), "map_estampie", "get_current_track() refleja map_estampie al instante")
	var max_playing: int = 0
	for i in 12:
		await process_frame
		max_playing = maxi(max_playing, _count_playing_players())
	_check_eq(max_playing, 1, "durante la transición nunca hay más de 1 AudioStreamPlayer en playing")
	await create_timer(0.65).timeout
	_check(bool(_music.call("is_playing")), "is_playing() = true tras cambiar a map_estampie")
	_check_eq(str(_music.call("get_audible_track")), "map_estampie", "audible = map_estampie tras el fundido")
	_check_eq(_music.call("get_audible_track"), _music.call("get_current_track"), "audible y current coinciden una vez asentado")
	_check_eq(_music.call("get_player_count"), 1, "sigue existiendo un único BgmPlayer")
	if tplayer.stream is AudioStreamOggVorbis:
		_check_between((tplayer.stream as AudioStreamOggVorbis).get_length(), 71.85, 72.15, "longitud del stream ≈ 72 s (map_estampie)")
		_check_eq(bool((tplayer.stream as AudioStreamOggVorbis).loop), true, "map_estampie loop = true")

	# resto de pistas alcanzables por play_for
	var seq := [
		{"screen": "bulletin", "track": "year_end", "len": 43.636},
		{"screen": "chronicle", "track": "year_end", "len": 43.636},
		{"screen": "battle", "track": "battle_n2_march", "len": 64.286},
		{"screen": "campaign_end", "track": "end_fanfare", "len": 36.0},
		{"screen": "main_menu", "track": "menu_consort", "len": 80.0},
		{"screen": "map", "track": "map_estampie", "len": 72.0},
	]
	for step in seq:
		var ret: String = str(_music.call("play_for", str(step["screen"])))
		await create_timer(0.6).timeout
		var playing_now: bool = bool(_music.call("is_playing"))
		var audible_now: String = str(_music.call("get_audible_track"))
		var count_now: int = _count_playing_players()
		var len_ok: bool = tplayer.stream is AudioStreamOggVorbis and absf((tplayer.stream as AudioStreamOggVorbis).get_length() - float(step["len"])) <= 0.15
		_check(ret == str(step["track"]) and playing_now and audible_now == str(step["track"]) and count_now == 1 and len_ok,
			"play_for(%s) → %s suena, 1 player, loop y longitud ≈ %.1f s" % [str(step["screen"]), str(step["track"]), float(step["len"])],
			"ret=%s playing=%s audible=%s players=%d len=%s" % [ret, str(playing_now), audible_now, count_now, str(tplayer.stream.get_length() if tplayer.stream != null else -1.0)])

	# =====================================================================
	# D · volumen, silencio a 0, set_volume_db, persistencia
	# =====================================================================
	_begin("D · volumen 0..100, silencio, set_volume_db y settings.cfg")
	_music.call("set_volume_0_100", 100.0)
	await process_frame
	var db100: float = float(_music.call("get_volume_db"))
	_check_between(db100, -5.02, -4.98, "volumen 100 → -5.0 dB (trim base)")
	_check_between(tplayer.volume_db, -5.02, -4.98, "player.volume_db = -5.0 dB con volumen 100")
	_music.call("set_volume_0_100", 70.0)
	await process_frame
	var db70: float = float(_music.call("get_volume_db"))
	_check_between(db70, -8.15, -8.05, "volumen 70 (por defecto) → ≈ -8.1 dB")
	_check_between(tplayer.volume_db, -8.15, -8.05, "player.volume_db ≈ -8.1 dB con volumen 70")
	_music.call("set_volume_0_100", 50.0)
	await process_frame
	var db50: float = float(_music.call("get_volume_db"))
	_music.call("set_volume_0_100", 0.0)
	await process_frame
	var db0: float = float(_music.call("get_volume_db"))
	_check(db100 > db70 and db70 > db50 and db50 > db0, "el volumen dB es monótono decreciente 100 > 70 > 50 > 0 (%.2f > %.2f > %.2f > %.2f)" % [db100, db70, db50, db0])
	_check(db0 <= -60.0 and tplayer.volume_db <= -60.0, "volumen 0 silencia (player.volume_db=%.1f ≤ -60 dB)" % tplayer.volume_db)
	_check(db_to_linear(tplayer.volume_db) < 0.001, "ganancia lineal con volumen 0 ≈ 0 (silencio real)")
	_check(bool(_music.call("is_playing")), "con volumen 0 el stream sigue activo (silencio, no stop; el slider responde al instante)")
	_music.call("set_volume_db", -12.0)
	await process_frame
	_check_between(tplayer.volume_db, -12.02, -11.98, "set_volume_db(-12) aplica -12.0 dB al player")
	_check_between(float(_music.call("get_volume_db")), -12.02, -11.98, "get_volume_db() = -12.0 dB")
	_music.call("set_volume_0_100", 63.0)
	await process_frame
	var cfg: ConfigFile = ConfigFile.new()
	var cfg_err: int = cfg.load(SETTINGS_PATH)
	_check_eq(cfg_err, OK, "user://settings.cfg existe y carga")
	_check(cfg.has_section_key("audio", "music_volume"), "settings.cfg tiene [audio] music_volume")
	_check_between(float(cfg.get_value("audio", "music_volume", -1.0)), 62.99, 63.01, "settings.cfg persiste music_volume = 63")
	_check_between(float(_music.call("get_volume_0_100")), 62.99, 63.01, "get_volume_0_100() = 63 tras el slider")
	# recarga real: un ConfigFile nuevo lee el valor
	var cfg2: ConfigFile = ConfigFile.new()
	cfg2.load(SETTINGS_PATH)
	_check_between(float(cfg2.get_value("audio", "music_volume", -1.0)), 62.99, 63.01, "la persistencia es legible por un ConfigFile nuevo")
	_music.call("set_volume_0_100", 70.0)

	# =====================================================================
	# E · stop, set_enabled y restauración
	# =====================================================================
	_begin("E · stop, set_enabled y restauración de settings")
	_music.call("stop")
	_check(not bool(_music.call("is_playing")), "stop() → is_playing() = false inmediato")
	_check_eq(str(_music.call("get_current_track")), "", "stop() → get_current_track() = ''")
	_check_eq(str(_music.call("get_audible_track")), "", "stop() → get_audible_track() = ''")
	_check(tplayer.stream == null, "stop() libera el stream del player")
	await create_timer(0.5).timeout
	_check(not bool(_music.call("is_playing")), "stop() sigue detenido tras 0.5 s")
	_music.call("play_for", "map")
	await create_timer(0.6).timeout
	_check(bool(_music.call("is_playing")), "play_for(map) reanuda tras stop()")
	_music.call("set_enabled", false)
	await create_timer(0.55).timeout
	_check(not bool(_music.call("is_playing")), "set_enabled(false) detiene la música tras el fundido")
	_check_eq(str(_music.call("get_current_track")), "", "set_enabled(false) → current = ''")
	_check_eq(str(_music.call("play_for", "map")), "", "con música desactivada play_for() no arranca y devuelve ''")
	await create_timer(0.30).timeout
	_check(not bool(_music.call("is_playing")), "con música desactivada no hay reproducción")
	_check(not bool(_music.call("is_enabled")), "is_enabled() = false")
	var cfg3: ConfigFile = ConfigFile.new()
	cfg3.load(SETTINGS_PATH)
	_check_eq(bool(cfg3.get_value("audio", "music_enabled", true)), false, "settings.cfg persiste music_enabled = false")
	_music.call("set_enabled", true)
	_music.call("play_for", "map")
	await create_timer(0.6).timeout
	_check(bool(_music.call("is_playing")) and str(_music.call("get_current_track")) == "map_estampie", "set_enabled(true) + play_for(map) vuelve a reproducir map_estampie")

	# restaurar estado previo del usuario
	_music.call("stop")
	_music.call("set_volume_0_100", clampf(old_volume, 0.0, 100.0))
	_music.call("set_enabled", old_enabled)
	await process_frame

	_finish()


func _finish() -> void:
	print("\n=== R7 MUSIC SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			print("  - " + f)
		print("R7_MUSIC_HARNESS_FAILED")
		quit(1)
	else:
		print("R7_MUSIC_HARNESS_OK")
		quit(0)
