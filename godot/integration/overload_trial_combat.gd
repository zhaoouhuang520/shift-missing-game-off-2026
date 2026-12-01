extends RefCounted

## Models the authored story arena without a browser, a save file, or a scene tree.
## Geometry is in 1280 × 720 arena pixels and all times are in game seconds.
const CATALOG_PATH := "res://integration/overload_trial_data.json"
const ARENA_MIN := Vector2(22.0, 74.0)
const ARENA_MAX := Vector2(1258.0, 602.0)
const PLAYER_RADIUS := 15.0
const PLAYER_SPEED := 350.0
const ENEMY_CAP := 420
const HOSTILE_SHOT_CAP := 320
const EFFECT_CAP := 420
const SUPPORT_LIMITS := {"warden": 3, "healer": 6, "summoner": 4, "sniper": 24}
const SLOT_IDS := ["tap", "combo", "short", "hold"]
const HAZARD := Color("#eb5a64")
const MINT := Color("#9ed0d2")
const COPPER := Color("#e5be83")

var arena := Vector2(1280.0, 720.0)
var position := Vector2(640.0, 360.0)
var aim := Vector2.RIGHT
var hp := 200.0
var max_hp := 200.0
var elapsed := 0.0
var wave_index := -1
var mode := "story"
var wave_name := ""
var kills := 0
var level := 1
var xp := 0.0
var xp_needed := 11.0
var elite_kills := 0
var boss_dead := false
var result := ""
var choices: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var gems: Array[Dictionary] = []
var effects: Array[Dictionary] = []
var zones: Array[Dictionary] = []
var slots: Dictionary = {}
var skills: Dictionary = {}
var wave_color := HAZARD
var wave_tip := ""
var boss_hp := 0.0
var boss_max_hp := 0.0
var player_hurt := 0.0

var _locale := "zh"
var _catalog: Dictionary
var _waves: Array
var _wave_times: Array
var _enemy_defs: Dictionary
var _skill_defs: Dictionary
var _rarity: Dictionary
var _blessings: Dictionary = {}
var _wave_seconds := 210.0
var _velocity := Vector2.ZERO
var _move_intent := Vector2.ZERO
var _pointer_heading := Vector2.RIGHT
var _i_time := 0.0
var _haste_time := 0.0
var _haste := 1.0
var _slow_time := 0.0
var _slow_amount := 0.0
var _spawn_time := 0.4
var _squad_time := 7.0
var _boss_result_time := -1.0
var _pending_levels := 0
var _serial := 0
var _zone_serial := 0
var _rng := RandomNumberGenerator.new()
var _scheduled: Array[Dictionary] = []
var _selected_cards: Array[Dictionary] = []
var _holding := false


func configure(data: Dictionary) -> void:
	var catalog_value: Variant = data.get("catalog")
	if catalog_value is Dictionary:
		_catalog = catalog_value
	else:
		var authored: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
		_catalog = authored if authored is Dictionary else {}
	_waves = _catalog.get("waves", [])
	_wave_times = _catalog.get("story_wave_times", [])
	_enemy_defs = _catalog.get("enemies", {})
	_skill_defs = _catalog.get("skills", {})
	_rarity = _catalog.get("rarity", {})
	mode = "classic" if data.get("mode") == "classic" else "story"
	_wave_seconds = float(_catalog.get("classic_time", 480)) if mode == "classic" else float(_catalog.get("story_time", 210))
	if mode == "classic":
		_wave_times = []
		for wave: Dictionary in _waves:
			_wave_times.append(float(wave.t))
	_rng.randomize()
	_locale = "en" if data.get("language") == "en" else "zh"
	_blessings.clear()
	var blessing_data: Variant = data.get("blessings", [])
	if blessing_data is Array or blessing_data is PackedStringArray or blessing_data is Dictionary:
		for key in blessing_data:
			if not blessing_data is Dictionary or blessing_data[key]:
				_blessings[str(key).to_lower()] = true
	position = arena / 2.0
	aim = Vector2.RIGHT
	max_hp = 200.0
	hp = max_hp
	elapsed = 0.0
	wave_index = -1
	wave_name = ""
	wave_color = HAZARD
	wave_tip = ""
	kills = 0
	level = 1
	xp = 0.0
	xp_needed = _xp_need()
	elite_kills = 0
	boss_dead = false
	boss_hp = 0.0
	boss_max_hp = 0.0
	result = ""
	player_hurt = 0.0
	_velocity = Vector2.ZERO
	_move_intent = Vector2.ZERO
	_pointer_heading = Vector2.RIGHT
	_i_time = 0.0
	_haste_time = 0.0
	_haste = 1.0
	_slow_time = 0.0
	_slow_amount = 0.0
	_spawn_time = 0.4
	_squad_time = 7.0
	_boss_result_time = -1.0
	_pending_levels = 0
	_serial = 0
	_zone_serial = 0
	_holding = false
	choices.clear()
	enemies.clear()
	projectiles.clear()
	gems.clear()
	effects.clear()
	zones.clear()
	_scheduled.clear()
	_selected_cards.clear()
	skills = {"slash": {"level": 1, "rarity": "common"}}
	slots.clear()
	for definition: Dictionary in _catalog.get("slots", []):
		var id: String = "combo" if definition.id == "multi" else definition.id
		slots[id] = {
			"id": id, "unlocked": id == "tap", "name": _copy(definition, "name"),
			"glyph": str(definition.glyph), "color": Color(definition.color),
			"cd": 0.0, "cd_max": float(definition.cd), "dmg": float(definition.dmg),
			"range": float(definition.range), "casts": int(definition.casts),
			"interval": float(definition.interval), "level": 1, "capacity": 2,
			"charges": 0, "max_charges": 6, "charge_time": 0.0,
			"skills": ["slash"] if id == "tap" else []
		}
	if not _waves.is_empty() and _wave_times.size() == _waves.size():
		_start_wave(0)
	else:
		push_error("Overload trial is missing its authored story catalogue")


func _copy(item: Dictionary, key: String) -> String:
	if _locale == "en":
		return str(item.get(key + "_en", item.get(key, "")))
	return str(item.get(key, ""))


func _tr(zh: String, en: String) -> String:
	return en if _locale == "en" else zh


func set_language(language: String) -> void:
	_locale = "en" if language == "en" else "zh"
	if wave_index >= 0:
		wave_name = _copy(_waves[wave_index], "name")
		wave_tip = _copy(_waves[wave_index], "tip")
	for definition: Dictionary in _catalog.get("slots", []):
		var id: String = "combo" if definition.id == "multi" else definition.id
		if slots.has(id):
			slots[id].name = _copy(definition, "name")
	for enemy in enemies:
		enemy.name = _copy(_enemy_defs[enemy.kind], "name")
	_refresh_choice_text()


func skill_name(id: String) -> String:
	return _copy(_skill_defs.get(id, {}), "name")


func result_tier() -> int:
	if result.is_empty():
		return 0
	if boss_dead:
		return 3
	var thresholds: Dictionary = _catalog.get("result", {})
	if elite_kills > 0 or elapsed >= float(thresholds.get("a_seconds", 150)):
		return 2
	return 1 if elapsed >= float(thresholds.get("b_seconds", 90)) else 0


func _xp_need() -> float:
	return roundf(8.0 + level * 3.0 + 0.14 * level * level)


func advance(dt: float, movement: Vector2, aim_target: Vector2) -> void:
	if not result.is_empty() or not choices.is_empty() or wave_index < 0:
		return
	var delta := clampf(dt, 0.0, 0.05)
	if delta <= 0.0:
		return
	elapsed += delta
	if mode == "story":
		elapsed = minf(elapsed, _wave_seconds)
	_move_intent = movement.limit_length()
	_haste_time = maxf(0.0, _haste_time - delta)
	var speed: float = PLAYER_SPEED * (_haste if _haste_time > 0.0 else 1.0)
	_velocity = _velocity.lerp(_move_intent * speed, 1.0 - exp(-delta * 13.0))
	position = (position + _velocity * delta).clamp(ARENA_MIN, ARENA_MAX)
	var heading := aim_target - position
	if heading.length_squared() >= 36.0:
		_pointer_heading = heading.normalized()
	var target := _nearest(position, 300.0, {}, true)
	if not target.is_empty():
		aim = position.direction_to(target.pos)
	elif heading.length_squared() >= 36.0:
		aim = _pointer_heading
	_i_time = maxf(0.0, _i_time - delta)
	player_hurt = maxf(0.0, player_hurt - delta)
	_slow_time = maxf(0.0, _slow_time - delta)
	if _slow_time <= 0.0:
		_slow_amount = 0.0
	_update_slots(delta)
	_update_spawns(delta)
	_update_enemies(delta)
	_update_shots(delta)
	_update_zones(delta)
	_update_gems(delta)
	_update_effects(delta)
	if not result.is_empty():
		return
	if mode == "story" and elapsed + 0.000001 >= _wave_seconds:
		elapsed = _wave_seconds
		_end("boss" if boss_dead else "timer")
		return
	if boss_dead:
		_boss_result_time -= delta
		if _boss_result_time <= 0.0:
			_end("boss")
			return
	if _pending_levels > 0:
		_open_choices()
	_update_scheduled(delta)


