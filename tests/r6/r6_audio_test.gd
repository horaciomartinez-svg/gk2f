extends SceneTree
## Harness R6 — audio de batalla (GDD R6 §8/§11/§12).
## Verifica: bloque manifest.battle_audio + schema; 8 SFX OGG Vorbis 44.1 kHz estéreo;
## existencia, bytes y SHA-256; duración (loops 4-8 s, one-shots 1-3 s); loudness
## -14 LUFS +/-1.5 medida con ffmpeg ebur128 sobre el OGG final; approved:false;
## carga real en Godot (ResourceLoader -> AudioStreamOggVorbis) y reproducción con
## AudioStreamPlayer en headless (driver Dummy).
## Uso: godot --headless --path . --script res://tests/r6/r6_audio_test.gd
## No modifica assets ni datos; solo lee y ejecuta ffprobe/ffmpeg.

const ART_DIR := "res://content/tsb/art/"
const MANIFEST_PATH := "res://content/tsb/art/manifest.json"
const SCHEMA_PATH := "res://content/tsb/schema/art_manifest.schema.json"
const AUDIO_DIR := "res://content/tsb/art/audio/sfx/"
const EVIDENCE_DIR := "res://docs/qa/evidence/r6/"
const TARGET_LUFS := -14.0
const LUFS_TOL := 1.5
const MANIFEST_LUFS_TOL := 0.35
const DURATION_TOL := 0.06
const LOOP_MIN := 4.0
const LOOP_MAX := 8.0
const SHOT_MIN := 1.0
const SHOT_MAX := 3.0
const BUDGET_USD := 1.0
const EXPECTED_SR := 44100
const EXPECTED_CH := 2
const AUDIO_IDS := [
	{"id": "cavalry_charge_loop", "loop": true, "crowd": true},
	{"id": "infantry_march_loop", "loop": true, "crowd": true},
	{"id": "arrow_volley", "loop": false, "crowd": true},
	{"id": "arrow_impact", "loop": false, "crowd": true},
	{"id": "melee", "loop": false, "crowd": true},
	{"id": "rout", "loop": false, "crowd": true},
	{"id": "victory_trumpet", "loop": false, "crowd": false},
	{"id": "retreat_horn", "loop": false, "crowd": false},
]

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _player: AudioStreamPlayer


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R6 AUDIO TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R6-AUD-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R6-AUD-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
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
	var raw: String = FileAccess.get_file_as_string(path)
	return JSON.parse_string(raw)


func _exec(cmd: String, args: Array) -> Dictionary:
	var out: Array = []
	var code: int = OS.execute(cmd, args, out, true)
	var parts: Array = []
	for o in out:
		parts.append(str(o))
	return {"code": code, "text": "\n".join(parts)}


func _probe_audio(res_path: String) -> Dictionary:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var r: Dictionary = _exec("ffprobe", ["-v", "error", "-select_streams", "a:0", "-show_entries",
		"stream=codec_name,sample_rate,channels:format=duration,format_name", "-of", "json", abs_path])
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


func _measure_loudness(res_path: String) -> Dictionary:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var r: Dictionary = _exec("ffmpeg", ["-hide_banner", "-nostats", "-i", abs_path,
		"-af", "ebur128=peak=true", "-f", "null", "-"])
	var txt: String = str(r["text"])
	var res: Dictionary = {"code": r["code"], "ok": false}
	var summary_at: int = txt.rfind("Summary:")
	if summary_at < 0:
		res["error"] = "ebur128 sin Summary"
		res["tail"] = txt.substr(max(0, txt.length() - 300))
		return res
	var tail: String = txt.substr(summary_at)
	var re_i: RegEx = RegEx.new()
	re_i.compile("I:\\s+(-?[0-9.]+)\\s+LUFS")
	var re_tp: RegEx = RegEx.new()
	re_tp.compile("Peak:\\s+(-?[0-9.]+)\\s+dBFS")
	var m_i: RegExMatch = re_i.search(tail)
	var m_tp: RegExMatch = re_tp.search(tail)
	if m_i == null or m_tp == null:
		res["error"] = "no se pudo parsear I/Peak"
		res["tail"] = tail.substr(0, 300)
		return res
	res["lufs"] = float(m_i.get_string(1))
	res["true_peak"] = float(m_tp.get_string(1))
	res["ok"] = true
	return res


func _find_asset(assets: Array, id: String) -> Dictionary:
	for av in assets:
		if typeof(av) == TYPE_DICTIONARY and str((av as Dictionary).get("id", "")) == id:
			return av
	return {}


