extends RefCounted
## R7 §2 — Consejero estilo GK2: lógica de propuestas accionables (sin nodos).
##
## `build_proposal(area)` devuelve la propuesta concreta y determinista para el
## estado actual y `execute(area)` la ejecuta con las MISMAS APIs que usan los
## ministerios (Family.educate / Diplomacy.propose_alliance|accept_offer /
## Economy.send_expedition / Military.recruit): mismo gating de PG/orden/oro.
## La UI (ui/r7_advisor_ui.gd) solo pinta el diccionario y llama a execute().
##
## Dificultad (R7 §2, documentado): en `principiante` el botón «Hacerlo» ejecuta
## directamente; en dificultades superiores el Consejero solo aconseja (el botón
## se deshabilita y execute() devuelve `advisor_advice_only` sin tocar estado).
##
## Áreas y candidato determinista:
##   family    -> hijo menor educable (heredero primero si es menor de edad); la
##                mejor educación por `command_bonus` (empate: id alfabético).
##   diplomacy -> oferta de alianza pendiente del jugador (si la hay) o la Casa
##                con mejor relación que acepte una alianza (evaluate_alliance).
##   economy   -> expedición desde el mercado propio al destino con mayor
##                beneficio esperado (get_best_trade) con 2 mercaderes y 500 oro.
##   military  -> recluta el batallón de mayor factor asequible (tope 300 oro)
##                en la región con hueco y guarnición más débil (capital primero).

const Portraits := preload("res://ui/court_portrait_map.gd")

const AREA_ORDER := ["family", "diplomacy", "economy", "military"]
const AREA_LABEL := {"family": "Familia", "diplomacy": "Diplomacia", "economy": "Economía", "military": "Militar"}
const AREA_EYEBROW := {
	"family": "Familia y educación",
	"diplomacy": "Diplomacia y alianzas",
	"economy": "Economía y expediciones",
	"military": "Militar y reclutamiento",
}
const DIRECT_DIFFICULTY := "principiante"
const BUTTON_TEXT := "Hacerlo"
const EXPEDITION_MAX_MERCHANTS := 2
const EXPEDITION_MAX_CAPITAL := 500
const RECRUIT_MAX_GOLD := 300
const EDUCATE_ORDER_PREFIX := "family_educate:"
const EDUCATION_PHRASE := {
	"marcial": "el arte militar",
	"cortesana": "la corte",
	"eclesiastica": "la Iglesia",
}
const ADVISOR_POOL_ROLES := ["consejero", "dama"]

## Nodo-árbol desde el que resolver los autoloads (`/root/State`, ...). Las
## pantallas pasan `self`/`ui`; los tests headless pasan `root`. Se guarda como
## último host válido para llamadas auxiliares sin host explícito.
static var _active_host: Node = null


# ---------------------------------------------------------------------------
# Autoloads (accesibles también desde tests headless sin escena)
# ---------------------------------------------------------------------------

## Registra el nodo-árbol para resolver autoloads. IMPORTANTE: en este proyecto
## el autoload `Engine` (TurnEngine) choca con la clase nativa `Engine`; dentro
## de funciones estáticas `Engine` resuelve a la clase nativa y no al autoload,
## por eso NO se usa `Engine` aquí: el host se pasa explícitamente.
static func set_host(host: Node) -> void:
	if host != null and is_instance_valid(host) and host.is_inside_tree():
		_active_host = host


static func _node(node_name: String) -> Node:
	var host: Node = _active_host
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	return host.get_node_or_null("/root/" + node_name)


static func _state_node() -> GameState:
	return _node("State") as GameState


static func _engine_node() -> TurnEngine:
	return _node("Engine") as TurnEngine


static func _family_node() -> FamilySystem:
	return _node("Family") as FamilySystem


static func _dip_node() -> DiplomacySystem:
	return _node("Diplomacy") as DiplomacySystem


static func _eco_node() -> EconomySystem:
	return _node("Economy") as EconomySystem


static func _mil_node() -> MilitarySystem:
	return _node("Military") as MilitarySystem


static func _cfg_int(node: Node, path: String, default_value: int) -> int:
	if node == null or not node.has_method("_cfg_int"):
		return default_value
	return int(node.call("_cfg_int", path, default_value))


static func _cfg_str(node: Node, path: String, default_value: String) -> String:
	if node == null or not node.has_method("_cfg"):
		return default_value
	var raw: Variant = node.call("_cfg", path, default_value)
	return str(raw) if raw != null else default_value


# ---------------------------------------------------------------------------
# Retrato del Consejero (pool R6)
# ---------------------------------------------------------------------------

## Retrato determinista del Consejero: facción del jugador + primera coincidencia
## del pool entre `consejero` (consejero varón) y `dama` (consejera). Si el sello
## no tuviera ninguno de los dos, se delega en CourtPortraitMap.resolve_info
## (sello del jugador → sello de respaldo `france` → primer asset del manifest);
## el resultado marca `fallback: true` para que la UI/QA lo documente.
## Devuelve {path, pool_role, faction, requested_faction, fallback, source}.
static func get_advisor_portrait_info(faction: String) -> Dictionary:
	var requested: String = faction.strip_edges().to_lower()
	for role_value in ADVISOR_POOL_ROLES:
		var role: String = str(role_value)
		if Portraits.has_asset(requested, role):
			return {
				"path": Portraits.asset_path(requested, role),
				"pool_role": role,
				"faction": requested,
				"requested_faction": requested,
				"fallback": false,
				"source": "faction_pool_" + role,
			}
	var info: Dictionary = Portraits.resolve_info(requested, {"role": "advisor", "gender": "male", "age": 65}, "advisor")
	return {
		"path": str(info.get("path", "")),
		"pool_role": str(info.get("pool_role", "")),
		"faction": str(info.get("faction", "")),
		"requested_faction": requested,
		"fallback": true,
		"source": "court_portrait_map_fallback",
	}


## Retrato del Consejero para la facción del jugador (o `faction` explícita).
static func get_advisor_portrait(host: Node = null) -> Dictionary:
	set_host(host)
	var state: GameState = _state_node()
	var faction: String = ""
	if state != null and state.has_game:
		faction = state.player_faction
	if faction == "":
		faction = "france"
	return get_advisor_portrait_info(faction)


static func advisor_texture(info: Dictionary) -> Texture2D:
	return Portraits.texture_for_path(str(info.get("path", "")))


# ---------------------------------------------------------------------------
# Textos de alianza (§3) reutilizables por la UI y los tests
# ---------------------------------------------------------------------------

