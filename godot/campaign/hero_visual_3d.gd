extends Node3D

## Pure presentation rig. Nothing in this node changes a collision or actor position.
var torso: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_eye: MeshInstance3D
var right_eye: MeshInstance3D
var mouth: MeshInstance3D
var halo: MeshInstance3D
var pouch: Node3D
var _materials: Array = []
var _soul := false
var _ready_rig := false

const INK = Color("312336")
const CREAM = Color("f5ecd8")
const GOLD = Color("d6b17b")

func _ready() -> void:
	torso=Node3D.new();torso.name="KeycapAndFace";add_child(torso)
	if ResourceLoader.exists("res://models/courier.glb"):
		var original: Node3D=load("res://models/courier.glb").instantiate()
		original.name="OriginalBlenderKeycap"
		original.scale=Vector3.ONE*0.78
		original.position.y=0.05
		_filter_original(original)
		torso.add_child(original)
	else:
		var mesh:=BoxMesh.new();mesh.size=Vector3(0.49,0.46,0.40)
		_part(torso,mesh,Vector3(0,0.05,0),CREAM)
	# The face and brass legend remain readable in the archive's side camera.
	left_eye=_sphere(torso,Vector3(-0.095,0.06,0.235),Vector3(0.032,0.065,0.025),INK)
	right_eye=_sphere(torso,Vector3(0.095,0.06,0.235),Vector3(0.032,0.065,0.025),INK)
	left_eye.set_meta("hero_eye",true);right_eye.set_meta("hero_eye",true)
	mouth=_sphere(torso,Vector3(0,-0.035,0.242),Vector3(0.047,0.018,0.016),INK)
	mouth.set_meta("hero_eye",true)
	_arrow_badge()
	pouch=Node3D.new();pouch.name="SwingingToolPouch";pouch.position=Vector3(0.20,0.13,-0.23);torso.add_child(pouch)
	var pack_mesh:=BoxMesh.new();pack_mesh.size=Vector3(0.19,0.24,0.13)
	_part(pouch,pack_mesh,Vector3(0,-0.12,0),Color("a8743d"))
	var clasp:=BoxMesh.new();clasp.size=Vector3(0.09,0.04,0.02)
	_part(pouch,clasp,Vector3(0,-0.10,-0.075),GOLD)
	left_arm=_limb("LeftArm",Vector3(-0.25,0.05,0),0.16,false)
	right_arm=_limb("RightArm",Vector3(0.25,0.05,0),0.16,false)
	left_leg=_limb("LeftLeg",Vector3(-0.11,-0.08,0),0.20,true)
	right_leg=_limb("RightLeg",Vector3(0.11,-0.08,0),0.20,true)
	var halo_mesh:=TorusMesh.new()
	halo_mesh.inner_radius=0.32;halo_mesh.outer_radius=0.34
	halo_mesh.rings=24
	halo=_part(self,halo_mesh,Vector3(0,0.02,0),Color("c2a6ed"))
	halo.rotation.x=PI/2
	halo.visible=false
	_collect_materials(self)
	_ready_rig=true

func _material(color: Color) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color;mat.roughness=0.74
	return mat

func _filter_original(node: Node) -> void:
	if node is MeshInstance3D:
		# Keep the authored Blender keycap, replace its static face/limbs with
		# the rigged presentation parts instead of drawing duplicate eyes/feet.
		node.visible="Ivory_Keycap_Shell" in str(node.name) or "Underside_Rim" in str(node.name)
		if node.visible:
			node.material_override = _material(CREAM if "Ivory_Keycap_Shell" in str(node.name) else Color("b89a72"))
	for child in node.get_children():_filter_original(child)

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.mesh=mesh;part.position=pos;part.material_override=_material(color)
	parent.add_child(part)
	return part

