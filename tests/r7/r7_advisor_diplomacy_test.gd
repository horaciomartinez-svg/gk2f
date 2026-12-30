extends SceneTree
## R7 §2 + §3 — Harness headless de Consejero (propuestas accionables) y Alianza
## persistente / bloqueo de repetición / expiración.
##
## Uso:
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode headless \
##     --log docs\qa\evidence\r7\advisor_headless_test.log --timeout 300 \
##     '--arg=--script' '--arg=res://tests/r7/r7_advisor_diplomacy_test.gd'
##
## Autoloads reales (State/Save/Engine/Economy/Military/Family/Diplomacy/UI), sin
## mocks. Aserciones numeradas R7-ADV-001…; al final escribe
## docs/qa/evidence/r7/advisor_test_metrics.json y sale con código 0 si FAIL=0.

const Advisor := preload("res://ui/r7_advisor.gd")
const Portraits := preload("res://ui/court_portrait_map.gd")
const EVIDENCE_DIR := "res://docs/qa/evidence/r7/"

var state: GameState
var engine: TurnEngine
var eco: EconomySystem
var mil: MilitarySystem
var fam: FamilySystem
var dip: DiplomacySystem
var ui: UIManager
var save: SaveManager
var _root: Window

var _num: int = 0
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _metrics: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _begin(title: String) -> void:
	print("\n=== R7 CONSEJERO+DIPLOMACIA TEST: %s ===" % title)


func _emit(ok: bool, name: String, detail: String = "") -> void:
	_num += 1
	if ok:
		_passed += 1
		print("  PASS [R7-ADV-%03d] %s" % [_num, name])
	else:
		_failed += 1
		var line: String = "[R7-ADV-%03d] %s%s" % [_num, name, (" — " + detail) if detail != "" else ""]
		_failures.append(line)
		print("  FAIL %s" % line)