## "1 año restante" / "N años restantes".
static func alliance_years_text(years: int) -> String:
	var value: int = maxi(0, years)
	if value == 1:
		return "1 año restante"
	return "%d años restantes" % value


## Texto persistente de alianza: «Aliados (X años restantes)» / «Propuesta
## pendiente» / «Sin alianza». Se calcula SIEMPRE desde el estado (get_alliance_status).
static func alliance_status_text(player: String, target: String, host: Node = null) -> String:
	set_host(host)
	var dip: DiplomacySystem = _dip_node()
	if dip == null or player == "" or target == "" or player == target:
		return "Sin alianza"
	var status: Dictionary = dip.get_alliance_status(player, target)
	match str(status.get("state", "none")):
		"allied":
			return "Aliados (%s)" % alliance_years_text(int(status.get("years_remaining", 0)))
		"pending":
			return "Propuesta pendiente"
		_:
			return "Sin alianza"


## Motivo por el que NO se puede proponer alianza a `target` (o blocked=false).
## Devuelve {blocked, code, text, status}: status allied|pending|none.
## Los códigos son los existentes del sistema (`already_allied` / `treaty_active`).
static func alliance_gate_reason(player: String, target: String, years: int = 3, host: Node = null) -> Dictionary:
	set_host(host)
	var dip: DiplomacySystem = _dip_node()
	if dip == null:
		return {"blocked": true, "code": "no_game", "text": "No hay partida en curso.", "status": "none"}
	var state: GameState = _state_node()
	if state == null or not state.has_game:
		return {"blocked": true, "code": "no_game", "text": "No hay partida en curso.", "status": "none"}
	if target == "":
		return {"blocked": true, "code": "no_target", "text": "Elige una Casa para proponer la alianza.", "status": "none"}
	var status: Dictionary = dip.get_alliance_status(player, target)
	var ally_state: String = str(status.get("state", "none"))
	if ally_state == "allied":
		var until_year: int = int(status.get("until_year", 0))
		var years_left: int = int(status.get("years_remaining", 0))
		return {
			"blocked": true,
			"code": "already_allied",
			"text": "Ya sois aliados · Alianza vigente hasta %d (%s)" % [until_year, alliance_years_text(years_left)],
			"status": "allied",
		}
	if ally_state == "pending":
		var offer: Dictionary = status.get("offer", {}) if typeof(status.get("offer", {})) == TYPE_DICTIONARY else {}
		var from_fid: String = str(offer.get("from", ""))
		var offer_years: int = int(offer.get("years", years))
		var detail: String = ""
		if from_fid == player:
			detail = "Propuesta pendiente enviada a %s (%d años)" % [state.get_faction_name(target), offer_years]
		else:
			detail = "Propuesta pendiente · %s propone una alianza de %d años" % [state.get_faction_name(from_fid), offer_years]
		return {"blocked": true, "code": "treaty_active", "text": detail, "status": "pending"}
	return {"blocked": false, "code": "", "text": "", "status": "none"}


# ---------------------------------------------------------------------------
# Propuestas
# ---------------------------------------------------------------------------

static func _base(area: String) -> Dictionary:
	return {
		"area": area,
		"area_label": str(AREA_LABEL.get(area, area)),
		"eyebrow": "CONSEJERO · " + str(AREA_EYEBROW.get(area, area)).to_upper(),
		"available": false,
		"executable": false,
		"advice_only": false,
		"blocked_reason": "",
		"title": "",
		"motive": "",
		"detail": "",
		"effect": "",
		"button_text": BUTTON_TEXT,
		"action": "",
		"params": {},
		"pg_cost": 0,
		"expected": "",
		"target_label": "",
		"difficulty": "",
		"order": AREA_ORDER.find(area),
	}


static func _blocked(proposal: Dictionary, reason: String, title: String, motive: String = "", detail: String = "", effect: String = "") -> void:
	proposal["available"] = false
	proposal["executable"] = false
	proposal["blocked_reason"] = reason
	proposal["title"] = title
	proposal["motive"] = motive
	proposal["detail"] = detail
	proposal["effect"] = effect
	proposal["action"] = ""
	proposal["params"] = {}


## Construye la propuesta del área indicada desde el estado actual.
## Devuelve un diccionario con: area, area_label, eyebrow, available (candidato
## válido y sin bloqueo de estado), executable (available y dificultad permite
## ejecución directa), advice_only, blocked_reason, title, motive, detail,
## effect, button_text, action, params, pg_cost, expected, target_label.
static func build_proposal(area: String, host: Node = null) -> Dictionary:
	set_host(host)
	var proposal: Dictionary = _base(area)
	var engine: TurnEngine = _engine_node()
	var state: GameState = _state_node()
	if state == null or engine == null or not state.has_game:
		_blocked(proposal, "no_game", "Sin partida en curso", "Inicia una partida para recibir consejo.")
		return proposal
	proposal["difficulty"] = str(state.difficulty)
	proposal["advice_only"] = str(state.difficulty) != DIRECT_DIFFICULTY
	if not state.is_campaign:
		_blocked(proposal, "campaign_only", "Consejero disponible en la campaña Dos Coronas", "En la muestra R1 el Consejero solo informa; las órdenes de ministerio están deshabilitadas.")
		return proposal
	match area:
		"family":
			_proposal_family(proposal, state, engine)
		"diplomacy":
			_proposal_diplomacy(proposal, state, engine)
		"economy":
			_proposal_economy(proposal, state, engine)
		"military":
			_proposal_military(proposal, state, engine)
		_:
			_blocked(proposal, "invalid_argument", "Área desconocida", "El Consejero no tiene propuesta para «%s»." % area)
	proposal["executable"] = bool(proposal.get("available", false)) and not bool(proposal.get("advice_only", false))
	return proposal


## Propuesta destacada para el mapa: primera área con propuesta ejecutable en el
## orden Familia → Diplomacia → Economía → Militar; si ninguna es ejecutable,
## la primera con candidato (bloqueada por PG/orden/oro); si no, Familia.
static func build_map_proposal(host: Node = null) -> Dictionary:
	set_host(host)
	var fallback: Dictionary = {}
	for area_value in AREA_ORDER:
		var area: String = str(area_value)
		var proposal: Dictionary = build_proposal(area)
		if bool(proposal.get("executable", false)):
			return proposal
		if fallback.is_empty() and bool(proposal.get("available", false)):
			fallback = proposal
	if not fallback.is_empty():
		return fallback
	return build_proposal("family")


