class_name R5MarchPlanner
extends RefCounted
## R5 — Planificador de las marchas visibles del mapa N2.
##
## Mantiene memoria estática entre reconstrucciones de MapScreen (cada `ui.go_to("map")`
## crea una pantalla nueva) para detectar:
##   - guerras NUEVAS en `state.military.wars` que implican al jugador, y
##   - ejércitos del jugador que han cambiado de región (`state.military.armies`).
##
## Devuelve planes con datos reales (id de ejército, región de origen, región
## objetivo, unidades y hombres) que MapView anima con un Tween. No modifica el
## estado de juego: es solo presentación.

const START_YEAR := 1337
const MAX_PLANS_PER_SYNC := 4

static var _initialized: bool = false
static var _player_faction: String = ""
static var _army_counter: int = -1
static var _war_counter: int = -1
static var _tracked_armies: Dictionary = {}
static var _seen_wars: Dictionary = {}


## Limpia la memoria entre campañas (útil en tests y al reiniciar partida).
static func reset_tracking() -> void:
	_initialized = false
	_player_faction = ""
	_army_counter = -1
	_war_counter = -1
	_tracked_armies.clear()
	_seen_wars.clear()


static func _turn_index(state: GameState) -> int:
	return (int(state.year) - START_YEAR) * 4 + (int(state.quarter) - 1)


static func _war_key(war: Dictionary) -> String:
	return "%s|%s|%s" % [str(war.get("a", "")), str(war.get("b", "")), str(war.get("since_turn", 0))]


static func _war_involves(war: Dictionary, faction_id: String) -> bool:
	return faction_id != "" and (str(war.get("a", "")) == faction_id or str(war.get("b", "")) == faction_id)


static func _other_side(war: Dictionary, faction_id: String) -> String:
	if str(war.get("a", "")) == faction_id:
		return str(war.get("b", ""))
	if str(war.get("b", "")) == faction_id:
		return str(war.get("a", ""))
	return ""


## Sincroniza con el estado real y devuelve los planes de marcha nuevos.
## `MapView.sync_effects()` los convierte en animaciones; llamadas sucesivas sin
## cambios devuelven un array vacío.
static func sync(state: GameState, military: MilitarySystem) -> Array:
	var plans: Array = []
	if state == null or military == null or not state.is_campaign:
		reset_tracking()
		return plans
	var mil: Dictionary = state.military if typeof(state.military) == TYPE_DICTIONARY else {}
	var army_counter: int = int(mil.get("army_counter", 0))
	var war_counter: int = int(mil.get("war_counter", 0))
	var current_turn: int = _turn_index(state)
	var armies: Array = mil.get("armies", []) if typeof(mil.get("armies", [])) == TYPE_ARRAY else []
	var wars: Array = mil.get("wars", []) if typeof(mil.get("wars", [])) == TYPE_ARRAY else []
	var is_new_campaign: bool = (not _initialized) or _player_faction != state.player_faction or army_counter < _army_counter or war_counter < _war_counter
	if is_new_campaign:
		# Primera sincronización: registrar lo existente sin animar el pasado. Solo
		# una guerra declarada en el turno actual puede producir marcha (p. ej. si
		# el mapa se abre por primera vez justo tras declarar la guerra).
		reset_tracking()
		_initialized = true
		_player_faction = state.player_faction
		for wv in wars:
			if typeof(wv) != TYPE_DICTIONARY:
				continue
			var w0: Dictionary = wv
			_seen_wars[_war_key(w0)] = true
			if plans.size() < MAX_PLANS_PER_SYNC and _war_involves(w0, state.player_faction) and int(w0.get("since_turn", -1)) == current_turn:
				var plan0: Dictionary = _plan_for_war(state, military, w0, current_turn)
				if not plan0.is_empty():
					plans.append(plan0)
		for av in armies:
			if typeof(av) == TYPE_DICTIONARY:
				var a0: Dictionary = av
				_tracked_armies[str(a0.get("id", ""))] = str(a0.get("region", ""))
		_army_counter = army_counter
		_war_counter = war_counter
		return plans

	# 1) Guerras nuevas que implican al jugador.
	var planned_armies: Dictionary = {}
	for wv in wars:
		if typeof(wv) != TYPE_DICTIONARY:
			continue
		var w: Dictionary = wv
		var key: String = _war_key(w)
		if _seen_wars.has(key):
			continue
		_seen_wars[key] = true
		if plans.size() >= MAX_PLANS_PER_SYNC or not _war_involves(w, state.player_faction):
			continue
		var plan: Dictionary = _plan_for_war(state, military, w, current_turn)
		if not plan.is_empty():
			plans.append(plan)
			planned_armies[str(plan.get("army_id", ""))] = true

	# 2) Movimientos de ejércitos del jugador que no sean ya una marcha de guerra.
	for av in armies:
		if typeof(av) != TYPE_DICTIONARY or plans.size() >= MAX_PLANS_PER_SYNC:
			continue
		var a: Dictionary = av
		if str(a.get("faction", "")) != state.player_faction:
			continue
		var aid: String = str(a.get("id", ""))
		if aid == "" or planned_armies.has(aid) or not _tracked_armies.has(aid):
			continue
		var prev_region: String = str(_tracked_armies.get(aid, ""))
		var cur_region: String = str(a.get("region", ""))
		if prev_region == "" or cur_region == "" or prev_region == cur_region:
			continue
		if state.get_region(prev_region).is_empty() or state.get_region(cur_region).is_empty():
			continue
		if (a.get("units", []) as Array).is_empty():
			continue
		plans.append(_build_plan(state, military, a, prev_region, cur_region, "move", {}, current_turn))
		planned_armies[aid] = true

	# 3) Actualizar memoria.
	_tracked_armies.clear()
	for av in armies:
		if typeof(av) == TYPE_DICTIONARY:
			var a2: Dictionary = av
			_tracked_armies[str(a2.get("id", ""))] = str(a2.get("region", ""))
	_army_counter = army_counter
	_war_counter = war_counter
	return plans


