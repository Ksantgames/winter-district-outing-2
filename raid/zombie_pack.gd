extends Node

const Enemy := preload("res://raid/enemy.gd")
const Order := Enemy.PackOrder
const THINK_INTERVAL := .12
const SUPPORT_RADIUS := 7.6
const SAFE_RADIUS := 10.5
const MIN_GROUP := 3
const MAX_WAVE := 4

var target: CharacterBody3D
var close_quarters := false
var members: Array[Enemy] = []
var _wave: Array[Enemy] = []
var _wave_time := 0.0
var _next_wave := 0.0
var _think_time := 0.0
var _memory := 0.0
var _last_seen := Vector3.ZERO
var _formation_forward := Vector3.FORWARD

func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or float(target.get("health")) <= 0.0:
		return
	_think_time -= delta
	if _think_time > 0.0:
		return
	_think_time += THINK_INTERVAL
	var living: Array[Enemy] = members.filter(func(foe: Enemy) -> bool:
		return is_instance_valid(foe) and foe.health > 0.0)
	var mobile: Array[Enemy] = living.filter(func(foe: Enemy) -> bool:
		return foe.mode not in [Enemy.Mode.DOWN, Enemy.Mode.RISE])
	if mobile.any(func(foe: Enemy) -> bool: return foe.chasing_vehicle()):
		_wave.clear()
		_memory = 4.5
		_next_wave = 1.45
		_last_seen = target.global_position
		for foe: Enemy in mobile:
			foe.pack_order = Order.CHASE
			foe.pack_goal = foe.vehicle_goal if foe.chasing_vehicle() else _last_seen
		return
	var spotted := mobile.any(func(foe: Enemy) -> bool: return foe.sees_target and foe.attention > 0.0)
	if spotted:
		_last_seen = target.global_position
		if _memory <= 0.0:
			_formation_forward = -target.global_basis.z.slide(Vector3.UP).normalized()
			_next_wave = 1.45
		_memory = 4.5
	else:
		_memory = maxf(0.0, _memory - THINK_INTERVAL)
	if _memory <= 0.0:
		_wave.clear()
		for foe: Enemy in living:
			foe.pack_order = Order.WAIT
		return

	var supported: Array[Enemy] = []
	for foe: Enemy in mobile:
		if _nearby(foe, mobile).size() >= MIN_GROUP:
			supported.append(foe)
	_update_wave(supported, spotted)
	var radius := 4.8 if living.size() > 5 else 3.7
	for index in mobile.size():
		var foe := mobile[index]
		if mobile.size() < MIN_GROUP:
			foe.pack_order = Order.RETREAT
			foe.pack_goal = _retreat_point(foe, mobile)
		elif foe not in supported:
			foe.pack_order = Order.REGROUP
			foe.pack_goal = _regroup_point(foe, mobile)
		elif foe in _wave:
			foe.pack_order = Order.RUSH
			foe.pack_goal = _last_seen
		else:
			foe.pack_order = Order.ENCIRCLE
			var slot := _formation_forward.rotated(Vector3.UP, TAU * float(index) / float(mobile.size()))
			foe.pack_goal = _ring_step(foe, slot, radius)

func _update_wave(supported: Array[Enemy], spotted: bool) -> void:
	if not _wave.is_empty():
		_wave_time -= THINK_INTERVAL
		_wave = _wave.filter(func(foe: Enemy) -> bool: return foe in supported and not foe.pack_strike_done)
		if _wave_time <= 0.0:
			_wave.clear()
		if _wave.is_empty():
			_next_wave = 1.1
		return
	_next_wave = maxf(0.0, _next_wave - THINK_INTERVAL)
	if not spotted or _next_wave > 0.0:
		return
	var ready: Array[Enemy] = []
	for foe: Enemy in supported:
		var distance := _radial(foe.global_position).length()
		if foe.mode == Enemy.Mode.WALK and foe.sees_target and foe.recovery <= 0.0 and distance < 6.5:
			ready.append(foe)
	if ready.size() < MIN_GROUP or (not close_quarters and not _has_flank(ready)):
		return
	ready.sort_custom(func(a: Enemy, b: Enemy) -> bool: return _rear_score(a) > _rear_score(b))
	var size := mini(MAX_WAVE, mini(ready.size() - 1, supported.size() - 1))
	for index in size:
		var foe := ready[index]
		foe.pack_strike_done = false
		foe.recovery = float(index) * .09
		_wave.append(foe)
	_wave_time = 2.4

func _has_flank(ready: Array[Enemy]) -> bool:
	for first: Enemy in ready:
		for second: Enemy in ready:
			if _radial(first.global_position).normalized().dot(_radial(second.global_position).normalized()) < -.22:
				return true
	return false

func _rear_score(foe: Enemy) -> float:
	var offset := _radial(foe.global_position)
	return offset.normalized().dot(target.global_basis.z) - offset.length() * .032

func _nearby(foe: Enemy, living: Array[Enemy]) -> Array[Enemy]:
	var nearby: Array[Enemy] = [foe]
	var start := foe.global_position + Vector3.UP
	var space := foe.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(start, start, 1)
	for other: Enemy in living:
		if other == foe or foe.global_position.distance_squared_to(other.global_position) > SUPPORT_RADIUS * SUPPORT_RADIUS:
			continue
		ray.to = other.global_position + Vector3.UP
		if space.intersect_ray(ray).is_empty():
			nearby.append(other)
	return nearby

func _radial(at: Vector3) -> Vector3:
	return (at - _last_seen).slide(Vector3.UP)

func _ring_step(foe: Enemy, desired: Vector3, radius: float) -> Vector3:
	var offset := _radial(foe.global_position)
	if offset.length_squared() < .04:
		return _last_seen + desired * radius
	var radial := offset.normalized()
	var turn := radial.signed_angle_to(desired, Vector3.UP)
	return _last_seen + radial.rotated(Vector3.UP, clampf(turn, -.55, .55)) * radius

func _regroup_point(foe: Enemy, living: Array[Enemy]) -> Vector3:
	var closest: Enemy
	var strongest := 0
	var nearest := INF
	for other: Enemy in living:
		if other == foe:
			continue
		var distance := foe.global_position.distance_squared_to(other.global_position)
		var support := _nearby(other, living).size()
		if support > strongest or (support == strongest and distance < nearest):
			closest = other
			strongest = support
			nearest = distance
	var radial := _radial(closest.global_position).normalized()
	return _ring_step(foe, radial, maxf(3.7, _radial(closest.global_position).length()))

func _retreat_point(foe: Enemy, living: Array[Enemy]) -> Vector3:
	var offset := _radial(foe.global_position)
	var away := offset.normalized()
	for other: Enemy in living:
		if other != foe:
			var partner := _radial(other.global_position).normalized()
			away = away.rotated(Vector3.UP, clampf(away.signed_angle_to(partner, Vector3.UP), -.46, .46))
			break
	if offset.length() > SAFE_RADIUS and offset.normalized().dot(away) > .96:
		return foe.global_position
	return _last_seen + away * maxf(SAFE_RADIUS, offset.length())