## Ejecuta la propuesta del área con las APIs reales de cada sistema.
## Devuelve {ok, reason, area, proposal, text, effect, api?, detail?}.
## No ejecuta en dificultades superiores (`advisor_advice_only`) ni fuera de campaña.
static func execute(area: String, host: Node = null) -> Dictionary:
	set_host(host)
	var state: GameState = _state_node()
	var engine: TurnEngine = _engine_node()
	if state == null or engine == null or not state.has_game:
		return {"ok": false, "reason": "no_game", "area": area, "text": "No hay partida en curso."}
	if not state.is_campaign:
		return {"ok": false, "reason": "campaign_only", "area": area, "text": "El Consejero solo actúa en la campaña Dos Coronas."}
	if str(state.difficulty) != DIRECT_DIFFICULTY:
		var p_advice: Dictionary = build_proposal(area)
		return {
			"ok": false,
			"reason": "advisor_advice_only",
			"area": area,
			"proposal": p_advice,
			"text": advice_only_note(str(state.difficulty)),
		}
	var proposal: Dictionary = build_proposal(area)
	if not bool(proposal.get("available", false)):
		return {
			"ok": false,
			"reason": str(proposal.get("blocked_reason", "no_candidate")),
			"area": area,
			"proposal": proposal,
			"text": proposal_blocked_text(proposal),
		}
	match area:
		"family":
			return _execute_family(proposal, state, engine)
		"diplomacy":
			return _execute_diplomacy(proposal, state, engine)
		"economy":
			return _execute_economy(proposal, state, engine)
		"military":
			return _execute_military(proposal, state, engine)
	return {"ok": false, "reason": "invalid_argument", "area": area, "proposal": proposal, "text": "Área desconocida."}


static func advice_only_note(difficulty: String) -> String:
	return "Solo consejo en dificultad «%s»: el Consejero propone, pero ejecuta tú la orden desde el ministerio." % difficulty


## Texto visible del motivo por el que una propuesta no está disponible.
static func proposal_blocked_text(proposal: Dictionary) -> String:
	var reason: String = str(proposal.get("blocked_reason", ""))
	match reason:
		"":
			return "Puedes ejecutar la propuesta."
		"campaign_only":
			return "Disponible solo en la campaña Dos Coronas (1337)."
		"no_game":
			return "No hay partida en curso."
		"no_candidate":
			return "Sin candidato válido en el estado actual."
		"order_used":
			return "La orden de esta propuesta ya se usó en este trimestre."
		"recruit_limit":
			return "Cupo de reclutamiento agotado en las provincias con hueco este trimestre."
		"insufficient_pg":
			return "No hay PG suficientes este trimestre."
		"insufficient_gold":
			return "El tesoro no cubre el coste de esta propuesta."
		"no_merchants":
			return "No hay mercaderes disponibles."
		"garrison_full":
			return "Las guarniciones propias están llenas."
		"battle_active":
			return "Hay una batalla en curso; no se puede reclutar."
		"invalid_argument":
			return "Propuesta no válida."
		_:
			return "No disponible (%s)." % reason


static func _pg_remaining(state: GameState, engine: TurnEngine) -> int:
	return int(engine.get_pg_remaining())


static func _mark_soft_gate(proposal: Dictionary, state: GameState, engine: TurnEngine) -> void:
	if not bool(proposal.get("available", false)):
		return
	if _pg_remaining(state, engine) < int(proposal.get("pg_cost", 0)):
		proposal["available"] = false
		proposal["blocked_reason"] = "insufficient_pg"


# ---------------------------------------------------------------------------
# §2 Familia — educar al heredero / hijo menor
# ---------------------------------------------------------------------------

static func _effective_education(fam: FamilySystem, child: Dictionary) -> String:
	var raw: String = str(child.get("education", ""))
	if raw != "" and fam.get_education_ids().has(raw):
		return raw
	return "cortesana"


## Mejor educación por `command_bonus` (empate: id alfabético).
static func _best_education(fam: FamilySystem) -> String:
	var best_id: String = ""
	var best_bonus: int = -999999
	var ids: Array = fam.get_education_ids()
	ids.sort()
	for id_value in ids:
		var edu: String = str(id_value)
		var info: Dictionary = fam.get_education_info(edu)
		var bonus: int = int(info.get("command_bonus", 0))
		if bonus > best_bonus:
			best_bonus = bonus
			best_id = edu
	return best_id


## Mando esperado de un hijo con una educación dada, con la MISMA fórmula que
## Family (`_heir_command`): base adulta + bonus de educación − penalización de
## regencia si es menor; + experiencia (hasta el tope) si ya es adulto.
static func _child_command(fam: FamilySystem, child: Dictionary, education: String) -> int:
	var probe: Dictionary = child.duplicate(true)
	probe["education"] = education
	if fam.has_method("_heir_command"):
		return int(fam.call("_heir_command", probe))
	# Respaldo si Family cambiara de método interno: réplica de la fórmula pública.
	var info: Dictionary = fam.get_education_info(education)
	var bonus: int = int(info.get("command_bonus", 0))
	var base: int = _cfg_int(fam, "rules.adult_base_command", 50)
	var majority: int = fam.get_majority_age()
	var age: int = int(probe.get("age", 0))
	if age >= majority:
		return base + bonus + mini(age - majority, _cfg_int(fam, "rules.command_experience_cap", 12))
	return maxi(20, base + bonus - _cfg_int(fam, "rules.regency.command_penalty", 12))


static func _family_pg_cost(fam: FamilySystem) -> int:
	for action_value in fam.get_council_actions():
		if typeof(action_value) == TYPE_DICTIONARY and str((action_value as Dictionary).get("action", "")) == "educate":
			return int((action_value as Dictionary).get("pg_cost", 1))
	return 1