static func _build_plan(state: GameState, military: MilitarySystem, army: Dictionary, origin: String, target: String, reason: String, war: Dictionary, current_turn: int) -> Dictionary:
	var units_array: Array = army.get("units", []) if typeof(army.get("units", [])) == TYPE_ARRAY else []
	var men: int = 0
	if military != null and military.has_method("get_army_men"):
		var men_info: Dictionary = military.get_army_men(army)
		men = int(men_info.get("cur", 0))
	if men <= 0:
		for uv in units_array:
			if typeof(uv) == TYPE_DICTIONARY:
				men += int((uv as Dictionary).get("hp", 0))
	var aid: String = str(army.get("id", ""))
	return {
		"id": "march:%s:%s:%s" % [str(current_turn), aid, target],
		"army_id": aid,
		"faction": str(army.get("faction", state.player_faction)),
		"origin": origin,
		"target": target,
		"other": _other_side(war, state.player_faction) if not war.is_empty() else "",
		"units": units_array.size(),
		"men": men,
		"reason": reason,
		"war": war.duplicate(true),
		"turn": current_turn,
	}


## Plan para una guerra nueva: elige objetivo (batalla en curso, última batalla
## del turno o región enemiga adyacente) y el ejército protagonista.
static func _plan_for_war(state: GameState, military: MilitarySystem, war: Dictionary, current_turn: int) -> Dictionary:
	var player: String = state.player_faction
	var other: String = _other_side(war, player)
	if other == "":
		return {}
	var mil: Dictionary = state.military if typeof(state.military) == TYPE_DICTIONARY else {}
	var target: String = ""
	# (a) Batalla táctica N3 pendiente: región atacada.
	var battle: Dictionary = mil.get("battle", {}) if typeof(mil.get("battle", {})) == TYPE_DICTIONARY else {}
	if not battle.is_empty():
		var b_atk: String = str(battle.get("attacker", ""))
		var b_def: String = str(battle.get("defender", ""))
		var b_rid: String = str(battle.get("region_id", ""))
		if b_rid != "" and ((b_atk == player and b_def == other) or (b_atk == other and b_def == player)):
			target = b_rid
	# (b) Última batalla del turno actual contra el mismo rival (N1/N2 ya resuelta).
	if target == "":
		var last: Dictionary = mil.get("last_battle", {}) if typeof(mil.get("last_battle", {})) == TYPE_DICTIONARY else {}
		if not last.is_empty() and int(last.get("turn", -1)) == current_turn:
			var l_atk: String = str(last.get("attacker", ""))
			var l_def: String = str(last.get("defender", ""))
			var l_rid2: String = str(last.get("region_id", ""))
			if l_rid2 != "" and ((l_atk == player and l_def == other) or (l_atk == other and l_def == player)):
				target = l_rid2
	# (c) Informes del trimestre (`quarter_reports`): BattleContinue limpia
	# `last_battle` con acknowledge_battle antes de volver al mapa, así que el
	# informe de la batalla que declaró la guerra sigue disponible aquí.
	if target == "":
		var reports: Array = mil.get("quarter_reports", []) if typeof(mil.get("quarter_reports", [])) == TYPE_ARRAY else []
		for i in range(reports.size() - 1, -1, -1):
			if typeof(reports[i]) != TYPE_DICTIONARY:
				continue
			var rep: Dictionary = reports[i]
			var r_atk: String = str(rep.get("attacker", ""))
			var r_def: String = str(rep.get("defender", ""))
			var r_rid: String = str(rep.get("region_id", ""))
			if r_rid == "" or state.get_region(r_rid).is_empty():
				continue
			if (r_atk == player and r_def == other) or (r_atk == other and r_def == player):
				target = r_rid
				break
	# (d) Ocupaciones recientes: región tomada por el jugador a este rival
	# (ocupación de una guerra nueva, p. ej. N1/N2 ganada en este mismo turno).
	if target == "":
		var occupations: Dictionary = mil.get("occupations", {}) if typeof(mil.get("occupations", {})) == TYPE_DICTIONARY else {}
		var best_occ_turn: int = -1
		var occ_keys: Array = occupations.keys()
		occ_keys.sort()
		for occ_var in occ_keys:
			var occ_rid: String = str(occ_var)
			var occ_v: Variant = occupations[occ_var]
			if typeof(occ_v) != TYPE_DICTIONARY:
				continue
			var occ: Dictionary = occ_v
			if str(occ.get("by", "")) != player or str(occ.get("from", "")) != other:
				continue
			if state.get_region(occ_rid).is_empty():
				continue
			var occ_turn: int = int(occ.get("since_turn", -1))
			if occ_turn > best_occ_turn:
				best_occ_turn = occ_turn
				target = occ_rid
	# (e) Región enemiga adyacente a un ejército o a territorio propio.
	if target == "":
		target = _pick_enemy_region(state, military, player, other)
	if target == "" or state.get_region(target).is_empty():
		return {}

	var army: Dictionary = _pick_army_for_target(state, military, player, other, target, battle)
	if army.is_empty():
		return {}
	var aid: String = str(army.get("id", ""))
	var cur_region: String = str(army.get("region", ""))
	var origin: String = ""
	if _tracked_armies.has(aid):
		origin = str(_tracked_armies.get(aid, ""))
	if origin == "" or origin == cur_region:
		origin = _origin_fallback(state, player, target, cur_region)
	# Si el ejército ya está en el objetivo (p. ej. lo capturó en la batalla que
	# declaró la guerra), el origen es su región anterior o una región propia
	# adyacente al objetivo.
	if origin == "" or origin == target:
		origin = _origin_fallback(state, player, target, cur_region)
	if origin == "" or origin == target:
		return {}
	if state.get_region(origin).is_empty():
		return {}
	return _build_plan(state, military, army, origin, target, "war", war, current_turn)


