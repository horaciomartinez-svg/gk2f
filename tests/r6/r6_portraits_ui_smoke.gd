extends Node
## R6 §10 — UI smoke de retratos de corte en modo GUI (SubViewport 1920×1080,
## escena real `scenes/main.tscn` + autoloads reales, sin mocks de pantalla).
##
## Uso (GUI, render real):
##   python C:\Proyectos\gk2f_r3_evidence\run_godot.py --mode gui \
##     --log docs/qa/evidence/r6/portraits_ui_smoke.log --timeout 540 \
##     '--arg=res://tests/r6/r6_portraits_ui_smoke.tscn'
##
## Recorre y captura (docs/qa/evidence/r6/portraits_*.png):
##   - Familia → Árbol (TSB del gobernante + pool para cónyuge, heredero, hijos,
##     parientes y cortesanos), Matrimonio y Educación (suitor/hijo con retrato).
##   - Gobernadores (candidatos, selección y gobernador asignado con retrato).
##   - Comandantes (ejército con TSB del gobernante por defecto, candidatos con
##     pool, asignación de comandante con pool).
##   - Diplomacia (soberano TSB de la Casa + cónyuge/heredero con pool; Francia
##     y otra Casa, Inglaterra).
##   - Ejércitos (comandante asignado con retrato y nombre).
##   - Muestra R1 (Aragón, sin campaña): árbol con retratos y fallback seguro.
## Comprueba en cada pantalla que no hay nodos `PortraitInitials` /
## `PortraitPlaceholder` y que cada marco de personaje tiene textura + ruta real.
## Salida: PASS/FAIL, resumen, `portraits_capture_manifest.json` y
## `portraits_SHA256SUMS`.

const Portraits := preload("res://ui/court_portrait_map.gd")
const RESOLUTION := Vector2i(1920, 1080)
const EVIDENCE_DIR := "res://docs/qa/evidence/r6/"
const MIN_CAPTURES: Array = [
	"portraits_familia_arbol.png",
	"portraits_familia_matrimonio.png",
	"portraits_familia_educar.png",
	"portraits_gobernadores.png",
	"portraits_gobernadores_seleccion.png",
	"portraits_gobernadores_asignado.png",
	"portraits_comandantes.png",
	"portraits_comandantes_seleccion.png",
	"portraits_comandantes_asignado.png",
	"portraits_diplomacia_resumen.png",
	"portraits_diplomacia_casa.png",
	"portraits_ejercitos.png",
	"portraits_muestra_r1_consejo.png",
	"portraits_muestra_r1_familia.png",
]

