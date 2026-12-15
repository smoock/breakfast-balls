extends Node3D
## The Blender skin and rigid kit share the same address, swing and foot controls.
const SHAFT_LENGTH:=1.16
const PLAYER_SCALE := 1.3
const MODEL=preload("res://game/assets/models/tour_golfer.glb")
const Data = preload("res://game/data.gd")
const BENGAL_HEAD = preload("res://game/assets/models/bengal_head.glb")
# Bengal's separate sculpt has no human face or cap in the tour GLB.
const BENGAL_FIT = {
	"shoulders": 1.08, "rise": 0.0, "depth": 1.06, "limbs": 1.06,
	"left_handed": false, "skin": "df812d", "chinos": "2c3035"
}
const CLUB_SHADER = preload("res://game/club_finish.gdshader")
const FABRIC_SHADER = preload("res://game/golfer_fabric.gdshader")
const SKIN_SHADER = preload("res://game/golfer_skin.gdshader")

class Segment extends Node3D:
	var length: float
	var rest_length: float

	func pose(start: Vector3, end: Vector3) -> void:
		var offset:=end-start
		length=offset.length()
		position=start
		quaternion=Quaternion(Vector3.DOWN,offset/length)

var skeleton: Skeleton3D
var controls: Array[Node3D]=[]
var torso: Node3D
var clubheads: Array[MeshInstance3D] = []
var heel_offsets := PackedFloat32Array()
var build: float
var rise: float
var depth: float
var limbs: float
var left_handed: bool
var active_head := -1

func align(aim: float) -> void:
	# Mirror across the target line for a left-handed address. Apply the
	# same basis to the foot samples, grip, equipment and contact offset.
	var stance := Vector3(1, 1, -1 if left_handed else 1)
	basis = Basis(Vector3.UP, -aim - PI/2).scaled_local(stance * PLAYER_SCALE)

func strike_offset(club: int,ball_radius: float) -> Vector3:
	var mesh := clubheads[club]
	# X in the authored frame is normal to the actual milled face. Only its
	# horizontal projection separates the grip-to-tip line from the ball.
	var setback := (ball_radius - mesh.get_aabb().position.x) * mesh.basis.x.x
	return Vector3(-setback, 0, -heel_offsets[club])

func _control(label: String,parent: Node3D,rest_length:=0.0) -> Node3D:
	var bone:=skeleton.find_bone(label)
	var node: Node3D
	if rest_length>0.0:
		var segment:=Segment.new()
		segment.rest_length=rest_length
		node=segment
	else:
		node=Node3D.new()
	node.name=label
	parent.add_child(node)
	node.position=skeleton.get_bone_global_rest(bone).origin
	if parent==torso:
		node.position-=torso.position
	controls[bone]=node
	return node

func _finish(original: StandardMaterial3D, palette: Dictionary) -> ShaderMaterial:
	var slot := original.resource_name
	var material := ShaderMaterial.new()
	material.resource_name = slot
	match slot:
		"Complexion", "Skin":
			material.shader = SKIN_SHADER
			material.set_shader_parameter("roster_art", Data.ROSTER_ART)
			material.set_shader_parameter("portrait", slot == "Complexion")
			material.set_shader_parameter("complexion", palette.get(slot, Color.WHITE))
			if original.albedo_texture:
				material.set_shader_parameter("grain", original.albedo_texture)
		"Enamel", "Hardware":
			material.shader = CLUB_SHADER
			material.set_shader_parameter("polish", original.roughness)
			material.set_shader_parameter("metal", original.metallic)
			if original.albedo_texture:
				material.set_shader_parameter("marks", original.albedo_texture)
				material.set_shader_parameter("left_handed", left_handed)
		_:
			material.shader = FABRIC_SHADER
			material.set_shader_parameter("dye", palette.get(slot, Color.WHITE))
			material.set_shader_parameter("strands", slot == "Hair")
			if original.albedo_texture:
				material.set_shader_parameter("knit", true)
				material.set_shader_parameter("weave", original.albedo_texture)
	return material