func _check(condition: bool, name: String, detail: String = "") -> void:
	_emit(condition, name, detail)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_emit(actual == expected, name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _reset(difficulty: String = "principiante") -> void:
	engine.start_new_game("france", 1337, difficulty)


func _go_to_q4() -> void:
	var guard: int = 0
	while state.quarter != 4 and guard < 6:
		engine.end_turn()
		guard += 1


func _bulletin_text(result: Dictionary, category_id: String) -> String:
	var out: String = ""
	for cat_value in (result.get("categories", []) as Array):
		if typeof(cat_value) != TYPE_DICTIONARY:
			continue
		var cat: Dictionary = cat_value
		if str(cat.get("id", "")) != category_id:
			continue
		for line in (cat.get("lines", []) as Array):
			out += str(line) + "\n"
	return out


func _child(state_ref: GameState, fid: String, child_id: String) -> Dictionary:
	var dyn_v: Variant = state_ref.get("dynasty")
	if typeof(dyn_v) != TYPE_DICTIONARY:
		return {}
	var facs_v: Variant = (dyn_v as Dictionary).get("factions", {})
	if typeof(facs_v) != TYPE_DICTIONARY or not (facs_v as Dictionary).has(fid):
		return {}
	var fac: Dictionary = (facs_v as Dictionary)[fid]
	for cv in (fac.get("children", []) as Array):
		if typeof(cv) == TYPE_DICTIONARY and str((cv as Dictionary).get("id", "")) == child_id:
			return cv
	return {}


func _offers() -> Array:
	var d_v: Variant = state.diplomacy.get("offers", [])
	if typeof(d_v) != TYPE_ARRAY:
		state.diplomacy["offers"] = []
	return state.diplomacy["offers"] as Array


func _set_offer(id: String, from_fid: String, to_fid: String, kind: String = "alliance", years: int = 3) -> void:
	var list_value: Array = _offers()
	for i in range(list_value.size()):
		if typeof(list_value[i]) == TYPE_DICTIONARY and str((list_value[i] as Dictionary).get("id", "")) == id:
			list_value.remove_at(i)
			break
	list_value.append({
		"id": id,
		"from": from_fid,
		"to": to_fid,
		"kind": kind,
		"years": years,
		"gold_per_year": 0,
		"created_year": state.year,
		"created_quarter": state.quarter,
	})


func _clear_offers() -> void:
	state.diplomacy["offers"] = []


func _run() -> void:
	await process_frame
	_root = root
	state = root.get_node_or_null("State") as GameState
	engine = root.get_node_or_null("Engine") as TurnEngine
	eco = root.get_node_or_null("Economy") as EconomySystem
	mil = root.get_node_or_null("Military") as MilitarySystem
	fam = root.get_node_or_null("Family") as FamilySystem
	dip = root.get_node_or_null("Diplomacy") as DiplomacySystem
	ui = root.get_node_or_null("UI") as UIManager
	save = root.get_node_or_null("Save") as SaveManager
	if state == null or engine == null or eco == null or mil == null or fam == null or dip == null or ui == null or save == null:
		print("GK2F_R7_ADVISOR_DIPLOMACY_FAIL: autoloads ausentes")
		quit(1)
		return
	print("R7 Consejero + Diplomacia (Alianza) — harness headless (autoloads reales)")
	Advisor.set_host(_root)

	_test_advisor_portrait()
	_test_advisor_family()
	_test_advisor_diplomacy()
	_test_advisor_economy()
	_test_advisor_military()
	_test_advisor_gates_difficulty_and_sample()
	_test_diplomacy_alliance_flow()
	_test_alliance_save_roundtrip()
	_test_diplomacy_pending_block()
	_test_diplomacy_expiry()
	_test_alliance_text_helpers()

	_write_metrics()
	print("\n=== R7 CONSEJERO+DIPLOMACIA RESUMEN: PASS=%d FAIL=%d ===" % [_passed, _failed])
	for f in _failures:
		print("  FALLO: %s" % f)
	if _failed == 0:
		print("GK2F_R7_ADVISOR_DIPLOMACY_OK")
		quit(0)
	else:
		print("GK2F_R7_ADVISOR_DIPLOMACY_FAIL")
		quit(1)


# ---------------------------------------------------------------------------
# §2 — Retrato del Consejero (pool R6)
# ---------------------------------------------------------------------------

func _test_advisor_portrait() -> void:
	_begin("Consejero · retrato (pool R6, facción del jugador + consejero/dama, fallback)")
	_reset()
	var info: Dictionary = Advisor.get_advisor_portrait_info("france")
	_check_eq(str(info.get("pool_role", "")), "consejero", "retrato: Francia usa la primera coincidencia del pool (consejero)")
	_check_eq(str(info.get("faction", "")), "france", "retrato: facción del sello = Francia")
	_check(not bool(info.get("fallback", true)), "retrato: sin fallback para Francia")
	trace_check_path(str(info.get("path", "")), "retrato: ruta del pool existe en disco")
	_check(str(info.get("path", "")) == Portraits.asset_path("france", "consejero"), "retrato: ruta == CourtPortraitMap.asset_path(france, consejero)")
	var tex: Texture2D = Advisor.advisor_texture(info)
	_check(tex != null and tex.get_width() >= 96 and tex.get_height() >= 96, "retrato: textura cargada y ≥96 px (para el nodo AdvisorPortrait de 120 px)", "tex=%s" % (str(tex.get_size()) if tex != null else "null"))
	# Fallback documentado: facción desconocida → sello de respaldo (france) + consejero.
	var fb: Dictionary = Advisor.get_advisor_portrait_info("zzz")
	_check(bool(fb.get("fallback", false)), "retrato: facción desconocida marca fallback=true")
	_check(str(fb.get("faction", "")) == "france" and str(fb.get("pool_role", "")) == "consejero", "retrato: fallback documentado a france/consejero")
	trace_check_path(str(fb.get("path", "")), "retrato: ruta de fallback existe")
	# Todas las Casas de la campaña tienen consejero/dama.
	var all_ok: bool = true
	var missing: Array = []
	for fid_v in Portraits.factions():
		var fid: String = str(fid_v)
		var ci: Dictionary = Advisor.get_advisor_portrait_info(fid)
		if bool(ci.get("fallback", true)) or str(ci.get("path", "")) == "" or not FileAccess.file_exists(str(ci.get("path", ""))):
			all_ok = false
			missing.append(fid)
	_check(all_ok, "retrato: las 14 Casas resuelven retrato del pool sin fallback", "faltan=%s" % str(missing))
	_metrics["portrait"] = {
		"faction": "france",
		"pool_role": str(info.get("pool_role", "")),
		"path": str(info.get("path", "")),
		"texture": [tex.get_width(), tex.get_height()] if tex != null else [],
		"fallback_faction": str(fb.get("faction", "")),
		"all_factions_ok": all_ok,
	}


func trace_check_path(path: String, name: String) -> void:
	_check(path != "" and FileAccess.file_exists(path), name, path)


# ---------------------------------------------------------------------------
# §2 — Familia: educar heredero / hijo menor ⇒ Mando medible
# ---------------------------------------------------------------------------

func _test_advisor_family() -> void:
	_begin("Consejero · Familia: educar al hijo menor (heredero adulto) ⇒ +4 Mando esperado, 1 PG")
	_reset()
	var p: Dictionary = Advisor.build_proposal("family", _root)
	_check(bool(p.get("available", false)) and bool(p.get("executable", false)), "familia: propuesta disponible y ejecutable en principiante")
	_check_eq(str(p.get("action", "")), "educate", "familia: acción = educate (Family.educate)")
	_check_eq(str(p.get("params", {}).get("child_id", "")), "france_child_2", "familia: candidato determinista = hijo menor Juan (france_child_2)")
	_check_eq(str(p.get("params", {}).get("education", "")), "marcial", "familia: mejor educación por command_bonus = marcial")
	_check_eq(int(p.get("pg_cost", 0)), 1, "familia: coste 1 PG (mismo que Family.EDUCATE_PG_COST)")
	_check_eq(int(p.get("params", {}).get("before_command", -1)), 40, "familia: Mando esperado antes = 40 (50+2−12 regencia)")
	_check_eq(int(p.get("params", {}).get("after_command", -1)), 44, "familia: Mando esperado después = 44 (50+6−12)")
	_check(str(p.get("title", "")).contains("Juan") and str(p.get("title", "")).contains("militar"), "familia: título concreto «Educar a Juan en el arte militar»", str(p.get("title", "")))
	_check(str(p.get("detail", "")).contains("+4"), "familia: detalle declara +4 de Mando", str(p.get("detail", "")))
	var before_child: Dictionary = fam.get_character("france", "france_child_2")
	_check_eq(str(before_child.get("education", "")), "cortesana", "familia: Juan parte de educación cortesana")
	var cmd_before: int = int(fam.call("_heir_command", before_child))
	var pg0: int = engine.get_pg_remaining()
	var treasury0: int = state.treasury
	var r: Dictionary = Advisor.execute("family", _root)
	_check(bool(r.get("ok", false)), "familia: execute() ok", str(r.get("text", "")))
	_check(str(r.get("text", "")).contains("Hecho") and str(r.get("text", "")).contains("Mando esperado 40 → 44 (+4)"), "familia: feedback visible del efecto", str(r.get("text", "")))
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "familia: gasta 1 PG")
	_check_eq(state.treasury, treasury0, "familia: no toca el tesoro")
	var after_child: Dictionary = fam.get_character("france", "france_child_2")
	_check_eq(str(after_child.get("education", "")), "marcial", "familia: estado del hijo cambia a marcial")
	var cmd_after: int = int(fam.call("_heir_command", after_child))
	_check_eq(cmd_after - cmd_before, 4, "familia: Mando medible +4 con la fórmula de Family")
	_check_eq(int(r.get("detail", {}).get("delta", 0)), 4, "familia: resultado declara delta +4")
	_check(engine.is_order_used("family_educate:france_child_2"), "familia: orden family_educate:france_child_2 marcada como usada")
	var edu_event: bool = false
	for ev_v in (state.dynasty.get("quarter_events", []) as Array):
		if typeof(ev_v) == TYPE_DICTIONARY and str((ev_v as Dictionary).get("kind", "")) == "education" and str(((ev_v as Dictionary).get("vars", {}) as Dictionary).get("child", "")) == "Juan":
			edu_event = true
	_check(edu_event, "familia: evento education de Juan registrado en dynasty.quarter_events")
	var p2: Dictionary = Advisor.build_proposal("family", _root)
	_check(not bool(p2.get("available", true)) and not bool(p2.get("executable", true)), "familia: tras educar no queda candidato (heredero adulto, Juan ya en marcial)")
	_check_eq(str(p2.get("blocked_reason", "")), "no_candidate", "familia: motivo no_candidate")
	var pg1: int = engine.get_pg_remaining()
	var r2: Dictionary = Advisor.execute("family", _root)
	_check(not bool(r2.get("ok", true)) and str(r2.get("reason", "")) == "no_candidate", "familia: execute() sin candidato → no_candidate")
	_check_eq(engine.get_pg_remaining(), pg1, "familia: rechazo sin gastar PG")

	# --- Fixture: heredero menor de edad ⇒ la propuesta educa al HEREDERO y su
	# Mando (Family.get_heir().command) sube de forma medible (+4).
	_reset()
	var c1: Dictionary = _child(state, "france", "france_child_1")
	var c2: Dictionary = _child(state, "france", "france_child_2")
	c1["age"] = 14
	c2["age"] = 12
	var heir_before: Dictionary = fam.get_heir("france")
	_check_eq(str(heir_before.get("id", "")), "france_child_1", "familia/heredero menor: el heredero es Juana (14)")
	_check_eq(int(heir_before.get("command", 0)), 40, "familia/heredero menor: Mando inicial del heredero 40")
	_check(bool(heir_before.get("regency", false)), "familia/heredero menor: heredero en regencia")
	var ph: Dictionary = Advisor.build_proposal("family", _root)
	_check_eq(str(ph.get("params", {}).get("child_id", "")), "france_child_1", "familia/heredero menor: la propuesta elige al heredero")
	_check(bool(ph.get("params", {}).get("is_heir", false)), "familia/heredero menor: params.is_heir = true")
	_check(str(ph.get("title", "")).contains("heredera"), "familia/heredero menor: título «Educar a la heredera Juana…»", str(ph.get("title", "")))
	var rh: Dictionary = Advisor.execute("family", _root)
	_check(bool(rh.get("ok", false)), "familia/heredero menor: execute() ok")
	var heir_after: Dictionary = fam.get_heir("france")
	_check_eq(str(heir_after.get("education", "")), "marcial", "familia/heredero menor: heredero educado en marcial")
	_check_eq(int(heir_after.get("command", 0)) - int(heir_before.get("command", 0)), 4, "familia/heredero menor: Mando del heredero sube +4 (40→44)")
	_metrics["family"] = {
		"minor_child": {"child_id": "france_child_2", "education": "marcial", "command_expected": [40, 44], "delta": 4},
		"minor_heir_fixture": {"child_id": "france_child_1", "heir_command": [40, 44], "delta": 4},
	}

	# --- Gating: sin PG / orden ya usada (sin gasto)
	_reset()
	state.pg_spent = engine.get_pg_max()
	var pn: Dictionary = Advisor.build_proposal("family", _root)
	_check(not bool(pn.get("available", true)) and str(pn.get("blocked_reason", "")) == "insufficient_pg", "familia: sin PG → bloqueada con insufficient_pg")
	var rn: Dictionary = Advisor.execute("family", _root)
	_check(not bool(rn.get("ok", true)) and str(rn.get("reason", "")) == "insufficient_pg", "familia: execute() sin PG → insufficient_pg")
	_check_eq(str(fam.get_character("france", "france_child_2").get("education", "")), "cortesana", "familia: rechazo por PG no educa")
	_reset()
	_check(engine.issue_order("family_educate:france_child_2", 0, "fixture QA"), "familia/fixture: orden de educación pre-marcada")
	var po: Dictionary = Advisor.build_proposal("family", _root)
	_check(not bool(po.get("available", true)) and str(po.get("blocked_reason", "")) == "order_used", "familia: orden usada → order_used")
	var pg_o: int = engine.get_pg_remaining()
	var ro: Dictionary = Advisor.execute("family", _root)
	_check(not bool(ro.get("ok", true)) and str(ro.get("reason", "")) == "order_used", "familia: execute() con orden usada → order_used")
	_check_eq(engine.get_pg_remaining(), pg_o, "familia: rechazo por orden usada no gasta PG")