func _sphere(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var sphere:=SphereMesh.new();sphere.radius=0.5;sphere.height=1.0
	sphere.radial_segments=12;sphere.rings=8
	var part:=_part(parent,sphere,pos,color)
	part.scale=size
	return part

func _limb(label: String, pos: Vector3, length: float, shoe: bool) -> Node3D:
	var pivot:=Node3D.new();pivot.name=label;pivot.position=pos;add_child(pivot)
	var arm:=CapsuleMesh.new()
	arm.radius=0.026 if shoe else 0.021;arm.height=length
	arm.radial_segments=10;arm.rings=3
	_part(pivot,arm,Vector3(0,-length*0.5,0),INK)
	_sphere(pivot,Vector3(0,-length,0.025 if shoe else 0),Vector3(0.11,0.055,0.13) if shoe else Vector3.ONE*0.075,GOLD if shoe else CREAM)
	return pivot

func _arrow_badge() -> void:
	var points:=PackedVector2Array([Vector2(0,0.115),Vector2(0.075,-0.015),Vector2(-0.075,-0.015)])
	var indices: PackedInt32Array=Geometry2D.triangulate_polygon(points)
	var mesh:=ImmediateMesh.new();mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in indices:
		mesh.surface_set_normal(Vector3.FORWARD)
		mesh.surface_add_vertex(Vector3(points[index].x,points[index].y+0.20,0.245))
	mesh.surface_end()
	var badge:=_part(torso,mesh,Vector3.ZERO,INK)
	var mat:=_material(INK);mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	badge.material_override=mat

func _collect_materials(node: Node) -> void:
	if node is MeshInstance3D:
		_materials.append({"node":node,"base":node.material_override,"shadow":node.cast_shadow})
	for child in node.get_children():_collect_materials(child)

func set_soul(active: bool) -> void:
	_soul=active
	for data in _materials:
		var node: MeshInstance3D=data.node
		if active:
			var mat:=StandardMaterial3D.new()
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color=Color(0.27,0.17,0.43,0.98) if node.get_meta("hero_eye",false) else Color(0.78,0.63,1.0,0.82)
			mat.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_ALWAYS
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.emission_enabled=not node.get_meta("hero_eye",false)
			mat.emission=Color("af8fdf");mat.emission_energy_multiplier=0.28
			node.material_override=mat
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			node.material_override=data.base
			node.cast_shadow=data.shadow

func pose(info: Dictionary) -> void:
	if not _ready_rig:return
	var time: float=float(info.get("clock",0.0))
	var state: String=str(info.get("state","idle_breathe"))
	var reduced: bool=bool(info.get("reduced_motion",false))
	var amount: float=0.25 if reduced else 1.0
	var phase: float=float(info.get("phase",0.0))
	var parked: bool=bool(info.get("parked",false))
	var walk: float=sin(time*16.0) if state=="walk" else 0.0
	pouch.rotation=Vector3(walk*0.18*amount,0,sin(time*16.0-0.7)*0.11*amount if state=="walk" else 0.0)
	var breathing: float=sin(time*2.4)*0.012*amount
	torso.scale=Vector3.ONE
	torso.position=Vector3(0,breathing,0)
	left_arm.rotation=Vector3(walk*0.72*amount,0,-0.12)
	right_arm.rotation=Vector3(-walk*0.72*amount,0,0.12)
	left_leg.rotation=Vector3(-walk*0.65*amount,0,0)
	right_leg.rotation=Vector3(walk*0.65*amount,0,0)
	left_leg.scale=Vector3.ONE;right_leg.scale=Vector3.ONE
	var blink: bool=parked or (fmod(time,3.6)>3.43 and not _soul)
	left_eye.scale.y=0.009 if blink else 0.065
	right_eye.scale.y=0.009 if blink else 0.065
	mouth.scale=Vector3(0.047,0.018,0.016)
	halo.visible=_soul or state=="recall_join" or state=="gravity_flip"
	halo.scale=Vector3.ONE*(1.0+sin(time*5)*0.06*amount)
	halo.rotation.z=time*0.6
	if state in ["jump_takeoff","jump_rise","fall"]:
		left_arm.rotation.z=-0.8;right_arm.rotation.z=0.8
		left_leg.rotation.x=-0.5;right_leg.rotation.x=0.5
		mouth.scale=Vector3(0.035,0.038,0.016)
		if state=="jump_takeoff":torso.scale=Vector3(0.93,1.12,0.93)
	elif state=="land_squash":
		var bounce: float=sin(phase*PI)*amount
		torso.scale=Vector3(1+bounce*0.17,1-bounce*0.20,1+bounce*0.12)
		torso.position.y-=bounce*0.055
		left_leg.scale.y=1-bounce*0.4;right_leg.scale.y=1-bounce*0.4
	elif state=="gravity_flip":
		left_arm.rotation.z=-1.1;right_arm.rotation.z=1.1
		torso.scale=Vector3(1.0,1.0+sin(phase*PI)*0.08*amount,1.0)
	elif state in ["soul_separate","soul_drift"]:
		torso.position.y+=sin(time*4.2)*0.045*amount
		left_arm.rotation.z=-0.6;right_arm.rotation.z=0.6
		left_leg.rotation.x=-0.25;right_leg.rotation.x=0.25
		left_leg.scale.y=0.68;right_leg.scale.y=0.68
	elif state=="recall_join":
		var pop: float=sin(phase*PI)*0.12*amount
		torso.scale=Vector3(1+pop,1-pop*0.7,1+pop)
	elif state=="celebrate":
		left_arm.rotation.z=-1.8;right_arm.rotation.z=1.8
		torso.position.y+=absf(sin(phase*TAU*2))*0.09*amount
	if state=="arrival_fold" and not reduced:
		# A physical keycap visibly unfolds from a thin paper silhouette.
		var unfold: float=smoothstep(0,1,phase)
		torso.scale=Vector3(lerpf(0.25,1.0,unfold),1.0,lerpf(0.04,1.0,unfold))
		left_arm.rotation.z=-0.8*(1-unfold)
		right_arm.rotation.z=0.8*(1-unfold)
