extends Node
## R7 §2 + §3 — UI smoke GUI (SubViewport 1920×1080, escena real
## `scenes/main.tscn` + autoloads reales, sin mocks de pantalla).
##
## Uso (GUI, render real):
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui \
##     --log docs\qa\evidence\r7\advisor_ui_smoke.log --timeout 540 \
##     '--arg=res://tests/r7/r7_advisor_ui_smoke.tscn'
##
## Recorre y captura (docs/qa/evidence/r7/advisor_*.png y diplomacy_*.png):
##   - Mapa: retrato grande del Consejero (AdvisorPortrait, pool R6) + propuesta
##     (AdvisorProposalPanel / AdvisorExecuteButton), sin tapar mapa ni HUD, y
##     conmutador del HUD.
##   - Consejo, 4 ministerios: propuesta del Consejero por ministerio
##     (R7AdvisorProposalPanel/R7AdvisorPortrait) y botón «Hacerlo» que ejecuta
##     la orden real (Family.educate, Diplomacy.propose_alliance,
##     Economy.send_expedition, Military.recruit) con feedback y HUD.
##   - Mapa: ejecución de la propuesta destacada del Consejero.
##   - Diplomacia: «Aliados (X años restantes)» en el listado de relaciones y en
##     la ficha de relación; botón «Proponer alianza» deshabilitado con motivo
##     («Ya sois aliados · Alianza vigente hasta 1340…») que persiste al cambiar
##     de pestaña y al reabrir; oferta pendiente («Propuesta pendiente»); y
##     cuenta regresiva con 1 año restante.
## Salida: PASS/FAIL, resumen, `advisor_capture_manifest.json`,
## `advisor_SHA256SUMS` y `advisor_ui_metrics.json`.

const Advisor := preload("res://ui/r7_advisor.gd")
const Portraits := preload("res://ui/court_portrait_map.gd")
const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r7/"
const MIN_PORTRAIT_PX := 96.0

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _save: SaveManager
var _mil: MilitarySystem
var _fam: FamilySystem
var _dip: DiplomacySystem
var _eco: EconomySystem

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _captures: Array[String] = []
var _descriptions: Dictionary = {}
var _metrics: Dictionary = {}


