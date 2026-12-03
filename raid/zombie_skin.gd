extends Node3D

const WALKER := preload("res://raid/art/district_walker.glb")
const RUNNER := preload("res://raid/art/district_runner.glb")
const WORKER := preload("res://raid/art/district_worker.glb")
const SOLDIER := preload("res://raid/art/district_soldier.glb")
const BRUTE := preload("res://raid/art/district_brute.glb")
const BONE_NAMES := ["Hips", "Head", "RightArm", "RightForeArm", "RightUpLeg",
	"RightLeg", "LeftArm", "LeftForeArm", "LeftUpLeg", "LeftLeg", "RightFoot", "LeftFoot"]
const DRAW_RANGE := 112.0

var skeleton: Skeleton3D
var joints: Array[Node3D]
var bones := PackedInt32Array()
var bind_offsets: Array[Transform3D] = []

func bind(drivers: Array[Node3D], variant: int, boss: bool, pack: bool) -> void:
	var source: PackedScene = [WORKER, RUNNER, SOLDIER][variant % 3] if boss else [WALKER, RUNNER, BRUTE, WALKER][variant % 4]
	if pack:
		source = [RUNNER, WALKER, WORKER][variant % 3]
	var avatar := source.instantiate() as Node3D
	add_child(avatar)
	avatar.scale *= [1.17, 1.16, 1.08][variant % 3] if boss else 1.0
	skeleton = avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for mesh: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = DRAW_RANGE
		mesh.visibility_range_end_margin = 8.0
		mesh.extra_cull_margin = .8
	joints = drivers
	var to_skeleton := skeleton.global_transform.affine_inverse()
	for index in BONE_NAMES.size():
		var bone := skeleton.find_bone(BONE_NAMES[index])
		bones.append(bone)
		bind_offsets.append((to_skeleton * joints[index].global_transform).affine_inverse()
			* skeleton.get_bone_global_rest(bone))
	process_priority = 30

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_squared_to(joints[0].global_position) > (DRAW_RANGE + 8.0) ** 2:
		return
	var to_skeleton := skeleton.global_transform.affine_inverse()
	for index in bones.size():
		# Legacy joints also drive fall and get-up poses, so the skin follows
		# the same joints while the ragdoll takes control of them.
		skeleton.set_bone_global_pose(bones[index], to_skeleton * joints[index].global_transform * bind_offsets[index])
