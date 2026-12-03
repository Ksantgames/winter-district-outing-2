extends SkeletonModifier3D

var concealed := false
var parts := PackedInt32Array()

func _ready() -> void:
	var rig:=get_skeleton()
	for name:StringName in [&"m9_mag", &"m9_bullets"]:
		var bone:=rig.find_bone(name)
		if bone>=0:
			parts.append(bone)

func _process_modification_with_delta(_delta:float) -> void:
	if not concealed:
		return
	var rig:=get_skeleton()
	for bone in parts:
		rig.set_bone_pose_scale(bone,Vector3.ONE*.0001)
