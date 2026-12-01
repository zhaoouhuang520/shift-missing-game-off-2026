extends CanvasLayer

## Presentation only: event observation never changes physics, gates or progress.
const MAX_PARTICLES := 160
const MAX_WAVES := 24
const GOLD := Color("e1bc77")
const CREAM := Color("fff0cb")
const SOUL := Color("c5a0ed")
const MINT := Color("a6d5b7")
const INK := Color("493344")

class FXCanvas extends Node2D:
	var director: Node
	func _draw() -> void:
		if is_instance_valid(director): director.draw_effects(self)

var game: Node
var canvas: Node2D
var particles: Array = []
var waves: Array = []
var elapsed := 0.0
var events: Dictionary = {}
var _world_id: int = 0
var _last_mode := ""
var _last_level := ""
var _gravity := 1.0
var _ghost := false
var _supported := false
var _animation := ""
var _last_position: Variant
var _flags: Dictionary = {}
var _abilities: Dictionary = {}
var _checkpoint := ""
var _failures: int = 0
var _step_clock := 0.0
var _soul_clock := 0.0
var _reduced := false
var _seed: int = 7

func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	canvas = FXCanvas.new()
	canvas.name = "BrassAndInkEffects"
	canvas.director = self
	canvas.z_index = 1
	add_child(canvas)

func _process(delta: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.ui): return
	var playing: bool = game.ui.page == "game" and not get_tree().paused
	canvas.visible = playing
	if not playing: return
	var reduced: bool = bool(game.options.get("reduced_motion",false))
	if reduced != _reduced:
		particles.clear(); waves.clear(); _reduced = reduced
	if not is_instance_valid(game.world) or not is_instance_valid(game.world.player): return
	var world: Node = game.world
	var player: Node = world.player
	if world.get_instance_id() != _world_id:
		bind_world(world,player)
	elapsed += delta
	observe_player(player,delta)
	observe_circuits(world)
	for id in game.abilities:
		if game.abilities[id] and not _abilities.get(id,false):
			emit_at("permit",player.position,1.25)
	_abilities = game.abilities.duplicate()
	var cp: String = str(game.checkpoint_state.get("id",""))
	if cp != _checkpoint and not cp.is_empty():
		emit_at("checkpoint",player.position,0.85)
	_checkpoint = cp
	if int(game.failures) > _failures: emit_at("recover",player.position,0.9)
	_failures = int(game.failures)
	for p in particles:
		p.age += delta
		p.offset += p.velocity*delta
		p.velocity *= maxf(0,1-delta*2.6)
		p.velocity.y += p.fall*delta
	for w in waves: w.age += delta
	particles = particles.filter(func(p): return p.age < p.life)
	waves = waves.filter(func(w): return w.age < w.life)
	canvas.queue_redraw()

func bind_world(world: Node, player: Node) -> void:
	particles.clear(); waves.clear()
	var changed_mode: bool = not _last_mode.is_empty() and str(game.mode) != _last_mode and str(game.current_level.id) == _last_level
	_world_id = world.get_instance_id()
	_last_mode = str(game.mode); _last_level = str(game.current_level.id)
	_gravity = float(player.gravity_sign); _ghost = bool(player.ghost)
	_supported = player.is_on_floor() and not _ghost
	_animation = str(player.animation_state)
	_last_position = player.position
	_flags = game.flags.duplicate(); _abilities = game.abilities.duplicate()
	_checkpoint = str(game.checkpoint_state.get("id","")); _failures = int(game.failures)
	_step_clock = 0; _soul_clock = 0
	emit_at("dimension" if changed_mode else "arrival",player.position,1.0)

func observe_player(player: Node, delta: float) -> void:
	var ghost: bool = bool(player.ghost)
	var supported: bool = player.is_on_floor() and not ghost
	var state: String = str(player.animation_state)
	if float(player.gravity_sign) != _gravity:
		emit_at("flip",player.position,1.0)
	if ghost != _ghost:
		if ghost: emit_at("separate",player.position,1.0)
		else:
			emit_at("recall",player.position,1.0)
			if _last_position != null: add_link(_last_position,player.position,SOUL,0.35)
	if supported and not _supported and _animation != "arrival_fold": emit_at("land",player.position,0.7)
	if state == "jump_takeoff" and state != _animation: emit_at("jump",player.position,0.6)
	if state == "celebrate" and state != _animation: emit_at("celebrate",player.position,1.0)
	if supported and state == "walk":
		_step_clock += delta
		if _step_clock >= 0.16:
			_step_clock = 0; emit_at("step",player.position,0.4)
	else: _step_clock = 0.12
	if ghost:
		_soul_clock += delta
		if _soul_clock >= 0.075:
			_soul_clock = 0; emit_at("drift",player.position,0.55)
	else: _soul_clock = 0
	_gravity = float(player.gravity_sign); _ghost = ghost
	_supported = supported; _animation = state; _last_position = player.position

