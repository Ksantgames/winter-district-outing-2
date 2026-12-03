extends "res://player/weapon_model.gd"

const SCENES := [preload("res://relay/assets/v_pist_m9.glb"), preload("res://relay/assets/v_shot_toz.glb")]
const RELAY_LASER := preload("res://relay/assets/relay_laser_emitter.glb")
const CLOSEUP_MATERIALS := {
	&"v_m9": preload("res://player/art/view_finishes/v_m9.tres"),
	&"v_hands_us": preload("res://player/art/view_finishes/v_hands_us.tres"),
	&"v_sleeves": preload("res://player/art/view_finishes/v_sleeves.tres"),
}
# Camera-space attachment positions measured in the original hip and iron-sight poses.
const MUZZLE_HIP := [Vector3(2.44802,-2.49433,-19.06496), Vector3(2.50734,-2.87889,-31.7387)]
const MUZZLE_IRON := [Vector3(.00654,-.50208,-16.0219), Vector3(-.00836,-.61485,-26.65243)]
const HIP := [Vector3(3.35,-3.22,-19.10), Vector3(3.30,-3.69,-31.75)]
const IRON := [Vector3(0,-.55,-16.02), Vector3(0,-.66,-26.65)]

var animators: Array[AnimationPlayer] = []
var ejectors: Array[BoneAttachment3D] = []
var magazine_visibility: SkeletonModifier3D
var laser_mounts: Array[Node3D]=[]

const RELAY_TOZ_HIP := Vector3(.228,-.252,-.995)
const RELAY_TOZ_HIP_ANGLES := Vector3(-.065,-.093,-.10)

func configure(_profiles: Array[Profile]) -> void:
	for index in SCENES.size():
		var scene:PackedScene=SCENES[index]
		var visual := scene.instantiate() as Node3D
		add_child(visual)
		models.append(visual)
		animators.append(visual.find_children("*","AnimationPlayer",true,false)[0])
		for mesh: MeshInstance3D in visual.find_children("*","MeshInstance3D",true,false):
			mesh.layers = VIEWMODEL_LAYER
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for surface in mesh.mesh.get_surface_count():
				var authored := mesh.mesh.surface_get_material(surface)
				if index != 1 and authored and CLOSEUP_MATERIALS.has(authored.resource_name):
					mesh.set_surface_override_material(surface, CLOSEUP_MATERIALS[authored.resource_name])
		var skeleton: Skeleton3D = visual.find_children("*","Skeleton3D",true,false)[0]
		if index==0:
			magazine_visibility=preload("res://relay/pistol_magazine_visibility.gd").new()
			skeleton.add_child(magazine_visibility)
		ejectors.append(_attachment(skeleton, &"eject"))
		var muzzle_bone:=_attachment(skeleton,&"muzzle_flash")
		_attach_flash(muzzle_bone)
		_attach_laser(skeleton,index)
		var tip := Marker3D.new()
		if index==1:
			muzzle_bone.add_child(tip)
		else:
			visual.add_child(tip)
		muzzles.append(tip)
	_configure_flash_lights()
	equip(0)

func _attachment(skeleton: Skeleton3D, bone: StringName) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	skeleton.add_child(attachment)
	attachment.bone_name = bone
	return attachment

func _attach_laser(skeleton:Skeleton3D,index:int) -> void:
	# Fit the front aperture to the solid frame bone, below the imported bore.
	var frame:=_attachment(skeleton,&"m9_body" if index==0 else &"TOZ187")
	var axes:=Basis(Vector3.DOWN,Vector3.LEFT,Vector3.FORWARD) if index==0 \
		else Basis(Vector3.BACK,Vector3.UP,Vector3.LEFT)
	var at:=Vector3(.028,.006,.083) if index==0 else Vector3(.413,-.047,-.008)
	var housing:=RELAY_LASER.instantiate() as Node3D
	housing.name="LaserEmitter"
	frame.add_child(housing)
	housing.transform=Transform3D(axes*Basis(Vector3.RIGHT,.0042 if index==0 else .0060),at)
	for part:MeshInstance3D in housing.find_children("*","MeshInstance3D",true,false):
		part.layers=VIEWMODEL_LAYER
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser_mounts.append(housing.get_node("BeamOrigin") as Node3D)

func ejection_port() -> Node3D:
	return ejectors[slot]

func clearance_tip(index:int, ads:float) -> Vector3:
	return _hip_target(index).lerp(IRON[index]/40.,ads)+Vector3.FORWARD*.09

func _hip_target(index:int) -> Vector3:
	return RELAY_TOZ_HIP if index==1 else HIP[index]/40.

func place(eye: Vector3, angles: Vector3, ads: float, offset: Vector3) -> void:
	var pose := Basis.from_euler(angles)
	var bore: Vector3 = MUZZLE_HIP[slot].lerp(MUZZLE_IRON[slot],ads) / 40.0
	var target: Vector3 = _hip_target(slot).lerp(IRON[slot]/40.,ads)
	if slot==1:
		var grip:=Basis.from_euler(RELAY_TOZ_HIP_ANGLES*(1.-ads))
		transform=Transform3D(pose*grip,eye+pose*(target+offset-grip*bore))
		return
	transform = Transform3D(pose,eye + pose*(target + offset - bore))
	muzzles[slot].position = bore

func animate(_state: State, delta: float) -> void:
	if magazine_visibility:
		magazine_visibility.concealed=not _state.magazine_present and _state.phase!=State.Phase.INSERT
	# Finger, sleeve and mechanism tracks are all part of each imported clip.
	_advance_flash(delta)