func _end(reason: String) -> void:
	if result.is_empty():
		result = reason
		choices.clear()
		_set_hold_state(false)
		_scheduled.clear()


func _start_wave(index: int) -> void:
	wave_index = index
	var wave: Dictionary = _waves[index]
	wave_name = _copy(wave, "name")
	wave_tip = _copy(wave, "tip")
	wave_color = Color(wave.color)
	_spawn_time = 0.3
	_squad_time = _rng.randf_range(5.0, 8.0)
	var count := mini(40, 10 + index * 4)
	for i in range(count):
		var angle := float(i) / count * TAU + _rng.randf_range(-0.06, 0.06)
		var spawn := (position + Vector2.from_angle(angle) * arena.x * 0.62)
		spawn = spawn.clamp(Vector2(-70.0, -70.0), arena + Vector2(70.0, 70.0))
		_spawn_enemy(_weighted_id(wave.pool), spawn)
	if wave.get("elite", false):
		_spawn_enemy("elite", Vector2(-70.0, _rng.randf_range(80.0, arena.y - 120.0)))
	if wave.get("boss", false):
		_spawn_enemy("boss", Vector2(arena.x / 2.0, -90.0), float(_catalog.get("story_boss_hp", 3000)) if mode == "story" else 0.0)


func _weighted_id(weights: Dictionary) -> String:
	var total := 0.0
	for value in weights.values():
		total += float(value)
	var pick := _rng.randf() * total
	for id in weights:
		pick -= float(weights[id])
		if pick <= 0.0 and float(weights[id]) > 0.0:
			return str(id)
	return ""


func _update_spawns(dt: float) -> void:
	while wave_index + 1 < _waves.size() and elapsed + 0.000001 >= float(_wave_times[wave_index + 1]):
		_start_wave(wave_index + 1)
	var wave: Dictionary = _waves[wave_index]
	_spawn_time -= dt
	if _spawn_time <= 0.0 and enemies.size() < ENEMY_CAP:
		_spawn_time = float(wave.spawn) * _rng.randf_range(0.82, 1.18)
		var extra := int(wave_index >= 3 and elapsed - float(_wave_times[wave_index]) > 30.0 * _wave_seconds / 480.0)
		var side := _rng.randi_range(0, 3)
		for i in range(int(wave.count) + extra):
			var edge := _rng.randf_range(44.0, 84.0)
			_spawn_enemy(_weighted_id(wave.pool), _edge_spawn(side, edge))
	_squad_time -= dt
	if _squad_time <= 0.0:
		_squad_time = _rng.randf_range(12.0, 16.0)
		if enemies.size() < ENEMY_CAP - 20:
			var side := _rng.randi_range(0, 3)
			var center := Vector2(_rng.randf_range(arena.x * 0.2, arena.x * 0.8), _rng.randf_range(arena.y * 0.15, arena.y * 0.85))
			match side:
				0: center.y = -70.0
				1: center.x = arena.x + 70.0
				2: center.y = arena.y + 70.0
				3: center.x = -70.0
			for i in range(mini(22, 8 + wave_index * 2)):
				_spawn_enemy(_weighted_id(wave.pool), center + _random_vector(100.0))


func _edge_spawn(side: int, margin: float) -> Vector2:
	match side:
		0: return Vector2(_rng.randf_range(0.0, arena.x), -margin)
		1: return Vector2(arena.x + margin, _rng.randf_range(0.0, arena.y))
		2: return Vector2(_rng.randf_range(0.0, arena.x), arena.y + margin)
	return Vector2(-margin, _rng.randf_range(0.0, arena.y))


func _random_vector(extent: float) -> Vector2:
	return Vector2(_rng.randf_range(-extent, extent), _rng.randf_range(-extent, extent))


func _spawn_enemy(id: String, at: Vector2, override_hp := 0.0) -> Dictionary:
	if not _enemy_defs.has(id):
		return {}
	var definition: Dictionary = _enemy_defs[id]
	if enemies.size() >= ENEMY_CAP and id != "elite" and id != "boss":
		return {}
	if SUPPORT_LIMITS.has(id):
		var count := 0
		for enemy in enemies:
			if enemy.kind == id and not enemy.dead:
				count += 1
		if count >= int(SUPPORT_LIMITS[id]):
			return {}
	var wave: Dictionary = _waves[wave_index]
	var hit_points := float(definition.hp) * (1.0 if id == "boss" else float(wave.hp) * (1.0 + elapsed / 220.0))
	if override_hp > 0.0:
		hit_points = override_hp
	var speed_scale := 1.0 if id == "boss" else float(wave.speed) * _rng.randf_range(0.9, 1.1)
	var damage_scale := 1.0 if id == "boss" else 0.9 + float(wave.hp) * 0.1
	_serial += 1
	var enemy := {
		"id": _serial, "kind": id, "ai": str(definition.ai), "name": _copy(definition, "name"),
		"pos": at, "r": float(definition.r), "color": Color(definition.color),
		"hp": hit_points, "max_hp": hit_points, "speed": float(definition.speed) * speed_scale,
		"dmg": float(definition.dmg) * damage_scale, "damage_scale": damage_scale,
		"xp": int(definition.xp), "sides": int(definition.sides),
		"dead": false, "spawn": 0.35, "vel": Vector2.ZERO, "warded": 0.0,
		"stun": 0.0, "slow": 0.0, "invulnerable": 0.0, "flash": 0.0,
		"burn": 0.0, "burn_dps": 0.0, "burn_tick": 0.0,
		"mark": 0.0, "mark_mul": 1.0, "rotate": _rng.randf_range(0.0, TAU),
		"wobble": _rng.randf_range(0.0, TAU), "stand_off": _rng.randf_range(0.0, 34.0),
		"orbit_dir": 1.0 if _rng.randf() < 0.5 else -1.0,
		"phase": 0, "born": elapsed, "attack_time": 2.6, "summon_time": 5.0,
		"phase_time": _rng.randf_range(1.2, float(definition.get("phase", 3.0))),
		"fire_time": _rng.randf_range(0.8, float(definition.get("fire", 2.4))),
		"skill_time": _rng.randf_range(1.4, float(definition.get("skillCd", definition.get("summonCd", 3.4)))),
		"charge": 0.0, "charging": false, "warning": Vector2.ZERO
	}
	enemies.append(enemy)
	if id == "boss":
		boss_max_hp = hit_points
		boss_hp = hit_points
	return enemy



func _nearest(from: Vector2, radius: float, ignored: Dictionary = {}, include_phased := false) -> Dictionary:
	var best: Dictionary = {}
	var depth := radius * radius
	for enemy in enemies:
		if enemy.dead or ignored.has(enemy.id) or (not include_phased and float(enemy.invulnerable) > 0.0):
			continue
		var point: Vector2 = enemy.pos
		var distance := from.distance_squared_to(point)
		if distance < depth:
			best = enemy
			depth = distance
	return best