# ---------------------------------------------------------------------------
# §2 — Diplomacia: proponer alianza con la Casa concreta de mejor relación
# ---------------------------------------------------------------------------

func _test_advisor_diplomacy() -> void:
	_begin("Consejero · Diplomacia: alianza con la Casa de mejor relación (Escocia) ⇒ alianza real, 1 PG")
	_reset()
	var p: Dictionary = Advisor.build_proposal("diplomacy", _root)
	_check(bool(p.get("available", false)) and bool(p.get("executable", false)), "diplomacia: propuesta disponible y ejecutable")
	_check_eq(str(p.get("action", "")), "propose_alliance", "diplomacia: acción = propose_alliance (Diplomacy.propose_alliance)")
	_check_eq(str(p.get("params", {}).get("target", "")), "scotland", "diplomacia: candidato determinista = scotland (mejor relación que acepta)")
	_check_eq(int(p.get("params", {}).get("years", 0)), 3, "diplomacia: duración estándar = 3 años (alliance.default_years)")
	_check_eq(int(p.get("pg_cost", 0)), 1, "diplomacia: coste 1 PG (alliance.pg_cost)")
	_check(int(p.get("params", {}).get("score", 0)) >= int(p.get("params", {}).get("threshold", 999)), "diplomacia: evaluate_alliance ok (score ≥ umbral)", "score=%s" % str(p.get("params", {}).get("score", 0)))
	_check(str(p.get("title", "")).contains("Escocia") and str(p.get("title", "")).contains("3 años"), "diplomacia: título concreto con reino y duración", str(p.get("title", "")))
	var pg0: int = engine.get_pg_remaining()
	var rel0: int = dip.get_relation("france", "scotland")
	var sup0: int = dip.get_support("france")
	var r: Dictionary = Advisor.execute("diplomacy", _root)
	_check(bool(r.get("ok", false)), "diplomacia: execute() ok", str(r.get("text", "")))
	_check(str(r.get("text", "")).contains("Hecho") and str(r.get("text", "")).contains("Escocia"), "diplomacia: feedback visible", str(r.get("text", "")))
	_check(dip.are_allied("france", "scotland"), "diplomacia: are_allied(france, scotland) = true")
	var al: Dictionary = dip.get_alliance("france", "scotland")
	_check_eq(int(al.get("years_remaining", -1)), 3, "diplomacia: alianza con 3 años restantes")
	_check_eq(int(al.get("until_year", -1)), 1340, "diplomacia: until_year = 1340")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "diplomacia: gasta 1 PG")
	_check_eq(dip.get_relation("france", "scotland"), rel0 + 5, "diplomacia: relación +5")
	_check_eq(dip.get_support("france"), sup0 + 3, "diplomacia: apoyo +3")
	# Tras aliarse con Escocia, la propuesta ya no vuelve a ofrecer Escocia.
	var p2: Dictionary = Advisor.build_proposal("diplomacy", _root)
	if bool(p2.get("available", false)):
		_check(str(p2.get("params", {}).get("target", "")) != "scotland", "diplomacia: la siguiente propuesta no repite Escocia")
		_check(not dip.are_allied("france", str(p2.get("params", {}).get("target", ""))), "diplomacia: la siguiente propuesta es con una Casa no aliada")
	else:
		_check_eq(str(p2.get("blocked_reason", "")), "no_candidate", "diplomacia: sin más candidatos → no_candidate")
	_metrics["diplomacy"] = {
		"target": "scotland",
		"years": 3,
		"score": int(p.get("params", {}).get("score", 0)),
		"threshold": int(p.get("params", {}).get("threshold", 0)),
		"until_year": int(al.get("until_year", 0)),
		"pg_cost": 1,
	}

	# --- Oferta pendiente: el Consejero propone ACEPTARLA (0 PG) y no duplicar.
	_reset()
	_set_offer("offer_r7_adv_1", "scotland", "france", "alliance", 3)
	var pp: Dictionary = Advisor.build_proposal("diplomacy", _root)
	_check_eq(str(pp.get("action", "")), "accept_offer", "diplomacia/pendiente: acción = accept_offer")
	_check_eq(str(pp.get("params", {}).get("offer_id", "")), "offer_r7_adv_1", "diplomacia/pendiente: oferta concreta")
	_check_eq(int(pp.get("pg_cost", -1)), 0, "diplomacia/pendiente: aceptar no cuesta PG")
	_check(bool(pp.get("executable", false)), "diplomacia/pendiente: aceptar es ejecutable")
	var pgp0: int = engine.get_pg_remaining()
	var rp: Dictionary = Advisor.execute("diplomacy", _root)
	_check(bool(rp.get("ok", false)) and dip.are_allied("france", "scotland"), "diplomacia/pendiente: execute() acepta la oferta y crea la alianza")
	_check_eq(engine.get_pg_remaining(), pgp0, "diplomacia/pendiente: aceptar no gasta PG")
	_check_eq(int(dip.get_alliance("france", "scotland").get("years_remaining", 0)), 3, "diplomacia/pendiente: alianza de 3 años")
	_check(dip.get_offers_to("france").is_empty(), "diplomacia/pendiente: la oferta aceptada desaparece")


# ---------------------------------------------------------------------------
# §2 — Economía: expedición de mercaderes al mejor mercado
# ---------------------------------------------------------------------------

func _best_destination(origin: String, merchants: int, capital: int) -> Dictionary:
	var best: Dictionary = {}
	for rid_v in state.regions.keys():
		var rid: String = str(rid_v)
		if rid == origin:
			continue
		if str(state.get_region(rid).get("faction", "")) == state.player_faction:
			continue
		var bt: Dictionary = eco.get_best_trade(origin, rid, merchants, capital)
		if not bool(bt.get("ok", false)):
			continue
		if int(bt.get("expected_profit", 0)) <= 0:
			continue
		if int(bt.get("capital_used", 0)) > state.treasury:
			continue
		if best.is_empty() or int(bt.get("expected_profit", 0)) > int(best.get("expected_profit", 0)):
			best = bt
	return best