var _viewport: SubViewport
var _scene: Control
var _ui: UIManager
var _engine: TurnEngine
var _state: GameState
var _save: SaveManager
var _mil: MilitarySystem
var _fam: FamilySystem
var _dip: DiplomacySystem
var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _captures: Array[String] = []
var _descriptions: Dictionary = {}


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
	if _ui == null or _engine == null or _state == null or _save == null or _mil == null or _fam == null or _dip == null:
		print("GK2F_R6_PORTRAITS_UI_SMOKE_FAIL: autoloads ausentes")
		get_tree().quit(1)
		return
	_save.clear_all_saves()
	Portraits.reload()
	_viewport = SubViewport.new()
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
	_log("R6 PORTRAITS UI SMOKE start; viewport=%s screen=%s" % [str(_viewport.get_texture().get_size()), _ui.get_current_screen_id()])

	# Campaña Francia 1337 (misma semilla que los smokes R4/R5).
	_engine.start_new_game("france", 1337, "principiante")
	await _settle(4)
	_ui.enter_game()
	_check(_state.is_campaign and _state.player_faction == "france", "campaña Francia 1337 iniciada")
	_check(_ui.in_game, "UI en partida (HUD activo)")

	# =====================================================================
	# 1. Familia → Árbol: TSB del gobernante + pool para el resto
	# =====================================================================
	_ui.go_to("family", {"tab": "tree"})
	await _settle(4)
	_check_screen("family")
	_check_eq(str(_ui.get_current_screen().call("get_active_tab")), "tree", "Familia abre en la pestaña Árbol")
	var ruler_tex: TextureRect = _find_node(_ui.get_current_screen(), "RulerPortrait") as TextureRect
	_check(ruler_tex != null and ruler_tex.texture != null and ruler_tex.is_visible_in_tree(), "árbol: RulerPortrait con textura TSB visible")
	_check(ruler_tex != null and ruler_tex.texture != null and ruler_tex.texture.get_width() == 256 and ruler_tex.texture.get_height() == 256, "árbol: retrato TSB del gobernante 256×256 (conservado)")
	_check_not_initials(_ui.get_current_screen(), "árbol de familia")
	var expected_tree: Dictionary = {
		"SpousePortraitFrame": "dama",
		"HeirPortraitFrame": "heredera",
		"ChildPortrait_france_child_1": "heredera",
		"ChildPortrait_france_child_2": "nino",
		"RelativePortrait_france_rel_1": "noble_hombre",
		"CourtierPortrait_france_courtier_1": "noble_hombre",
		"CourtierPortrait_france_courtier_2": "noble_hombre",
	}
	var tree_frames: Array = []
	_collect_frames(_ui.get_current_screen(), tree_frames)
	_check(tree_frames.size() >= expected_tree.size(), "árbol: %d marcos de retrato del pool para personajes no gobernantes" % tree_frames.size())
	for frame_name_value in expected_tree.keys():
		var frame_name: String = str(frame_name_value)
		var expected_role: String = str(expected_tree[frame_name_value])
		var frame: PanelContainer = _find_node(_ui.get_current_screen(), frame_name) as PanelContainer
		_check(frame != null, "árbol: marco %s presente" % frame_name)
		if frame == null:
			continue
		_check(_pool_frame_ok(frame, expected_role, "france"), "árbol: %s = retrato del pool %s con textura real" % [frame_name, expected_role], _frame_debug(frame))
		_check(frame.custom_minimum_size.x >= 96.0 and frame.custom_minimum_size.y >= 96.0, "árbol: %s mide 96–160 px (%s)" % [frame_name, str(frame.custom_minimum_size)])
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "RulerPortrait"), "RulerPortrait del árbol")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "SuccessionLabel"), "SuccessionLabel del árbol")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "SpousePortraitFrame"), "SpousePortraitFrame del árbol")
	_assert_in_viewport(_find_node(_ui.get_current_screen(), "HeirPortraitFrame"), "HeirPortraitFrame del árbol")
	_check(_find_node(_ui.get_current_screen(), "SpouseNameLabel") != null and _find_node(_ui.get_current_screen(), "HeirNameLabel") != null, "árbol: SpouseNameLabel/HeirNameLabel conservados")
	await _capture("portraits_familia_arbol.png", "Familia → Árbol: retrato TSB de Felipe VI (256×256) + retratos del pool para cónyuge (Juana de Borgoña, dama), heredera Juana (heredera), hijo Juan (nino), pariente Carlos (noble) y cortesanos Godofredo y Mateo (noble); sin iniciales")

	# =====================================================================
	# 2. Familia → Matrimonio y Educación: botones con retrato del pool
	# =====================================================================
	_ui.go_to("family", {"tab": "marriage"})
	await _settle(4)
	_check_eq(str(_ui.get_current_screen().call("get_active_tab")), "marriage", "Familia abre en la pestaña Matrimonio")
	_check_not_initials(_ui.get_current_screen(), "Familia → Matrimonio")
	var marriage_child_frame: PanelContainer = _find_node(_ui.get_current_screen(), "MarriageChild_france_child_1_Portrait") as PanelContainer
	_check(marriage_child_frame != null and _pool_frame_ok(marriage_child_frame, "heredera", "france"), "matrimonio: Juana casadera con retrato del pool (heredera)", _frame_debug(marriage_child_frame))
	_check(_find_node(_ui.get_current_screen(), "MarriageChild_france_child_1_Button") != null, "matrimonio: botón MarriageChild_france_child_1_Button conservado")
	await _capture("portraits_familia_matrimonio.png", "Familia → Matrimonio: Juana (18) casadera con retrato del pool (heredera) junto a su botón; 13 Casas objetivo y previsión de aceptación (conservadas)")

	_ui.go_to("family", {"tab": "educate"})
	await _settle(4)
	_check_eq(str(_ui.get_current_screen().call("get_active_tab")), "educate", "Familia abre en la pestaña Educación")
	_check_not_initials(_ui.get_current_screen(), "Familia → Educación")
	var educate_child_frame: PanelContainer = _find_node(_ui.get_current_screen(), "EducateChild_france_child_2_Portrait") as PanelContainer
	_check(educate_child_frame != null and _pool_frame_ok(educate_child_frame, "nino", "france"), "educación: Juan (12) menor con retrato del pool (nino)", _frame_debug(educate_child_frame))
	_check(_find_node(_ui.get_current_screen(), "EducateChild_france_child_2_Button") != null, "educación: botón EducateChild_france_child_2_Button conservado")
	await _capture("portraits_familia_educar.png", "Familia → Educación: Juan (12) menor con retrato del pool (nino); 3 formaciones disponibles y ficha de educación")

	# =====================================================================
	# 3. Gobernadores: candidatos, selección y gobernador asignado
	# =====================================================================
	_ui.go_to("governors", {"tab": "governors"})
	await _settle(4)
	_check_screen("governors")
	_check_eq(str(_ui.get_current_screen().call("get_active_tab")), "governors", "Gobernadores abre en la pestaña Gobernadores")
	_check_not_initials(_ui.get_current_screen(), "Gobernadores")
	var gov_candidates: Array = _dip.get_governor_candidates("france")
	_check_eq(gov_candidates.size(), 5, "gobernadores: 5 candidatos adultos libres (cónyuge, hija, pariente y 2 cortesanos)")
	var gov_frames_ok: int = 0
	for candidate_value in gov_candidates:
		if typeof(candidate_value) != TYPE_DICTIONARY:
			continue
		var cid: String = str((candidate_value as Dictionary).get("id", ""))
		var cand_frame: PanelContainer = _find_node(_ui.get_current_screen(), "GovCandidate_%s_Portrait" % cid) as PanelContainer
		var role: String = "dama" if str((candidate_value as Dictionary).get("gender", "male")) == "female" else "noble_hombre"
		if cand_frame != null and _pool_frame_ok(cand_frame, role, "france") and _find_node(_ui.get_current_screen(), "GovCandidate_%s_Button" % cid) != null:
			gov_frames_ok += 1
	_check_eq(gov_frames_ok, gov_candidates.size(), "gobernadores: los 5 candidatos tienen retrato del pool (gobernador varón -> noble, mujer -> dama) junto a su botón")
	await _capture("portraits_gobernadores.png", "Gobernadores y comandantes → Gobernadores: candidatos con retrato del pool (Juana dama; Godofredo, Mateo, Carlos y Juana de Borgoña noble/dama), regiones gobernables y producción")

	await _press("GovCandidate_france_courtier_1_Button")
	await _settle(3)
	_check_screen("governors")
	var gov_selected_frame: PanelContainer = _find_node(_ui.get_current_screen(), "GovSelectedPortrait") as PanelContainer
	_check(gov_selected_frame != null and _pool_frame_ok(gov_selected_frame, "noble_hombre", "france"), "gobernadores: candidato seleccionado Godofredo con retrato del pool (noble)", _frame_debug(gov_selected_frame))
	_check_text_contains("GovSelectedCandidate", "Godofredo de Charny", "gobernadores: GovSelectedCandidate conserva el texto del candidato")
	_check_not_initials(_ui.get_current_screen(), "Gobernadores (selección)")
	await _capture("portraits_gobernadores_seleccion.png", "Gobernadores → candidato Godofredo de Charny seleccionado: retrato del pool (noble_hombre) en la ficha de selección y en la lista de candidatos")

	await _press("GovRegion_region_normandia_Button")
	await _settle(3)
	await _press("AssignGovernorButton")
	await _settle(4)
	_check_screen("governors")
	_check_eq(str(_dip.get_governor_name("region_normandia")), "Godofredo de Charny", "gobernadores: Godofredo asignado a Normandía")
	var gov_current_frame: PanelContainer = _find_node(_ui.get_current_screen(), "GovCurrentPortrait_region_normandia") as PanelContainer
	_check(gov_current_frame != null and _pool_frame_ok(gov_current_frame, "noble_hombre", "france"), "gobernadores: gobernador activo en el resumen con retrato del pool (noble)", _frame_debug(gov_current_frame))
	var gov_region_frame: PanelContainer = _find_node(_ui.get_current_screen(), "GovRegion_region_normandia_Portrait") as PanelContainer
	_check(gov_region_frame != null and _pool_frame_ok(gov_region_frame, "noble_hombre", "france"), "gobernadores: región con gobernador muestra su retrato en la fila", _frame_debug(gov_region_frame))
	_check(_find_node(_ui.get_current_screen(), "GovCurrent_region_normandia") != null, "gobernadores: GovCurrent_region_normandia (Label) conservado")
	_check_not_initials(_ui.get_current_screen(), "Gobernadores (asignado)")
	await _capture("portraits_gobernadores_asignado.png", "Gobernadores → Normandía con gobernador Godofredo de Charny: retrato del pool (noble_hombre) en la lista de regiones y en el resumen de gobernadores activos (+10 % de producción)")

	# =====================================================================
	# 4. Comandantes: TSB del gobernante por defecto + pool para candidatos
	# =====================================================================
	var spawn: Dictionary = _mil.spawn_army("france", "region_normandia", ["militia_spearman"])
	_check(bool(spawn.get("ok", false)), "comandantes: fixture army_1 en Normandía (1 milicia)")
	_ui.go_to("governors", {"tab": "commanders"})
	await _settle(4)
	_check_eq(str(_ui.get_current_screen().call("get_active_tab")), "commanders", "Gobernadores abre en la pestaña Comandantes")
	_check_not_initials(_ui.get_current_screen(), "Comandantes")
	var army_frame: PanelContainer = _find_node(_ui.get_current_screen(), "CmdArmy_army_1_Portrait") as PanelContainer
	_check(army_frame != null and _tsb_frame_ok(army_frame, "philippe_vi_de_valois"), "comandantes: ejército sin asignar muestra el retrato TSB del gobernante (Philippe VI)", _frame_debug(army_frame))
	_check(_find_node(_ui.get_current_screen(), "CmdArmy_army_1_Button") != null, "comandantes: botón CmdArmy_army_1_Button conservado")
	var cmd_selected_army_frame: PanelContainer = _find_node(_ui.get_current_screen(), "CmdSelectedArmyPortrait") as PanelContainer
	_check(cmd_selected_army_frame != null and _tsb_frame_ok(cmd_selected_army_frame, "philippe_vi_de_valois"), "comandantes: ficha del ejército seleccionado con retrato TSB del gobernante", _frame_debug(cmd_selected_army_frame))
	var cmd_candidates: Array = _dip.get_commander_candidates("france")
	_check(cmd_candidates.size() >= 3, "comandantes: candidatos libres (%d)" % cmd_candidates.size())
	var cmd_frames_ok: int = 0
	for candidate_value in cmd_candidates:
		if typeof(candidate_value) != TYPE_DICTIONARY:
			continue
		var cand: Dictionary = candidate_value
		var cid: String = str(cand.get("id", ""))
		var cand_frame: PanelContainer = _find_node(_ui.get_current_screen(), "CmdCandidate_%s_Portrait" % cid) as PanelContainer
		var expected_role: String = _expected_commander_role(cand)
		if cand_frame != null and _pool_frame_ok(cand_frame, expected_role, "france") and _find_node(_ui.get_current_screen(), "CmdCandidate_%s_Button" % cid) != null:
			cmd_frames_ok += 1
	_check_eq(cmd_frames_ok, cmd_candidates.size(), "comandantes: los %d candidatos tienen retrato del pool militar (general_veteran/general_joven/capitan; mujer -> dama)" % cmd_candidates.size())
	var mateo_frame: PanelContainer = _find_node(_ui.get_current_screen(), "CmdCandidate_france_courtier_2_Portrait") as PanelContainer
	_check(mateo_frame != null and _pool_frame_ok(mateo_frame, "capitan", "france"), "comandantes: Mateo de Montmorency (35) -> capitan del pool", _frame_debug(mateo_frame))
	await _capture("portraits_comandantes.png", "Gobernadores y comandantes → Comandantes: army_1 con retrato TSB del gobernante (comandante por defecto) y candidatos con retrato del pool (Mateo capitan, Juana dama, Carlos capitan)")

	await _press("CmdCandidate_france_courtier_2_Button")
	await _settle(3)
	_check_screen("governors")
	var cmd_selected_frame: PanelContainer = _find_node(_ui.get_current_screen(), "CmdSelectedCandidatePortrait") as PanelContainer
	_check(cmd_selected_frame != null and _pool_frame_ok(cmd_selected_frame, "capitan", "france"), "comandantes: candidato seleccionado Mateo con retrato del pool (capitan)", _frame_debug(cmd_selected_frame))
	_check_text_contains("CmdSelectedCandidate", "Mateo de Montmorency", "comandantes: CmdSelectedCandidate conserva el texto del candidato")
	_check_not_initials(_ui.get_current_screen(), "Comandantes (selección)")
	await _capture("portraits_comandantes_seleccion.png", "Comandantes → Mateo de Montmorency seleccionado: retrato del pool (capitan) en la ficha de selección y en la lista de candidatos")

	await _press("AssignCommanderButton")
	await _settle(4)
	_check_screen("governors")
	var assignment: Dictionary = _dip.get_commander_assignment("army_1")
	_check_eq(str(assignment.get("name", "")), "Mateo de Montmorency", "comandantes: Mateo asignado a army_1")
	var assigned_army_frame: PanelContainer = _find_node(_ui.get_current_screen(), "CmdArmy_army_1_Portrait") as PanelContainer
	_check(assigned_army_frame != null and _pool_frame_ok(assigned_army_frame, "capitan", "france"), "comandantes: army_1 con comandante asignado muestra el retrato del pool (capitan)", _frame_debug(assigned_army_frame))
	_check_not_initials(_ui.get_current_screen(), "Comandantes (asignado)")
	await _capture("portraits_comandantes_asignado.png", "Comandantes → army_1 con Mateo de Montmorency asignado: retrato del pool (capitan) en la fila del ejército y en la ficha de selección; poder actualizado")

	# =====================================================================
	# 5. Diplomacia: soberano TSB de la Casa + cónyuge/heredero con pool
	# =====================================================================
	_ui.go_to("diplomacy", {"tab": "treaties"})
	await _settle(4)
	_check_screen("diplomacy")
	_check(_find_node(_ui.get_current_screen(), "HousePortraitPanel") != null, "diplomacia: HousePortraitPanel presente")
	_check_not_initials(_ui.get_current_screen(), "Diplomacia (Francia)")
	var fr_ruler_tex: TextureRect = _find_node(_ui.get_current_screen(), "PortraitTexture") as TextureRect
	_check(fr_ruler_tex != null and fr_ruler_tex.texture != null and fr_ruler_tex.texture.get_width() == 256, "diplomacia: retrato TSB 256×256 del soberano de Francia (Felipe VI) conservado")
	var fr_spouse_frame: PanelContainer = _find_node(_ui.get_current_screen(), "HouseSpousePortrait") as PanelContainer
	_check(fr_spouse_frame != null and _pool_frame_ok(fr_spouse_frame, "dama", "france"), "diplomacia: cónyuge de Francia (Juana de Borgoña, 40) con retrato del pool (dama)", _frame_debug(fr_spouse_frame))
	var fr_heir_frame: PanelContainer = _find_node(_ui.get_current_screen(), "HouseHeirPortrait") as PanelContainer
	_check(fr_heir_frame != null and _pool_frame_ok(fr_heir_frame, "heredera", "france"), "diplomacia: heredera de Francia (Juana, 18) con retrato del pool (heredera)", _frame_debug(fr_heir_frame))
	await _capture("portraits_diplomacia_resumen.png", "Diplomacia → Resumen: Casa de Francia con retrato TSB de Felipe VI (256×256) y retratos del pool para cónyuge Juana de Borgoña (dama) y heredera Juana (heredera); relaciones y tratados")

	_ui.go_to("diplomacy", {"tab": "alliance", "target": "england"})
	await _settle(4)
	_check_screen("diplomacy")
	_check_eq(str(_ui.get_current_screen().get("_selected_target")), "england", "diplomacia: Casa objetivo Inglaterra seleccionada")
	_check_not_initials(_ui.get_current_screen(), "Diplomacia (Inglaterra)")
	var en_ruler_frame: PanelContainer = _find_node(_ui.get_current_screen(), "HouseRulerPortraitFrame") as PanelContainer
	_check(en_ruler_frame != null and _tsb_frame_ok(en_ruler_frame, "edward_iii_plantagenet"), "diplomacia: soberano de Inglaterra (Eduardo III) con retrato TSB conservado", _frame_debug(en_ruler_frame))
	var en_spouse_frame: PanelContainer = _find_node(_ui.get_current_screen(), "HouseSpousePortrait") as PanelContainer
	_check(en_spouse_frame != null and _pool_frame_ok(en_spouse_frame, "cortesana_joven", "england"), "diplomacia: cónyuge de Inglaterra (Felipa de Henao, 27) con retrato del pool (cortesana_joven)", _frame_debug(en_spouse_frame))
	var en_heir_frame: PanelContainer = _find_node(_ui.get_current_screen(), "HouseHeirPortrait") as PanelContainer
	_check(en_heir_frame != null and _pool_frame_ok(en_heir_frame, "nino", "england"), "diplomacia: heredero de Inglaterra (Eduardo, 9) con retrato del pool (nino)", _frame_debug(en_heir_frame))
	await _capture("portraits_diplomacia_casa.png", "Diplomacia → Alianza con Inglaterra: Casa de Inglaterra con retrato TSB de Eduardo III y retratos del pool para cónyuge Felipa de Henao (cortesana_joven) y heredero Eduardo (nino)")

	# =====================================================================
	# 6. Ejércitos: comandante asignado con retrato + nombre
	# =====================================================================
	_ui.go_to("armies")
	await _settle(4)
	_check_screen("armies")
	_check_not_initials(_ui.get_current_screen(), "Ejércitos")
	var army_cmd_row: HBoxContainer = _find_node(_ui.get_current_screen(), "ArmyCommanderRow_army_1") as HBoxContainer
	_check(army_cmd_row != null, "ejércitos: ArmyCommanderRow_army_1 presente")
	var army_cmd_frame: PanelContainer = _find_node(_ui.get_current_screen(), "ArmyCommanderPortrait_army_1") as PanelContainer
	_check(army_cmd_frame != null and _pool_frame_ok(army_cmd_frame, "capitan", "france"), "ejércitos: comandante asignado Mateo con retrato del pool (capitan)", _frame_debug(army_cmd_frame))
	var army_cmd_label: Label = _find_node(_ui.get_current_screen(), "ArmyCommanderLabel_army_1") as Label
	_check(army_cmd_label != null and army_cmd_label.text == _mil.text("military.commander_line", {"name": "Mateo de Montmorency", "command": 60}), "ejércitos: ArmyCommanderLabel con «Comandante: Mateo de Montmorency · Mando 60»", army_cmd_label.text if army_cmd_label != null else "<ausente>")
	await _capture("portraits_ejercitos.png", "Ejércitos → army_1: comandante Mateo de Montmorency con retrato del pool (capitan) y línea «Comandante: Mateo de Montmorency · Mando 60»; unidades y guarniciones")

	# =====================================================================
	# 7. Muestra R1 (sin facción de campaña): árbol con retratos y fallback
	# =====================================================================
	_engine.start_new_game("francia", 1337, "principiante")
	await _settle(4)
	_check(_state.has_game and not _state.is_campaign, "muestra R1: partida de muestra sin campaña activa")
	_check(_state.player_faction == "francia", "muestra R1: facción de la muestra = francia (sin facción de campaña)")
	# Consejo (pantalla alcanzable en la muestra R1): sigue funcionando y sin iniciales.
	_ui.go_to("council", {"ministry": "family"})
	await _settle(4)
	_check_screen("council")
	_check_not_initials(_ui.get_current_screen(), "muestra R1 → Consejo")
	var r1_council_action: Button = _find_node(_ui.get_current_screen(), "Action_family_tree_Button") as Button
	_check(r1_council_action != null and r1_council_action.disabled, "muestra R1: acción de árbol deshabilitada (Solo campaña Dos Coronas), como en R4")
	await _capture("portraits_muestra_r1_consejo.png", "Muestra R1 (sin campaña): Consejo → Familia con las 3 acciones deshabilitadas («Solo campaña Dos Coronas»), sin iniciales y con el Consejero de Familia")
	# Árbol de la muestra R1: sin dinastía de campaña, el gobernante cae al pool
	# de respaldo (facción desconocida -> france, varón -> noble_hombre), nunca a
	# iniciales, y la pantalla no falla.
	_ui.go_to("family", {"tab": "tree"})
	await _settle(4)
	_check_screen("family")
	_check_not_initials(_ui.get_current_screen(), "muestra R1 → Familia")
	var r1_ruler_tex: TextureRect = _find_node(_ui.get_current_screen(), "RulerPortrait") as TextureRect
	_check(r1_ruler_tex != null and r1_ruler_tex.texture != null and r1_ruler_tex.texture.get_width() == 256, "muestra R1: RulerPortrait presente con textura de respaldo del pool (sin TSB ni iniciales)")
	var r1_info: Dictionary = Portraits.resolve_info("francia", {}, "ruler")
	_check(str(r1_info.get("faction", "")) == "france" and str(r1_info.get("pool_role", "")) == "noble_hombre" and _real_file(str(r1_info.get("path", ""))), "muestra R1: facción 'francia' sin mapeo cae a france/noble_hombre con PNG real")
	var r1_fallback_empty: Texture2D = Portraits.portrait_for("", {})
	_check(r1_fallback_empty != null, "muestra R1: helper con facción/personaje vacíos devuelve textura de respaldo sin crashear")
	var r1_fallback_frame: PanelContainer = Portraits.make_portrait_frame("", {}, "", 96, "QaR1Fallback", "PortraitTexture", "")
	var r1_fallback_rect: TextureRect = r1_fallback_frame.get_node_or_null("PortraitTexture") as TextureRect
	_check(r1_fallback_rect != null and r1_fallback_rect.texture != null and r1_fallback_frame.find_child("PortraitInitials", true, false) == null, "muestra R1: marco de respaldo con textura y sin iniciales")
	r1_fallback_frame.free()
	await _capture("portraits_muestra_r1_familia.png", "Muestra R1 (sin campaña): árbol de familia sin dinastía de campaña; el marco del gobernante usa el retrato de respaldo del pool (france/noble_hombre) en lugar de iniciales; la pantalla no falla")

	# =====================================================================
	# Cierre: manifest, SHA256, capturas mínimas
	# =====================================================================
	_write_manifests()
	_check(FileAccess.file_exists(EVIDENCE_DIR + "portraits_capture_manifest.json"), "portraits_capture_manifest.json escrito")
	_check(FileAccess.file_exists(EVIDENCE_DIR + "portraits_SHA256SUMS"), "portraits_SHA256SUMS escrito")
	_check(_captures.size() >= MIN_CAPTURES.size(), "UI smoke R6 con al menos %d capturas (%d)" % [MIN_CAPTURES.size(), _captures.size()])
	for fname_value in MIN_CAPTURES:
		_check(_captures.has(str(fname_value)), "captura mínima presente: %s" % str(fname_value))
	_save.clear_all_saves()
	await _settle(4)
	print("")
	print("=== R6 PORTRAITS UI SMOKE SUMMARY ===")
	print("PASS=%d FAIL=%d CAPTURES=%d" % [_passed, _failed, _captures.size()])
	if _failed > 0:
		for failure in _failures:
			print("FAILED: " + failure)
		print("GK2F_R6_PORTRAITS_UI_SMOKE_FAILED")
		get_tree().quit(1)
		return
	print("GK2F_R6_PORTRAITS_UI_SMOKE_OK captures=%d" % _captures.size())
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Comprobaciones
# ---------------------------------------------------------------------------