func _update_enemies(dt: float) -> void:
	var global_slow := 1.0 - _slow_amount
	for index in range(enemies.size() - 1, -1, -1):
		var e := enemies[index]
		if e.dead:
			enemies.remove_at(index)
			continue
		e.flash = maxf(0.0, float(e.flash) - dt)
		if float(e.spawn) > 0.0:
			e.spawn = float(e.spawn) - dt
			e.rotate = float(e.rotate) + dt * 3.0
			continue
		for timer in ["invulnerable", "slow", "mark", "stun"]:
			e[timer] = maxf(0.0, float(e[timer]) - dt)
		if float(e.burn) > 0.0:
			e.burn = float(e.burn) - dt
			e.burn_tick = float(e.burn_tick) - dt
			if float(e.burn_tick) <= 0.0:
				e.burn_tick = 0.35
				_hit(e, float(e.burn_dps) * 0.35, 0.0, {"quiet": true})
			if e.dead:
				continue
		var at: Vector2 = e.pos
		var gap := position - at
		var distance := gap.length()
		var toward := gap.normalized()
		var heading := toward
		var tangent := Vector2(-toward.y, toward.x)
		var ai := str(e.ai)
		var kiter := ai in ["ranged", "healer", "summoner", "sniper"]
		if ai == "zig":
			heading = (toward + tangent * sin(elapsed * 7.0 + float(e.wobble)) * 0.85).normalized()
		elif kiter:
			var far := 420.0 if ai == "sniper" else 300.0
			var near := 250.0 if ai == "sniper" else 180.0
			if distance < near:
				heading = -toward
			elif distance < far:
				heading = tangent
		elif ai == "phase":
			e.phase_time = float(e.phase_time) - dt
			if float(e.phase_time) <= 0.0:
				e.phase_time = 3.2
				e.invulnerable = 1.1
				var travel := clampf(distance - 60.0, 0.0, 160.0)
				_fx("ring", at, 54.0, e.color, 0.35)
				var end := at + toward * travel
				_fx("trail", at, 0.0, e.color, 0.25, {"to": end})
				at = end
		if float(e.stun) <= 0.0:
			var speed := float(e.speed) * global_slow * (0.55 if float(e.slow) > 0.0 else 1.0)
			if not kiter and ai != "boss" and distance < float(e.r) + PLAYER_RADIUS + float(e.stand_off):
				heading = tangent * float(e.orbit_dir)
				speed *= 0.5
			at += heading * speed * dt
		var knock_velocity: Vector2 = e.vel
		e.pos = at + knock_velocity * dt
		e.vel = knock_velocity * exp(-dt * 7.0)
		e.rotate = float(e.rotate) + dt * (0.5 if ai == "boss" else 0.8)
		if distance < float(e.r) + PLAYER_RADIUS + 2.0:
			if ai == "bomber":
				_kill(e)
			else:
				_hurt(float(e.dmg))
		if not result.is_empty() or e.dead:
			continue
		if float(e.stun) > 0.0:
			if ai == "sniper":
				e.charging = false
				e.charge = 0.0
			continue
		match ai:
			"ranged":
				e.fire_time = float(e.fire_time) - dt
				if float(e.fire_time) <= 0.0 and distance < 560.0:
					e.fire_time = 2.4 * _rng.randf_range(0.85, 1.15)
					_hostile(e.pos, toward.angle(), 250.0, float(e.dmg) * 0.65, 5.0)
			"healer": _healer(e, dt)
			"summoner": _summoner(e, dt)
			"sniper": _sniper(e, dt, distance)
			"boss": _boss(e, dt, distance)
	_ward_auras()
	_separate_enemies()


func _healer(e: Dictionary, dt: float) -> void:
	e.skill_time = float(e.skill_time) - dt
	if float(e.skill_time) > 0.0:
		return
	var definition: Dictionary = _enemy_defs.healer
	e.skill_time = float(definition.skillCd)
	var healed := 0
	var at: Vector2 = e.pos
	var radius := float(definition.healR)
	for other in enemies:
		if other.dead or other.id == e.id or other.kind == "boss" or float(other.hp) >= float(other.max_hp):
			continue
		if at.distance_squared_to(other.pos) > radius * radius:
			continue
		var amount := minf(float(other.max_hp) - float(other.hp), float(other.max_hp) * float(definition.healPct))
		if amount < 1.0:
			continue
		other.hp = float(other.hp) + amount
		_fx("bolt", at, 0.0, MINT, 0.22, {"to": other.pos})
		healed += 1
		if healed >= 4:
			break
	if healed > 0:
		_fx("ring", at, radius * 0.55, MINT, 0.45)


func _summoner(e: Dictionary, dt: float) -> void:
	e.skill_time = float(e.skill_time) - dt
	if float(e.skill_time) > 0.0:
		return
	e.skill_time = float(_enemy_defs.summoner.summonCd)
	for index in range(3):
		var angle := float(index) * TAU / 3.0 + _rng.randf_range(0.0, 0.4)
		_spawn_enemy("mite", e.pos + Vector2.from_angle(angle) * 34.0)
	_fx("ring", e.pos, 72.0, e.color, 0.42)


func _sniper(e: Dictionary, dt: float, distance: float) -> void:
	var definition: Dictionary = _enemy_defs.sniper
	if e.charging:
		e.charge = float(e.charge) + dt
		e.warning = position
		if float(e.charge) >= float(definition.charge):
			e.charging = false
			e.charge = 0.0
			e.skill_time = float(definition.fireCd)
			var direction := position - Vector2(e.pos)
			_hostile(e.pos, direction.angle(), 640.0, float(definition.bdmg) * float(e.damage_scale), 7.0)
			_fx("bolt", e.pos, 0.0, HAZARD, 0.2, {"to": e.pos + direction.normalized() * 54.0})
	else:
		e.skill_time = float(e.skill_time) - dt
		if float(e.skill_time) <= 0.0 and distance < 720.0:
			e.charging = true
			e.charge = 0.0
			e.warning = position


func _ward_auras() -> void:
	for e in enemies:
		e.warded = 0.0
	for e in enemies:
		if e.dead or e.kind != "warden":
			continue
		var at: Vector2 = e.pos
		var radius := float(_enemy_defs.warden.wardR)
		var reduction := float(_enemy_defs.warden.wardMul)
		for other in enemies:
			if other.dead or other.id == e.id or other.kind == "boss":
				continue
			if at.distance_squared_to(other.pos) < radius * radius:
				other.warded = maxf(float(other.warded), reduction)


func _separate_enemies() -> void:
	var grid: Dictionary = {}
	for enemy in enemies:
		if enemy.dead or enemy.kind == "boss" or float(enemy.spawn) > 0.0:
			continue
		var at: Vector2 = enemy.pos
		var cell := Vector2i(floori(at.x / 44.0), floori(at.y / 44.0))
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(enemy)
	for cell: Vector2i in grid:
		for e: Dictionary in grid[cell]:
			for y in range(-1, 2):
				for x in range(-1, 2):
					var close: Array = grid.get(cell + Vector2i(x, y), [])
					for other: Dictionary in close:
						if other.id == e.id:
							continue
						var shift: Vector2 = e.pos - other.pos
						var min_gap := (float(e.r) + float(other.r)) * 0.92
						if absf(shift.x) >= min_gap or absf(shift.y) >= min_gap:
							continue
						var gap := shift.length()
						if gap < min_gap and gap > 0.001:
							e.pos = e.pos + shift / gap * (min_gap - gap) * 0.35


func _boss(e: Dictionary, dt: float, distance: float) -> void:
	var age := elapsed - float(e.born)
	var life := float(e.hp) / float(e.max_hp)
	if int(e.phase) == 0 and (life < 0.66 or age > 15.0):
		e.phase = 1
		e.speed = float(e.speed) * 1.18
		_radial(e, 14, 240.0)
	if int(e.phase) == 1 and (life < 0.33 or age > 30.0):
		e.phase = 2
		e.speed = float(e.speed) * 1.15
		_radial(e, 22, 280.0)
	e.attack_time = float(e.attack_time) - dt
	if float(e.attack_time) <= 0.0:
		var phase := int(e.phase)
		e.attack_time = [3.2, 2.6, 2.1][phase]
		_radial(e, 12 + phase * 5, 220.0 + phase * 30.0)
	e.summon_time = float(e.summon_time) - dt
	if float(e.summon_time) <= 0.0:
		e.summon_time = 9.0
		for index in range(4):
			var angle := float(index) * TAU / 4.0 + _rng.randf()
			var at: Vector2 = e.pos + Vector2.from_angle(angle) * 80.0
			_spawn_enemy(_weighted_id({"grunt": 5, "runner": 3, "brute": 2}), at)
		_fx("ring", e.pos, 130.0, HAZARD, 0.5)
	if distance < float(e.r) + PLAYER_RADIUS + 4.0:
		_hurt(float(e.dmg))