func _test_advisor_economy() -> void:
	_begin("Consejero · Economía: expedición de mercaderes al mercado con mejor beneficio esperado")
	_reset()
	var hub: String = eco.get_market_hub("france")
	var expected_best: Dictionary = _best_destination(hub, 2, mini(500, state.treasury))
	var p: Dictionary = Advisor.build_proposal("economy", _root)
	_check(bool(p.get("available", false)) and bool(p.get("executable", false)), "economía: propuesta disponible y ejecutable")
	_check_eq(str(p.get("action", "")), "send_expedition", "economía: acción = send_expedition (Economy.send_expedition)")
	_check_eq(str(p.get("params", {}).get("origin_region_id", "")), hub, "economía: origen = mercado propio (get_market_hub)")
	_check_eq(str(p.get("params", {}).get("destination_region_id", "")), str(expected_best.get("destination_region_id", "")), "economía: destino = mejor beneficio esperado (determinista)")
	_check_eq(str(p.get("params", {}).get("good_id", "")), str(expected_best.get("good_id", "")), "economía: bien = mejor comercio del destino")
	_check_eq(int(p.get("params", {}).get("merchants", 0)), 2, "economía: 2 mercaderes (o todos los disponibles si hay menos)")
	_check_eq(int(p.get("params", {}).get("capital_used", 0)), int(expected_best.get("capital_used", -1)), "economía: capital usado = get_best_trade")
	_check_eq(int(p.get("params", {}).get("expected_profit", 0)), int(expected_best.get("expected_profit", -1)), "economía: beneficio esperado = get_best_trade")
	_check(int(p.get("params", {}).get("expected_profit", 0)) > 0, "economía: resultado positivo declarado")
	_check_eq(int(p.get("pg_cost", 0)), 2, "economía: coste 2 PG (expedition.pg_cost)")
	_check(str(p.get("title", "")).contains("expedición") and str(p.get("title", "")).contains("El Cairo"), "economía: título con destino concreto «El Cairo»", str(p.get("title", "")))
	var pg0: int = engine.get_pg_remaining()
	var treasury0: int = state.treasury
	var merchants0: int = eco.get_available_merchants("france")
	var exp_before: int = eco.get_active_expeditions("france").size()
	var r: Dictionary = Advisor.execute("economy", _root)
	_check(bool(r.get("ok", false)), "economía: execute() ok", str(r.get("text", "")))
	_check(str(r.get("text", "")).contains("Hecho") and str(r.get("text", "")).contains("El Cairo"), "economía: feedback visible con destino", str(r.get("text", "")))
	var exps: Array = eco.get_active_expeditions("france")
	_check_eq(exps.size(), exp_before + 1, "economía: expedición registrada en state.economy.expeditions")
	var exp: Dictionary = exps[exps.size() - 1] if not exps.is_empty() else {}
	_check_eq(str(exp.get("faction", "")), "france", "economía: expedición de Francia")
	_check_eq(str(exp.get("destination_region_id", "")), str(p.get("params", {}).get("destination_region_id", "")), "economía: expedición al destino propuesto")
	_check_eq(str(exp.get("good_id", "")), str(p.get("params", {}).get("good_id", "")), "economía: expedición con el bien propuesto")
	_check_eq(int(exp.get("merchants", 0)), 2, "economía: expedición con 2 mercaderes")
	_check_eq(int(exp.get("expected_profit", -1)), int(p.get("params", {}).get("expected_profit", -2)), "economía: expected_profit persistido coincide")
	_check_eq(state.treasury, treasury0 - int(p.get("params", {}).get("capital_used", 0)), "economía: tesoro −capital_used")
	_check_eq(engine.get_pg_remaining(), pg0 - 2, "economía: gasta 2 PG")
	_check_eq(eco.get_available_merchants("france"), merchants0 - 2, "economía: mercaderes disponibles −2")
	var p2: Dictionary = Advisor.build_proposal("economy", _root)
	_check(not bool(p2.get("available", true)) and str(p2.get("blocked_reason", "")) == "order_used", "economía: misma orden en el trimestre → order_used")
	var pg1: int = engine.get_pg_remaining()
	var exp_count: int = eco.get_active_expeditions("france").size()
	var r2: Dictionary = Advisor.execute("economy", _root)
	_check(not bool(r2.get("ok", true)) and str(r2.get("reason", "")) == "order_used", "economía: execute() repetido → order_used")
	_check_eq(engine.get_pg_remaining(), pg1, "economía: rechazo por orden usada no gasta PG")
	_check_eq(eco.get_active_expeditions("france").size(), exp_count, "economía: rechazo no crea expedición")
	# Siguiente trimestre: la orden se libera y la propuesta vuelve a estar disponible.
	engine.end_turn()
	var p3: Dictionary = Advisor.build_proposal("economy", _root)
	_check(bool(p3.get("available", false)) and bool(p3.get("executable", false)), "economía: tras cambiar de trimestre la propuesta vuelve a estar disponible", "bloqueo=%s" % str(p3.get("blocked_reason", "")))
	_metrics["economy"] = {
		"origin": hub,
		"destination": str(p.get("params", {}).get("destination_region_id", "")),
		"good": str(p.get("params", {}).get("good_id", "")),
		"merchants": 2,
		"capital_used": int(p.get("params", {}).get("capital_used", 0)),
		"expected_profit": int(p.get("params", {}).get("expected_profit", 0)),
		"pg_cost": 2,
	}
	# Sin mercaderes → no_merchants, sin gasto.
	_reset()
	state.factions["france"]["merchants"] = 0
	var pm: Dictionary = Advisor.build_proposal("economy", _root)
	_check(not bool(pm.get("available", true)) and str(pm.get("blocked_reason", "")) == "no_merchants", "economía: sin mercaderes → no_merchants")
	var rpg: int = engine.get_pg_remaining()
	var rm: Dictionary = Advisor.execute("economy", _root)
	_check(not bool(rm.get("ok", true)) and str(rm.get("reason", "")) == "no_merchants", "economía: execute() sin mercaderes → no_merchants")
	_check_eq(engine.get_pg_remaining(), rpg, "economía: rechazo sin mercaderes no gasta PG")
	# Sin oro → insufficient_gold.
	_reset()
	state.treasury = 0
	var pgold: Dictionary = Advisor.build_proposal("economy", _root)
	_check(not bool(pgold.get("available", true)) and str(pgold.get("blocked_reason", "")) == "insufficient_gold", "economía: tesoro 0 → insufficient_gold")
	var rold: Dictionary = Advisor.execute("economy", _root)
	_check(not bool(rold.get("ok", true)) and str(rold.get("reason", "")) == "insufficient_gold", "economía: execute() sin oro → insufficient_gold")


# ---------------------------------------------------------------------------
# §2 — Militar: reclutar el mejor batallón asequible en la región más floja
# ---------------------------------------------------------------------------

func _expected_recruit_unit() -> String:
	var budget: int = mini(state.treasury, 300)
	var best_id: String = ""
	var best_factor: int = -1
	var best_cost: int = 999999
	var ids: Array = mil.get_unit_ids()
	ids.sort()
	for uid_v in ids:
		var uid: String = str(uid_v)
		var u: Dictionary = mil.get_unit(uid)
		if u.is_empty():
			continue
		var cost: int = int(u.get("cost_gold", 0))
		if cost > state.treasury or cost > budget:
			continue
		var factor: int = int(u.get("factor", 0))
		if factor > best_factor or (factor == best_factor and cost < best_cost):
			best_factor = factor
			best_cost = cost
			best_id = uid
	return best_id