func observe_circuits(world: Node) -> void:
	for id in game.flags:
		if bool(game.flags[id]) == bool(_flags.get(id,false)): continue
		var source: Variant = null
		for object in world.layout.get("objects",[]):
			if str(object.get("flag",object.get("id",""))) == str(id) or str(object.get("sequence_done","")) == str(id):
				source = as_position(object.pos); break
		if source == null: source = world.player.position
		var tint: Color = MINT if bool(game.flags[id]) else GOLD
		emit_at("circuit" if bool(game.flags[id]) else "reroute",source,0.8)
		var count: int = 0
		for door in world.layout.get("doors",[]):
			if id not in door.get("requires",[]) and id not in door.get("requires_not",[]): continue
			var target: Variant = door_position(door)
			if target != null: add_link(source,target,tint,0.6)
			count += 1
			if count >= 3: break
	_flags = game.flags.duplicate()

func as_position(pos: Array) -> Variant:
	return Vector3(float(pos[0]),float(pos[1]),float(pos[2])) if pos.size()==3 else Vector2(float(pos[0]),float(pos[1]))

func door_position(data: Dictionary) -> Variant:
	if data.has("rect"):
		var r: Array = data.rect
		return Vector2(float(r[0])+float(r[2])*0.5,float(r[1])+float(r[3])*0.5)
	if data.has("box"):
		var b: Array = data.box
		return Vector3(float(b[0]),float(b[1]),float(b[2]))
	return null

func projected(pos: Variant) -> Vector2:
	if pos is Vector2:
		if is_instance_valid(game.world) and game.world is Node2D:
			return game.world.get_global_transform_with_canvas()*pos
		return Vector2(-500,-500)
	if pos is Vector3:
		var camera: Camera3D = get_viewport().get_camera_3d()
		if is_instance_valid(camera) and not camera.is_position_behind(pos): return camera.unproject_position(pos)
	return Vector2(-500,-500)

func emit_at(kind: String, world_position: Variant, strength: float = 1.0) -> void:
	emit(kind,world_position,false,strength)

func burst(kind: String, screen_position: Vector2, strength: float = 1.0) -> void:
	## Optional external presentation hook. No gameplay mutation.
	emit(kind,screen_position,true,strength)

func emit(kind: String, origin: Variant, screen: bool, strength: float) -> void:
	events[kind] = int(events.get(kind,0))+1
	if _reduced and kind in ["step","drift","land","jump","celebrate"]: return
	var color: Color = SOUL if kind in ["separate","recall","drift","dimension"] else (MINT if kind in ["circuit","checkpoint"] else GOLD)
	var life: float = 0.52
	if kind in ["arrival","dimension","permit"]: life=0.72
	if kind == "step": life=0.26
	if kind == "drift": life=0.38
	if kind == "recover": color=INK
	if kind not in ["step","drift"]:
		waves.append({"kind":kind,"origin":origin,"screen":screen,"age":0.0,"life":life,"color":color,"strength":strength})
		if waves.size()>MAX_WAVES: waves.pop_front()
	if _reduced: return
	var count: int = 3 if kind in ["step","drift"] else (16 if kind in ["permit","celebrate","dimension"] else 9)
	for i in range(count):
		var angle: float = random_value()*TAU
		var speed: float = (24+random_value()*60)*strength
		var velocity: Vector2 = Vector2(cos(angle),sin(angle))*speed
		var offset := Vector2.ZERO
		var fall := 0.0
		if kind == "step":
			offset.y=16*_gravity; velocity=Vector2(-8+random_value()*16,-15*_gravity); fall=0
		elif kind == "drift":
			velocity *= 0.2
		elif kind in ["land","jump"]:
			offset.y=15*_gravity;velocity.y=-absf(velocity.y)*0.5*_gravity;fall=60*_gravity
		particles.append({"origin":origin,"screen":screen,"offset":offset,"velocity":velocity,"age":0.0,"life":life*(0.7+random_value()*0.45),"size":1.6+random_value()*2.7,"color":color,"shape":i%3,"fall":fall})
	while particles.size()>MAX_PARTICLES: particles.pop_front()

func random_value() -> float:
	# Local deterministic generator; never changes global gameplay randomness.
	_seed = (_seed*48271)%2147483647
	return float(_seed)/2147483647.0

