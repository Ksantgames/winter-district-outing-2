extends RefCounted

const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const CURL := [.66, .72, .44]

var skeleton: Skeleton3D
var anchor: Node3D
var contact_frame: Transform3D
var joints := PackedInt32Array()
var hinges := PackedVector3Array()
var rests: Array[Quaternion] = []
var grip := PackedFloat32Array([0, 0, 0, 0, 0])

func _init(wrist: Node3D, left: bool) -> void:
	anchor = wrist
	contact_frame = wrist.transform.affine_inverse()
	var rigs := anchor.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		return
	skeleton = rigs[0] as Skeleton3D
	var palm := anchor.global_basis.orthonormalized() * (Vector3.RIGHT if left else Vector3.LEFT)
	palm = skeleton.global_basis.orthonormalized().inverse() * palm
	for finger in FINGERS:
		for joint in range(1, 4):
			var index := skeleton.find_bone("%s_%d" % [finger, joint])
			joints.append(index)
			var axis := Vector3.RIGHT
			var rest_rotation := Quaternion.IDENTITY
			if index >= 0:
				var rest := skeleton.get_bone_global_rest(index).basis.orthonormalized()
				axis = (rest.inverse() * rest.y.cross(palm)).normalized()
				rest_rotation = skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
			hinges.append(axis if axis.length_squared() > .1 else Vector3.RIGHT)
			rests.append(rest_rotation)

func pose(target: PackedFloat32Array, blend: float) -> void:
	if not skeleton:
		return
	for digit in FINGERS.size():
		grip[digit] = lerpf(grip[digit], target[digit], blend)
		for joint in CURL.size():
			var offset := digit * CURL.size() + joint
			if joints[offset] >= 0:
				# Godot 4's pose is an absolute local transform, including the bind rotation.
				skeleton.set_bone_pose_rotation(joints[offset], rests[offset] *
						Quaternion(hinges[offset], grip[digit] * float(CURL[joint])))

func fit_digits(paths: Dictionary, weight: float = 1.0, wrist_space := false) -> void:
	if not skeleton or weight <= 0.0:
		return
	var to_rig := skeleton.global_transform.affine_inverse() * anchor.global_transform
	if not wrist_space:
		to_rig *= contact_frame
	for digit in paths:
		var landmarks: Array = paths[digit]
		for segment in landmarks.size():
			var offset: int = digit * CURL.size() + segment
			var bone := joints[offset]
			if bone == -1:
				continue
			var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
			var landmark: Vector3 = landmarks[segment]
			var direction := (parent.affine_inverse() * (to_rig * landmark) -
					skeleton.get_bone_pose_position(bone)).normalized()
			if not direction.is_zero_approx():
				var rest := rests[offset]
				var fit := Quaternion(rest * Vector3.UP, direction) * rest
				var actual := skeleton.get_bone_pose_rotation(bone)
				skeleton.set_bone_pose_rotation(bone, actual.slerp(fit, weight))
