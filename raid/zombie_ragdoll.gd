extends Node3D

const Figure := preload("res://raid/figure.gd")
const LAYER := 32

class Limb extends RigidBody3D:
	var enemy: CharacterBody3D
	var zone: Figure.HitZone

	func take_projectile_hit(amount: float, direction: Vector3, at: Vector3) -> bool:
		apply_impulse(direction * clampf(amount * .13, .45, 11.0), at - global_position)
		return enemy.take_ragdoll_projectile_hit(amount, direction, at, zone)

	func take_vehicle_impact(speed: float, direction: Vector3, at: Vector3) -> void:
		enemy.take_vehicle_impact(speed, direction, at)

var _bones: Array[Node3D]
var _parts: Array[Limb] = []
var _offsets: Array[Transform3D] = []
var torso: Limb

func start(enemy: CharacterBody3D, figure: Figure, movement: Vector3,
		impact: Vector3, at: Vector3) -> void:
	top_level = true
	_bones = figure.joints()
	var size := figure.global_basis.get_scale()
	_part(enemy, 0, .33, .63, .235, 29.0, Figure.HitZone.TORSO, size)
	torso = _parts[0]
	_part(enemy, 1, .10, .285, .136, 5.1, Figure.HitZone.HEAD, size)
	_cone(0, 1, .59, .53)
	for side in 2:
		var arm := 2 + side * 4
		_part(enemy, arm, -.148, .32, .088, 3.2, Figure.HitZone.ARM, size)
		_part(enemy, arm + 1, -.125, .302, .077, 2.4, Figure.HitZone.ARM, size)
		_part(enemy, arm + 2, -.183, .375, .104, 7.8, Figure.HitZone.LEG, size)
		_part(enemy, arm + 3, -.183, .409, .081, 4.8, Figure.HitZone.LEG, size)
		_cone(0, arm, 1.25, .77)
		_hinge(arm, arm + 1, -.25, 1.62)
		_cone(0, arm + 2, .92, .44)
		_hinge(arm + 2, arm + 3, -1.57, .26)
	var center := torso.global_position
	var direction := impact.slide(Vector3.UP)
	if direction.length_squared() < 1.0:
		direction = (movement + enemy.global_basis.z).slide(Vector3.UP)
	var spin := Vector3.UP.cross(direction.normalized()) * clampf(2.9 + impact.length()*.012, 2.9, 5.1)
	for part: Limb in _parts:
		var rotation_speed := spin.cross(part.global_position-center)
		part.linear_velocity = (movement + rotation_speed).limit_length(12.0)
		part.angular_velocity = spin
	impulse(impact, at)

func _part(enemy: CharacterBody3D, index: int, height_offset: float, height: float,
		radius: float, weight: float, zone: Figure.HitZone, size: Vector3) -> void:
	var bone := _bones[index]
	var body := Limb.new()
	body.name = bone.name + "Physics"
	body.enemy = enemy
	body.zone = zone
	body.mass = weight * (1.48 if enemy.is_boss else 1.0)
	body.collision_layer = LAYER
	body.collision_mask = 1 | 2 | 8 | LAYER
	body.linear_damp = .52
	body.angular_damp = 1.25
	body.continuous_cd = true
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius * maxf(size.x,size.z)
	capsule.height = maxf(height * size.y, capsule.radius * 2.0)
	shape.shape = capsule
	body.add_child(shape)
	add_child(body)
	body.global_transform = Transform3D(bone.global_basis.orthonormalized(),
		bone.to_global(Vector3.UP * height_offset))
	for other: Limb in _parts:
		body.add_collision_exception_with(other)
	_parts.append(body)
	_offsets.append(body.global_transform.affine_inverse() * bone.global_transform)

func _cone(parent: int, child: int, swing: float, twist: float) -> void:
	var joint := ConeTwistJoint3D.new()
	joint.swing_span = swing
	joint.twist_span = twist
	var axes := _bones[child].global_basis.orthonormalized() * Basis(Vector3.FORWARD, PI * .5)
	_attach(joint, parent, child, axes)

func _hinge(parent: int, child: int, lower: float, upper: float) -> void:
	var joint := HingeJoint3D.new()
	joint.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, lower)
	joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, upper)
	var axes := _bones[child].global_basis.orthonormalized() * Basis(Vector3.UP, PI * .5)
	_attach(joint, parent, child, axes)

func _attach(joint: Joint3D, parent: int, child: int, axes: Basis) -> void:
	add_child(joint)
	joint.global_transform = Transform3D(axes, _bones[child].global_position)
	joint.node_a = joint.get_path_to(_parts[parent])
	joint.node_b = joint.get_path_to(_parts[child])

func impulse(force: Vector3, at: Vector3) -> void:
	if not at.is_finite():
		at = torso.global_position + Vector3.UP * .17
	var closest := torso
	for body: Limb in _parts:
		if body.global_position.distance_squared_to(at) < closest.global_position.distance_squared_to(at):
			closest = body
	torso.apply_central_impulse(force * .65)
	closest.apply_impulse(force * .35, (at-closest.global_position).limit_length(.42))

func sync_visuals() -> void:
	for index in _parts.size():
		_bones[index].global_transform = _parts[index].global_transform * _offsets[index]

func _process(_delta: float) -> void:
	if torso and not torso.sleeping:
		sync_visuals()

func halt() -> void:
	set_process(false)
	for body: Limb in _parts:
		body.collision_layer = 0
		body.collision_mask = 0
		body.freeze = true
