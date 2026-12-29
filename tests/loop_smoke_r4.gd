extends Node
## Smoke R4 — DOS AÑOS (8 trimestres) de la campaña «Dos Coronas» con economía,
## IA militar y R4 activos: Familia (matrimonio, educación, eventos anuales,
## herencia), Diplomacia (tributo, soborno, oferta de alianza de la IA, oferta
## de paz de la IA, paz forzosa, tratados con cuenta regresiva), gobernadores y
## comandantes, apoyo popular y autosave v4.
## Uso: godot --headless --path . res://tests/loop_smoke_r4.tscn
## o vía MCP godot_run {scene:"res://tests/loop_smoke_r4.tscn", frames:300}.
## Fixture QA documentado: antes de resolver el Q4 de 1338 se envejece al
## gobernante de HRE a 85 años para que la herencia IA sea determinista (como
## spawn_army en R3); el resto de la partida usa solo órdenes reales.

const EXPECTED_END_YEAR := 1339
const EXPECTED_END_QUARTER := 1

var _failed: bool = false


func _fail(msg: String) -> void:
	print("GK2F_R4_LOOP_SMOKE_FAIL: " + msg)
	_failed = true


func _wkey(w: Dictionary) -> String:
	var a: String = str(w.get("a", ""))
	var b: String = str(w.get("b", ""))
	return (a + "|" + b) if a < b else (b + "|" + a)


func _advisors_text(res: Dictionary, cat_id: String) -> String:
	var out: String = ""
	for cv in (res.get("categories", []) as Array):
		if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == cat_id:
			for line in ((cv as Dictionary).get("lines", []) as Array):
				out += str(line) + "\n"
	return out