func _test_advisor_military() -> void:
	_begin("Consejero · Militar: reclutar el mejor batallón asequible en la región más floja")
	_reset()
	var capital: String = str(state.get_faction("france").get("capital", ""))
	var p: Dictionary = Advisor.build_proposal("military", _root)
	_check(bool(p.get("available", false)) and bool(p.get("executable", false)), "militar: propuesta disponible y ejecutable")
	_check_eq(str(p.get("action", "")), "recruit", "militar: acción = recruit (Military.recruit)")
	_check_eq(str(p.get("params", {}).get("unit_id", "")), _expected_recruit_unit(), "militar: unidad = mayor factor asequible (tope 300 oro)")
	_check_eq(int(p.get("params", {}).get("qty", 0)), 1, "militar: 1 batallón por propuesta")
	_check_eq(int(p.get("pg_cost", 0)), 1, "militar: coste 1 PG (recruitment.pg_cost)")
	_check(state.get_owned_region_ids("france").has(str(p.get("params", {}).get("region_id", ""))), "militar: región propia")
	var capital_ok: bool = mil.get_garrison_count("france", capital) < int(mil.call("_cfg_int", "recruitment.max_garrison_per_region", 6))
	if capital_ok:
		_check_eq(str(p.get("params", {}).get("region_id", "")), capital, "militar: región = capital si tiene hueco y orden libre")
	_check(str(p.get("title", "")).contains("Reclutar"), "militar: título concreto de reclutamiento", str(p.get("title", "")))
	var rid: String = str(p.get("params", {}).get("region_id", ""))
	var unit_id: String = str(p.get("params", {}).get("unit_id", ""))
	var cost: int = int(p.get("params", {}).get("cost_gold", 0))
	var g0: int = mil.get_garrison_count("france", rid)
	var pg0: int = engine.get_pg_remaining()
	var treasury0: int = state.treasury
	var r: Dictionary = Advisor.execute("military", _root)
	_check(bool(r.get("ok", false)), "militar: execute() ok", str(r.get("text", "")))
	_check(str(r.get("text", "")).contains("Hecho") and str(r.get("text", "")).contains("reclutado"), "militar: feedback visible", str(r.get("text", "")))
	_check_eq(mil.get_garrison_count("france", rid), g0 + 1, "militar: guarnición de la región +1 batallón")
	_check_eq(state.treasury, treasury0 - cost, "militar: tesoro −coste de la unidad")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "militar: gasta 1 PG")
	var has_quota_api: bool = mil.has_method("get_recruit_used") and mil.has_method("get_recruit_remaining")
	if has_quota_api:
		_check_eq(int(mil.call("get_recruit_used", "france", rid)), int(p.get("params", {}).get("recruit_used_before", 0)) + 1, "militar: cupo de reclutamiento de la región +1 (R7 §6)")
	else:
		_check(engine.is_order_used("military_recruit:" + rid), "militar: orden military_recruit:<región> usada")
	var g_units: Array = mil.get_garrison("france", rid)
	var last_unit: Dictionary = g_units[g_units.size() - 1] if not g_units.is_empty() else {}
	_check_eq(str(last_unit.get("unit_id", last_unit.get("id", ""))), unit_id, "militar: el batallón reclutado es de la unidad propuesta")
	# Siguiente propuesta: otra región con guarnición más floja o la misma si
	# sigue teniendo cupo (R7 §6 permite hasta 4 por provincia y trimestre).
	var p2: Dictionary = Advisor.build_proposal("military", _root)
	if bool(p2.get("available", false)):
		var rid2: String = str(p2.get("params", {}).get("region_id", ""))
		var unit2: String = str(p2.get("params", {}).get("unit_id", ""))
		var g2_before: int = mil.get_garrison_count("france", rid2)
		var r2: Dictionary = Advisor.execute("military", _root)
		_check(bool(r2.get("ok", false)) and mil.get_garrison_count("france", rid2) == g2_before + 1, "militar: segunda propuesta recluta 1 batallón más (%s en %s)" % [unit2, rid2])
		if has_quota_api:
			var expected_used: int = 2 if rid2 == rid else 1
			_check_eq(int(mil.call("get_recruit_used", "france", rid2)), expected_used, "militar: contador de reclutamiento coherente (%s)" % rid2)
			if rid2 != rid:
				_check_eq(int(mil.call("get_recruit_used", "france", rid)), 1, "militar: la región anterior conserva su cupo usado = 1")
	else:
		_check(str(p2.get("blocked_reason", "")) in ["order_used", "recruit_limit", "garrison_full"], "militar: sin más cupo → bloqueo coherente", str(p2.get("blocked_reason", "")))
	_metrics["military"] = {"region": rid, "unit": unit_id, "gold": cost, "pg_cost": 1, "garrison": [g0, g0 + 1]}
	# Cupo por provincia/trimestre (R7 §6): con las demás regiones llenas, la
	# capital admite 4 reclutamientos y el 5.º queda bloqueado con recruit_limit.
	if has_quota_api:
		_reset()
		var max_g: int = int(mil.call("_cfg_int", "recruitment.max_garrison_per_region", 6))
		var fill_ids: Array = []
		for i in range(max_g):
			fill_ids.append("militia_spearman")
		for rid_v in state.get_owned_region_ids("france"):
			var other_rid: String = str(rid_v)
			if other_rid != capital:
				mil.spawn_garrison("france", other_rid, fill_ids)
		var limit_n: int = int(mil.call("get_recruit_limit"))
		var done: int = 0
		for i in range(limit_n):
			var pq: Dictionary = Advisor.build_proposal("military", _root)
			if bool(pq.get("available", false)) and str(pq.get("params", {}).get("region_id", "")) == capital:
				var rq: Dictionary = Advisor.execute("military", _root)
				if bool(rq.get("ok", false)):
					done += 1
		_check_eq(done, limit_n, "militar/cupo: la propuesta recluta %d veces en la capital (una por clic)" % limit_n)
		_check_eq(int(mil.call("get_recruit_used", "france", capital)), limit_n, "militar/cupo: contador de la capital = %d" % limit_n)
		var p5: Dictionary = Advisor.build_proposal("military", _root)
		_check(not bool(p5.get("available", true)) and str(p5.get("blocked_reason", "")) == "recruit_limit", "militar/cupo: 5.º batallón bloqueado con recruit_limit (sin gasto)", "bloqueo=%s" % str(p5.get("blocked_reason", "")))
		var pg_cap: int = engine.get_pg_remaining()
		var r5: Dictionary = Advisor.execute("military", _root)
		_check(not bool(r5.get("ok", true)) and str(r5.get("reason", "")) == "recruit_limit", "militar/cupo: execute() → recruit_limit")
		_check_eq(engine.get_pg_remaining(), pg_cap, "militar/cupo: rechazo por cupo no gasta PG")
	# Sin oro suficiente → insufficient_gold.
	_reset()
	state.treasury = 10
	var pgold: Dictionary = Advisor.build_proposal("military", _root)
	_check(not bool(pgold.get("available", true)) and str(pgold.get("blocked_reason", "")) == "insufficient_gold", "militar: tesoro 10 → insufficient_gold")
	var gold_before: int = state.treasury
	var rold: Dictionary = Advisor.execute("military", _root)
	_check(not bool(rold.get("ok", true)) and str(rold.get("reason", "")) == "insufficient_gold", "militar: execute() sin oro → insufficient_gold")
	_check_eq(state.treasury, gold_before, "militar: rechazo sin oro no toca el tesoro")
	# Sin PG → insufficient_pg.
	_reset()
	state.pg_spent = engine.get_pg_max()
	var pn: Dictionary = Advisor.build_proposal("military", _root)
	_check(not bool(pn.get("available", true)) and str(pn.get("blocked_reason", "")) == "insufficient_pg", "militar: sin PG → insufficient_pg")
	var rn: Dictionary = Advisor.execute("military", _root)
	_check(not bool(rn.get("ok", true)) and str(rn.get("reason", "")) == "insufficient_pg", "militar: execute() sin PG → insufficient_pg")