func _radial(e: Dictionary, count: int, speed: float) -> void:
	for index in range(count):
		var angle := float(index) / count * TAU + _rng.randf_range(-0.04, 0.04)
		_hostile(e.pos, angle, speed, 14.0, 8.0)
	_fx("ring", e.pos, 180.0, HAZARD, 0.4)


func _hostile(at: Vector2, angle: float, speed: float, damage: float, radius: float) -> void:
	var count := 0
	for shot in projectiles:
		if shot.hostile:
			count += 1
	if count < HOSTILE_SHOT_CAP:
		_shot("hostile", at, angle, speed, radius, damage, 1, 5.0, HAZARD, {"hostile": true})


func _hit(e: Dictionary, damage: float, knock: float, options: Dictionary = {}) -> void:
	if e.dead or float(e.invulnerable) > 0.0:
		return
	if float(e.warded) > 0.0 and e.kind != "boss":
		damage *= float(e.warded)
	if float(e.mark) > 0.0:
		damage *= float(e.mark_mul)
	e.hp = float(e.hp) - damage
	e.flash = 0.08 if float(e.hp) <= 0.0 else 0.06
	if options.get("burn", 0):
		e.burn = maxf(float(e.burn), float(options.burn))
		e.burn_dps = maxf(float(e.burn_dps), float(options.get("burnDps", 0)))
	for status in ["slow", "stun"]:
		e[status] = maxf(float(e[status]), float(options.get(status, 0)))
	if knock != 0.0:
		var at: Vector2 = e.pos
		var resistance := float(_enemy_defs[e.kind].get("knockRes", 1.0))
		e.vel = e.vel + (at - position).normalized() * knock * resistance * (1.25 if _blessings.has("g") else 1.0)
	if not options.get("quiet", false) and effects.size() < 260:
		var at: Vector2 = e.pos
		# Attach contact ink to the existing number. This keeps the FX count and RNG sequence intact.
		var hit_ink := {"text": str(roundi(damage)), "impact": at, "impact_radius": float(e.r),
			"impact_heading": position.direction_to(at).angle(),
			"impact_style": str(options.get("visual_id", options.get("kind", "")))}
		_fx("text", at + Vector2(_rng.randf_range(-7.0, 7.0), -10.0), 0.0, options.get("color", Color("#f5ecd8")),
			0.45, hit_ink)
	if e.kind == "boss":
		boss_hp = maxf(0.0, float(e.hp))
	if float(e.hp) <= 0.0:
		_kill(e)


func _kill(e: Dictionary) -> void:
	if e.dead:
		return
	e.dead = true
	e.hp = 0.0
	kills += 1
	var at: Vector2 = e.pos
	var definition: Dictionary = _enemy_defs[e.kind]
	if e.kind == "boss":
		boss_dead = true
		_boss_result_time = 1.4
		for i in range(8):
			var angle := float(i) * TAU / 8.0
			_fx("shock", at + Vector2.from_angle(angle) * 30.0, 220.0, COPPER if i % 2 else HAZARD, 0.7)
		_drop_gem(at, int(e.xp), true)
		return
	if e.kind == "elite":
		elite_kills += 1
		_fx("shock", at, 150.0, COPPER, 0.5)
	for i in range(int(definition.get("split", 0))):
		var child := _spawn_enemy("mite", at + _random_vector(16.0), maxf(8.0, float(e.max_hp) * 0.12))
		if not child.is_empty():
			child.speed = float(e.speed) * 1.15
	if e.kind == "bomber":
		var radius := float(definition.bombR)
		_fx("shock", at, radius, Color("#d4a36a"), 0.5)
		_fx("ring", at, radius * 0.8, Color("#fff8e8"), 0.28)
		if at.distance_squared_to(position) < pow(radius + PLAYER_RADIUS, 2.0):
			_hurt(float(definition.bombDmg) * float(e.damage_scale))
	_drop_gem(at, int(e.xp))
	_fx("burst", at, float(e.r) * 1.5, e.color, 0.35)


func _hurt(damage: float) -> void:
	if _i_time > 0.0 or not result.is_empty():
		return
	hp = maxf(0.0, hp - damage)
	_i_time = 1.05 + (0.35 if _blessings.has("q") else 0.0)
	player_hurt = 0.3
	_fx("text", position + Vector2(0.0, -24.0), 0.0, HAZARD, 0.6, {"text": "-%d" % roundi(damage)})
	if hp <= 0.0:
		_end("dead")


func _drop_gem(at: Vector2, value: int, big := false) -> void:
	gems.append({
		"pos": at, "r": 9.0 if big else 5.0, "value": value, "big": big,
		"color": COPPER if big else MINT, "vel": _random_vector(60.0), "life": 0.0
	})


func _update_gems(dt: float) -> void:
	var radius := 340.0 if _blessings.has("g") else 260.0
	for i in range(gems.size() - 1, -1, -1):
		var gem := gems[i]
		var at: Vector2 = gem.pos
		var gap := position - at
		var distance := gap.length_squared()
		gem.life = float(gem.life) + dt
		if distance < radius * radius or float(gem.life) > 6.0:
			var pull := 420.0 if float(gem.life) > 6.0 else 560.0
			gem.pos = at + gap.normalized() * pull * dt
		else:
			gem.pos = at + gem.vel * dt
			gem.vel = gem.vel * 0.94
		if distance < 34.0 * 34.0:
			xp += float(gem.value)
			gems.remove_at(i)
			while xp >= xp_needed:
				xp -= xp_needed
				level += 1
				xp_needed = _xp_need()
				_pending_levels += 1


func _fx(kind: String, at: Vector2, radius: float, color: Color, life: float, extra: Dictionary = {}) -> void:
	if effects.size() >= EFFECT_CAP:
		return
	var effect := {"kind": kind, "pos": at, "r": radius, "color": color, "life": life, "max_life": life}
	effect.merge(extra, true)
	effects.append(effect)


func _update_effects(dt: float) -> void:
	for i in range(effects.size() - 1, -1, -1):
		var effect := effects[i]
		effect.life = float(effect.life) - dt
		if float(effect.life) <= 0.0:
			effects.remove_at(i)
		elif effect.kind == "text":
			effect.pos = effect.pos + Vector2(0.0, -30.0 * dt)



func _slot_id(id: String) -> String:
	return "combo" if id == "multi" else id


func cast(slot: String) -> bool:
	if not result.is_empty() or not choices.is_empty():
		return false
	var id := _slot_id(slot)
	var state: Dictionary = slots.get(id, {})
	if not state.get("unlocked", false) or state.skills.is_empty():
		return false
	if id == "hold":
		if int(state.charges) < 1:
			return false
		set_holding(false)
		return true
	if float(state.cd) > 0.0:
		return false
	_fire_slot(state, int(state.casts), float(state.interval), 0.09)
	state.cd = state.cd_max
	var radius := 62.0
	if id == "short":
		radius = 150.0
	elif id == "combo":
		radius = 76.0
	_fx("shock" if id == "short" else "ring", position, radius, state.color, 0.32)
	return true


func set_holding(active: bool) -> void:
	if active == _holding:
		return
	var state: Dictionary = slots.get("hold", {})
	if state.is_empty():
		return
	if active:
		if not result.is_empty() or not choices.is_empty() or not state.unlocked or state.skills.is_empty():
			return
		_holding = true
		state.charges = 1
		state.charge_time = 0.0
		_fx("ring", position, 40.0, state.color, 0.2)
	else:
		var count := int(state.charges)
		_set_hold_state(false)
		if count <= 0 or not result.is_empty() or not choices.is_empty():
			return
		_fire_slot(state, count, 0.055, 0.07)
		_fx("shock", position, 120.0 + count * 16.0, state.color, 0.42)


func cancel_holding() -> void:
	_set_hold_state(false)


func _set_hold_state(active: bool) -> void:
	_holding = active
	if slots.has("hold"):
		slots.hold.charges = 0
		slots.hold.charge_time = 0.0