func _ready() -> void:
	await get_tree().process_frame
	var engine: TurnEngine = get_node_or_null("/root/Engine") as TurnEngine
	var state: GameState = get_node_or_null("/root/State") as GameState
	var save: SaveManager = get_node_or_null("/root/Save") as SaveManager
	var eco: EconomySystem = get_node_or_null("/root/Economy") as EconomySystem
	var mil: MilitarySystem = get_node_or_null("/root/Military") as MilitarySystem
	var fam: FamilySystem = get_node_or_null("/root/Family") as FamilySystem
	var dip: DiplomacySystem = get_node_or_null("/root/Diplomacy") as DiplomacySystem
	if engine == null or state == null or save == null or eco == null or mil == null or fam == null or dip == null:
		print("GK2F_R4_LOOP_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	save.delete_save("autosave")
	engine.start_new_game("france", 1337, "principiante")
	print("LOOP_R4 initial_hud=%s regions=%d units=%d ruler=%s support=%d relation_fe=%d relation_fs=%d" % [
		engine.get_hud_text(), state.regions.size(), mil.get_unit_ids().size(),
		str(fam.get_ruler("france").get("name", "")), dip.get_support("france"),
		dip.get_relation("france", "england"), dip.get_relation("france", "scotland"),
	])
	if state.regions.size() != 47 or not state.is_campaign:
		_fail("campaña no cargada (regiones=%d)" % state.regions.size())
	if mil.get_unit_ids().size() != 17:
		_fail("unidades militares=%d (esperadas 17)" % mil.get_unit_ids().size())
	if state.dynasty.get("factions", {}).size() != 14:
		_fail("dinastía con %d facciones (esperadas 14)" % state.dynasty.get("factions", {}).size())
	if dip.get_support("france") != 50:
		_fail("apoyo inicial de Francia=%d (esperado 50)" % dip.get_support("france"))
	if dip.get_relation("france", "england") != -60 or dip.get_relation("france", "scotland") != 45:
		_fail("relaciones iniciales incorrectas")
	# Nombres iniciales de gobernantes (para medir herencias IA).
	var initial_rulers: Dictionary = {}
	for fid_v in state.factions.keys():
		initial_rulers[str(fid_v)] = str(fam.get_ruler(str(fid_v)).get("name", ""))

	# ------------------------------------------------------------------
	# Q1 1337: órdenes R4 del jugador + ataque N1 a Sur de Inglaterra
	# ------------------------------------------------------------------
	var marry: Dictionary = fam.marry("france", "scotland", "france_child_1")
	if not bool(marry.get("ok", false)):
		_fail("matrimonio Francia–Escocia rechazado (%s)" % str(marry.get("reason", "")))
	if dip.get_support("france") != 54:
		_fail("apoyo tras la boda=%d (esperado 54: 50+4)" % dip.get_support("france"))
	if dip.get_relation("france", "scotland") != 70:
		_fail("boda: relación Francia–Escocia=%d (esperada 70)" % dip.get_relation("france", "scotland"))
	var educate: Dictionary = fam.educate("france", "france_child_2", "marcial")
	var tribute: Dictionary = dip.propose_tribute("france", "papacy", 200, 3)
	var bribe: Dictionary = dip.bribe("france", "england")
	var rec: Dictionary = mil.recruit("france", "region_normandia", "militia_spearman", 2)
	var form: Dictionary = mil.form_army("france", "region_normandia")
	var governor: Dictionary = dip.assign_governor("france", "region_normandia", "france_courtier_1")
	var commander: Dictionary = dip.assign_commander("france", "army_1", "france_courtier_2")
	var atk: Dictionary = mil.attack_region("france", "region_inglaterra_sur", ["army_1"])
	print("LOOP_R4 player marry=%s(rel=%d) educate=%s tribute=%s bribe=%s(+%d) recruit=%s form=%s governor=%s commander=%s(power=%.2f) attack=%s type=%s war=%s support_now=%d" % [
		str(marry.get("ok", false)), dip.get_relation("france", "scotland"),
		str(educate.get("ok", false)), str(tribute.get("ok", false)),
		str(bribe.get("ok", false)), int(bribe.get("gain", 0)),
		str(rec.get("ok", false)), str(form.get("ok", false)), str(governor.get("ok", false)), str(commander.get("ok", false)),
		mil.get_army_power(mil.get_army("army_1"), "region_normandia", false, "N1"),
		str(atk.get("ok", false)), str(atk.get("battle_type", "")), str(atk.get("war_declared", false)), dip.get_support("france"),
	])
	for pair in [["educación", educate], ["tributo", tribute], ["soborno", bribe], ["reclutar", rec], ["formar", form], ["gobernador", governor], ["comandante", commander], ["ataque", atk]]:
		if not bool((pair[1] as Dictionary).get("ok", false)):
			_fail("orden del jugador falló: %s (%s)" % [str(pair[0]), str((pair[1] as Dictionary).get("reason", ""))])
	if dip.get_relation("france", "england") != -40:
		_fail("soborno: relación Francia–Inglaterra=%d (esperada −40)" % dip.get_relation("france", "england"))
	if mil.get_army_power(mil.get_army("army_1"), "region_normandia", false, "N1") != 7.78:
		_fail("comandante Mateo (60): poder esperado 7.78")
	var player_battle: Dictionary = atk.get("result", {})
	if str(player_battle.get("type", "")) != "N1" or not bool(player_battle.get("attacker_won", false)):
		_fail("ataque inicial N1 no ganado")
	if str(state.get_region("region_inglaterra_sur").get("faction", "")) != "france":
		_fail("Sur de Inglaterra no quedó ocupada por Francia")
	if not mil.are_at_war("france", "england"):
		_fail("la guerra con Inglaterra no se declaró")
	if str(dip.get_governor("region_normandia").get("character", "")) != "france_courtier_1":
		_fail("gobernador de Normandía no asignado")
	if str(dip.get_commander_assignment("army_1").get("character", "")) != "france_courtier_2":
		_fail("comandante de army_1 no asignado")

	# ------------------------------------------------------------------
	# 8 trimestres (2 años) con R4 activo
	# ------------------------------------------------------------------
	var known_wars: Dictionary = {}
	for wv in mil.get_wars(""):
		known_wars[_wkey(wv as Dictionary)] = true
	var accepted_offers: Array = []
	var new_wars: Array = []
	var aggressive_new_wars: int = 0
	var defensive_new_wars: int = 0
	var changed_ai: Array = []
	var edu_action_seen: bool = false
	var birth_seen: bool = false
	var majority_seen: bool = false
	var support_line_seen: bool = false
	var hre_fixture_done: bool = false
	var last_ai_peaces: int = 0
	var last_ai_offers: Dictionary = {}
	var support_history: Array = []
	# Snapshot del estado que queda en el autosave (justo tras end_turn, antes
	# de aceptar ofertas: el autosave se escribe dentro de end_turn).
	var post_hash: String = ""
	var post_armies: int = 0
	var post_wars: int = 0
	var post_occ: int = 0
	var post_ruler: String = ""
	var post_support: int = 0
	var post_treaties: int = 0
	var post_commander: String = ""
	for i in range(8):
		# Fixture QA: herencia IA determinista (HRE a 85 antes de resolver Q4 1338).
		if state.year == 1338 and state.quarter == 4 and not hre_fixture_done:
			state.dynasty["factions"]["hre"]["ruler"]["age"] = 85
			hre_fixture_done = true
			print("LOOP_R4 fixture_qa herencia HRE: gobernante envejecido a 85 antes de Q4 1338")
		var season_label: String = engine.get_season_label()
		var res: Dictionary = engine.end_turn()
		var econ: Dictionary = res.get("economy_result", {})
		# Snapshot (contenido del autosave)
		post_hash = state.canonical_hash()
		post_armies = mil.get_armies("").size()
		post_wars = mil.get_wars("").size()
		post_occ = mil.get_occupations().size()
		post_ruler = str(fam.get_ruler("france").get("name", ""))
		post_support = dip.get_support("france")
		post_treaties = dip.get_treaties("france").size()
		post_commander = mil.get_commander_name("france")
		var actions_text: String = _advisors_text(res, "actions")
		var events_text: String = _advisors_text(res, "events")
		var support_text: String = _advisors_text(res, "support")
		if actions_text.contains("Se elige la formación Marcial para Juan."):
			edu_action_seen = true
		if events_text.contains("Nace Carlos"):
			birth_seen = true
		if events_text.contains("Juana alcanza la mayoría de edad"):
			majority_seen = true
		if support_text.contains("Apoyo popular:"):
			support_line_seen = true
		# Guerras nuevas declaradas en este trimestre (comparando con las conocidas)
		for wv in mil.get_wars(""):
			var w: Dictionary = wv
			var key: String = _wkey(w)
			if not known_wars.has(key):
				known_wars[key] = true
				var a: String = str(w.get("a", ""))
				var b: String = str(w.get("b", ""))
				var posture_a: String = str(state.get_faction(a).get("military_posture", "equilibrada"))
				new_wars.append("%s(%s)>%s" % [a, posture_a, b])
				if posture_a == "agresiva":
					aggressive_new_wars += 1
				elif posture_a == "defensiva":
					defensive_new_wars += 1
				print("LOOP_R4 new_war %s(%s) -> %s(%s) year=%d quarter=%d" % [a, posture_a, b, str(state.get_faction(b).get("military_posture", "")), state.year, state.quarter])
		# Herencias IA producidas (comparar gobernante actual con el inicial)
		for fid_v in state.factions.keys():
			var fid: String = str(fid_v)
			if fid == "france":
				continue
			var cur_name: String = str(fam.get_ruler(fid).get("name", ""))
			if cur_name != str(initial_rulers.get(fid, "")) and not changed_ai.has(fid):
				changed_ai.append(fid)
				print("LOOP_R4 ai_inheritance faction=%s old=%s new=%s command=%d" % [fid, str(initial_rulers.get(fid, "")), cur_name, int(fam.get_ruler(fid).get("command", 0))])
		# Ofertas de la IA al jugador (alianza/tributo/paz): aceptar (0 PG)
		for ov in dip.get_offers_to("france"):
			var o: Dictionary = ov
			var kind: String = str(o.get("kind", ""))
			var from_fid: String = str(o.get("from", ""))
			var acc: Dictionary = dip.accept_offer(str(o.get("id", "")))
			if bool(acc.get("ok", false)):
				accepted_offers.append("%s:%s" % [kind, from_fid])
				print("LOOP_R4 accept_offer kind=%s from=%s year=%d quarter=%d" % [kind, from_fid, state.year, state.quarter])
			else:
				_fail("no se pudo aceptar la oferta %s de %s (%s)" % [kind, from_fid, str(acc.get("reason", ""))])
		var ai_armies: int = 0
		for av in mil.get_armies(""):
			if str((av as Dictionary).get("faction", "")) != "france":
				ai_armies += 1
		var ai_governors: int = 0
		for fid_v in state.factions.keys():
			var fid2: String = str(fid_v)
			if fid2 != "france":
				ai_governors += dip.get_governed_regions(fid2).size()
		var rep: Array = []
		var mil_res: Dictionary = econ.get("military", {})
		if typeof(mil_res.get("reports", [])) == TYPE_ARRAY:
			rep = mil_res.get("reports", [])
		var ai_last: Dictionary = state.diplomacy.get("ai_last", {}) if typeof(state.diplomacy.get("ai_last", {})) == TYPE_DICTIONARY else {}
		last_ai_peaces = int(ai_last.get("ai_peaces", 0))
		last_ai_offers = ai_last.duplicate(true)
		support_history.append(dip.get_support("france"))
		print("LOOP_R4 turn_%d %s resolved=%s next=%s year_ended=%s chronicle=%d autosaved=%s treasury=%d support=%d delta=%d wars=%d peaces=%d alliances=%d tributes=%d marriages=%d offers=%d ai_armies=%d ai_governors=%d ai_peaces=%d reports=%d" % [
			i + 1, season_label, str(res.get("season_label", "")), str(res.get("next_season_label", "")),
			str(res.get("year_ended", false)), state.chronicle.size(), str(res.get("autosaved", false)),
			state.treasury, dip.get_support("france"), dip.get_support_delta("france"),
			mil.get_wars("").size(), dip.get_peaces("france").size(), dip.get_alliances("france").size(),
			dip.get_tributes("france").size(), dip.get_marriages("france").size(),
			dip.get_offers_to("france").size(), ai_armies, ai_governors, last_ai_peaces, rep.size(),
		])
		if not bool(res.get("autosaved", false)):
			_fail("autosave ausente en el turno %d" % (i + 1))
		if mil.has_active_battle():
			_fail("batalla táctica sin resolver al cerrar el turno %d" % (i + 1))
		var occ: Dictionary = mil.get_occupations()
		for rid in occ.keys():
			var o2: Dictionary = occ[rid]
			if str(state.get_region(str(rid)).get("faction", "")) != str(o2.get("by", "")):
				_fail("ocupación inconsistente en %s" % str(rid))
		var sup_v: int = dip.get_support("france")
		if sup_v < 0 or sup_v > 100:
			_fail("apoyo fuera de rango en el turno %d (%d)" % [i + 1, sup_v])

	# ------------------------------------------------------------------
	# Comprobaciones finales
	# ------------------------------------------------------------------
	var final_hash: String = state.canonical_hash()
	if state.year != EXPECTED_END_YEAR or state.quarter != EXPECTED_END_QUARTER:
		_fail("estado final %d Q%d (esperado %d Q%d)" % [state.year, state.quarter, EXPECTED_END_YEAR, EXPECTED_END_QUARTER])
	if state.chronicle.size() != 2:
		_fail("crónica anual=%d (esperadas 2)" % state.chronicle.size())
	if not edu_action_seen:
		_fail("el boletín de Q1 no mostró la orden de educación de Juan")
	if not birth_seen:
		_fail("el boletín de Q4 1337 no mostró el nacimiento de Carlos")
	if not majority_seen:
		_fail("el boletín de Q4 1337 no mostró la mayoría de edad de Juana")
	if not support_line_seen:
		_fail("el boletín no mostró la línea propia de apoyo popular")
	if not accepted_offers.has("alliance:scotland"):
		_fail("la IA de Escocia no ofreció alianza (o no se aceptó)")
	if not accepted_offers.has("peace:england"):
		_fail("la IA de Inglaterra no ofreció la paz (o no se aceptó)")
	if dip.get_peaces("france").size() < 1:
		_fail("sin paz firmada con Inglaterra al final")
	if not dip.are_peace_forced("france", "england"):
		_fail("la paz forzosa con Inglaterra no está activa")
	if dip.get_marriages("france").size() != 1:
		_fail("matrimonio de Francia no activo al final (%d)" % dip.get_marriages("france").size())
	if dip.get_tributes("france").size() < 1:
		_fail("tributo de Francia no activo al final")
	if dip.get_alliances("france").size() < 1 or not dip.are_allied("france", "scotland"):
		_fail("alianza con Escocia no activa al final")
	if changed_ai.is_empty():
		_fail("no hubo herencias IA en 2 años")
	if not changed_ai.has("hre"):
		_fail("la herencia IA de HRE (fixture) no se produjo")
	if aggressive_new_wars < 1:
		_fail("ninguna IA agresiva declaró guerra en 2 años")
	if defensive_new_wars != 0:
		_fail("una IA defensiva declaró guerra (%d)" % defensive_new_wars)
	# crónica: contenido R4
	var ch_text: String = ""
	if state.chronicle.size() >= 1:
		ch_text = "\n".join((state.chronicle[0] as Dictionary).get("lines", []))
	if not ch_text.contains("Nace Carlos en Reino de Francia"):
		_fail("la crónica de 1337 no incluye el nacimiento de Carlos")
	if not ch_text.contains("Apoyo popular:"):
		_fail("la crónica de 1337 no incluye el apoyo popular")
	if not ch_text.contains("Enlace dinástico con Reino de Escocia"):
		_fail("la crónica de 1337 no incluye el enlace dinástico")
	# gobernadores IA y del jugador
	var ai_gov_total: int = 0
	for fid_v in state.factions.keys():
		var fid3: String = str(fid_v)
		if fid3 != "france":
			ai_gov_total += dip.get_governed_regions(fid3).size()
	if ai_gov_total < 20:
		_fail("gobernadores IA insuficientes al final (%d; se esperaban ~26)" % ai_gov_total)
	if str(dip.get_governor("region_normandia").get("character", "")) != "france_courtier_1":
		_fail("el gobernador del jugador en Normandía no se conserva")
	# --- autosave v4: carga y restauración ---
	if not FileAccess.file_exists(save.get_save_path("autosave")):
		_fail("no existe autosave")
	else:
		var info: Dictionary = save._read_header("autosave")
		if int(info.get("version", -1)) != SaveManager.SAVE_VERSION or int(info.get("version", -1)) != 4:
			_fail("autosave con versión %s (esperada 4)" % str(info.get("version", -1)))
	if not save.load_game("autosave"):
		_fail("el autosave v4 no carga")
	else:
		# El autosave se escribió al final del end_turn (antes de aceptar la oferta
		# de paz de Inglaterra): debe reproducir exactamente el snapshot post_*.
		if state.canonical_hash() != post_hash:
			_fail("el autosave no restaura el estado exacto (hash)")
		if mil.get_armies("").size() != post_armies or mil.get_wars("").size() != post_wars or mil.get_occupations().size() != post_occ:
			_fail("el autosave no restaura el estado militar")
		if str(fam.get_ruler("france").get("name", "")) != post_ruler or mil.get_commander_name("france") != post_commander:
			_fail("el autosave no restaura la dinastía/gobernante")
		if dip.get_support("france") != post_support or dip.get_treaties("france").size() != post_treaties:
			_fail("el autosave no restaura la diplomacia (apoyo/tratados)")
		# La oferta de paz pendiente sobrevive al autosave; aceptarla tras cargar
		# reproduce el estado final (hash final idéntico al de la partida en vivo).
		var pending_peace: String = ""
		for ov2 in dip.get_offers_to("france"):
			if str((ov2 as Dictionary).get("kind", "")) == "peace":
				pending_peace = str((ov2 as Dictionary).get("id", ""))
		if pending_peace == "":
			_fail("el autosave no contiene la oferta de paz pendiente de Inglaterra")
		else:
			var acc2: Dictionary = dip.accept_offer(pending_peace)
			if not bool(acc2.get("ok", false)):
				_fail("no se pudo aceptar la oferta de paz tras cargar (%s)" % str(acc2.get("reason", "")))
			elif state.canonical_hash() != final_hash:
				_fail("cargar + aceptar la oferta no reproduce el estado final (hash)")
			if not dip.are_peace_forced("france", "england"):
				_fail("la paz forzosa no queda activa tras cargar y aceptar la oferta")
	if _failed:
		print("GK2F_R4_LOOP_SMOKE_FAILED")
		get_tree().quit(1)
		return
	var final_ai_armies: int = 0
	for av2 in mil.get_armies(""):
		if str((av2 as Dictionary).get("faction", "")) != "france":
			final_ai_armies += 1
	var ai_gov_final: int = 0
	for fid_v in state.factions.keys():
		var fid4: String = str(fid_v)
		if fid4 != "france":
			ai_gov_final += dip.get_governed_regions(fid4).size()
	print("LOOP_R4 accepted_offers=%s new_wars=%s aggressive_new_wars=%d defensive_new_wars=%d ai_inheritances=%s support_history=%s ai_last=%s" % [
		str(accepted_offers), str(new_wars), aggressive_new_wars, defensive_new_wars, str(changed_ai), str(support_history), str(last_ai_offers),
	])
	print("GK2F_R4_LOOP_SMOKE_OK year=%d quarter=%d chronicle=%d treasury=%d support=%d delta=%d wars=%d peaces=%d alliances=%d tributes=%d marriages=%d ai_armies=%d ai_governors=%d ai_inheritances=%d accepted_offers=%d new_wars=%d rng_position=%d hud=%s state_sha256=%s" % [
		state.year, state.quarter, state.chronicle.size(), state.treasury, dip.get_support("france"), dip.get_support_delta("france"),
		mil.get_wars("").size(), dip.get_peaces("france").size(), dip.get_alliances("france").size(), dip.get_tributes("france").size(), dip.get_marriages("france").size(),
		final_ai_armies, ai_gov_final, changed_ai.size(), accepted_offers.size(), new_wars.size(), state.rng_position,
		engine.get_hud_text(), state.canonical_hash(),
	])
	get_tree().quit(0)