static func _proposal_family(proposal: Dictionary, state: GameState, engine: TurnEngine) -> void:
	var fam: FamilySystem = _family_node()
	if fam == null:
		_blocked(proposal, "no_game", "Familia no disponible", "El sistema de Familia no está cargado.")
		return
	var player: String = state.player_faction
	var children: Array = fam.get_children_of(player)
	var majority: int = fam.get_majority_age()
	var heir: Dictionary = fam.get_heir(player)
	var heir_id: String = str(heir.get("id", ""))
	var preferred: String = _best_education(fam)
	if preferred == "":
		_blocked(proposal, "no_candidate", "Sin formación disponible", "No hay catálogo de educaciones cargado.")
		return
	var candidates: Array = []
	for child_value in children:
		if typeof(child_value) != TYPE_DICTIONARY:
			continue
		var child: Dictionary = child_value
		if not bool(child.get("alive", true)):
			continue
		if int(child.get("age", 0)) >= majority:
			continue
		var current: String = _effective_education(fam, child)
		if current == preferred:
			continue
		candidates.append({"child": child, "current": current})
	candidates.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ca: Dictionary = (a as Dictionary).get("child", {})
		var cb: Dictionary = (b as Dictionary).get("child", {})
		var ah: bool = str(ca.get("id", "")) == heir_id
		var bh: bool = str(cb.get("id", "")) == heir_id
		if ah != bh:
			return ah
		var aa: int = int(ca.get("age", 0))
		var ab: int = int(cb.get("age", 0))
		if aa != ab:
			return aa > ab
		return str(ca.get("id", "")) < str(cb.get("id", "")))
	var chosen: Dictionary = {}
	for cand_value in candidates:
		var cand: Dictionary = cand_value
		var cid: String = str((cand.get("child", {}) as Dictionary).get("id", ""))
		if engine.is_order_used(EDUCATE_ORDER_PREFIX + cid):
			continue
		chosen = cand
		break
	if chosen.is_empty():
		if candidates.is_empty():
			_blocked(
				proposal,
				"no_candidate",
				"Educación de los hijos al día",
				"No hay hijos menores a los que dar una formación mejor que la actual.",
				"El heredero %s (%d años) ya es adulto y no recibe educación." % [str(heir.get("name", "—")), int(heir.get("age", 0))] if not heir.is_empty() else "No hay heredero ni hijos menores."
			)
		else:
			_blocked(proposal, "order_used", "Educación ya decidida este trimestre", "La orden de educación de este hijo ya se usó en el trimestre; espera al siguiente.")
		return
	var child: Dictionary = chosen.get("child", {})
	var current: String = str(chosen.get("current", "cortesana"))
	var child_id: String = str(child.get("id", ""))
	var child_name: String = str(child.get("name", child_id))
	var age: int = int(child.get("age", 0))
	var is_heir: bool = child_id == heir_id
	var before_command: int = _child_command(fam, child, current)
	var after_command: int = _child_command(fam, child, preferred)
	var delta: int = after_command - before_command
	var pg_cost: int = _family_pg_cost(fam)
	var phrase: String = str(EDUCATION_PHRASE.get(preferred, fam.get_education_name(preferred)))
	var current_name: String = fam.get_education_name(current)
	var new_name: String = fam.get_education_name(preferred)
	var child_female: bool = str(child.get("gender", "male")) == "female"
	var heir_female: bool = str(heir.get("gender", "male")) == "female"
	var title: String = ""
	if is_heir:
		if child_female:
			title = "Educar a la heredera %s en %s" % [child_name, phrase]
			proposal["motive"] = "La heredera %s (%d años) aún no ha recibido formación." % [child_name, age]
		else:
			title = "Educar al heredero %s en %s" % [child_name, phrase]
			proposal["motive"] = "El heredero %s (%d años) aún no ha recibido formación." % [child_name, age]
	else:
		title = "Educar a %s en %s" % [child_name, phrase]
		var heir_word: String = "La heredera" if heir_female else "El heredero"
		var adult_word: String = "adulta" if heir_female else "adulto"
		proposal["motive"] = "%s %s (%d) ya es %s; %s (%d) aún puede formarse." % [heir_word, str(heir.get("name", "—")), int(heir.get("age", 0)), adult_word, child_name, age]
	proposal["title"] = title
	proposal["detail"] = "Formación %s → %s: Mando %d → %d (%+d), a los %d años." % [current_name, new_name, before_command, after_command, delta, majority]
	proposal["effect"] = "Mando esperado %d → %d (%+d)" % [before_command, after_command, delta]
	proposal["expected"] = "Mando %+d" % delta
	proposal["button_text"] = BUTTON_TEXT
	proposal["action"] = "educate"
	proposal["params"] = {
		"child_id": child_id,
		"child_name": child_name,
		"age": age,
		"is_heir": is_heir,
		"education": preferred,
		"education_name": new_name,
		"current_education": current,
		"current_education_name": current_name,
		"before_command": before_command,
		"after_command": after_command,
		"command_delta": delta,
	}
	proposal["pg_cost"] = pg_cost
	proposal["target_label"] = child_name
	proposal["available"] = true
	proposal["blocked_reason"] = ""
	_mark_soft_gate(proposal, state, engine)


static func _execute_family(proposal: Dictionary, state: GameState, engine: TurnEngine) -> Dictionary:
	var fam: FamilySystem = _family_node()
	if fam == null:
		return {"ok": false, "reason": "no_game", "area": "family", "proposal": proposal, "text": "El sistema de Familia no está cargado."}
	var params: Dictionary = proposal.get("params", {})
	var child_id: String = str(params.get("child_id", ""))
	var education: String = str(params.get("education", ""))
	var before_command: int = int(params.get("before_command", 0))
	var after_command: int = int(params.get("after_command", 0))
	var current_name: String = str(params.get("current_education_name", ""))
	var new_name: String = str(params.get("education_name", education))
	var child_name: String = str(params.get("child_name", child_id))
	var raw: Dictionary = fam.educate(state.player_faction, child_id, education)
	if not bool(raw.get("ok", false)):
		return {
			"ok": false,
			"reason": str(raw.get("reason", "invalid_argument")),
			"area": "family",
			"proposal": proposal,
			"api": raw,
			"text": fam.error_text(str(raw.get("reason", "invalid_argument"))),
		}
	var text: String = "Hecho: %s recibe formación %s (antes %s). Mando esperado %d → %d (%+d)." % [child_name, new_name, current_name, before_command, after_command, after_command - before_command]
	return {
		"ok": true,
		"reason": "ok",
		"area": "family",
		"proposal": proposal,
		"api": raw,
		"text": text,
		"effect": "Mando esperado %d → %d (%+d)" % [before_command, after_command, after_command - before_command],
		"detail": {
			"child_id": child_id,
			"education": education,
			"before_command": before_command,
			"after_command": after_command,
			"delta": after_command - before_command,
		},
	}


# ---------------------------------------------------------------------------
# §2/§3 Diplomacia — alianza con la Casa con mejor relación (o aceptar pendiente)
# ---------------------------------------------------------------------------