func _update_slots(dt: float) -> void:
	for state: Dictionary in slots.values():
		state.cd = maxf(0.0, float(state.cd) - dt)
	if not _holding:
		return
	var state: Dictionary = slots.hold
	var step := maxf(0.1, float(state.cd_max))
	state.charge_time = float(state.charge_time) + dt
	while float(state.charge_time) >= step and int(state.charges) < int(state.max_charges):
		state.charge_time = float(state.charge_time) - step
		state.charges = int(state.charges) + 1
		_fx("ring", position, 34.0 + int(state.charges) * 4.0, state.color, 0.18)
	if int(state.charges) >= int(state.max_charges):
		state.charge_time = 0.0


func _fire_slot(state: Dictionary, count: int, interval: float, spread: float) -> void:
	var equipped: Array = state.skills.duplicate()
	var mod := {"dmg": state.dmg, "range": state.range, "casts": count}
	for i in range(count):
		var offset := (i - (count - 1) / 2.0) * spread
		if i == 0:
			_cast_list(equipped, mod, offset, i)
		else:
			var cast_index := 0 if state.id == "hold" else i
			_schedule(i * interval, func() -> void: _cast_list(equipped, mod, offset, cast_index))


func _cast_list(equipped: Array, mod: Dictionary, offset: float, index: int) -> void:
	for id in equipped:
		if not result.is_empty():
			return
		_cast_skill(str(id), mod, offset, index)


func _schedule(seconds: float, callback: Callable) -> void:
	_scheduled.append({"time": seconds, "callback": callback})


func _update_scheduled(dt: float) -> void:
	for i in range(_scheduled.size() - 1, -1, -1):
		if not result.is_empty():
			return
		var scheduled := _scheduled[i]
		scheduled.time = float(scheduled.time) - dt
		if float(scheduled.time) <= 0.0:
			_scheduled.remove_at(i)
			scheduled.callback.call()


func _card(kind: String, id: String, weight: float) -> Dictionary:
	return {"kind": kind, "id": id, "weight": weight}


func _pick_card(pool: Array[Dictionary]) -> Dictionary:
	if pool.is_empty():
		return {}
	var total := 0.0
	for option in pool:
		total += float(option.weight)
	var pick := _rng.randf() * total
	for option in pool:
		pick -= float(option.weight)
		if pick <= 0.0:
			return option
	return pool.back()


func _rarity_boost(rarity: String) -> float:
	return 1.15 if _blessings.has("f") and rarity in ["rare", "epic"] else 1.0


func _open_choices() -> void:
	var pool: Array[Dictionary] = []
	var upgrades: Array[Dictionary] = []
	var unlocks: Array[Dictionary] = []
	for id in SLOT_IDS:
		if not slots[id].unlocked:
			var option := _card("slot-unlock", id, 12.0)
			pool.append(option)
			unlocks.append(option)
		elif int(slots[id].level) < 5:
			pool.append(_card("slot-up", id, 12.0))
	for id: String in _skill_defs:
		var rarity := str(_skill_defs[id].rarity)
		if not skills.has(id):
			pool.append(_card("skill-new", id, float(_rarity[rarity].drop) * _rarity_boost(rarity)))
		elif int(skills[id].level) < 5:
			var option := _card("skill-up", id, float(_rarity[rarity].up) * 3.0 * _rarity_boost(rarity))
			pool.append(option)
			upgrades.append(option)
	_selected_cards.clear()
	if not upgrades.is_empty():
		var option := _pick_card(upgrades)
		pool.erase(option)
		_selected_cards.append(option)
	if level <= 8 and not unlocks.is_empty():
		var option := _pick_card(unlocks)
		pool.erase(option)
		_selected_cards.append(option)
	while _selected_cards.size() < 3 and not pool.is_empty():
		var option := _pick_card(pool)
		pool.erase(option)
		_selected_cards.append(option)
	for i in range(_selected_cards.size() - 1, 0, -1):
		var other := _rng.randi_range(0, i)
		var swap := _selected_cards[i]
		_selected_cards[i] = _selected_cards[other]
		_selected_cards[other] = swap
	_pending_levels -= 1
	cancel_holding()
	_refresh_choice_text()


func _refresh_choice_text() -> void:
	choices.clear()
	for option in _selected_cards:
		var id := str(option.id)
		var kind := str(option.kind)
		if kind.begins_with("skill"):
			var definition: Dictionary = _skill_defs[id]
			var name := _copy(definition, "name")
			var title := name
			var body := _copy(definition, "desc")
			var next_level := 1
			if kind == "skill-up":
				var old_level := int(skills[id].level)
				next_level = old_level + 1
				title += " Lv%d" % next_level
				body = _copy(definition.ups[old_level - 1], "d")
			choices.append({"kind": kind, "id": id, "title": title, "name": name, "body": body, "icon": str(definition.icon),
				"rarity": str(definition.rarity), "color": Color(definition.color), "level": next_level})
		else:
			var state: Dictionary = slots[id]
			var body := _tr("解锁槽位，附赠一个随机技能。", "Unlock this slot and gain a random skill.")
			if kind == "slot-up":
				match id:
					"tap": body = _tr("冷却 −40%，容量 +1。", "Cooldown −40%, capacity +1.")
					"combo": body = _tr("冷却 −20%，连发 +1，容量 +1。", "Cooldown −20%, one extra shot, capacity +1.")
					"short": body = _tr("冷却 −20%，伤害与范围 +50%，容量 +1。", "Cooldown −20%, damage and range +50%, capacity +1.")
					"hold": body = _tr("蓄力间隔 −20%，额外 6 层，容量 +1。", "Charge interval −20%, six extra charges, capacity +1.")
			var name := str(state.name)
			var title := name
			var next_level := 1
			if kind == "slot-up":
				next_level = int(state.level) + 1
				title += " Lv%d" % next_level
			choices.append({"kind": kind, "id": id, "title": title, "name": name, "body": body,
				"icon": str(state.glyph), "color": state.color, "level": next_level})


func choose(index: int) -> bool:
	if index < 0 or index >= _selected_cards.size() or not result.is_empty():
		return false
	var option := _selected_cards[index]
	var id := str(option.id)
	match str(option.kind):
		"skill-new":
			_gain_skill(id)
			var best: Dictionary = {}
			for slot_id in SLOT_IDS:
				var state: Dictionary = slots[slot_id]
				if state.unlocked and state.skills.size() < int(state.capacity):
					if best.is_empty() or state.skills.size() < best.skills.size():
						best = state
			if not best.is_empty():
				best.skills.append(id)
		"skill-up":
			skills[id].level = int(skills[id].level) + 1
		"slot-unlock":
			var state: Dictionary = slots[id]
			state.unlocked = true
			var unowned: Dictionary = {}
			for skill_id in _skill_defs:
				if not skills.has(skill_id):
					unowned[skill_id] = _rarity[_skill_defs[skill_id].rarity].drop
			var gift := _weighted_id(unowned)
			if not gift.is_empty():
				_gain_skill(gift)
				state.skills.append(gift)
			_fill_from_stash(state)
		"slot-up":
			var state: Dictionary = slots[id]
			state.level = int(state.level) + 1
			state.capacity = mini(6, int(state.capacity) + 1)
			state.cd_max = float(state.cd_max) * (0.6 if id == "tap" else 0.8)
			match id:
				"combo": state.casts = int(state.casts) + 1
				"short":
					state.range = float(state.range) * 1.5
					state.dmg = float(state.dmg) * 1.5
				"hold": state.max_charges = int(state.max_charges) + 6
			_fill_from_stash(state)
	if hp > 0.0 and hp < max_hp:
		var heal := maxf(6.0, roundf(max_hp * 0.12))
		hp = minf(max_hp, hp + heal)
		_fx("text", position + Vector2(0.0, -30.0), 0.0, MINT, 0.55, {"text": "+%d" % roundi(heal)})
		_fx("ring", position, 54.0, MINT, 0.35)
	_selected_cards.clear()
	choices.clear()
	return true


func _gain_skill(id: String) -> void:
	skills[id] = {"level": 1, "rarity": str(_skill_defs[id].rarity)}


func _owner(id: String) -> Dictionary:
	for slot_id in SLOT_IDS:
		if id in slots[slot_id].skills:
			return slots[slot_id]
	return {}


func _fill_from_stash(state: Dictionary) -> void:
	for id: String in skills:
		if state.skills.size() >= int(state.capacity):
			break
		if _owner(id).is_empty():
			state.skills.append(id)