func _run() -> void:
	_begin("A · manifiesto y schema (battle_audio)")
	var manifest_raw: Variant = _read_json(MANIFEST_PATH)
	var schema_raw: Variant = _read_json(SCHEMA_PATH)
	_check(typeof(manifest_raw) == TYPE_DICTIONARY and typeof(schema_raw) == TYPE_DICTIONARY, "manifest.json y art_manifest.schema.json existen y son JSON válidos")
	if typeof(manifest_raw) != TYPE_DICTIONARY or typeof(schema_raw) != TYPE_DICTIONARY:
		_finish()
		return
	var manifest: Dictionary = manifest_raw
	var schema: Dictionary = schema_raw
	var validator: RefCounted = preload("res://tests/r2/schema_validator.gd").new()
	var errors: Array = validator.validate(manifest, schema)
	_check(errors.is_empty(), "manifiesto válido contra art_manifest.schema.json (con battle_audio)%s" % ("" if errors.is_empty() else " — " + str(errors[0])))
	_check_eq((manifest.get("assets", []) as Array).size(), 154, "manifest.assets sigue en 154 (sin cambios)")
	_check_eq(((manifest.get("video_intro", {}) as Dictionary).get("assets", []) as Array).size(), 12, "manifest.video_intro sigue en 12 (sin cambios)")
	_check_eq((manifest.get("transferred", []) as Array).size(), 264, "manifest.transferred sigue en 264 (sin cambios)")
	var ba_raw: Variant = manifest.get("battle_audio", null)
	_check(typeof(ba_raw) == TYPE_DICTIONARY, "manifest.battle_audio existe")
	if typeof(ba_raw) != TYPE_DICTIONARY:
		_finish()
		return
	var battle: Dictionary = ba_raw
	var ba_assets: Array = battle.get("assets", [])
	_check_eq(ba_assets.size(), 8, "battle_audio.assets contiene 8 SFX")
	_check_eq(bool(battle.get("approved", true)), false, "battle_audio.approved=false (pendiente de preview del usuario)")
	_check(str(battle.get("approval_note", "")).find("Pendiente de preview") >= 0, "battle_audio.approval_note documenta 'Pendiente de preview del usuario'")
	_check_eq(str(battle.get("model", "")), "bytedance-seed/seed-audio-1-5", "battle_audio.model = bytedance-seed/seed-audio-1-5")
	_check_eq(str(battle.get("provider", "")), "openrouter", "battle_audio.provider = openrouter")
	_check(str(battle.get("via", "")).contains("/api/v1/audio/speech"), "battle_audio.via documenta POST /api/v1/audio/speech")
	# ids, tipo, lote, aprobación y rutas exactas que espera la UI
	var ids_ok: bool = true
	var kind_ok: bool = true
	var path_ok: bool = true
	var approved_ok: bool = true
	var prompts_ok: bool = true
	var ids_found: Array = []
	for spec in AUDIO_IDS:
		var sid: String = str(spec["id"])
		var a: Dictionary = _find_asset(ba_assets, sid)
		if a.is_empty():
			ids_ok = false
			continue
		ids_found.append(sid)
		if str(a.get("kind", "")) != "battle_sfx" or str(a.get("batch", "")) != "r6_audio":
			kind_ok = false
		if str(a.get("path", "")) != "audio/sfx/%s.ogg" % sid:
			path_ok = false
		if bool(a.get("approved", true)) != false:
			approved_ok = false
		var prompt: String = str(a.get("prompt", ""))
		if not prompt.to_lower().contains("no voices"):
			prompts_ok = false
		if bool(spec["crowd"]):
			if not prompt.to_lower().contains("no voices, no music"):
				prompts_ok = false
		else:
			if not prompt.to_lower().contains("no background music") or not str(a.get("prompt_note", "")).contains("no voices"):
				prompts_ok = false
	_check(ids_ok and ids_found.size() == 8, "battle_audio registra los 8 ids esperados (cavalry_charge_loop, infantry_march_loop, arrow_volley, arrow_impact, melee, rout, victory_trumpet, retreat_horn)")
	_check(kind_ok, "los 8 assets son kind=battle_sfx y batch=r6_audio")
	_check(path_ok, "rutas exactas audio/sfx/<id>.ogg para los 8 SFX que carga la UI")
	_check(approved_ok, "los 8 SFX tienen approved=false (pendiente de preview)")
	_check(prompts_ok, "prompts en inglés: 6 de multitud con 'no voices, no music' literal; trompeta/corneta con 'no voices'+'no background music' y prompt_note")
	# coste
	var cost_raw: Variant = battle.get("cost", {})
	var cost: Dictionary = cost_raw if typeof(cost_raw) == TYPE_DICTIONARY else {}
	var total_usd: float = float(cost.get("total_usd", 999.0))
	var usage_delta: float = float(cost.get("key_usage_after", 0.0)) - float(cost.get("key_usage_before", 0.0))
	_check(total_usd <= BUDGET_USD, "coste real de audio (%.4f USD) ≤ presupuesto %.2f USD" % [total_usd, BUDGET_USD])
	_check(absf(total_usd - usage_delta) <= 0.00001, "cost.total_usd coincide con el delta real de /api/v1/key (%.6f)" % usage_delta)
	# ficheros .ogg exactos en el directorio
	var da: DirAccess = DirAccess.open(AUDIO_DIR)
	var ogg_files: Array = []
	if da != null:
		for f in da.get_files():
			if f.to_lower().ends_with(".ogg"):
				ogg_files.append(f)
	_check_eq(ogg_files.size(), 8, "content/tsb/art/audio/sfx/ contiene exactamente 8 .ogg")
	# higiene: la clave nunca aparece en manifest/evidencias (formato real: prefijo + 20+ alfanuméricos)
	var leak_re: RegEx = RegEx.new()
	leak_re.compile("sk-or-v1-[0-9A-Za-z]{20,}")
	var leak_ok: bool = leak_re.search(FileAccess.get_file_as_string(MANIFEST_PATH)) == null
	for ev_name in ["audio_cost.json", "audio_prompts.json", "audio_generation_ledger.json", "audio_report.md", "audio_license.md"]:
		var ev_path: String = EVIDENCE_DIR + ev_name
		if FileAccess.file_exists(ev_path) and leak_re.search(FileAccess.get_file_as_string(ev_path)) != null:
			leak_ok = false
	_check(leak_ok, "sin clave OpenRouter con formato real en manifest ni en las evidencias audio_*")

	_begin("B · 8 SFX: disco, OGG 44.1 kHz, duración, -14 LUFS, carga y reproducción Godot")
	_player = AudioStreamPlayer.new()
	root.add_child(_player)
	var driver_name: String = AudioServer.get_driver_name()
	print("  INFO AudioServer driver=%s mix_rate=%.0f" % [driver_name, AudioServer.get_mix_rate()])
	var all_files_ok: bool = true
	for spec in AUDIO_IDS:
		var sid: String = str(spec["id"])
		var is_loop: bool = bool(spec["loop"])
		var res_path: String = AUDIO_DIR + sid + ".ogg"
		var a: Dictionary = _find_asset(ba_assets, sid)
		print("\n  -- %s (%s)" % [sid, "loop" if is_loop else "one-shot"])
		# 1) archivo + bytes + sha256
		var exists: bool = FileAccess.file_exists(res_path)
		_check(exists, "%s: el OGG existe en %s" % [sid, res_path])
		if not exists or a.is_empty():
			all_files_ok = false
			continue
		var disk_bytes: int = FileAccess.get_file_as_bytes(res_path).size()
		_check_eq(disk_bytes, int(a.get("bytes", -1)), "%s: bytes en disco coinciden con manifest (%d)" % [sid, disk_bytes])
		var disk_sha: String = FileAccess.get_sha256(res_path)
		_check(disk_sha == str(a.get("sha256", "")), "%s: SHA-256 coincide con manifest" % sid, "manifest=%s disco=%s" % [str(a.get("sha256", "")), disk_sha])
		# 2) ffprobe: OGG/Vorbis 44.1 kHz estéreo
		var pr: Dictionary = _probe_audio(res_path)
		_check(bool(pr.get("ok", false)), "%s: ffprobe responde JSON válido" % sid, str(pr.get("error", "")))
		if bool(pr.get("ok", false)):
			_check_eq(str(pr.get("codec", "")), "vorbis", "%s: codec Vorbis" % sid)
			_check_eq(int(pr.get("sample_rate", 0)), EXPECTED_SR, "%s: sample_rate 44100 Hz" % sid)
			_check_eq(int(pr.get("channels", 0)), EXPECTED_CH, "%s: estéreo (2 canales)" % sid)
			_check(str(pr.get("format", "")).contains("ogg"), "%s: contenedor OGG" % sid, "format=%s" % str(pr.get("format", "")))
			var dur: float = float(pr.get("duration", 0.0))
			var man_dur: float = float(a.get("duration_s", 0.0))
			if is_loop:
				_check_between(dur, LOOP_MIN, LOOP_MAX, "%s: duración de loop en 4-8 s (%.3f s)" % [sid, dur])
			else:
				_check_between(dur, SHOT_MIN, SHOT_MAX, "%s: duración de one-shot en 1-3 s (%.3f s)" % [sid, dur])
			_check(absf(dur - man_dur) <= DURATION_TOL, "%s: duration_s del manifest coincide con ffprobe (%.3f vs %.3f)" % [sid, man_dur, dur])
		# 3) loudness medida sobre el OGG final (-14 LUFS ±1.5)
		var lo: Dictionary = _measure_loudness(res_path)
		_check(bool(lo.get("ok", false)), "%s: ebur128 mide loudness/true peak" % sid, str(lo.get("error", "")))
		if bool(lo.get("ok", false)):
			var lufs: float = float(lo.get("lufs", 0.0))
			var tp: float = float(lo.get("true_peak", 0.0))
			_check(absf(lufs - TARGET_LUFS) <= LUFS_TOL, "%s: loudness %.2f LUFS dentro de -14 ±1.5 LU" % [sid, lufs])
			_check(absf(lufs - float(a.get("lufs", 99.0))) <= MANIFEST_LUFS_TOL, "%s: lufs del manifest (%.2f) coincide con la medición (%.2f)" % [sid, float(a.get("lufs", 99.0)), lufs])
			_check(tp <= -0.5, "%s: true peak %.2f dBFS ≤ -0.5 (sin clipping)" % [sid, tp])
		# 4) approved:false por asset
		_check_eq(bool(a.get("approved", true)), false, "%s: approved=false" % sid)
		# 5) carga Godot
		var res_exists: bool = ResourceLoader.exists(res_path)
		var stream: Variant = load(res_path) if res_exists else null
		var load_ok: bool = res_exists and stream != null and stream is AudioStreamOggVorbis
		_check(load_ok, "%s: Godot ResourceLoader.exists + load() -> AudioStreamOggVorbis no nulo" % sid, "exists=%s stream=%s" % [str(res_exists), str(stream)])
		if stream != null and stream is AudioStreamOggVorbis:
			var st_len: float = (stream as AudioStreamOggVorbis).get_length()
			_check(absf(st_len - float(a.get("duration_s", 0.0))) <= 0.1, "%s: get_length() de Godot (%.3f s) coincide con manifest" % [sid, st_len])
			_check_eq(bool((stream as AudioStreamOggVorbis).loop), is_loop, "%s: stream.loop=%s (coherente con manifest)" % [sid, str(is_loop)])
			# 6) AudioStreamPlayer: asignar + reproducir en headless (driver Dummy) sin error
			_player.stop()
			_player.stream = stream
			_player.play()
			await process_frame
			await process_frame
			await process_frame
			var playing: bool = _player.playing
			var pos: float = _player.get_playback_position()
			_check(playing and pos >= 0.0, "%s: AudioStreamPlayer asigna y reproduce en headless (playing=%s pos=%.4f driver=%s)" % [sid, str(playing), pos, driver_name], "stream=%s" % str(_player.stream))
			_player.stop()
			_player.stream = null
			stream = null
		else:
			all_files_ok = false
	_check(all_files_ok, "los 8 SFX existen, cargan y se reproducen")
	root.remove_child(_player)
	_player.free()
	_player = null

	_begin("C · evidencias y notas")
	for ev_name in ["audio_report.md", "audio_cost.json", "audio_license.md", "audio_prompts.json", "audio_generation_ledger.json"]:
		_check(FileAccess.file_exists(EVIDENCE_DIR + ev_name), "existe docs/qa/evidence/r6/%s" % ev_name)
	var report: String = FileAccess.get_file_as_string(EVIDENCE_DIR + "audio_report.md") if FileAccess.file_exists(EVIDENCE_DIR + "audio_report.md") else ""
	var report_ids_ok: bool = report.contains("-14") or report.contains("−14")
	for spec in AUDIO_IDS:
		if not report.contains(str(spec["id"])):
			report_ids_ok = false
	_check(report_ids_ok and report.contains("SHA-256"), "audio_report.md documenta los 8 SFX, -14 LUFS y SHA-256")
	var cost_json: Variant = _read_json(EVIDENCE_DIR + "audio_cost.json")
	var cost_ok: bool = typeof(cost_json) == TYPE_DICTIONARY and float((cost_json as Dictionary).get("total_usd", 999.0)) <= BUDGET_USD and absf(float((cost_json as Dictionary).get("total_usd", 0.0)) - total_usd) <= 0.00001
	_check(cost_ok, "audio_cost.json reporta el coste real (%.4f USD) y coincide con manifest" % total_usd)
	print("  INFO Vía real: OpenRouter POST /api/v1/audio/speech, modelo bytedance-seed/seed-audio-1-5; coste real %.4f USD (≤ %.2f)." % [total_usd, BUDGET_USD])
	print("  INFO Reproducción headless: AudioStreamPlayer.play() con driver '%s' -> playing=true (sin salida física de audio en headless)." % driver_name)
	await process_frame
	_finish()


func _finish() -> void:
	print("\n=== R6 AUDIO SUMMARY ===")
	print("PASS=%d FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			print("  - " + f)
		print("R6_AUDIO_HARNESS_FAILED")
		quit(1)
	else:
		print("R6_AUDIO_HARNESS_OK")
		quit(0)