func _ready() -> void:
	await _run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EVIDENCE_DIR))
	_ui = get_node_or_null("/root/UI") as UIManager
	_engine = get_node_or_null("/root/Engine") as TurnEngine
	_state = get_node_or_null("/root/State") as GameState
	_save = get_node_or_null("/root/Save") as SaveManager
	_mil = get_node_or_null("/root/Military") as MilitarySystem
	_fam = get_node_or_null("/root/Family") as FamilySystem
	_dip = get_node_or_null("/root/Diplomacy") as DiplomacySystem
	_eco = get_node_or_null("/root/Economy") as EconomySystem
	if _ui == null or _engine == null or _state == null or _save == null or _mil == null or _fam == null or _dip == null or _eco == null:
		print("GK2F_R7_ADVISOR_UI_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	Portraits.reload()
	_viewport = SubViewport.new()
	_viewport.name = "R7AdvisorViewport"
	_viewport.size = RESOLUTION
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.disable_3d = true
	add_child(_viewport)
	_ui.intro_enabled = false
	var scene_resource: PackedScene = load("res://scenes/main.tscn")
	_scene = scene_resource.instantiate() as Control
	_viewport.add_child(_scene)
	await _settle(4)
	_log("R7 ADVISOR UI SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])

	# Campaña Francia 1337 (misma semilla que los smokes R4/R5/R6).
	_engine.start_new_game("france", 1337, "principiante")
	await _settle(4)
	_ui.enter_game()
	await _settle(2)
	_check(_state.is_campaign and _state.player_faction == "france", "campaña Francia 1337 iniciada")
	_check(_ui.in_game, "UI en partida (HUD activo)")
	Advisor.set_host(self)

	# =====================================================================
	# 1. MAPA — retrato grande del Consejero + propuesta (sin tapar mapa/HUD)
	# =====================================================================
	_ui.go_to("map")
	await _settle(4)
	_check_screen("map")
	await _check_map_advisor_panel("inicial")
	_check_eq(_ui.advisor_enabled, true, "Consejero activado por defecto en principiante")
	await _capture("advisor_mapa_retrato.png", "Mapa del reino: retrato grande del Consejero (AdvisorPortrait, pool R6 consejero de Francia) junto al panel de propuesta (AdvisorProposalPanel) con botón «Hacerlo», sin tapar el mapa ni el HUD")
	# Conmutador del HUD: oculta/reaparece el panel del Consejero (compatibilidad R1/R2).
	var outer: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(outer != null and not outer.visible, "HUD Consejero OFF: AdvisorPanel oculto")
	_check(_state.advisor_enabled == false, "HUD Consejero OFF: estado advisor_enabled=false")
	await _press("HudAdvisorButton", _ui.get_hud())
	_check(outer != null and outer.visible, "HUD Consejero ON: AdvisorPanel visible de nuevo")
	_check(_state.advisor_enabled == true, "HUD Consejero ON: estado advisor_enabled=true")

	# =====================================================================
	# 2. CONSEJO — propuesta accionable en los 4 ministerios + ejecución real
	# =====================================================================
	var pre_pg: int = _engine.get_pg_remaining()
	for ministry_value in ["family", "diplomacy", "economy", "military"]:
		var ministry: String = str(ministry_value)
		_ui.go_to("council", {"ministry": ministry})
		await _settle(4)
		_check_screen("council")
		_check_eq(str(_ui.get_current_screen().call("get_active_ministry_id")), ministry, "Consejo abre en el ministerio %s" % ministry)
		# Compatibilidad R1-R5: AdvisorPanel/AdvisorText del Consejo intactos y
		# sin AdvisorPortrait (economía) en Familia/Militar.
		var advisor_text: Label = _find_node(_ui.get_current_screen(), "AdvisorText") as Label
		_check(advisor_text != null and advisor_text.text == _ui.get_advisor_text(ministry), "Consejo %s: AdvisorText R4 intacto" % ministry)
		if ministry == "economy":
			_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") != null, "Consejo Economía: retrato OMG del Consejero de economía conservado")
		elif ministry == "family" or ministry == "military":
			_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") == null, "Consejo %s: sin AdvisorPortrait de economía (compatibilidad R3/R4)" % ministry)
		var panel: PanelContainer = _find_node(_ui.get_current_screen(), "R7AdvisorProposalPanel") as PanelContainer
		_check(panel != null and panel.is_visible_in_tree(), "Consejo %s: R7AdvisorProposalPanel visible" % ministry)
		var portrait: TextureRect = _find_node(_ui.get_current_screen(), "R7AdvisorPortrait") as TextureRect
		_check(portrait != null and portrait.texture != null and portrait.is_visible_in_tree(), "Consejo %s: R7AdvisorPortrait con textura visible" % ministry)
		var title: Label = _find_node(_ui.get_current_screen(), "R7AdvisorTitle") as Label
		var body: Label = _find_node(_ui.get_current_screen(), "R7AdvisorBody") as Label
		_check(title != null and title.text != "" and body != null and body.text != "", "Consejo %s: propuesta concreta con título y texto" % ministry, "title=%s" % (title.text if title != null else "<ausente>"))
		var proposal: Dictionary = panel.get_meta("r7_proposal", {}) if panel != null else {}
		_check_eq(str(proposal.get("area", "")), ministry, "Consejo %s: la propuesta corresponde al ministerio" % ministry)
		_check(bool(proposal.get("available", false)) and bool(proposal.get("executable", false)), "Consejo %s: propuesta disponible y ejecutable en principiante" % ministry, "bloqueo=%s" % str(proposal.get("blocked_reason", "")))
		var exec_button: Button = _find_node(_ui.get_current_screen(), "R7AdvisorExecuteButton") as Button
		_check(exec_button != null and not exec_button.disabled and not exec_button.pressed.get_connections().is_empty(), "Consejo %s: botón «Hacerlo» habilitado y conectado" % ministry)
		_check(exec_button != null and exec_button.text == "Hacerlo", "Consejo %s: texto del botón = «Hacerlo»" % ministry)
		var feedback_before: Label = _find_node(_ui.get_current_screen(), "R7AdvisorFeedbackLabel") as Label
		_check(feedback_before != null and not feedback_before.visible, "Consejo %s: sin feedback antes de ejecutar" % ministry)
		_audit_enabled_buttons(_ui.get_current_screen(), "council_%s" % ministry)
		if ministry == "family":
			_check_eq(_find_node(_ui.get_current_screen(), "R7AdvisorTitle").text.contains("Juan"), true, "Consejo Familia: propone educar a Juan (hijo menor; heredera adulta)")
		elif ministry == "diplomacy":
			_check_eq(str(proposal.get("params", {}).get("target", "")), "scotland", "Consejo Diplomacia: propone alianza con Escocia (mejor relación que acepta)")
		elif ministry == "economy":
			_check_eq(_find_node(_ui.get_current_screen(), "R7AdvisorTitle").text.contains("El Cairo"), true, "Consejo Economía: propone expedición al mejor mercado (El Cairo)")
		elif ministry == "military":
			_check_eq(str(proposal.get("action", "")), "recruit", "Consejo Militar: propone reclutar batallón")
		await _capture("advisor_ministerio_%s.png" % ministry, "Consejo, ministerio %s: panel del Consejero (R7AdvisorProposalPanel con R7AdvisorPortrait) y propuesta concreta con botón «Hacerlo»" % ministry)
		# --- Ejecutar la propuesta con el botón real ---
		var sig_before: String = _state_signature(proposal)
		var pg_before: int = _engine.get_pg_remaining()
		var treasury_before: int = _state.treasury
		var pressed: bool = await _press("R7AdvisorExecuteButton")
		_check(pressed, "Consejo %s: pulsado R7AdvisorExecuteButton" % ministry)
		var feedback: Label = _find_node(_ui.get_current_screen(), "R7AdvisorFeedbackLabel") as Label
		_check(feedback != null and feedback.visible and feedback.text.contains("Hecho:"), "Consejo %s: feedback visible con el resultado de la ejecución" % ministry, (feedback.text if feedback != null else "<ausente>"))
		_check(_state_signature(proposal) != sig_before, "Consejo %s: el estado cambia tras ejecutar (%s → %s)" % [ministry, sig_before, _state_signature(proposal)])
		_check(_engine.get_pg_remaining() <= pg_before, "Consejo %s: PG descontados o iguales (sin gasto extra)" % ministry)
		var hud_label: Label = _find_node(_ui.get_hud(), "HUDLabel") as Label
		_check(hud_label != null and hud_label.text == _engine.get_hud_text(), "Consejo %s: HUD sincronizado tras ejecutar" % ministry, "HUD=%s esperado=%s" % [(hud_label.text if hud_label != null else "?"), _engine.get_hud_text()])
		if ministry == "family":
			_check_eq(_engine.get_pg_remaining(), pg_before - 1, "Familia: 1 PG gastado")
			_check_eq(str(_fam.get_character("france", "france_child_2").get("education", "")), "marcial", "Familia: Juan queda educado en marcial")
			_check_eq(_state.treasury, treasury_before, "Familia: no toca el tesoro")
			_check(feedback != null and feedback.text.contains("Mando esperado 40 → 44 (+4)"), "Familia: feedback con Mando 40 → 44 (+4)")
		elif ministry == "diplomacy":
			_check(_dip.are_allied("france", "scotland"), "Diplomacia: alianza Francia–Escocia creada")
			var al: Dictionary = _dip.get_alliance("france", "scotland")
			_check_eq(int(al.get("years_remaining", -1)), 3, "Diplomacia: alianza con 3 años restantes")
			_check_eq(int(al.get("until_year", -1)), 1340, "Diplomacia: until_year = 1340")
			_check_eq(_engine.get_pg_remaining(), pg_before - 1, "Diplomacia: 1 PG gastado")
		elif ministry == "economy":
			var exp_count: int = _eco.get_active_expeditions("france").size()
			_check(exp_count >= 1, "Economía: expedición registrada en el estado")
			_check(_state.treasury < treasury_before, "Economía: tesoro −capital de la expedición (%d → %d)" % [treasury_before, _state.treasury])
			_check_eq(_engine.get_pg_remaining(), pg_before - 2, "Economía: 2 PG gastados")
			_check(feedback != null and feedback.text.contains("Expedición enviada") or (feedback != null and feedback.text.contains("expedición enviada")), "Economía: feedback con el resultado de la expedición", (feedback.text if feedback != null else ""))
		elif ministry == "military":
			var rid: String = str(proposal.get("params", {}).get("region_id", ""))
			var sig_after: String = _state_signature(proposal)
			_check(sig_after.contains("garrison:%d" % (int(proposal.get("params", {}).get("garrison_before", 0)) + 1)), "Militar: guarnición de %s +1 batallón" % rid, sig_after)
			_check(_state.treasury < treasury_before, "Militar: tesoro −coste del batallón")
			_check_eq(_engine.get_pg_remaining(), pg_before - 1, "Militar: 1 PG gastado")
		var panel_after: PanelContainer = _find_node(_ui.get_current_screen(), "R7AdvisorProposalPanel") as PanelContainer
		_check(panel_after != null and panel_after.get_meta("r7_proposal", {}) != proposal, "Consejo %s: la propuesta se recalcula desde el estado tras ejecutar" % ministry)
		await _capture("advisor_ministerio_%s_ejecutado.png" % ministry, "Consejo, ministerio %s: tras pulsar «Hacerlo» — feedback «Hecho: …» visible, estado actualizado y propuesta recalculada" % ministry)
		# Lo que sigue debe seguir siendo coherente con el nuevo estado.
		if ministry == "diplomacy":
			_check(_dip.get_alliance_status("france", "scotland").get("state", "") == "allied", "Diplomacia: get_alliance_status = allied tras ejecutar")
	_metrics["council"] = {"pg_after": _engine.get_pg_remaining(), "treasury_after": _state.treasury, "pg_start": pre_pg}

	# =====================================================================
	# 3. MAPA — botón del Consejero ejecutando la propuesta destacada
	# =====================================================================
	_ui.go_to("map")
	await _settle(4)
	_check_screen("map")
	var map_panel: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorProposalPanel") as PanelContainer
	var map_prop: Dictionary = map_panel.get_meta("r7_proposal", {}) if map_panel != null else {}
	_check(not map_prop.is_empty(), "Mapa: propuesta destacada calculada desde el estado")
	var map_button: Button = _find_node(_ui.get_current_screen(), "AdvisorExecuteButton") as Button
	if bool(map_prop.get("executable", false)):
		var map_sig_before: String = _state_signature(map_prop)
		var map_pg_before: int = _engine.get_pg_remaining()
		var map_pressed: bool = await _press("AdvisorExecuteButton")
		_check(map_pressed, "Mapa: pulsado AdvisorExecuteButton")
		var map_fb: Label = _find_node(_ui.get_current_screen(), "AdvisorEffect") as Label
		_check(map_fb != null and map_fb.visible and map_fb.text.contains("Hecho:"), "Mapa: «Hacerlo» ejecuta la propuesta destacada y muestra el resultado en el panel (línea de efecto)", (map_fb.text if map_fb != null else "<ausente>"))
		var map_panel_after: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorProposalPanel") as PanelContainer
		_assert_in_viewport(map_panel_after, "AdvisorProposalPanel tras ejecutar (mapa)")
		_assert_in_viewport(_find_node(_ui.get_current_screen(), "MapView") as MapView, "MapView tras ejecutar (mapa)")
		_check(_state_signature(map_prop) != map_sig_before, "Mapa: el estado cambia tras ejecutar (%s)" % str(map_prop.get("area", "")))
		_check_eq(_engine.get_pg_remaining(), map_pg_before - int(map_prop.get("pg_cost", 0)), "Mapa: PG descontados según la propuesta (%s)" % str(map_prop.get("area", "")))
		_check((_find_node(_ui.get_hud(), "HUDLabel") as Label).text == _engine.get_hud_text(), "Mapa: HUD sincronizado tras ejecutar")
		_metrics["map_execute"] = {"area": str(map_prop.get("area", "")), "action": str(map_prop.get("action", "")), "pg_cost": int(map_prop.get("pg_cost", 0))}
		await _capture("advisor_mapa_ejecutado.png", "Mapa: tras pulsar «Hacerlo» en el panel del Consejero — feedback del resultado, propuesta siguiente y HUD con PG actualizados")
	else:
		_check(map_button != null and map_button.disabled, "Mapa: botón deshabilitado si no hay propuesta ejecutable")
		_log("mapa: sin propuesta ejecutable tras los 4 ministerios (bloqueo=%s); no se captura ejecución en mapa" % str(map_prop.get("blocked_reason", "")))

	# =====================================================================
	# 4. DIPLOMACIA — «Aliados (X años restantes)», botón bloqueado y motivo
	# =====================================================================
	_ui.go_to("diplomacy", {"tab": "treaties", "target": "scotland"})
	await _settle(4)
	_check_screen("diplomacy")
	var rel_scot: Label = _find_node(_ui.get_current_screen(), "Relation_scotland_Label") as Label
	_check(rel_scot != null and rel_scot.text.contains("Aliados (3 años restantes)"), "Diplomacia/Resumen: Relation_scotland_Label muestra «Aliados (3 años restantes)»", (rel_scot.text if rel_scot != null else "<ausente>"))
	var rel_card: Label = _find_node(_ui.get_current_screen(), "RelationAllianceLabel") as Label
	_check(rel_card != null and rel_card.text.contains("Aliados (3 años restantes)") and rel_card.text.contains("Alianza vigente hasta 1340"), "Diplomacia/Resumen: ficha de relación con «Aliados (3 años restantes) · Alianza vigente hasta 1340»", (rel_card.text if rel_card != null else "<ausente>"))
	var treaty_text: String = "\n".join(_label_texts(_find_node(_ui.get_current_screen(), "TreatiesList")))
	_check(treaty_text.contains("Alianza con Reino de Escocia"), "Diplomacia/Resumen: tratado de alianza listado")
	await _capture("diplomacy_aliados_resumen.png", "Diplomacia → Resumen: listado de relaciones con «Escocia · relación 50 (Cordial) · Aliados (3 años restantes)» y ficha de relación con «Aliados (3 años restantes) · Alianza vigente hasta 1340»")

	# Pestaña Alianza (el objetivo se conserva al cambiar de pestaña): botón
	# deshabilitado con motivo visible.
	await _press("DiplomacyTab_alliance")
	await _settle(3)
	_check_eq(str(_ui.get_current_screen().call("get_active_tab")), "alliance", "Diplomacia: pestaña Alianza activa")
	var status_label: Label = _find_node(_ui.get_current_screen(), "AllianceStatusLabel") as Label
	_check(status_label != null and status_label.text.contains("Aliados (3 años restantes)"), "Alianza: AllianceStatusLabel «Aliados (3 años restantes) · Alianza vigente hasta 1340»", (status_label.text if status_label != null else "<ausente>"))
	var gate_label: Label = _find_node(_ui.get_current_screen(), "AllianceGateLabel") as Label
	_check(gate_label != null and gate_label.visible and gate_label.text.contains("Ya sois aliados") and gate_label.text.contains("Alianza vigente hasta 1340"), "Alianza: motivo visible «Ya sois aliados · Alianza vigente hasta 1340 (3 años restantes)»", (gate_label.text if gate_label != null else "<ausente>"))
	var propose_button: Button = _find_node(_ui.get_current_screen(), "AllianceProposeButton") as Button
	_check(propose_button != null and propose_button.disabled, "Alianza: AllianceProposeButton deshabilitado")
	_check(propose_button != null and propose_button.tooltip_text.contains("Ya sois aliados"), "Alianza: tooltip del botón con el motivo", (propose_button.tooltip_text if propose_button != null else ""))
	var target_scot: Button = _find_node(_ui.get_current_screen(), "Target_scotland_Button") as Button
	_check(target_scot != null and target_scot.text.contains("Aliados (3 años restantes)"), "Alianza: el selector de Casa de Escocia muestra «Aliados (3 años restantes)»", (target_scot.text if target_scot != null else "<ausente>"))
	_check(_find_node(_ui.get_current_screen(), "AdvisorPortrait") == null, "Diplomacia: sin AdvisorPortrait de economía (compatibilidad)")
	_audit_enabled_buttons(_ui.get_current_screen(), "diplomacy_alianza_bloqueada")
	await _capture("diplomacy_alianza_bloqueada.png", "Diplomacia → Alianza con Escocia aliada: estado «Aliados (3 años restantes) · Alianza vigente hasta 1340», botón «Proponer alianza (1 PG)» deshabilitado y motivo visible «Ya sois aliados · Alianza vigente hasta 1340 (3 años restantes)»")
	# Duplicado a nivel de sistema: código already_allied y sin gasto de PG.
	var pg_dup: int = _engine.get_pg_remaining()
	var dup: Dictionary = _dip.propose_alliance("france", "scotland", 3)
	_check(not bool(dup.get("ok", true)) and str(dup.get("reason", "")) == "already_allied", "Alianza: propose_alliance duplicado → already_allied")
	_check_eq(_engine.get_pg_remaining(), pg_dup, "Alianza: duplicado sin gasto de PG")
	var scot_alliances: int = 0
	for al_value in _dip.get_alliances("france"):
		if typeof(al_value) == TYPE_DICTIONARY and str((al_value as Dictionary).get("other", "")) == "scotland":
			scot_alliances += 1
	_check_eq(scot_alliances, 1, "Alianza: una sola alianza con Escocia (sin duplicados)")
	# Persistencia: cambiar de pestaña y volver; reabrir desde el Consejo.
	await _press("DiplomacyTab_treaties")
	await _settle(2)
	var rel_scot2: Label = _find_node(_ui.get_current_screen(), "Relation_scotland_Label") as Label
	_check(rel_scot2 != null and rel_scot2.text.contains("Aliados (3 años restantes)"), "Diplomacia: tras cambiar de pestaña el listado sigue mostrando «Aliados (3 años restantes)»")
	await _press("DiplomacyTab_alliance")
	await _settle(2)
	_check_eq(str(_ui.get_current_screen().get("_selected_target")), "scotland", "Alianza: el objetivo Escocia persiste al volver a la pestaña")
	var gate_again: Label = _find_node(_ui.get_current_screen(), "AllianceGateLabel") as Label
	var propose_again: Button = _find_node(_ui.get_current_screen(), "AllianceProposeButton") as Button
	_check(propose_again != null and propose_again.disabled and gate_again != null and gate_again.visible and gate_again.text.contains("Ya sois aliados"), "Alianza: botón y motivo persisten tras cambiar de pestaña (recalculado desde estado)")
	await _capture("diplomacy_alianza_bloqueada_tras_pestana.png", "Diplomacia → Alianza tras cambiar Resumen ⇄ Alianza: Escocia sigue seleccionada y el botón sigue deshabilitado con «Ya sois aliados · Alianza vigente hasta 1340 (3 años restantes)» (estado leído de Diplomacy, no de variable local)")
	_ui.go_to("council", {"ministry": "diplomacy"})
	await _settle(3)
	_ui.go_to("diplomacy", {"tab": "alliance", "target": "scotland"})
	await _settle(3)
	var gate_reopen: Label = _find_node(_ui.get_current_screen(), "AllianceGateLabel") as Label
	var propose_reopen: Button = _find_node(_ui.get_current_screen(), "AllianceProposeButton") as Button
	_check(propose_reopen != null and propose_reopen.disabled and gate_reopen != null and gate_reopen.text.contains("Ya sois aliados"), "Alianza: al reabrir Diplomacia el botón sigue deshabilitado con motivo")
	# Oferta pendiente: «Propuesta pendiente» y botón deshabilitado. Se elige una
	# Casa no aliada (el mapa pudo cerrar una segunda alianza tras los ministerios).
	var pending_fid: String = ""
	for cand_value in ["aragon", "bohemia", "papacy", "hungary", "poland", "hre"]:
		var cand: String = str(cand_value)
		if not _dip.are_allied("france", cand) and not _mil.are_at_war("france", cand):
			pending_fid = cand
			break
	_check(pending_fid != "", "Alianza/pendiente: hay una Casa no aliada para la oferta pendiente", pending_fid)
	var pending_name: String = _state.get_faction_name(pending_fid)
	var offers: Array = _state.diplomacy.get("offers", []) as Array
	offers.append({"id": "offer_r7_ui_1", "from": pending_fid, "to": "france", "kind": "alliance", "years": 3, "gold_per_year": 0, "created_year": _state.year, "created_quarter": _state.quarter})
	_state.diplomacy["offers"] = offers
	_ui.go_to("diplomacy", {"tab": "alliance", "target": pending_fid})
	await _settle(4)
	var pend_status: Label = _find_node(_ui.get_current_screen(), "AllianceStatusLabel") as Label
	var pend_gate: Label = _find_node(_ui.get_current_screen(), "AllianceGateLabel") as Label
	var pend_button: Button = _find_node(_ui.get_current_screen(), "AllianceProposeButton") as Button
	var pend_card: Label = _find_node(_ui.get_current_screen(), "RelationAllianceLabel") as Label
	_check(pend_status != null and pend_status.text.contains("Propuesta pendiente"), "Alianza/pendiente: estado «Propuesta pendiente»", (pend_status.text if pend_status != null else "<ausente>"))
	_check(pend_gate != null and pend_gate.visible and pend_gate.text.contains("Propuesta pendiente") and pend_gate.text.contains(pending_name), "Alianza/pendiente: motivo visible con la oferta de %s" % pending_name, (pend_gate.text if pend_gate != null else "<ausente>"))
	_check(pend_button != null and pend_button.disabled, "Alianza/pendiente: AllianceProposeButton deshabilitado")
	_check(pend_card != null and pend_card.text.contains("Propuesta pendiente"), "Alianza/pendiente: ficha de relación con «Propuesta pendiente…»")
	await _capture("diplomacy_alianza_pendiente.png", "Diplomacia → Alianza con oferta pendiente de %s: estado y motivo «Propuesta pendiente · %s propone una alianza de 3 años», botón deshabilitado" % [pending_name, pending_name])
	_state.diplomacy["offers"] = []
	# Cuenta regresiva: 1 año restante (año de juego 1339, alianza hasta 1340).
	_state.year = 1339
	_ui.go_to("diplomacy", {"tab": "treaties", "target": "scotland"})
	await _settle(4)
	var rel_one: Label = _find_node(_ui.get_current_screen(), "Relation_scotland_Label") as Label
	_check(rel_one != null and rel_one.text.contains("Aliados (1 año restante)"), "Diplomacia/1339: listado con «Aliados (1 año restante)»", (rel_one.text if rel_one != null else "<ausente>"))
	var card_one: Label = _find_node(_ui.get_current_screen(), "RelationAllianceLabel") as Label
	_check(card_one != null and card_one.text.contains("Aliados (1 año restante)") and card_one.text.contains("Alianza vigente hasta 1340"), "Diplomacia/1339: ficha «Aliados (1 año restante) · Alianza vigente hasta 1340»", (card_one.text if card_one != null else "<ausente>"))
	await _capture("diplomacy_aliados_1_anio.png", "Diplomacia → Resumen en 1339: «Escocia · relación 50 (Cordial) · Aliados (1 año restante)» y ficha «Aliados (1 año restante) · Alianza vigente hasta 1340» (cuenta regresiva desde until_year − year)")
	_state.year = 1337
	_ui.go_to("diplomacy", {"tab": "treaties", "target": "scotland"})
	await _settle(3)
	var rel_restored: Label = _find_node(_ui.get_current_screen(), "Relation_scotland_Label") as Label
	_check(rel_restored != null and rel_restored.text.contains("Aliados (3 años restantes)"), "Diplomacia: de vuelta en 1337 el estado vuelve a «Aliados (3 años restantes)»")
	_metrics["alliance"] = {
		"target": "scotland",
		"until_year": 1340,
		"years_remaining_1337": 3,
		"years_remaining_1339": 1,
		"duplicate_reason": str(dup.get("reason", "")),
		"pending_block": true,
	}

	# =====================================================================
	# Cierre: manifiesto, SHA256SUMS y métricas
	# =====================================================================
	_write_manifests()
	print("\nR7 ADVISOR UI SMOKE RESUMEN: PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	for f in _failures:
		print("  FALLO: %s" % f)
	if _failed == 0:
		print("GK2F_R7_ADVISOR_UI_SMOKE_OK")
		get_tree().quit(0)
	else:
		print("GK2F_R7_ADVISOR_UI_SMOKE_FAIL")
		get_tree().quit(1)


# ---------------------------------------------------------------------------
# Comprobaciones del panel del Consejero en el mapa
# ---------------------------------------------------------------------------

func _check_map_advisor_panel(label: String) -> void:
	var outer: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorPanel") as PanelContainer
	_check(outer != null and outer.is_visible_in_tree(), "mapa (%s): AdvisorPanel visible" % label)
	var panel: PanelContainer = _find_node(_ui.get_current_screen(), "AdvisorProposalPanel") as PanelContainer
	_check(panel != null and panel.is_visible_in_tree(), "mapa (%s): AdvisorProposalPanel visible" % label)
	var portrait: TextureRect = _find_node(_ui.get_current_screen(), "AdvisorPortrait") as TextureRect
	var ok_portrait: bool = portrait != null and portrait.texture != null and portrait.is_visible_in_tree() and portrait.size.x >= MIN_PORTRAIT_PX and portrait.size.y >= MIN_PORTRAIT_PX
	_check(ok_portrait, "mapa (%s): AdvisorPortrait con textura visible y ≥96 px (grande)" % label, "size=%s" % (str(portrait.size) if portrait != null else "null"))
	if portrait != null:
		var frame: PanelContainer = portrait.get_parent() as PanelContainer
		var info: Dictionary = Advisor.get_advisor_portrait_info(_state.player_faction)
		_check(frame != null and str(frame.get_meta("court_pool_role", "")) == str(info.get("pool_role", "")) and str(frame.get_meta("court_portrait_faction", "")) == "france", "mapa (%s): retrato del pool R6 de Francia (rol %s)" % [label, str(info.get("pool_role", ""))])
		_check(frame != null and str(frame.get_meta("court_portrait_path", "")) == str(info.get("path", "")) and FileAccess.file_exists(str(info.get("path", ""))), "mapa (%s): ruta real del pool R6 (%s)" % [label, str(info.get("path", ""))])
		_check(frame != null and not bool(frame.get_meta("court_advisor_fallback", true)), "mapa (%s): sin fallback para Francia" % label)
	var title: Label = _find_node(_ui.get_current_screen(), "AdvisorTitle") as Label
	var body: Label = _find_node(_ui.get_current_screen(), "AdvisorBody") as Label
	_check(title != null and title.text != "" and body != null and body.text != "", "mapa (%s): propuesta concreta (título + texto)" % label, "title=%s" % (title.text if title != null else "<ausente>"))
	var button: Button = _find_node(_ui.get_current_screen(), "AdvisorExecuteButton") as Button
	_check(button != null and not button.disabled and not button.pressed.get_connections().is_empty() and button.text == "Hacerlo", "mapa (%s): botón «Hacerlo» habilitado y conectado" % label)
	# No tapa el mapa ni el HUD: el panel vive en la columna lateral, a la derecha del MapView.
	var map_view: MapView = _find_node(_ui.get_current_screen(), "MapView") as MapView
	_check(map_view != null, "mapa (%s): MapView presente" % label)
	if panel != null and map_view != null:
		var pr: Rect2 = panel.get_global_rect()
		var mr: Rect2 = map_view.get_global_rect()
		_check(not pr.intersects(mr), "mapa (%s): el panel del Consejero no se solapa con el mapa" % label, "panel=%s mapa=%s" % [str(pr), str(mr)])
		_assert_in_viewport(panel, "AdvisorProposalPanel (%s)" % label)
		_assert_in_viewport(map_view, "MapView (%s)" % label)
		_assert_in_viewport(_ui.get_hud(), "HUD")


# ---------------------------------------------------------------------------
# Firma del estado relevante para el área de una propuesta
# ---------------------------------------------------------------------------

func _state_signature(proposal: Dictionary) -> String:
	var area: String = str(proposal.get("area", ""))
	var params: Dictionary = proposal.get("params", {}) if typeof(proposal.get("params", {})) == TYPE_DICTIONARY else {}
	var action: String = str(proposal.get("action", ""))
	match area:
		"family":
			var cid: String = str(params.get("child_id", ""))
			return "edu:%s" % str(_fam.get_character(_state.player_faction, cid).get("education", ""))
		"diplomacy":
			var target: String = str(params.get("target", ""))
			if action == "accept_offer":
				return "offers:%d:allied:%s" % [_dip.get_offers_to(_state.player_faction).size(), str(_dip.are_allied(_state.player_faction, target))]
			return "allied:%s:count:%d" % [str(_dip.are_allied(_state.player_faction, target)), _dip.get_alliances(_state.player_faction).size()]
		"economy":
			return "exp:%d:treasury:%d" % [_eco.get_active_expeditions(_state.player_faction).size(), _state.treasury]
		"military":
			var rid: String = str(params.get("region_id", ""))
			var units_sum: int = 0
			for rid_v in _state.get_owned_region_ids(_state.player_faction):
				units_sum += _mil.get_garrison_count(_state.player_faction, str(rid_v))
			return "garrison:%d:sum:%d:treasury:%d" % [_mil.get_garrison_count(_state.player_faction, rid), units_sum, _state.treasury]
	return "unknown"


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _settle(frames: int = 3) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _log(message: String) -> void:
	print("[R7_ADVISOR_UI] " + message)


func _check(condition: bool, name: String, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("  PASS: " + name)
	else:
		_failed += 1
		var line: String = name + ((" — " + detail) if detail != "" else "")
		_failures.append(line)
		print("  FAIL: " + line)


func _check_eq(actual: Variant, expected: Variant, name: String) -> void:
	_check(actual == expected, name, "esperado=%s actual=%s" % [str(expected), str(actual)])


func _check_screen(screen_id: String) -> void:
	_check(_ui.get_current_screen_id() == screen_id, "pantalla actual = %s (fue %s)" % [screen_id, _ui.get_current_screen_id()])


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


func _collect_buttons(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Button:
		out.append(root)
	for child in root.get_children():
		_collect_buttons(child, out)


func _is_internal_button(node: Button) -> bool:
	var p: Node = node.get_parent()
	while p != null:
		if p is SpinBox or p is OptionButton:
			return true
		p = p.get_parent()
	return false


func _audit_enabled_buttons(scope: Node, label: String) -> void:
	var buttons: Array = []
	_collect_buttons(scope, buttons)
	var enabled_count: int = 0
	var dead: Array[String] = []
	for entry in buttons:
		var button: Button = entry as Button
		if button == null or button.disabled or _is_internal_button(button):
			continue
		enabled_count += 1
		if button.pressed.get_connections().is_empty():
			dead.append(str(button.name))
	_check(dead.is_empty(), "%s: cero botones habilitados sin conexión (%d habilitados)" % [label, enabled_count], "muertos=%s" % str(dead))


func _label_texts(root: Node) -> Array:
	var out: Array = []
	_collect_labels(root, out)
	return out


func _collect_labels(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Label:
		out.append((root as Label).text)
	for child in root.get_children():
		_collect_labels(child, out)


func _press(button_name: String, scope: Node = null) -> bool:
	var search_root: Node = scope if scope != null else _ui.get_current_screen()
	var node: Node = _find_node(search_root, button_name)
	if node == null:
		_check(false, "botón no encontrado: %s" % button_name)
		return false
	if not (node is Button):
		_check(false, "nodo %s no es Button" % button_name)
		return false
	var button: Button = node as Button
	if button.disabled:
		_check(false, "botón deshabilitado: %s" % button_name)
		return false
	if button.pressed.get_connections().is_empty():
		_check(false, "botón sin conexión pressed: %s" % button_name)
		return false
	_log("press " + button_name)
	button.pressed.emit()
	await _settle(4)
	return true


func _assert_in_viewport(node: Node, label: String) -> void:
	if node == null or not (node is Control):
		_check(false, "viewport: nodo %s ausente" % label)
		return
	var c: Control = node as Control
	var in_tree_visible: bool = c.is_visible_in_tree()
	var rect: Rect2 = c.get_global_rect()
	var inside: bool = rect.position.x >= -1.0 and rect.position.y >= -1.0 and rect.end.x <= float(RESOLUTION.x) + 1.0 and rect.end.y <= float(RESOLUTION.y) + 1.0
	_check(in_tree_visible and inside and rect.size.x > 4.0 and rect.size.y > 4.0, "viewport: %s visible y dentro de 1920×1080 (rect=%s%s)" % [label, str(rect), "" if in_tree_visible else ", oculto"])


func _capture(filename: String, description: String) -> void:
	await _settle(3)
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	if image == null:
		_check(false, "captura %s sin imagen" % filename)
		return
	if image.get_width() != RESOLUTION.x or image.get_height() != RESOLUTION.y:
		_check(false, "captura %s con tamaño %dx%d (se exige 1920×1080)" % [filename, image.get_width(), image.get_height()])
		return
	var path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + filename)
	var err: int = image.save_png(path)
	if err != OK:
		_check(false, "no se pudo guardar %s (%s)" % [filename, error_string(err)])
		return
	_passed += 1
	_captures.append(filename)
	_descriptions[filename] = description
	print("  CAPTURE: %s (%dx%d)" % [filename, image.get_width(), image.get_height()])


func _write_manifests() -> void:
	var entries: Array = []
	var sums: Array = []
	for fname_value in _captures:
		var fname: String = str(fname_value)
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
	var utc_now: String = Time.get_datetime_string_from_system(true) + "Z"
	var manifest: Dictionary = {
		"phase": "R7",
		"test": "r7_advisor_ui_smoke",
		"captured_by": "tests/r7/r7_advisor_ui_smoke.gd (SubViewport 1920×1080 del árbol real de escena y autoloads)",
		"campaign": "dos_coronas_1337 / france / seed 1337 / dificultad principiante",
		"portrait_mapping": "content/tsb/data/court_portraits.json → facción del jugador + primera coincidencia consejero/dama (fallback CourtPortraitMap)",
		"timestamp_utc": utc_now,
		"count": entries.size(),
		"screenshots": entries,
	}
	var manifest_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "advisor_capture_manifest.json")
	var mf: FileAccess = FileAccess.open(manifest_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	var sums_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "advisor_SHA256SUMS")
	var sf: FileAccess = FileAccess.open(sums_path, FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(sums) + "\n")
		sf.close()
	_metrics["test"] = "r7_advisor_ui_smoke"
	_metrics["timestamp_utc"] = utc_now
	_metrics["passed"] = _passed
	_metrics["failed"] = _failed
	_metrics["captures"] = _captures.size()
	_metrics["failures"] = _failures
	var metrics_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "advisor_ui_metrics.json")
	var mf2: FileAccess = FileAccess.open(metrics_path, FileAccess.WRITE)
	if mf2 != null:
		mf2.store_string(JSON.stringify(_metrics, "  ") + "\n")
		mf2.close()
	print("[R7_ADVISOR_UI] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