static func _pick_army_for_target(state: GameState, military: MilitarySystem, player: String, other: String, target: String, battle: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_score: int = -1000
	var target_adjacent: Array = state.get_region(target).get("adjacent", []) if typeof(state.get_region(target).get("adjacent", [])) == TYPE_ARRAY else []
	var battle_armies: Array = battle.get("attacker_armies", []) if typeof(battle.get("attacker_armies", [])) == TYPE_ARRAY else []
	for av in (state.military.get("armies", []) as Array):
		if typeof(av) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = av
		if str(a.get("faction", "")) != player:
			continue
		if (a.get("units", []) as Array).is_empty():
			continue
		var aid: String = str(a.get("id", ""))
		var cur: String = str(a.get("region", ""))
		var prev: String = str(_tracked_armies.get(aid, ""))
		var score: int = 0
		if battle_armies.has(aid):
			score += 20
		if cur == target:
			score += 6
		elif target_adjacent.has(cur):
			score += 4
		if prev != "" and prev != cur:
			score += 3
			if target_adjacent.has(prev):
				score += 3
		if bool(a.get("moved", false)):
			score += 2
		if prev == "" and cur != target and not target_adjacent.has(cur):
			score -= 2
		if score > best_score:
			best_score = score
			best = a
	return best


static func _pick_enemy_region(state: GameState, military: MilitarySystem, player: String, other: String) -> String:
	var army_regions: Array = []
	for av in (state.military.get("armies", []) as Array):
		if typeof(av) == TYPE_DICTIONARY and str((av as Dictionary).get("faction", "")) == player:
			var ar: String = str((av as Dictionary).get("region", ""))
			if ar != "":
				army_regions.append(ar)
	var best: String = ""
	var best_score: int = -1
	var best_dist: float = 1.0e12
	var keys: Array = state.regions.keys()
	keys.sort()
	for rid_var in keys:
		var rid: String = str(rid_var)
		var region: Dictionary = state.get_region(rid)
		if str(region.get("faction", "")) != other:
			continue
		var adjacent: Array = region.get("adjacent", []) if typeof(region.get("adjacent", [])) == TYPE_ARRAY else []
		var score: int = 0
		for ar2 in army_regions:
			if adjacent.has(ar2):
				score = maxi(score, 6)
				break
		if score < 6:
			for adj_var in adjacent:
				if str(state.get_region(str(adj_var)).get("faction", "")) == player:
					score = maxi(score, 3)
					break
		# Desempate: región enemiga más cercana (etiqueta) a algún ejército propio.
		var pos_value: Variant = region.get("label_pos", null)
		var dist: float = 1.0e12
		if typeof(pos_value) == TYPE_ARRAY and (pos_value as Array).size() >= 2:
			var p: Vector2 = Vector2(float((pos_value as Array)[0]), float((pos_value as Array)[1]))
			for ar3 in army_regions:
				var ap: Variant = state.get_region(str(ar3)).get("label_pos", null)
				if typeof(ap) == TYPE_ARRAY and (ap as Array).size() >= 2:
					dist = minf(dist, p.distance_to(Vector2(float((ap as Array)[0]), float((ap as Array)[1]))))
		if score > best_score or (score == best_score and dist < best_dist):
			best_score = score
			best_dist = dist
			best = rid
	return best


static func _origin_fallback(state: GameState, player: String, target: String, cur_region: String) -> String:
	if cur_region != "" and cur_region != target and state.get_region(cur_region).get("faction", "") == player:
		return cur_region
	var adjacent: Array = state.get_region(target).get("adjacent", []) if typeof(state.get_region(target).get("adjacent", [])) == TYPE_ARRAY else []
	var owned_adjacent: Array = []
	for adj_var in adjacent:
		var aid: String = str(adj_var)
		if str(state.get_region(aid).get("faction", "")) == player:
			owned_adjacent.append(aid)
	owned_adjacent.sort()
	if not owned_adjacent.is_empty():
		return str(owned_adjacent[0])
	# Último recurso: región propia más cercana a la etiqueta del objetivo.
	var best: String = ""
	var best_dist: float = 1.0e12
	var target_pos: Variant = state.get_region(target).get("label_pos", null)
	var tp: Vector2 = Vector2.ZERO
	var has_tp: bool = typeof(target_pos) == TYPE_ARRAY and (target_pos as Array).size() >= 2
	if has_tp:
		tp = Vector2(float((target_pos as Array)[0]), float((target_pos as Array)[1]))
	for rid_var in state.regions.keys():
		var rid: String = str(rid_var)
		if str(state.get_region(rid).get("faction", "")) != player:
			continue
		var pos_value: Variant = state.get_region(rid).get("label_pos", null)
		if not has_tp or typeof(pos_value) != TYPE_ARRAY or (pos_value as Array).size() < 2:
			continue
		var d: float = tp.distance_to(Vector2(float((pos_value as Array)[0]), float((pos_value as Array)[1])))
		if d < best_dist:
			best_dist = d
			best = rid
	return best