func _frame_debug(frame: PanelContainer) -> String:
	if frame == null:
		return "marco ausente"
	return "role=%s faction=%s path=%s" % [str(frame.get_meta("court_pool_role", "")), str(frame.get_meta("court_portrait_faction", "")), str(frame.get_meta("court_portrait_path", ""))]


func _frame_texture(frame: PanelContainer) -> TextureRect:
	if frame == null:
		return null
	return frame.find_child("PortraitTexture", true, false) as TextureRect


func _pool_frame_ok(frame: PanelContainer, expected_role: String, expected_faction: String) -> bool:
	if frame == null:
		return false
	var rect: TextureRect = _frame_texture(frame)
	if rect == null or rect.texture == null:
		return false
	var path: String = str(frame.get_meta("court_portrait_path", ""))
	return str(frame.get_meta("court_pool_role", "")) == expected_role and str(frame.get_meta("court_portrait_faction", "")) == expected_faction and path == Portraits.asset_path(expected_faction, expected_role) and FileAccess.file_exists(path)


func _tsb_frame_ok(frame: PanelContainer, path_fragment: String) -> bool:
	if frame == null:
		return false
	var rect: TextureRect = _frame_texture(frame)
	if rect == null or rect.texture == null:
		return false
	var path: String = str(frame.get_meta("court_portrait_path", ""))
	return path.contains(path_fragment) and FileAccess.file_exists(path)