# ---------------------------------------------------------------------------
# §2 — Dificultad, muestra R1 y propuesta destacada del mapa
# ---------------------------------------------------------------------------

func _test_advisor_gates_difficulty_and_sample() -> void:
	_begin("Consejero · dificultad (principiante ejecuta; superiores solo aconsejan), muestra R1 y mapa")
	# Principiante: las 4 propuestas son ejecutables.
	_reset("principiante")
	for area_v in ["family", "diplomacy", "economy", "military"]:
		var area: String = str(area_v)
		var p: Dictionary = Advisor.build_proposal(area, _root)
		_check(bool(p.get("available", false)) and bool(p.get("executable", false)) and not bool(p.get("advice_only", true)), "principiante: %s disponible, ejecutable y sin advice_only" % area)
	# Dificultad superior: propuesta visible pero solo consejo; execute() no toca estado.
	_reset("dificil")
	var pd: Dictionary = Advisor.build_proposal("family", _root)
	_check(bool(pd.get("available", false)), "dificil: la propuesta sigue disponible como consejo")
	_check(bool(pd.get("advice_only", false)) and not bool(pd.get("executable", true)), "dificil: advice_only=true y executable=false")
	_check_eq(str(pd.get("difficulty", "")), "dificil", "dificil: difficulty reportada")
	var pg0: int = engine.get_pg_remaining()
	var r: Dictionary = Advisor.execute("family", _root)
	_check(not bool(r.get("ok", true)) and str(r.get("reason", "")) == "advisor_advice_only", "dificil: execute() → advisor_advice_only")
	_check(str(r.get("text", "")).contains("Solo consejo"), "dificil: texto explica que solo aconseja", str(r.get("text", "")))
	_check_eq(engine.get_pg_remaining(), pg0, "dificil: no gasta PG")
	_check_eq(str(fam.get_character("france", "france_child_2").get("education", "")), "cortesana", "dificil: no educa (solo consejo)")
	# Muestra R1 (no campaña): todas bloqueadas por campaign_only, ejecutar no hace nada.
	# "francia" es una facción de la muestra R1 (factions.json), no de la campaña.
	engine.start_new_game("francia", 1337, "principiante")
	_check(not state.is_campaign, "muestra R1: is_campaign=false (muestra con «francia»)")
	for area_v in ["family", "diplomacy", "economy", "military"]:
		var area: String = str(area_v)
		var ps: Dictionary = Advisor.build_proposal(area, _root)
		_check(not bool(ps.get("available", true)) and not bool(ps.get("executable", true)) and str(ps.get("blocked_reason", "")) == "campaign_only", "muestra R1: %s bloqueada con campaign_only" % area)
		var rs: Dictionary = Advisor.execute(area, _root)
		_check(not bool(rs.get("ok", true)) and str(rs.get("reason", "")) == "campaign_only", "muestra R1: execute(%s) → campaign_only" % area)
	# Mapa: propuesta destacada = primera ejecutable en orden Familia→Diplomacia→Economía→Militar.
	_reset()
	var pm: Dictionary = Advisor.build_proposal("family", _root)
	var p_map: Dictionary = Advisor.build_map_proposal(_root)
	_check_eq(str(p_map.get("area", "")), str(pm.get("area", "")), "mapa: propuesta destacada inicial = Familia (primera ejecutable)")
	_check(bool(p_map.get("executable", false)), "mapa: propuesta destacada ejecutable en principiante")
	var rm: Dictionary = Advisor.execute(str(p_map.get("area", "family")), _root)
	_check(bool(rm.get("ok", false)), "mapa: ejecutar la propuesta destacada funciona")
	var p_map2: Dictionary = Advisor.build_map_proposal(_root)
	_check(str(p_map2.get("area", "")) != "family", "mapa: tras ejecutar Familia pasa a la siguiente área ejecutable", str(p_map2.get("area", "")))
	_metrics["difficulty"] = {"direct": "principiante", "advice_only": "dificil", "sample_r1": "campaign_only"}


# ---------------------------------------------------------------------------
# §3 — Alianza: aceptación → estado visible → duplicado bloqueado → expiración
# ---------------------------------------------------------------------------

func _test_diplomacy_alliance_flow() -> void:
	_begin("Alianza · aceptación → «Aliados (3 años restantes)» → duplicado bloqueado sin PG")
	_reset()
	var pg0: int = engine.get_pg_remaining()
	var r: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(bool(r.get("ok", false)), "alianza: propose_alliance ok")
	_check_eq(engine.get_pg_remaining(), pg0 - 1, "alianza: gasta 1 PG")
	var st: Dictionary = dip.get_alliance_status("france", "scotland")
	_check_eq(str(st.get("state", "")), "allied", "alianza: get_alliance_status = allied")
	_check_eq(int(st.get("years_remaining", -1)), 3, "alianza: years_remaining = 3")
	_check_eq(int(st.get("until_year", -1)), 1340, "alianza: until_year = 1340")
	_check_eq(Advisor.alliance_status_text("france", "scotland", _root), "Aliados (3 años restantes)", "alianza: texto visible «Aliados (3 años restantes)»")
	var gate: Dictionary = Advisor.alliance_gate_reason("france", "scotland", 3, _root)
	_check(bool(gate.get("blocked", false)) and str(gate.get("code", "")) == "already_allied", "alianza: botón bloqueado con código already_allied")
	_check(str(gate.get("text", "")).contains("Ya sois aliados") and str(gate.get("text", "")).contains("Alianza vigente hasta 1340"), "alianza: motivo visible «Ya sois aliados · Alianza vigente hasta 1340»", str(gate.get("text", "")))
	var rel: int = dip.get_relation("france", "scotland")
	var sup: int = dip.get_support("france")
	var log_len: int = engine.get_turn_order_log().size()
	var pg1: int = engine.get_pg_remaining()
	var dup: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(not bool(dup.get("ok", true)) and str(dup.get("reason", "")) == "already_allied", "alianza: propuesta duplicada → already_allied")
	_check_eq(engine.get_pg_remaining(), pg1, "alianza: duplicado NO gasta PG")
	_check_eq(engine.get_turn_order_log().size(), log_len, "alianza: duplicado no añade orden al registro")
	_check_eq(dip.get_alliances("france").size(), 1, "alianza: solo hay 1 alianza con Escocia")
	_check_eq(dip.get_relation("france", "scotland"), rel, "alianza: duplicado no cambia la relación")
	_check_eq(dip.get_support("france"), sup, "alianza: duplicado no cambia el apoyo")
	_check_eq(int(dip.get_alliances("france")[0].get("years_remaining", -1)), 3, "alianza: el tratado vigente mantiene 3 años")
	# La previsión (evaluate_alliance) también refleja el bloqueo.
	var ev: Dictionary = dip.evaluate_alliance("france", "scotland", 3)
	_check(not bool(ev.get("ok", true)) and str(ev.get("reason", "")) == "already_allied", "alianza: evaluate_alliance → already_allied (previsión coherente)")
	_metrics["alliance_flow"] = {"target": "scotland", "years_remaining": 3, "until_year": 1340, "duplicate_reason": "already_allied", "duplicate_pg_spent": 0}