static func _proposal_diplomacy(proposal: Dictionary, state: GameState, engine: TurnEngine) -> void:
	var dip: DiplomacySystem = _dip_node()
	if dip == null:
		_blocked(proposal, "no_game", "Diplomacia no disponible", "El sistema de Diplomacia no está cargado.")
		return
	var player: String = state.player_faction
	var default_years: int = _cfg_int(dip, "alliance.default_years", 3)
	var pg_cost: int = _cfg_int(dip, "alliance.pg_cost", 1)
	# 1) Si hay una oferta de alianza pendiente al jugador, lo mejor es aceptarla.
	var pending_offers: Array = []
	for offer_value in dip.get_offers_to(player):
		if typeof(offer_value) != TYPE_DICTIONARY:
			continue
		var offer: Dictionary = offer_value
		if str(offer.get("kind", "")) != "alliance":
			continue
		var from_fid: String = str(offer.get("from", ""))
		if from_fid == "" or from_fid == player or not state.factions.has(from_fid):
			continue
		if state.is_faction_eliminated(from_fid):
			continue
		var mil0: MilitarySystem = _mil_node()
		if mil0 != null and mil0.are_at_war(player, from_fid):
			continue
		if dip.are_allied(player, from_fid):
			continue
		pending_offers.append(offer)
	pending_offers.sort_custom(func(a: Variant, b: Variant) -> bool:
		var fa: String = str((a as Dictionary).get("from", ""))
		var fb: String = str((b as Dictionary).get("from", ""))
		var ra: int = dip.get_relation(player, fa)
		var rb: int = dip.get_relation(player, fb)
		if ra != rb:
			return ra > rb
		return fa < fb)
	if not pending_offers.is_empty():
		var offer: Dictionary = pending_offers[0]
		var from_fid: String = str(offer.get("from", ""))
		var from_name: String = state.get_faction_name(from_fid)
		var offer_years: int = maxi(1, int(offer.get("years", default_years)))
		proposal["title"] = "Aceptar la alianza pendiente con %s" % from_name
		proposal["motive"] = "%s propone una alianza de %d años (relación %d)." % [from_name, offer_years, dip.get_relation(player, from_fid)]
		proposal["detail"] = "Aceptar no cuesta PG; vigente %d años desde este año." % offer_years
		proposal["effect"] = "Alianza con %s (%d años, hasta %d)" % [from_name, offer_years, state.year + offer_years]
		proposal["expected"] = "Alianza %d años" % offer_years
		proposal["button_text"] = BUTTON_TEXT
		proposal["action"] = "accept_offer"
		proposal["params"] = {"offer_id": str(offer.get("id", "")), "target": from_fid, "years": offer_years}
		proposal["pg_cost"] = 0
		proposal["target_label"] = from_name
		proposal["available"] = true
		proposal["blocked_reason"] = ""
		return
	# 2) Mejor Casa candidata: mayor relación entre las que aceptarían la alianza.
	var mil: MilitarySystem = _mil_node()
	var other_ids: Array = state.factions.keys()
	other_ids.sort()
	var candidates: Array = []
	var first_eval: Dictionary = {}
	var first_target: String = ""
	for fid_value in other_ids:
		var fid: String = str(fid_value)
		if fid == player or not state.factions.has(fid):
			continue
		if state.is_faction_eliminated(fid):
			continue
		if dip.are_allied(player, fid):
			continue
		if mil != null and mil.are_at_war(player, fid):
			continue
		if not dip.get_pending_offer(fid, player, "alliance").is_empty() or not dip.get_pending_offer(player, fid, "alliance").is_empty():
			continue
		var ev: Dictionary = dip.evaluate_alliance(player, fid, default_years)
		if first_eval.is_empty():
			first_eval = ev
			first_target = fid
		if not bool(ev.get("ok", false)):
			continue
		candidates.append({"fid": fid, "eval": ev, "relation": dip.get_relation(player, fid)})
	candidates.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ra: int = int((a as Dictionary).get("relation", 0))
		var rb: int = int((b as Dictionary).get("relation", 0))
		if ra != rb:
			return ra > rb
		return str((a as Dictionary).get("fid", "")) < str((b as Dictionary).get("fid", "")))
	if candidates.is_empty():
		_blocked(
			proposal,
			"no_candidate",
			"Sin alianza viable ahora mismo",
			"Ninguna Casa aceptaría una alianza en este estado (relación/poder insuficientes, guerra o alianza ya vigente).",
			"Soborna o mejora relaciones para abrir la puerta a una alianza." if first_eval.is_empty() else "Mejor candidata actual: %s (puntuación %d/%d)." % [state.get_faction_name(first_target), int(first_eval.get("score", 0)), int(first_eval.get("threshold", 0))]
		)
		return
	var chosen: Dictionary = candidates[0]
	var target: String = str(chosen.get("fid", ""))
	var ev: Dictionary = chosen.get("eval", {})
	var target_name: String = state.get_faction_name(target)
	var relation: int = dip.get_relation(player, target)
	var score: int = int(ev.get("score", 0))
	var threshold: int = int(ev.get("threshold", 55))
	var until_year: int = state.year + default_years
	proposal["title"] = "Proponer alianza con %s (%d años)" % [target_name, default_years]
	proposal["motive"] = "%s: mejor relación dispuesta a firmar (%d; aceptación %d/%d)." % [target_name, relation, score, threshold]
	proposal["detail"] = "%d PG · vigente hasta %d (%d años) · relación +%d, apoyo +%d." % [pg_cost, until_year, default_years, _cfg_int(dip, "alliance.relation_gain", 5), _cfg_int(dip, "alliance.support", 3)]
	proposal["effect"] = "Alianza con %s durante %d años (hasta %d)" % [target_name, default_years, until_year]
	proposal["expected"] = "Alianza %d años" % default_years
	proposal["button_text"] = BUTTON_TEXT
	proposal["action"] = "propose_alliance"
	proposal["params"] = {"target": target, "target_name": target_name, "years": default_years, "relation": relation, "score": score, "threshold": threshold}
	proposal["pg_cost"] = pg_cost
	proposal["target_label"] = target_name
	proposal["available"] = true
	proposal["blocked_reason"] = ""
	_mark_soft_gate(proposal, state, engine)