func assign_skill(id: String, target: String) -> bool:
	if not skills.has(id) or not result.is_empty():
		return false
	var owner := _owner(id)
	if target == "stash":
		if not owner.is_empty():
			owner.skills.erase(id)
		return true
	var state: Dictionary = slots.get(_slot_id(target), {})
	if not state.get("unlocked", false) or state.skills.size() >= int(state.capacity) or id in state.skills:
		return false
	if not owner.is_empty():
		owner.skills.erase(id)
	state.skills.append(id)
	return true



func _skill_params(id: String, mod: Dictionary) -> Dictionary:
	var def: Dictionary = _skill_defs[id]
	var parameters: Dictionary = def.p.duplicate()
	var stages: Array = def.ups
	for index in range(mini(int(skills[id].level) - 1, stages.size())):
		parameters.merge(stages[index].p, true)
	if _blessings.has("q") and id in ["turret", "orbit", "swarm"]:
		parameters.duration = float(parameters.duration) * 1.2
	if _blessings.has("f") and float(parameters.get("pierce", 0)) > 0.0:
		parameters.pierce = int(parameters.pierce) + 1
	for key in ["dmg", "burnDps", "knock"]:
		if parameters.has(key):
			parameters[key] = float(parameters[key]) * float(mod.dmg)
	for key in ["range", "radius", "explode", "dist"]:
		if parameters.has(key):
			parameters[key] = float(parameters[key]) * float(mod.range)
	return parameters


func _cast_skill(id: String, mod: Dictionary, offset: float, index: int) -> void:
	if not skills.has(id) or (id == "dash" and index >= 4):
		return
	var params := _skill_params(id, mod)
	var color := Color(_skill_defs[id].color)
	var angle := aim.angle() + offset
	var options := params.duplicate()
	options.color = color
	options.visual_id = id
	match id:
		"slash", "heavy":
			var radius := float(params.range)
			var spread := float(params.spread)
			for enemy in enemies.duplicate():
				if _inside(enemy, position, radius):
					var gap: Vector2 = enemy.pos - position
					if absf(angle_difference(angle, gap.angle())) <= spread / 2.0:
						_hit(enemy, float(params.dmg), float(params.get("knock", 0)), options)
			_fx("arc", position, radius, color, 0.14 if id == "slash" else 0.28, {"angle": angle, "spread": spread, "heavy": id == "heavy"})
			if id == "heavy":
				_fx("shock", position, radius * 0.9, color, 0.3)
			if params.get("wave", 0):
				var heavy := id == "heavy"
				_shot("wave", position, angle, 560.0 if heavy else 820.0, 26.0 if heavy else 15.0,
					float(params.dmg) * (0.8 if heavy else 0.95), 99, 0.9 if heavy else 0.7, color,
					{"knock": 720.0 if heavy else 160.0})
		"knife", "ricochet", "boomer", "lance", "seeker", "orbit":
			_cast_projectile_skill(id, position, angle, params, color)
		"aura", "spark", "frost":
			var radius := float(params.radius)
			_area(position, radius, float(params.dmg), float(params.get("knock", 20)), options)
			if params.get("pull", 0):
				for enemy in enemies:
					var at: Vector2 = enemy.pos
					if not enemy.dead:
						enemy.vel = enemy.vel + at.direction_to(position) * float(params.pull)
				_fx("ring", position, radius * 0.8, Color("#fff8e8"), 0.3)
			_fx("ring", position, radius, color, 0.42 if id == "frost" else 0.32)
			if id == "spark":
				_fx("burst", position, radius * 0.7, color, 0.32)
		"chain":
			_chain(params, color)
		"beam":
			_beam(params, color, angle)
		"dash":
			var direction := _move_intent.normalized() if _move_intent.length_squared() > 0.0001 else _pointer_heading
			var count := 1 if int(mod.casts) > 1 else maxi(1, int(params.segments))
			_dash(direction, params, color)
			for i in range(1, count):
				_schedule(i * 0.13, func() -> void: _dash(direction, params, color))
		"nova":
			_nova(position, float(params.radius), float(params.dmg), color)
			if params.get("echo", 0):
				_schedule(0.28, func() -> void: _nova(position, float(params.radius) * 0.82, float(params.dmg) * 0.7, Color("#fff8e8")))
		"mine":
			for i in range(int(params.count)):
				var at := position
				if i > 0:
					at += Vector2.from_angle(_rng.randf_range(0.0, TAU)) * _rng.randf_range(34.0, 76.0)
				_zone("mine", at, 16.0, INF, color, {
					"arm": 0.35, "damage": float(params.dmg), "blast": float(params.radius), "chain": bool(params.get("chain", 0))
				})
		"turret", "swarm":
			var count := int(params.count)
			for i in range(count):
				var direction := float(i) / count * TAU
				var drone := id == "swarm"
				var at := position + Vector2.from_angle(direction) * (64.0 if drone else 38.0)
				var timer := _rng.randf_range(0.2, 0.7) if drone else _rng.randf_range(0.1, 0.35)
				_zone(id, at, 8.0 if drone else 15.0, float(params.duration), color, {
					"target_range": float(params.get("range", 560.0)), "interval": float(params.get("interval", 0.62)),
					"angle": direction, "damage": float(params.dmg), "tick": timer, "blast": float(params.get("explode", 0))
				})
			_fx("ring", position, 68.0, color, 0.32)
		"poison":
			var target := _nearest(position, 560.0)
			var at: Vector2 = target.pos if not target.is_empty() else position + Vector2.from_angle(angle) * 180.0
			_zone("poison", at, float(params.radius), float(params.duration), color,
				{"damage": float(params.dmg), "burst": bool(params.get("burst", 0))})
			_fx("bolt", position, 0.0, color, 0.18, {"to": at})
		"meteor":
			var targets := _closest_sorted(position, INF, true)
			for i in range(int(params.count)):
				var at: Vector2 = targets[i].pos if i < targets.size() else position + Vector2.from_angle(angle + i * 1.2) * 160.0
				_zone("meteor", at, float(params.radius), 1.2, color, {
					"delay": 0.65, "damage": float(params.dmg), "fire": bool(params.get("fire", 0))
				})
		"void":
			var at := _densest(420.0)
			_zone("void", at, float(params.radius), float(params.life), color, {
				"damage": float(params.dmg), "pull": float(params.pull), "blast": float(params.explode)
			})
			_fx("ring", at, float(params.radius), color, 0.5)
		"storm":
			var targets := _closest_sorted(position, 760.0)
			for i in range(mini(int(params.count), targets.size())):
				var selected := _rng.randi_range(0, targets.size() - 1)
				var at: Vector2 = targets.pop_at(selected).pos
				_fx("bolt", Vector2(at.x, -40.0), 0.0, color, 0.24, {"to": at, "width": 4.0})
				_fx("ring", at, float(params.radius), color, 0.4)
				_area(at, float(params.radius), float(params.dmg), 90.0, options)
		"hunt", "execute":
			var center := _densest(520.0)
			for enemy in enemies.duplicate():
				if not _inside(enemy, center, float(params.radius)):
					continue
				var damage := float(params.dmg)
				if id == "execute":
					if enemy.kind == "boss":
						damage *= float(params.bossMul)
					elif float(enemy.hp) <= float(enemy.max_hp) * float(params.threshold):
						damage = maxf(damage, float(enemy.hp) + float(enemy.max_hp))
				_hit(enemy, damage, 10.0 if id == "hunt" else 90.0, options)
				if id == "hunt" and not enemy.dead:
					enemy.mark = maxf(float(enemy.mark), float(params.duration))
					enemy.mark_mul = maxf(float(enemy.mark_mul), float(params.amp))
			_fx("ring", center, float(params.radius), color, 0.5)
			if id == "execute":
				_fx("shock", center, float(params.radius) * 0.9, Color("#fff8e8"), 0.28)
		"timewarp":
			_slow_time = maxf(_slow_time, float(params.duration))
			_slow_amount = maxf(_slow_amount, float(params.slowFrac))
			_haste_time = maxf(_haste_time, float(params.duration))
			_haste = maxf(_haste, float(params.haste))
			_fx("ring", position, 460.0, color, 0.7)
			if params.get("finalNova", 0):
				_schedule(float(params.duration), func() -> void: _nova(position, 300.0, 80.0, color))
		"ubw":
			_pin_array(params, color)