func _test_alliance_save_roundtrip() -> void:
	_begin("Alianza · persistencia en save/load: «Aliados (3 años restantes)» y bloqueo tras reabrir la partida")
	_reset()
	_clear_offers()
	var r: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(bool(r.get("ok", false)), "save: alianza Francia–Escocia firmada")
	var slot: String = "r7_adv"
	_check(save.is_valid_slot(slot), "save: slot %s válido" % slot)
	var saved: bool = save.save_game(slot)
	_check(saved, "save: partida guardada (%s)" % slot)
	# Nueva partida (borra el estado en memoria): la alianza deja de existir.
	_reset()
	_check(not dip.are_allied("france", "scotland"), "save: nueva partida sin alianza (estado limpio)")
	_check_eq(Advisor.alliance_status_text("france", "scotland", _root), "Sin alianza", "save: antes de cargar, «Sin alianza»")
	var loaded: bool = save.load_game(slot)
	_check(loaded, "save: partida cargada (%s)" % slot)
	_check(dip.are_allied("france", "scotland"), "save/load: la alianza con Escocia persiste")
	_check_eq(int(dip.get_alliance("france", "scotland").get("years_remaining", -1)), 3, "save/load: 3 años restantes")
	_check_eq(int(dip.get_alliance("france", "scotland").get("until_year", -1)), 1340, "save/load: until_year = 1340")
	_check_eq(Advisor.alliance_status_text("france", "scotland", _root), "Aliados (3 años restantes)", "save/load: texto «Aliados (3 años restantes)» desde el estado cargado")
	var gate: Dictionary = Advisor.alliance_gate_reason("france", "scotland", 3, _root)
	_check(bool(gate.get("blocked", false)) and str(gate.get("code", "")) == "already_allied", "save/load: botón bloqueado con already_allied tras reabrir")
	var pg_before: int = engine.get_pg_remaining()
	var dup: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(not bool(dup.get("ok", true)) and str(dup.get("reason", "")) == "already_allied", "save/load: duplicado bloqueado tras reabrir")
	_check_eq(engine.get_pg_remaining(), pg_before, "save/load: duplicado no gasta PG tras reabrir")
	save.delete_save(slot)
	_metrics["alliance_save_roundtrip"] = {"slot": slot, "saved": saved, "loaded": loaded, "years_remaining": 3}


func _test_diplomacy_pending_block() -> void:
	_begin("Alianza · propuesta pendiente ⇒ bloqueo treaty_active sin gastar PG")
	_reset()
	_clear_offers()
	_set_offer("offer_r7_pending_1", "castile", "france", "alliance", 3)
	_check_eq(dip.get_offers_to("france").size(), 1, "pendiente: oferta de alianza de Castilla registrada")
	var pend: Dictionary = dip.get_pending_offer("castile", "france", "alliance")
	_check(not pend.is_empty() and str(pend.get("id", "")) == "offer_r7_pending_1", "pendiente: get_pending_offer devuelve la oferta")
	_check_eq(Advisor.alliance_status_text("france", "castile", _root), "Propuesta pendiente", "pendiente: texto de estado «Propuesta pendiente»")
	var gate: Dictionary = Advisor.alliance_gate_reason("france", "castile", 3, _root)
	_check(bool(gate.get("blocked", false)) and str(gate.get("code", "")) == "treaty_active", "pendiente: botón bloqueado con código treaty_active")
	_check(str(gate.get("text", "")).contains("Propuesta pendiente"), "pendiente: motivo visible «Propuesta pendiente…»", str(gate.get("text", "")))
	var pg0: int = engine.get_pg_remaining()
	var r: Dictionary = dip.propose_alliance("france", "castile", 3)
	_check(not bool(r.get("ok", true)) and str(r.get("reason", "")) == "treaty_active", "pendiente: propose_alliance → treaty_active")
	_check_eq(engine.get_pg_remaining(), pg0, "pendiente: bloqueo NO gasta PG")
	_check(not dip.are_allied("france", "castile"), "pendiente: no se crea alianza mientras la oferta siga pendiente")
	_check(dip.get_alliances("france").is_empty(), "pendiente: get_alliances vacío")
	var ev: Dictionary = dip.evaluate_alliance("france", "castile", 3)
	_check(not bool(ev.get("ok", true)) and str(ev.get("reason", "")) == "treaty_active", "pendiente: evaluate_alliance → treaty_active")
	# Aceptar la oferta (0 PG) crea la alianza; después, propose → already_allied sin gasto.
	var acc: Dictionary = dip.accept_offer("offer_r7_pending_1")
	_check(bool(acc.get("ok", false)) and dip.are_allied("france", "castile"), "pendiente: aceptar la oferta crea la alianza")
	_check_eq(engine.get_pg_remaining(), pg0, "pendiente: aceptar la oferta no gasta PG")
	var r2: Dictionary = dip.propose_alliance("france", "castile", 3)
	_check(not bool(r2.get("ok", true)) and str(r2.get("reason", "")) == "already_allied", "pendiente: tras aceptar, propose → already_allied")
	_check_eq(engine.get_pg_remaining(), pg0, "pendiente: already_allied tras aceptar no gasta PG")
	# Oferta pendiente en dirección jugador→IA (defensa): también bloquea.
	_reset()
	_clear_offers()
	_set_offer("offer_r7_pending_2", "france", "scotland", "alliance", 3)
	var r3: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(not bool(r3.get("ok", true)) and str(r3.get("reason", "")) == "treaty_active", "pendiente: oferta en dirección jugador→IA también bloquea (treaty_active)")
	_check_eq(engine.get_pg_remaining(), 38, "pendiente: sin gasto de PG (38/38)")
	_clear_offers()