func _expected_commander_role(person: Dictionary) -> String:
	var gender: String = str(person.get("gender", "male"))
	var age: int = int(person.get("age", -1))
	if gender == "female":
		return "dama"
	if age >= 0 and age >= 45:
		return "general_veteran"
	if age >= 0 and age <= 34:
		return "general_joven"
	return "capitan"


func _collect_frames(root: Node, out: Array) -> void:
	if root == null:
		return
	if root.has_meta("court_portrait_path") and root is PanelContainer:
		out.append(root)
	for child in root.get_children():
		_collect_frames(child, out)


func _check_not_initials(scope: Node, label: String) -> void:
	_check(_find_node(scope, "PortraitInitials") == null, "%s: sin nodo PortraitInitials" % label)
	_check(_find_node(scope, "PortraitPlaceholder") == null, "%s: sin nodo PortraitPlaceholder" % label)
	var labels: Array = []
	_collect_labels(scope, labels)
	var bad: Array[String] = []
	for value in labels:
		var text: String = str(value).strip_edges()
		if text == "FV" or text == "J" or text == "JB" or text == "FP" or text == "JM":
			bad.append(text)
	_check(bad.is_empty(), "%s: sin etiquetas de iniciales visibles" % label, str(bad))


func _collect_labels(root: Node, out: Array) -> void:
	if root == null:
		return
	if root is Label and (root as Label).is_visible_in_tree():
		out.append((root as Label).text)
	for child in root.get_children():
		_collect_labels(child, out)