func configure(identity: int, shirt_color: Color, parts: Array) -> void:
	var model: Node3D = MODEL.instantiate()
	add_child(model)
	skeleton = model.get_node("GolferRig/Skeleton3D")
	controls.resize(skeleton.get_bone_count())
	_control("Pelvis",self)
	torso = _control("SwingTorso",self)
	var head := _control("Head",torso)
	head.name = "HeadPivot"
	# The fit and contact geometry are exported from Blender on their
	# respective nodes. No second palette or club ordering to keep in sync.
	var face: MeshInstance3D
	var fit: Dictionary
	if identity == Data.BENGAL:
		fit = BENGAL_FIT
		var tiger := BENGAL_HEAD.instantiate()
		var painted: MeshInstance3D = tiger.get_node("BengalHead")
		var fur: StandardMaterial3D = painted.get_active_material(0).duplicate()
		fur.vertex_color_use_as_albedo = true
		painted.material_override = fur
		head.add_child(tiger)
	else:
		face = model.get_node("Face%d" % identity)
		fit = face.get_meta("extras")
	build = fit.shoulders
	rise = fit.rise
	depth = fit.depth
	limbs = fit.limbs
	left_handed = fit.left_handed
	align(0)
	var palette := {"Polo": shirt_color, "Skin": Color(fit.skin), "Tailoring": Color(fit.chinos)}
	var finishes := {}
	clubheads.resize(Data.CLUBS.size())
	heel_offsets.resize(Data.CLUBS.size())
	for item: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var extras: Dictionary = item.get_meta("extras", {})
		if extras.has("slot"):
			var slot := int(extras.slot)
			clubheads[slot] = item
			heel_offsets[slot] = extras.heel
			item.hide()
		elif item == face or (face != null and item.name == &"TourCap"):
			if item == face:
				item.name = "Face"
				item.lod_bias = 2.0
			else:
				item.scale.x = fit.cap
			item.reparent(head, false)
			item.position.y = -0.041
		elif extras.has("player") or item.name == &"TourCap":
			item.free()
			continue
		for surface in item.mesh.get_surface_count():
			var original: StandardMaterial3D = item.mesh.surface_get_material(surface)
			if not finishes.has(original):
				finishes[original] = _finish(original, palette)
			item.set_surface_override_material(surface, finishes[original])
	for side in [-1,1]:
		_control("Thigh%d"%side,self,0.51)
		_control("Shin%d"%side,self,0.525)
		_control("Shoe%d"%side,self)
		parts.append(_control("Upper%d"%side,torso,0.43))
		parts.append(_control("Fore%d"%side,torso,0.40))
		parts.append(_control("Hand%d"%side,torso))
	var shaft:=MeshInstance3D.new()
	var tube:=CylinderMesh.new()
	tube.height=SHAFT_LENGTH
	tube.bottom_radius=0.0105
	tube.top_radius=0.006
	tube.radial_segments=12
	tube.rings=0
	var metal:=StandardMaterial3D.new()
	metal.albedo_color = Color("df7292") if left_handed else Color("a5b5b3")
	metal.roughness=0.34
	metal.metallic=0.44
	shaft.mesh=tube
	shaft.material_override=metal
	torso.add_child(shaft)
	parts.append(shaft)
	model.get_node("Handle").reparent(shaft, false)
	var contact:=Node3D.new()
	torso.add_child(contact)
	parts.append(contact)
	for mesh in clubheads:
		mesh.reparent(contact, false)

func update_skin(club: int,offset: Vector3) -> void:
	# Bones in the master are independent and upright. The two-link IK controls give
	# them their final local frame; vertex weights preserve the continuous elbows and knees.
	for bone in controls.size():
		var control:=controls[bone]
		var frame:=control.transform
		if control.get_parent()==torso:
			frame=torso.transform*frame
		if control is Segment:
			frame.basis=frame.basis.scaled_local(Vector3(limbs, control.length/control.rest_length, limbs))
		elif control==torso or control.name==&"Pelvis":
			frame.basis=frame.basis.scaled_local(Vector3(build,1,depth))
		skeleton.set_bone_pose(bone,frame)
	if active_head != club:
		if active_head >= 0:
			clubheads[active_head].hide()
		active_head = club
		clubheads[club].show()
	var head := clubheads[club]
	head.position = head.basis.x * (-offset.x / head.basis.x.x)