func add_link(a: Variant, b: Variant, color: Color, life: float) -> void:
	if _reduced: return
	waves.append({"kind":"link","origin":a,"target":b,"screen":false,"age":0.0,"life":life,"color":color,"strength":1.0})
	if waves.size()>MAX_WAVES: waves.pop_front()

func draw_effects(pen: Node2D) -> void:
	for p in particles:
		var center: Vector2 = (p.origin if p.screen else projected(p.origin))+p.offset
		if not Rect2(-60,80,1400,570).has_point(center): continue
		var alpha: float = (1.0-float(p.age)/float(p.life))*0.7
		var color: Color = p.color; color.a=alpha
		var size: float = float(p.size)
		if p.shape==0:
			pen.draw_line(center-Vector2(size,0),center+Vector2(size,0),color,1.5,true)
			pen.draw_line(center-Vector2(0,size),center+Vector2(0,size),color,1.5,true)
		elif p.shape==1:
			pen.draw_circle(center,size*0.65,color)
		else:
			pen.draw_line(center,center-p.velocity.normalized()*size*2.3,color,1.7,true)
	for w in waves:
		var center: Vector2 = w.origin if w.screen else projected(w.origin)
		var progress: float = clampf(float(w.age)/float(w.life),0,1)
		var alpha: float = (1-progress)*0.82
		var color: Color = w.color; color.a=alpha
		if w.kind == "link":
			var target: Vector2 = projected(w.target)
			var point: Vector2 = center.lerp(target,smoothstep(0,1,progress))
			if Rect2(0,95,1280,550).has_point(point):
				pen.draw_line(point,center.lerp(target,maxf(0,progress-0.18)),Color(color,alpha*0.35),3,true)
				diamond(pen,point,5,color)
			continue
		if not Rect2(-60,95,1400,550).has_point(center): continue
		if _reduced:
			pen.draw_arc(center,24,0,TAU,32,Color(color,alpha*0.5),1.5,true)
			continue
		match str(w.kind):
			"flip":
				var radius: float = 27+progress*35
				pen.draw_arc(center,radius,progress*PI,progress*PI+PI*1.5,40,color,2.0,true)
				for side in [-1,1]:
					var tip: Vector2 = center+Vector2(side*38,side*_gravity*(10+progress*32))
					pen.draw_polyline(PackedVector2Array([tip+Vector2(-5,6*_gravity),tip,tip+Vector2(5,6*_gravity)]),color,2,true)
			"land","jump":
				var width: float = 12+progress*42
				var baseline: Vector2 = center+Vector2(0,17*_gravity)
				pen.draw_arc(baseline,width,0,PI,28,Color(color,alpha*0.75),1.7,true)
				pen.draw_line(baseline-Vector2(width,0),baseline+Vector2(width,0),Color(color,alpha*0.55),1.5,true)
			"separate","recall","dimension":
				var radius: float = lerpf(16,55,progress) if w.kind!="recall" else lerpf(58,18,progress)
				pen.draw_arc(center,radius,progress*PI,progress*PI+TAU*0.8,44,color,2,true)
				pen.draw_arc(center,radius*0.73,-progress*PI,TAU-progress*PI,40,Color(color,alpha*0.45),1.3,true)
				for i in range(4):
					var angle: float = float(i)*PI*0.5+progress
					diamond(pen,center+Vector2(cos(angle),sin(angle))*radius,3.5,color)
			"permit","celebrate","checkpoint","arrival":
				var radius: float = 20+progress*40
				pen.draw_arc(center,radius,0,TAU,48,Color(color,alpha*0.5),1.5,true)
				for i in range(6):
					var angle: float = float(i)*TAU/6.0-PI*0.5
					var direction := Vector2(cos(angle),sin(angle))
					pen.draw_line(center+direction*(radius+3),center+direction*(radius+9),color,2,true)
				if progress<0.55: diamond(pen,center,9*(1-progress),Color(CREAM,alpha*0.65))
			_:
				pen.draw_arc(center,18+progress*22,0,TAU,36,color,1.7,true)

func diamond(pen: Node2D, center: Vector2, size: float, color: Color) -> void:
	pen.draw_polyline(PackedVector2Array([center+Vector2(0,-size),center+Vector2(size,0),center+Vector2(0,size),center+Vector2(-size,0),center+Vector2(0,-size)]),color,1.6,true)

func debug_status() -> Dictionary:
	return {"particles":particles.size(),"waves":waves.size(),"particle_limit":MAX_PARTICLES,"wave_limit":MAX_WAVES,
		"events":events.duplicate(),"elapsed":elapsed,"reduced_motion":_reduced,"world_id":_world_id,"mode":_last_mode,
		"visible":is_instance_valid(canvas) and canvas.visible}