# ---------------------------------------------------------------------------
# Helpers de captura / escena
# ---------------------------------------------------------------------------

func _settle(frames: int = 3) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _log(message: String) -> void:
	print("[R6_PORTRAITS_UI] " + message)


func _real_file(path: String) -> bool:
	return path != "" and FileAccess.file_exists(path)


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


func _check_text_contains(node_name: String, needle: String, message: String) -> void:
	var node: Label = _find_node(_ui.get_current_screen(), node_name) as Label
	_check(node != null and node.text.contains(needle), message, ("nodo=%s texto=%s" % [str(node != null), (node.text if node != null else "<ausente>")]))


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
	await _settle(3)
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
	var local_now: String = Time.get_datetime_string_from_system(false)
	var manifest: Dictionary = {
		"phase": "R6",
		"test": "r6_portraits_ui_smoke",
		"captured_by": "tests/r6/r6_portraits_ui_smoke.gd (SubViewport 1920×1080 del árbol real de escena y autoloads)",
		"campaign": "dos_coronas_1337 / france / seed 1337 + muestra R1 aragon",
		"mapping": "content/tsb/data/court_portraits.json",
		"timestamp_utc": utc_now,
		"timestamp_local": local_now,
		"count": entries.size(),
		"screenshots": entries,
	}
	var manifest_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "portraits_capture_manifest.json")
	var mf: FileAccess = FileAccess.open(manifest_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	var sums_path: String = ProjectSettings.globalize_path(EVIDENCE_DIR + "portraits_SHA256SUMS")
	var sf: FileAccess = FileAccess.open(sums_path, FileAccess.WRITE)
	if sf != null:
		sf.store_string("\n".join(sums) + "\n")
		sf.close()
	print("[R6_PORTRAITS_UI] manifest: %d captures; UTC=%s" % [entries.size(), utc_now])