func _cast_projectile_skill(id: String, at: Vector2, angle: float, p: Dictionary, color: Color) -> void:
	var count := int(p.get("count", 1))
	var damage := float(p.dmg)
	var speed := float(p.get("speed", 430.0))
	var pierce := int(p.get("pierce", 1))
	if id == "ricochet":
		var target := _nearest(at, INF)
		if not target.is_empty():
			angle = (Vector2(target.pos) - at).angle()
	for i in range(count):
		var offset := i - (count - 1) / 2.0
		match id:
			"knife":
				_shot(id, at, angle + offset * 0.16, speed, 5.0, damage, pierce, 0.9, color, {
					"burn": p.get("burn", 0), "burnDps": p.get("burnDps", 0), "bounce": p.get("bounce", 0)
				})
			"ricochet":
				_shot(id, at, angle + offset * 0.12, speed, 6.0, damage, 1, 1.6, color, {
					"bounce": p.bounces, "search": p.search, "decay": p.decay, "shock": p.get("shock", 0)
				})
			"boomer":
				var heading := angle + offset * 0.22
				_shot(id, at, heading, speed, 8.0, damage, 99, float(p.life), color, {"slow": p.get("slow", 0)})
				if p.get("split", 0):
					for side in [-0.55, 0.55]:
						_shot(id, at, heading + float(side), speed, 8.0, damage * 0.5, 99, float(p.life), color, {"slow": p.get("slow", 0)})
			"lance":
				var anchor := at + Vector2.from_angle(angle + PI / 2.0) * offset * 16.0
				_shot(id, anchor, angle, speed, 7.0, damage, pierce, 1.1, color, {"explode": p.get("explode", 0)})
			"seeker":
				_shot(id, at, angle + offset * 0.28, 430.0, 6.0, damage, 1, 2.8, color, {
					"homing": true, "steer": p.steer, "explode": p.get("explode", 0)
				})
			"orbit":
				var heading := angle + offset * 0.35
				_shot("blade", at + Vector2.from_angle(heading) * 10.0, heading, speed, 11.0, damage, pierce, float(p.duration), color,
					{"homing": true, "steer": p.steer, "knock": 70.0})


func _inside(enemy: Dictionary, at: Vector2, radius: float) -> bool:
	var limit := radius + float(enemy.r)
	return not enemy.dead and at.distance_squared_to(enemy.pos) < limit * limit


func _area(at: Vector2, radius: float, damage: float, knock: float, options: Dictionary) -> void:
	for enemy in enemies.duplicate():
		if _inside(enemy, at, radius):
			_hit(enemy, damage, knock, options)


func _explode(at: Vector2, radius: float, damage: float, color: Color, options: Dictionary = {}) -> void:
	options = options.duplicate()
	options.color = color
	_area(at, radius, damage, 180.0, options)
	_fx("shock", at, radius, color, 0.4)
	_fx("ring", at, radius * 0.8, Color("#fff8e8"), 0.24)
	_fx("burst", at, radius * 0.5, color, 0.4)


func _chain(p: Dictionary, color: Color) -> void:
	var current := position
	var struck: Dictionary = {}
	for i in range(int(p.jumps)):
		var next := _nearest(current, float(p.range), struck, true)
		if next.is_empty():
			break
		struck[next.id] = true
		_hit(next, float(p.dmg) * maxf(0.25, 1.0 - i * float(p.decay)), 40.0, {"stun": p.get("stun", 0), "color": color})
		_fx("bolt", current, 0.0, color, 0.2, {"to": next.pos, "width": 2.5})
		current = next.pos


func _closest_sorted(at: Vector2, radius: float, include_phased := false) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var bound := radius * radius
	for enemy in enemies:
		if not enemy.dead and (include_phased or float(enemy.invulnerable) <= 0.0) and at.distance_squared_to(enemy.pos) < bound:
			list.append(enemy)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return at.distance_squared_to(a.pos) < at.distance_squared_to(b.pos))
	return list


func _beam(p: Dictionary, color: Color, angle: float) -> void:
	var start := position
	var targets := _closest_sorted(start, float(p.range))
	var count := 2 if p.get("reflect", 0) else 1
	for i in range(count):
		var heading := (Vector2(targets[i].pos) - start).angle() if i < targets.size() else angle
		var end := start + Vector2.from_angle(heading) * float(p.range)
		var width := float(p.width)
		_fx("beam", start, 0.0, color, 0.26, {"to": end, "width": width})
		_fx("beam", start, 0.0, Color("#fff8e8"), 0.14, {"to": end, "width": maxf(3.0, width * 0.3)})
		for enemy in enemies.duplicate():
			if enemy.dead:
				continue
			var at: Vector2 = enemy.pos
			var closest := Geometry2D.get_closest_point_to_segment(at, start, end)
			if at.distance_to(closest) < width * 0.5 + float(enemy.r):
				_hit(enemy, float(p.dmg), 120.0, {"burn": p.get("burn", 0), "burnDps": p.get("burnDps", 0), "color": color})


func _dash(direction: Vector2, p: Dictionary, color: Color) -> void:
	var start := position
	position = (position + direction * float(p.dist)).clamp(ARENA_MIN, ARENA_MAX)
	_i_time = maxf(_i_time, float(p.get("iframe", 0.35)))
	for enemy in enemies.duplicate():
		if enemy.dead:
			continue
		var at: Vector2 = enemy.pos
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, start, position)) < 46.0 + float(enemy.r):
			_hit(enemy, float(p.dmg), 240.0, {"color": color})
	_fx("trail", start, 0.0, color, 0.32, {"to": position})
	if p.get("explode", 0):
		_explode(position, float(p.explode), float(p.dmg) * 0.7, color)


func _densest(radius: float) -> Vector2:
	var step := maxi(1, floori(float(enemies.size()) / 24.0))
	var best := position + _random_vector(120.0)
	var score := -1
	for i in range(0, enemies.size(), step):
		var enemy := enemies[i]
		var at: Vector2 = enemy.pos
		if enemy.dead or position.distance_squared_to(at) > radius * radius:
			continue
		var neighbours := 0
		for other in enemies:
			if not other.dead and at.distance_squared_to(other.pos) < 120.0 * 120.0:
				neighbours += 1
		if neighbours > score:
			score = neighbours
			best = at
	return best


func _pin_array(p: Dictionary, color: Color) -> void:
	var targets := _closest_sorted(position, INF, true)
	for i in range(maxi(1, int(p.gates))):
		var enemy: Dictionary = targets[i % targets.size()] if not targets.is_empty() else {}
		var angle := _rng.randf_range(0.0, TAU)
		var at := position + Vector2.from_angle(angle) * _rng.randf_range(46.0, 112.0)
		_fx("gate", at, 25.0, color, 0.5, {"angle": angle})
		for j in range(maxi(1, int(p.swords))):
			_schedule(i * 0.045 + j * 0.09, func() -> void: _pin_shot(at, enemy, p, color))
	if p.get("field", 0):
		for i in range(8):
			var angle := float(i) / 8.0 * TAU + _rng.randf_range(-0.12, 0.12)
			var at := position + Vector2.from_angle(angle) * _rng.randf_range(95.0, 150.0)
			_fx("stuck", at, 12.0, color, 1.0)
			_schedule(1.0, func() -> void: _explode(at, 80.0, float(p.dmg) * 0.5, color))


func _pin_shot(at: Vector2, enemy: Dictionary, p: Dictionary, color: Color) -> void:
	var target := enemy
	if target.is_empty() or target.dead:
		target = _nearest(position, INF)
	var end: Vector2 = target.pos if not target.is_empty() else position + aim * 220.0
	_shot("sword", at, (end - at).angle(), float(p.speed), 6.0, float(p.dmg), 1, 1.6, color,
		{"explode": float(p.radius) if p.get("explode", 0) else 0.0})



func _shot(kind: String, at: Vector2, angle: float, speed: float, radius: float, damage: float,
		pierce: int, life: float, color: Color, options: Dictionary = {}) -> void:
	var shot := {
		"kind": kind, "pos": at, "vel": Vector2.from_angle(angle) * speed, "r": radius,
		"damage": damage, "pierce": pierce, "life": life, "color": color, "hostile": false,
		"age": 0.0, "hit": {}
	}
	shot.merge(options, true)
	projectiles.append(shot)


