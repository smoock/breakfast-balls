extends Node3D
## The Blender skin and rigid kit share the same address, swing and foot controls.
const SHAFT_LENGTH:=1.16
const Data=preload("res://game/data.gd")
const MODEL=preload("res://game/assets/models/tour_golfer.glb")
const BENGAL_HEAD=preload("res://game/assets/models/bengal_head.glb")
const SKIN=["d2a079","d9a17f","cf9b79","d5a075","c99674","d5ae8f","ddb092","cda078"]
const HAIR=["62412b","392c24","483225","211c18","2a211c","b8b8ad","795239","403027"]
const BUILD=[0.94,1.06,0.98,0.96,1.18,1.04,0.90,0.94]
const FACE_WIDTH=[0.94,1.08,1.0,0.97,1.10,1.02,0.92,0.93]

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
var clubheads: Array[Node3D]=[]
var build: float

func club_family(club: int) -> int:
	return 2 if club==13 else 0 if club<3 else 1

func strike_offset(club: int,ball_radius: float) -> float:
	var mesh:=clubheads[club_family(club)] as MeshInstance3D
	return ball_radius-mesh.get_aabb().position.x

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

func configure(identity: int, shirt_color: Color, parts: Array) -> void:
	var model: Node3D=MODEL.instantiate()
	add_child(model)
	skeleton=model.get_node("GolferRig/Skeleton3D")
	controls.resize(skeleton.get_bone_count())
	var bengal:=identity==Data.BENGAL
	build=1.08 if bengal else BUILD[identity]
	_control("Pelvis",self)
	torso=_control("SwingTorso",self)
	var head:=_control("Head",torso)
	head.name="HeadPivot"
	var palette: Dictionary={"Polo":shirt_color}
	var dyed: Dictionary={}
	var features: Array[String]=[]
	if bengal:
		palette.Skin=Color("df812d")
		var tiger:=BENGAL_HEAD.instantiate()
		# Godot imports the painted vertices but leaves them off on the glTF material.
		var face: MeshInstance3D=tiger.get_node("BengalHead")
		var fur: StandardMaterial3D=face.get_active_material(0).duplicate()
		fur.vertex_color_use_as_albedo=true
		face.material_override=fur
		head.add_child(tiger)
	else:
		palette.Skin=Color(SKIN[identity])
		palette.Hair=Color(HAIR[identity])
		features=["Face","TourCap","ShoulderHair" if identity==0 else "WavyHair" if identity==7 else "CroppedHair"]
	for item: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if item.name in [&"Driver",&"Iron",&"Putter"]:
			continue
		if item.get_parent()==model:
			if not String(item.name) in features:
				item.free()
				continue
			item.reparent(head,false)
			item.scale=Vector3(FACE_WIDTH[identity],1.035 if identity in [0,7] else 1.0,1.0)
		for surface in item.mesh.get_surface_count():
			var original: StandardMaterial3D=item.mesh.surface_get_material(surface)
			var slot:=original.resource_name
			if slot=="Complexion":
				var complexion: StandardMaterial3D=original.duplicate()
				complexion.uv1_offset=Vector3(float(identity%4)*0.25,-0.5 if identity>=4 else 0.0,0)
				item.set_surface_override_material(surface,complexion)
				continue
			if not palette.has(slot):
				continue
			if not dyed.has(slot):
				var material: StandardMaterial3D=original.duplicate()
				material.vertex_color_use_as_albedo=true
				material.albedo_color=palette[slot]
				dyed[slot]=material
			item.set_surface_override_material(surface,dyed[slot])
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
	tube.bottom_radius=0.011
	tube.top_radius=0.006
	tube.radial_segments=12
	tube.rings=0
	var metal:=StandardMaterial3D.new()
	metal.albedo_color=Color("a5b5b3")
	metal.roughness=0.34
	metal.metallic=0.44
	shaft.mesh=tube
	shaft.material_override=metal
	torso.add_child(shaft)
	parts.append(shaft)
	var grip:=MeshInstance3D.new()
	var rubber:=CylinderMesh.new()
	rubber.height=0.24
	rubber.bottom_radius=0.017
	rubber.top_radius=0.014
	rubber.radial_segments=12
	rubber.rings=0
	var dark:=StandardMaterial3D.new()
	dark.albedo_color=Color("383d36")
	dark.roughness=0.95
	grip.mesh=rubber
	grip.material_override=dark
	grip.position.y=-0.53
	shaft.add_child(grip)
	var contact:=Node3D.new()
	torso.add_child(contact)
	parts.append(contact)
	for label in ["Driver","Iron","Putter"]:
		var mesh: Node3D=model.get_node(label)
		mesh.reparent(contact,false)
		clubheads.append(mesh)

func update_skin(club: int,offset: float) -> void:
	# Bones in the master are independent and upright. The two-link IK controls give
	# them their final local frame; vertex weights preserve the continuous elbows and knees.
	for bone in controls.size():
		var control:=controls[bone]
		var frame:=control.transform
		if control.get_parent()==torso:
			frame=torso.transform*frame
		if control is Segment:
			frame.basis=frame.basis.scaled_local(Vector3(1,control.length/control.rest_length,1))
		elif control==torso or control.name==&"Pelvis":
			frame.basis=frame.basis.scaled_local(Vector3(build,1,1))
		skeleton.set_bone_pose(bone,frame)
	var selected:=club_family(club)
	for i in clubheads.size():
		clubheads[i].visible=(i==selected)
		clubheads[i].position.x=offset