func _test_diplomacy_expiry() -> void:
	_begin("Alianza · cuenta regresiva 3→2→1 años, expiración al cerrar 1339 y re-proposición en 1340")
	_reset()
	_clear_offers()
	var r0: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(bool(r0.get("ok", false)) and dip.are_allied("france", "scotland"), "expiración: alianza de 3 años firmada en 1337")
	_check_eq(int(dip.get_alliance("france", "scotland").get("years_remaining", -1)), 3, "expiración: 3 años restantes en 1337")
	_go_to_q4()
	_check_eq(state.quarter, 4, "expiración: en Q4 de 1337 antes del cierre")
	var res1: Dictionary = engine.end_turn()
	_check_eq(state.year, 1338, "expiración: tras Q4 1337 → 1338 Q1")
	_check_eq(state.quarter, 1, "expiración: trimestre 1 de 1338")
	_check(dip.are_allied("france", "scotland"), "expiración: sigue aliada en 1338")
	_check_eq(int(dip.get_alliance("france", "scotland").get("years_remaining", -1)), 2, "expiración: 2 años restantes en 1338")
	_check_eq(Advisor.alliance_status_text("france", "scotland", _root), "Aliados (2 años restantes)", "expiración: texto «Aliados (2 años restantes)» en 1338")
	var pg_a: int = engine.get_pg_remaining()
	var dup_a: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(not bool(dup_a.get("ok", true)) and str(dup_a.get("reason", "")) == "already_allied", "expiración: duplicado bloqueado en 1338")
	_check_eq(engine.get_pg_remaining(), pg_a, "expiración: duplicado en 1338 no gasta PG")
	state.quarter = 4
	var res2: Dictionary = engine.end_turn()
	_check_eq(state.year, 1339, "expiración: tras Q4 1338 → 1339 Q1")
	_check_eq(int(dip.get_alliance("france", "scotland").get("years_remaining", -1)), 1, "expiración: 1 año restante en 1339")
	_check_eq(Advisor.alliance_status_text("france", "scotland", _root), "Aliados (1 año restante)", "expiración: texto «Aliados (1 año restante)» en 1339")
	var gate_1: Dictionary = Advisor.alliance_gate_reason("france", "scotland", 3, _root)
	_check(bool(gate_1.get("blocked", false)) and str(gate_1.get("text", "")).contains("Alianza vigente hasta 1340 (1 año restante)"), "expiración: botón bloqueado con «Alianza vigente hasta 1340 (1 año restante)»", str(gate_1.get("text", "")))
	var pg_b: int = engine.get_pg_remaining()
	var dup_b: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(not bool(dup_b.get("ok", true)) and str(dup_b.get("reason", "")) == "already_allied", "expiración: duplicado bloqueado en 1339")
	_check_eq(engine.get_pg_remaining(), pg_b, "expiración: duplicado en 1339 no gasta PG")
	state.quarter = 4
	var res3: Dictionary = engine.end_turn()
	_check_eq(state.year, 1340, "expiración: tras Q4 1339 → 1340 Q1")
	_check(not dip.are_allied("france", "scotland"), "expiración: en 1340 are_allied = false")
	_check(dip.get_alliance("france", "scotland").is_empty(), "expiración: get_alliance vacío en 1340")
	_check(dip.get_alliances("france").is_empty(), "expiración: get_alliances vacío en 1340")
	# Al caducar la alianza, la IA puede haber dejado una oferta de alianza
	# pendiente en el mismo cierre de año: se comprueba el bloqueo «Propuesta
	# pendiente» y se rechaza para poder re-proponer (flujo real de la UI).
	var pending40: Dictionary = dip.get_pending_offer("scotland", "france", "alliance")
	if not pending40.is_empty():
		_check_eq(str(dip.get_alliance_status("france", "scotland").get("state", "")), "pending", "expiración: con oferta de la IA pendiente el estado es pending")
		var gate_p: Dictionary = Advisor.alliance_gate_reason("france", "scotland", 3, _root)
		_check(bool(gate_p.get("blocked", false)) and str(gate_p.get("code", "")) == "treaty_active" and str(gate_p.get("text", "")).contains("Propuesta pendiente"), "expiración: oferta pendiente bloquea re-proponer con «Propuesta pendiente»", str(gate_p.get("text", "")))
		var rej: Dictionary = dip.reject_offer(str(pending40.get("id", "")))
		_check(bool(rej.get("ok", false)), "expiración: oferta pendiente de la IA rechazada")
	_clear_offers()
	_check(dip.get_alliance_status("france", "scotland").get("state", "") == "none", "expiración: get_alliance_status = none en 1340")
	_check_eq(Advisor.alliance_status_text("france", "scotland", _root), "Sin alianza", "expiración: texto «Sin alianza» en 1340")
	var stale_pair: bool = false
	for av in (state.diplomacy.get("alliances", []) as Array):
		if typeof(av) != TYPE_DICTIONARY:
			continue
		var a_id: String = str((av as Dictionary).get("a", ""))
		var b_id: String = str((av as Dictionary).get("b", ""))
		if (a_id == "france" and b_id == "scotland") or (a_id == "scotland" and b_id == "france"):
			stale_pair = true
	_check(not stale_pair, "expiración: la alianza caducada Francia–Escocia se elimina de state.diplomacy.alliances")
	var gate_free: Dictionary = Advisor.alliance_gate_reason("france", "scotland", 3, _root)
	_check(not bool(gate_free.get("blocked", true)), "expiración: el botón vuelve a estar habilitado en 1340")
	var events_txt: String = _bulletin_text(res3, "events")
	_check(events_txt.contains("Expira el tratado con Reino de Escocia"), "expiración: boletín de eventos registra «Expira el tratado con Reino de Escocia»", events_txt.strip_edges())
	var pg_c: int = engine.get_pg_remaining()
	var re: Dictionary = dip.propose_alliance("france", "scotland", 3)
	_check(bool(re.get("ok", false)), "expiración: la alianza vuelve a ser proponible en 1340", str(re.get("reason", "")))
	_check_eq(engine.get_pg_remaining(), pg_c - 1, "expiración: re-proponer gasta 1 PG")
	var al_new: Dictionary = dip.get_alliance("france", "scotland")
	_check_eq(int(al_new.get("years_remaining", -1)), 3, "expiración: nueva alianza con 3 años restantes")
	_check_eq(int(al_new.get("until_year", -1)), 1343, "expiración: nueva alianza until_year = 1343")
	_check_eq(dip.get_alliances("france").size(), 1, "expiración: una sola alianza activa tras re-proponer")
	_metrics["alliance_expiry"] = {"timeline": [[1337, 3], [1338, 2], [1339, 1], [1340, "expired"]], "reproposed_until": int(al_new.get("until_year", 0))}


func _test_alliance_text_helpers() -> void:
	_begin("Alianza · helpers de texto y estado (singular/plural, sin alianza)")
	_check_eq(Advisor.alliance_years_text(1), "1 año restante", "texto: 1 año restante (singular)")
	_check_eq(Advisor.alliance_years_text(3), "3 años restantes", "texto: 3 años restantes (plural)")
	_reset()
	_check_eq(Advisor.alliance_status_text("france", "scotland", _root), "Sin alianza", "texto: sin alianza")
	_check_eq(Advisor.alliance_status_text("france", "france", _root), "Sin alianza", "texto: consigo misma = sin alianza")
	_check(dip.get_pending_offer("castile", "france", "alliance").is_empty(), "estado: get_pending_offer vacío sin ofertas")
	_check_eq(str(dip.get_alliance_status("france", "castile").get("state", "")), "none", "estado: get_alliance_status = none sin alianza")
	var gate: Dictionary = Advisor.alliance_gate_reason("france", "", 3, _root)
	_check(bool(gate.get("blocked", false)) and str(gate.get("code", "")) == "no_target", "estado: sin objetivo → botón bloqueado con no_target")


# ---------------------------------------------------------------------------
# Métricas
# ---------------------------------------------------------------------------

func _write_metrics() -> void:
	var dir_abs: String = ProjectSettings.globalize_path(EVIDENCE_DIR)
	DirAccess.make_dir_recursive_absolute(dir_abs)
	_metrics["test"] = "r7_advisor_diplomacy_test"
	_metrics["timestamp_utc"] = Time.get_datetime_string_from_system(true) + "Z"
	_metrics["passed"] = _passed
	_metrics["failed"] = _failed
	_metrics["assertions"] = _num
	_metrics["failures"] = _failures
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "advisor_test_metrics.json")
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_metrics, "  ") + "\n")
		f.close()
		print("[R7] métricas: %s" % path)