func _update_shots(dt: float) -> void:
	var min_bound := Vector2(-120.0, -120.0)
	var max_bound := arena + Vector2(120.0, 120.0)
	for i in range(projectiles.size() - 1, -1, -1):
		var shot := projectiles[i]
		shot.life = float(shot.life) - dt
		if float(shot.life) <= 0.0:
			projectiles.remove_at(i)
			continue
		shot.age = float(shot.age) + dt
		var at: Vector2 = shot.pos
		var velocity: Vector2 = shot.vel
		if shot.kind == "boomer" and float(shot.age) > 0.38:
			if position.distance_squared_to(at) < 30.0 * 30.0:
				projectiles.remove_at(i)
				continue
			velocity = Vector2.from_angle(lerp_angle(velocity.angle(), (position - at).angle(), minf(1.0, dt * 7.0))) * velocity.length()
		elif shot.get("homing", false):
			var target := _nearest(at, INF, shot.hit)
			if not target.is_empty():
				var direction: Vector2 = target.pos - at
				velocity = Vector2.from_angle(lerp_angle(velocity.angle(), direction.angle(),
					minf(1.0, dt * float(shot.get("steer", 6.0))))) * velocity.length()
		var end := at + velocity * dt
		shot.vel = velocity
		shot.pos = end
		var outside := end != end.clamp(min_bound, max_bound)
		if shot.hostile:
			if outside:
				projectiles.remove_at(i)
				continue
			var radius := float(shot.r) + PLAYER_RADIUS
			if position.distance_squared_to(end) < radius * radius:
				_hurt(float(shot.damage))
				_fx("burst", end, float(shot.r) * 2.0, HAZARD, 0.25)
				projectiles.remove_at(i)
			continue
		if outside:
			shot.life = minf(float(shot.life), 0.2)
		for target_index in range(enemies.size() - 1, -1, -1):
			var enemy := enemies[target_index]
			if enemy.dead or shot.hit.has(enemy.id):
				continue
			var enemy_pos: Vector2 = enemy.pos
			var radius := float(shot.r) + float(enemy.r)
			if enemy_pos.distance_squared_to(end) >= radius * radius:
				continue
			_hit(enemy, float(shot.damage), float(shot.get("knock", 80.0)), shot)
			shot.hit[enemy.id] = true
			var blast := float(shot.get("explode", 0))
			if blast > 0.0:
				shot.explode = 0.0
				var damage := float(shot.damage) * 0.55
				var color: Color = shot.color
				if shot.kind == "sword":
					_fx("stuck", end, 12.0, color, 0.4)
					_schedule(0.35, func() -> void: _explode(end, blast, damage, color))
				else:
					_explode(end, blast, damage, color)
			if _bounce(shot, end):
				continue
			shot.pierce = int(shot.pierce) - 1
			if int(shot.pierce) <= 0:
				projectiles.remove_at(i)
				break


func _bounce(shot: Dictionary, at: Vector2) -> bool:
	if int(shot.get("bounce", 0)) <= 0:
		return false
	var radius := float(shot.get("search", 280.0))
	var next := _nearest(at, radius if radius > 0.0 else INF, shot.hit)
	if next.is_empty():
		return false
	var velocity: Vector2 = shot.vel
	shot.vel = at.direction_to(next.pos) * velocity.length()
	shot.bounce = int(shot.bounce) - 1
	_fx("bolt", at, 0.0, shot.color, 0.14, {"to": next.pos, "width": 2.0})
	_fx("ring", at, 22.0, shot.color, 0.18)
	if shot.get("shock", 0):
		_explode(at, float(shot.shock), float(shot.damage) * 0.3, shot.color)
	shot.damage = float(shot.damage) * float(shot.get("decay", 1.0))
	return true


func _zone(kind: String, at: Vector2, radius: float, life: float, color: Color, options: Dictionary) -> void:
	_zone_serial += 1
	var zone := {
		"id": _zone_serial, "kind": kind, "pos": at, "r": radius, "life": life, "max_life": life,
		"color": color, "tick": 0.0
	}
	zone.merge(options, true)
	zones.append(zone)


func _nova(at: Vector2, radius: float, damage: float, color: Color) -> void:
	_zone("nova", at, 18.0, 0.75, color, {"damage": damage, "limit": radius, "hit": {}})
	_fx("nova-core", at, minf(radius, 34.0), color, 0.45)


func _update_zones(dt: float) -> void:
	for i in range(zones.size() - 1, -1, -1):
		var zone := zones[i]
		zone.life = float(zone.life) - dt
		zone.tick = float(zone.tick) - dt
		var at: Vector2 = zone.pos
		var radius := float(zone.r)
		var damage := float(zone.damage)
		var color: Color = zone.color
		match str(zone.kind):
			"meteor":
				zone.delay = float(zone.delay) - dt
				if float(zone.delay) <= 0.0:
					_area(at, radius, damage, 140.0, zone)
					_fx("shock", at, radius, color, 0.45)
					_fx("ring", at, radius, Color("#fff8e8"), 0.3)
					if zone.fire:
						_zone("fire", at, radius * 0.85, 3.2, Color("#d4a36a"), {"damage": damage * 0.16})
					zone.life = 0.0
			"mine":
				zone.arm = float(zone.arm) - dt
				if float(zone.arm) <= 0.0 and not _nearest(at, 52.0, {}, true).is_empty():
					_explode(at, float(zone.blast), damage, color)
					if zone.chain:
						for other in zones:
							if other.kind == "mine" and other.id != zone.id and at.distance_squared_to(other.pos) < 150.0 * 150.0:
								other.chain = false
								other.arm = 0.0
								other.life = minf(float(other.life), 0.1)
					zone.life = 0.0
			"void":
				for enemy in enemies:
					if enemy.dead or enemy.kind in ["elite", "boss"]:
						continue
					var gap: Vector2 = at - enemy.pos
					var depth := gap.length()
					if depth > 8.0 and depth < radius * 2.4:
						enemy.pos = enemy.pos + gap / depth * float(zone.pull) * dt
				if float(zone.tick) <= 0.0:
					zone.tick = 0.4
					_area(at, radius, damage * 0.25, 0.0, zone)
					_fx("ring", at, radius * 0.9, color, 0.3)
				if float(zone.life) <= 0.0:
					_explode(at, float(zone.blast), damage * 1.2, color)
			"poison", "fire":
				if float(zone.tick) <= 0.0:
					zone.tick = 0.4 if zone.kind == "fire" else 0.5
					_area(at, radius, damage, 0.0, zone)
				if float(zone.life) <= 0.0 and zone.get("burst", false):
					_explode(at, radius * 1.8, damage * 3.2, color, {"burn": 2.0, "burnDps": 8.0})
			"nova":
				radius += 780.0 * dt
				zone.r = radius
				for enemy in enemies.duplicate():
					if not enemy.dead and not zone.hit.has(enemy.id) and absf(at.distance_to(enemy.pos) - radius) < 30.0 + float(enemy.r):
						_hit(enemy, damage, 120.0, zone)
						zone.hit[enemy.id] = true
				if radius > float(zone.limit):
					zone.life = 0.0
			"turret", "swarm":
				if float(zone.life) > 0.0:
					_update_summoned(zone, dt)
		if float(zone.life) <= 0.0:
			zones.remove_at(i)


func _update_summoned(zone: Dictionary, dt: float) -> void:
	var drone: bool = zone.kind == "swarm"
	if drone:
		zone.angle = float(zone.angle) + dt * 1.7
		var radial := Vector2.from_angle(float(zone.angle))
		zone.pos = position + radial * Vector2(64.0, 64.0 * 0.72)
	if float(zone.tick) > 0.0:
		return
	zone.tick = float(zone.interval)
	var at: Vector2 = zone.pos
	var target := _nearest(at, float(zone.target_range))
	if target.is_empty():
		return
	var angle := (Vector2(target.pos) - at).angle()
	_shot("seeker" if drone else "turret", at, angle, 520.0 if drone else 720.0, 4.0 if drone else 5.0,
		float(zone.damage), 1, 1.4 if drone else 1.1, zone.color,
		{"homing": drone, "steer": 8.0, "explode": float(zone.blast)})
	if not drone:
		zone.visual_heading = angle
		_fx("muzzle", at, 20.0, zone.color, 0.12, {"angle": angle})


func resume_grace() -> void:
	_i_time = maxf(_i_time, 1.0)