static func _execute_diplomacy(proposal: Dictionary, state: GameState, engine: TurnEngine) -> Dictionary:
	var dip: DiplomacySystem = _dip_node()
	if dip == null:
		return {"ok": false, "reason": "no_game", "area": "diplomacy", "proposal": proposal, "text": "El sistema de Diplomacia no está cargado."}
	var params: Dictionary = proposal.get("params", {})
	var action: String = str(proposal.get("action", ""))
	if action == "accept_offer":
		var offer_id: String = str(params.get("offer_id", ""))
		var raw: Dictionary = dip.accept_offer(offer_id)
		if not bool(raw.get("ok", false)):
			return {"ok": false, "reason": str(raw.get("reason", "invalid_argument")), "area": "diplomacy", "proposal": proposal, "api": raw, "text": dip.error_text(str(raw.get("reason", "invalid_argument")))}
		var kind: String = str(raw.get("kind", ""))
		var from_fid: String = str(raw.get("from", params.get("target", "")))
		var from_name: String = state.get_faction_name(from_fid)
		var years: int = int(raw.get("years", params.get("years", 3)))
		var treaty: Dictionary = raw.get("treaty", {}) if typeof(raw.get("treaty", {})) == TYPE_DICTIONARY else {}
		var until_year: int = int(treaty.get("until_year", state.year + years))
		if kind == "alliance":
			var text: String = "Hecho: aceptada la alianza pendiente con %s durante %d años (hasta %d)." % [from_name, years, until_year]
			return {"ok": true, "reason": "ok", "area": "diplomacy", "proposal": proposal, "api": raw, "text": text, "effect": "Alianza con %s (%d años, hasta %d)" % [from_name, years, until_year], "detail": {"target": from_fid, "years": years, "until_year": until_year}}
		var text_other: String = "Hecho: aceptada la oferta de %s (%s)." % [from_name, kind]
		return {"ok": true, "reason": "ok", "area": "diplomacy", "proposal": proposal, "api": raw, "text": text_other, "detail": {"target": from_fid, "kind": kind}}
	var target: String = str(params.get("target", ""))
	var target_name: String = str(params.get("target_name", state.get_faction_name(target)))
	var years: int = int(params.get("years", _cfg_int(dip, "alliance.default_years", 3)))
	var raw2: Dictionary = dip.propose_alliance(state.player_faction, target, years)
	if not bool(raw2.get("ok", false)):
		return {"ok": false, "reason": str(raw2.get("reason", "invalid_argument")), "area": "diplomacy", "proposal": proposal, "api": raw2, "text": dip.error_text(str(raw2.get("reason", "invalid_argument")))}
	var treaty2: Dictionary = raw2.get("treaty", {}) if typeof(raw2.get("treaty", {})) == TYPE_DICTIONARY else {}
	var until_year2: int = int(treaty2.get("until_year", state.year + years))
	var text2: String = "Hecho: alianza firmada con %s durante %d años (hasta %d)." % [target_name, int(raw2.get("years", years)), until_year2]
	return {
		"ok": true,
		"reason": "ok",
		"area": "diplomacy",
		"proposal": proposal,
		"api": raw2,
		"text": text2,
		"effect": "Alianza con %s (%d años, hasta %d)" % [target_name, int(raw2.get("years", years)), until_year2],
		"detail": {
			"target": target,
			"years": int(raw2.get("years", years)),
			"until_year": until_year2,
			"pg_cost": int(raw2.get("pg_cost", 0)),
		},
	}


# ---------------------------------------------------------------------------
# §2 Economía — expedición de mercaderes al mejor mercado
# ---------------------------------------------------------------------------

static func _best_expedition(eco: EconomySystem, state: GameState, hub: String, merchants: int, capital: int) -> Dictionary:
	var best: Dictionary = {}
	var rids: Array = state.regions.keys()
	rids.sort()
	for rid_value in rids:
		var rid: String = str(rid_value)
		if rid == hub:
			continue
		var region: Dictionary = state.get_region(rid)
		if region.is_empty():
			continue
		if str(region.get("faction", "")) == state.player_faction:
			continue
		var trade: Dictionary = eco.get_best_trade(hub, rid, merchants, capital)
		if typeof(trade) != TYPE_DICTIONARY or not bool(trade.get("ok", false)):
			continue
		if int(trade.get("expected_profit", 0)) <= 0:
			continue
		if int(trade.get("capital_used", 0)) > state.treasury:
			continue
		if best.is_empty() or int(trade.get("expected_profit", 0)) > int(best.get("expected_profit", 0)):
			best = trade.duplicate(true)
	return best


static func _proposal_economy(proposal: Dictionary, state: GameState, engine: TurnEngine) -> void:
	var eco: EconomySystem = _eco_node()
	if eco == null:
		_blocked(proposal, "no_game", "Economía no disponible", "El sistema de Economía no está cargado.")
		return
	var player: String = state.player_faction
	var hub: String = eco.get_market_hub(player)
	var available_merchants: int = eco.get_available_merchants(player)
	var order_id: String = _cfg_str(eco, "expedition.order_id", "economy_expedition")
	if not eco.has_method("_cfg"):
		order_id = "economy_expedition"
	var pg_cost: int = _expedition_pg_cost(eco)
	var return_quarters: int = _expedition_return_quarters(eco)
	if hub == "":
		_blocked(proposal, "no_candidate", "Sin mercado propio", "La Casa no tiene ninguna región propia desde la que enviar mercaderes.")
		return
	if available_merchants <= 0:
		_blocked(proposal, "no_merchants", "Sin mercaderes disponibles", "Todos los mercaderes están ya en expedición o no tienes ninguno.", "Espera a que regresen o consigue mercaderes.")
		return
	var merchants: int = mini(EXPEDITION_MAX_MERCHANTS, available_merchants)
	var capital: int = mini(EXPEDITION_MAX_CAPITAL, state.treasury)
	var best: Dictionary = _best_expedition(eco, state, hub, merchants, capital)
	if best.is_empty() and (merchants != 1 or capital > 100):
		merchants = 1
		capital = mini(100, state.treasury)
		best = _best_expedition(eco, state, hub, merchants, capital)
	if best.is_empty():
		if state.treasury <= 0:
			_blocked(proposal, "insufficient_gold", "Sin oro para fletar expedición", "El tesoro está vacío; reúne oro antes de enviar mercaderes.")
		else:
			_blocked(proposal, "no_candidate", "Sin mercado rentable ahora mismo", "Ningún destino ajeno ofrece beneficio esperado positivo con el capital disponible.")
		return
	var dest_id: String = str(best.get("destination_region_id", ""))
	var dest_name: String = state.get_region_name(dest_id)
	var good_id: String = str(best.get("good_id", ""))
	var good_name: String = eco.get_good_name(good_id)
	var expected_profit: int = int(best.get("expected_profit", 0))
	var capital_used: int = int(best.get("capital_used", 0))
	var risk: float = float(best.get("risk", 0.0))
	var margin: float = float(best.get("margin", 0.0))
	proposal["title"] = "Enviar expedición de mercaderes a %s" % dest_name
	proposal["motive"] = "Mejor mercado: %s (margen %.2f, riesgo %d%%)." % [good_name, margin, int(roundf(risk * 100.0))]
	proposal["detail"] = "%d mercaderes · %d oro · beneficio esperado +%d en %d trimestres · %d PG." % [merchants, capital_used, expected_profit, return_quarters, pg_cost]
	proposal["effect"] = "Expedición a %s (%s): +%d oro esperado" % [dest_name, good_name, expected_profit]
	proposal["expected"] = "+%d oro esperado" % expected_profit
	proposal["button_text"] = BUTTON_TEXT
	proposal["action"] = "send_expedition"
	proposal["params"] = {
		"origin_region_id": hub,
		"destination_region_id": dest_id,
		"destination_name": dest_name,
		"good_id": good_id,
		"good_name": good_name,
		"merchants": merchants,
		"capital": capital,
		"capital_used": capital_used,
		"expected_profit": expected_profit,
		"risk": risk,
		"return_quarters": return_quarters,
	}
	proposal["pg_cost"] = pg_cost
	proposal["target_label"] = dest_name
	proposal["available"] = true
	proposal["blocked_reason"] = ""
	if engine.is_order_used(order_id):
		proposal["available"] = false
		proposal["blocked_reason"] = "order_used"
	elif state.treasury < capital_used:
		proposal["available"] = false
		proposal["blocked_reason"] = "insufficient_gold"
	else:
		_mark_soft_gate(proposal, state, engine)


