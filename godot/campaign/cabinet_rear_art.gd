extends RefCounted

const FRONT = preload("res://art/h0-repair-station/mail-cabinet.png")
const NUMBER := Rect2i(52,8,40,16)
const GRAIN := Rect2i(24,30,26,19)
const BRASS := Color("a98256")
const WOOD := Color("68483a")
const EDGE := Color("b28454")
const SHADE := Color("3a252d")
const PAPER := Color("e5c7a0")

static var number_texture: ImageTexture
static var plank_texture: ImageTexture

static func build(frame: Node3D, swing: Node3D, size: Vector3) -> void:
	if number_texture == null:
		var source := FRONT.get_image()
		number_texture = ImageTexture.create_from_image(source.get_region(NUMBER))
		plank_texture = ImageTexture.create_from_image(source.get_region(GRAIN))
	var w := size.x
	var h := size.y
	var depth := size.z
	var face := depth*0.5
	for side: float in [-1.0,1.0]:
		_box(frame,Vector3(side*(w*0.5+0.024),0,0),Vector3(0.17,h+0.16,depth+0.08),WOOD)
		_box(frame,Vector3(side*(w*0.5+0.105),0,0),Vector3(0.028,h+0.12,depth+0.11),EDGE)
	_box(frame,Vector3(0,-h*0.5-0.006,0),Vector3(w+0.22,0.09,depth+0.21),SHADE)
	_box(frame,Vector3(0,h*0.5+0.078,0),Vector3(w+0.26,0.17,depth+0.1),WOOD)
	_box(frame,Vector3(0,h*0.5+0.174,0),Vector3(w+0.31,0.06,depth+0.14),EDGE)
	swing.position.x = -w*0.5+0.026
	var shutter := Node3D.new()
	shutter.position.x = -swing.position.x
	swing.add_child(shutter)
	_box(shutter,Vector3.ZERO,Vector3(w-0.12,h-0.18,depth*0.9),WOOD)
	for side: float in [-1.0,1.0]:
		var mount := face*side
		_plate(frame,Vector3(0,h*0.5+0.077,(face+0.057)*side),Vector2(0.48,0.15),number_texture,side)
		_box(frame,Vector3(-w*0.5+0.021,0.41,mount),Vector3(0.22,0.24,0.08),BRASS)
		_box(frame,Vector3(-w*0.5+0.021,-0.42,mount),Vector3(0.22,0.24,0.08),BRASS)
		for y in [-0.43,0.40]:
			_box(frame,Vector3(-w*0.5-0.055,y,mount+side*0.043),Vector3(0.064,0.32,0.054),EDGE)
		for i in range(3):
			var x := (float(i)-1.0)*(w-0.11)/3
			_box(shutter,Vector3(x,0,mount),Vector3((w-0.155)/3,h-0.19,0.024),Color("ceb09b"),plank_texture)
			if i < 2:
				_box(shutter,Vector3(x+(w-0.11)/6,0,mount+side*0.016),Vector3(0.032,h-0.2,0.027),SHADE)
		for y in [-0.44,0.37]:
			_box(shutter,Vector3(0,y,mount+side*0.03),Vector3(w-0.19,0.079,0.063),WOOD.darkened(0.23))
			_box(shutter,Vector3(0,y+0.038,mount+side*0.055),Vector3(w-0.25,0.013,0.028),EDGE.darkened(0.23))
		_box(shutter,Vector3(w*0.17,-0.08,mount+side*0.055),Vector3(0.38,0.081,0.091),BRASS)
		_box(frame,Vector3(w*0.43,-0.08,mount+side*0.045),Vector3(0.10,0.13,0.07),EDGE.darkened(0.2))
		_box(frame,Vector3(w*0.40,-0.36,mount+side*0.045),Vector3(0.28,0.1,0.067),SHADE)
		var note := _box(frame,Vector3(w*0.40,-0.305,mount+side*0.079),Vector3(0.21,0.065,0.019),PAPER)
		note.rotation.z = -0.24

static func _box(parent: Node3D, center: Vector3, size: Vector3, color: Color, texture: Texture2D = null) -> MeshInstance3D:
	var unit := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	unit.mesh = mesh
	unit.position = center
	unit.material_override = _material(color,texture)
	parent.add_child(unit)
	return unit

static func _plate(parent: Node3D, pos: Vector3, size: Vector2, texture: Texture2D, side: float) -> void:
	var unit := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	unit.mesh = mesh
	unit.position = pos
	unit.rotation.y = PI if side < 0.0 else 0.0
	unit.material_override = _material(Color("f5dabb"),texture)
	parent.add_child(unit)

static func _material(color: Color, texture: Texture2D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.albedo_texture = texture
	material.roughness = 0.81
	if texture != null:
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return material