static func _expedition_pg_cost(eco: EconomySystem) -> int:
	if eco.has_method("_cfg_int"):
		return int(eco.call("_cfg_int", "expedition.pg_cost", 2))
	return 2


static func _expedition_return_quarters(eco: EconomySystem) -> int:
	if eco.has_method("_cfg_int"):
		return int(eco.call("_cfg_int", "expedition.return_quarters", 2))
	return 2


static func _execute_economy(proposal: Dictionary, state: GameState, engine: TurnEngine) -> Dictionary:
	var eco: EconomySystem = _eco_node()
	if eco == null:
		return {"ok": false, "reason": "no_game", "area": "economy", "proposal": proposal, "text": "El sistema de Economía no está cargado."}
	var params: Dictionary = proposal.get("params", {})
	var origin: String = str(params.get("origin_region_id", ""))
	var dest: String = str(params.get("destination_region_id", ""))
	var dest_name: String = str(params.get("destination_name", dest))
	var merchants: int = int(params.get("merchants", 1))
	var capital: int = int(params.get("capital", 0))
	var raw: Dictionary = eco.send_expedition(state.player_faction, origin, dest, merchants, capital)
	if not bool(raw.get("ok", false)):
		return {"ok": false, "reason": str(raw.get("reason", "invalid_argument")), "area": "economy", "proposal": proposal, "api": raw, "text": eco.error_text(str(raw.get("reason", "invalid_argument")))}
	var expedition: Dictionary = raw.get("expedition", {}) if typeof(raw.get("expedition", {})) == TYPE_DICTIONARY else {}
	var good_name: String = eco.get_good_name(str(expedition.get("good_id", params.get("good_id", ""))))
	var expected_profit: int = int(expedition.get("expected_profit", params.get("expected_profit", 0)))
	var capital_used: int = int(expedition.get("capital", params.get("capital_used", 0)))
	var return_quarters: int = int(params.get("return_quarters", 2))
	var text: String = "Hecho: expedición enviada a %s con %d mercaderes y %d oro (%s); beneficio esperado +%d oro, regresa en %d trimestres." % [dest_name, merchants, capital_used, good_name, expected_profit, return_quarters]
	return {
		"ok": true,
		"reason": "ok",
		"area": "economy",
		"proposal": proposal,
		"api": raw,
		"text": text,
		"effect": "Expedición a %s: +%d oro esperado" % [dest_name, expected_profit],
		"detail": {
			"origin_region_id": origin,
			"destination_region_id": dest,
			"destination_name": dest_name,
			"merchants": merchants,
			"capital_used": capital_used,
			"expected_profit": expected_profit,
			"good_id": str(expedition.get("good_id", "")),
			"expedition_id": str(expedition.get("id", "")),
			"return_turn": int(raw.get("return_turn", 0)),
		},
	}


# ---------------------------------------------------------------------------
# §2 Militar — reclutar el mejor batallón asequible en la región más floja
# ---------------------------------------------------------------------------

static func _proposal_military(proposal: Dictionary, state: GameState, engine: TurnEngine) -> void:
	var mil: MilitarySystem = _mil_node()
	if mil == null:
		_blocked(proposal, "no_game", "Militar no disponible", "El sistema Militar no está cargado.")
		return
	var player: String = state.player_faction
	var pg_cost: int = _cfg_int(mil, "recruitment.pg_cost", 1)
	var max_garrison: int = _cfg_int(mil, "recruitment.max_garrison_per_region", 6)
	var order_prefix: String = _cfg_str(mil, "recruitment.order_prefix", "military_recruit:")
	var capital: String = str(state.get_faction(player).get("capital", ""))
	# 1) Batallón: mayor factor asequible (tope 300 oro), empate: menor coste, id.
	var budget: int = mini(state.treasury, RECRUIT_MAX_GOLD)
	var unit: Dictionary = {}
	var unit_ids: Array = mil.get_unit_ids()
	unit_ids.sort()
	for uid_value in unit_ids:
		var uid: String = str(uid_value)
		var u: Dictionary = mil.get_unit(uid)
		if u.is_empty():
			continue
		var cost_gold: int = int(u.get("cost_gold", 0))
		if cost_gold > state.treasury or cost_gold > budget:
			continue
		if unit.is_empty():
			unit = u.duplicate(true)
			continue
		var f_new: int = int(u.get("factor", 0))
		var f_old: int = int(unit.get("factor", 0))
		if f_new > f_old or (f_new == f_old and cost_gold < int(unit.get("cost_gold", 0))):
			unit = u.duplicate(true)
	if unit.is_empty():
		if state.treasury < 45:
			_blocked(proposal, "insufficient_gold", "Sin oro para reclutar", "El tesoro no cubre ni el batallón más barato; espera ingresos o reduce gastos.")
		else:
			_blocked(proposal, "no_candidate", "Sin batallón asequible", "Ningún batallón del catálogo cabe en el tesoro actual.")
		return
	var unit_cost: int = int(unit.get("cost_gold", 0))
	var unit_name: String = str(unit.get("name", unit.get("id", "")))
	var unit_id: String = str(unit.get("id", ""))
	var unit_factor: int = int(unit.get("factor", 0))
	# 2) Región: propia, con hueco en guarnición y cupo de reclutamiento este
	# trimestre. R7 §6: hasta `max_per_region_per_quarter` batallones por
	# provincia/trimestre; se lee de Military.get_recruit_remaining()/used() y,
	# si no existieran (versión anterior), se cae a la orden única por región.
	var owned: Array = state.get_owned_region_ids(player)
	owned.sort()
	var has_quota_api: bool = mil.has_method("get_recruit_remaining") and mil.has_method("get_recruit_used")
	var regions: Array = []
	var any_quota: bool = false
	var any_room: bool = false
	for rid_value in owned:
		var rid: String = str(rid_value)
		var count: int = mil.get_garrison_count(player, rid)
		if count >= max_garrison:
			continue
		any_room = true
		var remaining: int = 1
		var used: int = 0
		if has_quota_api:
			remaining = int(mil.call("get_recruit_remaining", player, rid))
			used = int(mil.call("get_recruit_used", player, rid))
		elif engine.is_order_used(order_prefix + rid):
			remaining = 0
		if remaining <= 0:
			continue
		any_quota = true
		regions.append({"rid": rid, "garrison": count, "capital": rid == capital, "used": used, "remaining": remaining})
	regions.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ga: int = int((a as Dictionary).get("garrison", 0))
		var gb: int = int((b as Dictionary).get("garrison", 0))
		if ga != gb:
			return ga < gb
		var ca: bool = bool((a as Dictionary).get("capital", false))
		var cb: bool = bool((b as Dictionary).get("capital", false))
		if ca != cb:
			return ca
		return str((a as Dictionary).get("rid", "")) < str((b as Dictionary).get("rid", "")))
	if regions.is_empty():
		if has_quota_api and any_room and not any_quota:
			var limit: int = int(mil.call("get_recruit_limit")) if mil.has_method("get_recruit_limit") else 4
			_blocked(proposal, "recruit_limit", "Cupo de reclutamiento agotado este trimestre", "Todas las regiones con hueco alcanzan el máximo de %d batallones por provincia y trimestre; espera al siguiente trimestre." % limit)
		elif any_room and not any_quota:
			_blocked(proposal, "order_used", "Reclutamiento ya ordenado este trimestre", "Todas las regiones con hueco ya tienen su orden de reclutamiento usada; espera al siguiente trimestre.")
		elif not any_room and not owned.is_empty():
			_blocked(proposal, "garrison_full", "Guarniciones llenas", "Todas tus regiones alcanzan el máximo de %d batallones en guarnición." % max_garrison)
		else:
			_blocked(proposal, "no_candidate", "Sin región propia", "La Casa no tiene regiones propias donde reclutar.")
		return
	var chosen: Dictionary = regions[0]
	var rid: String = str(chosen.get("rid", ""))
	var garrison_before: int = int(chosen.get("garrison", 0))
	var quota_used: int = int(chosen.get("used", 0))
	var quota_remaining: int = int(chosen.get("remaining", 1))
	var quota_limit: int = int(mil.call("get_recruit_limit")) if has_quota_api and mil.has_method("get_recruit_limit") else (quota_used + quota_remaining)
	var region_name: String = state.get_region_name(rid)
	proposal["title"] = "Reclutar %s en %s" % [unit_name, region_name]
	proposal["motive"] = "Refuerza %s (%d/%d batallones); cupo %d/%d este trimestre." % [region_name, garrison_before, max_garrison, quota_used, quota_limit]
	proposal["detail"] = "%s · factor %d · %d oro y %d PG · guarnición %d → %d." % [unit_name, unit_factor, unit_cost, pg_cost, garrison_before, garrison_before + 1]
	proposal["effect"] = "Guarnición %s: %d → %d batallones; tesoro −%d oro" % [region_name, garrison_before, garrison_before + 1, unit_cost]
	proposal["expected"] = "+1 batallón · −%d oro" % unit_cost
	proposal["button_text"] = BUTTON_TEXT
	proposal["action"] = "recruit"
	proposal["params"] = {
		"region_id": rid,
		"region_name": region_name,
		"unit_id": unit_id,
		"unit_name": unit_name,
		"qty": 1,
		"cost_gold": unit_cost,
		"factor": unit_factor,
		"garrison_before": garrison_before,
		"recruit_used_before": quota_used,
		"recruit_limit": quota_limit,
	}
	proposal["pg_cost"] = pg_cost
	proposal["target_label"] = region_name
	proposal["available"] = true
	proposal["blocked_reason"] = ""
	if mil.has_active_battle():
		proposal["available"] = false
		proposal["blocked_reason"] = "battle_active"
	elif state.treasury < unit_cost:
		proposal["available"] = false
		proposal["blocked_reason"] = "insufficient_gold"
	else:
		_mark_soft_gate(proposal, state, engine)


static func _execute_military(proposal: Dictionary, state: GameState, engine: TurnEngine) -> Dictionary:
	var mil: MilitarySystem = _mil_node()
	if mil == null:
		return {"ok": false, "reason": "no_game", "area": "military", "proposal": proposal, "text": "El sistema Militar no está cargado."}
	var params: Dictionary = proposal.get("params", {})
	var region_id: String = str(params.get("region_id", ""))
	var region_name: String = str(params.get("region_name", region_id))
	var unit_id: String = str(params.get("unit_id", ""))
	var unit_name: String = str(params.get("unit_name", unit_id))
	var before: int = mil.get_garrison_count(state.player_faction, region_id)
	var raw: Dictionary = mil.recruit(state.player_faction, region_id, unit_id, 1)
	if not bool(raw.get("ok", false)):
		return {"ok": false, "reason": str(raw.get("reason", "invalid_argument")), "area": "military", "proposal": proposal, "api": raw, "text": mil.error_text(str(raw.get("reason", "invalid_argument")))}
	var after: int = mil.get_garrison_count(state.player_faction, region_id)
	var cost_gold: int = int(raw.get("gold", 0))
	var text: String = "Hecho: reclutado 1 %s en %s por %d oro (guarnición %d → %d batallones)." % [unit_name, region_name, cost_gold, before, after]
	return {
		"ok": true,
		"reason": "ok",
		"area": "military",
		"proposal": proposal,
		"api": raw,
		"text": text,
		"effect": "Guarnición %s: %d → %d batallones; tesoro −%d oro" % [region_name, before, after, cost_gold],
		"detail": {
			"region_id": region_id,
			"unit_id": unit_id,
			"unit_name": unit_name,
			"qty": int(raw.get("qty", 1)),
			"gold": cost_gold,
			"pg_cost": int(raw.get("pg_cost", 0)),
			"garrison_before": before,
			"garrison_after": after,
		},
	}
