extends CharacterBody3D

signal defeated
signal alerted

const GROWL := preload("res://audio/enemy.wav")
const BOSS_GROWL := preload("res://audio/boss.wav")
const Figure = preload("res://raid/figure.gd")
const Ragdoll := preload("res://raid/zombie_ragdoll.gd")
const RISE_SECONDS := .90
enum Mode { IDLE, WALK, WARN, LUNGE, RECOVER, DEAD, DOWN, RISE }
enum PackOrder { WAIT, ENCIRCLE, RUSH, REGROUP, RETREAT, CHASE }

@export var health := 56.0
@export var max_health := 56.0
@export var speed := 1.17
@export var attack_damage := 10.0
var is_boss := false
var costume := 0
var tell := 0.49
var lunge_time := 0.17
var lunge_speed := 1.75
var reach := 1.23
var reset_time := 0.99
var stagger := 0.0
var knock := Vector3.ZERO
var target: CharacterBody3D
var mode := Mode.IDLE
var phase := 0.0
var timer := 0.0
var strike_direction := Vector3.ZERO
var recovery := 0.0
var home := Vector3.ZERO
var last_seen := Vector3.ZERO
var attention := 0.0
var sight_refresh := 0.0
var sees_target := false
var vehicle_attention := 0.0
var vehicle_speed := 0.0
var vehicle_goal := Vector3.ZERO
var flank_side := 1.0
var keep_to_side := 0.0
var repeated_rush := false
var gait := 0.13
var body_height := 1.98
var body_radius := .29
var flinch := 0.0
var flinch_side := 1.0
var impact_zone := Figure.HitZone.TORSO
var limp_time := 0.0
var figure := Figure.new()
var voice := AudioStreamPlayer3D.new()
var pack_member := false
var pack_appearance := 0
var pack_order := PackOrder.WAIT
var pack_goal := Vector3.ZERO
var pack_strike_done := false
var ragdoll: Ragdoll
var balance := 0.0
var vehicle_cooldown := 0.0
var stumble_cooldown := 0.0
var _body: CollisionShape3D
var _bones: Array[Node3D]
var _local_pose: Array[Transform3D] = []
var _fallen_pose: Array[Transform3D]
var _kneeling_pose: Array[Transform3D]
var _standing_pose: Array[Transform3D]

func configure(player: CharacterBody3D, boss: bool, variant: int) -> void:
	target = player
	is_boss = boss
	costume = variant
	if boss:
		health = [245.0, 185.0, 330.0][variant % 3]
		speed = [1.48, 2.65, 1.02][variant % 3]
		attack_damage = [23.0, 17.0, 25.0][variant % 3]
		tell = [0.92, 0.42, 1.16][variant % 3]
		reach = [5.4, 6.7, 2.6][variant % 3]
		lunge_time = [0.63, 0.72, 0.42][variant % 3]
		lunge_speed = [6.8, 9.0, 4.7][variant % 3]
		reset_time = [1.70, 0.81, 1.91][variant % 3]
	else:
		health = [46.0, 32.0, 81.0, 36.0][variant % 4]
		speed = [1.58, 4.12, 1.15, 2.25][variant % 4]
		attack_damage = [9.0, 7.0, 13.0, 8.0][variant % 4]
		tell = [0.44, 0.24, 0.62, 0.32][variant % 4]
		lunge_speed = [1.76, 4.71, 1.83, 3.18][variant % 4]
		reach = [1.25, 1.69, 1.42, 1.50][variant % 4]
	max_health = health
	phase = costume * 2.38

func configure_pack(player: CharacterBody3D, index: int) -> void:
	configure(player, false, 1)
	pack_member = true
	pack_appearance = index
	health = 38.0
	max_health = health
	speed = 3.65
	attack_damage = 6.0
	tell = .28
	lunge_time = .36
	lunge_speed = 5.9
	reach = 2.5
	reset_time = 1.0
	phase = float(index) * 1.68

func _ready() -> void:
	add_to_group("raid_enemies")
	if pack_member:
		add_to_group("pack_zombies")
	collision_layer = 2
	collision_mask = 15 | Ragdoll.LAYER
	floor_snap_length = .24
	var shape := CapsuleShape3D.new()
	if is_boss:
		shape.height = [2.24, 1.96, 2.22][costume % 3]
	elif pack_member:
		shape.height = [1.75, 1.83, 1.88][pack_appearance % 3]
	else:
		shape.height = [1.87, 1.78, 2.11, 1.22][costume % 4]
	shape.radius = .45 if is_boss else (.38 if costume == 2 else .29)
	body_height = shape.height
	body_radius = shape.radius
	_body = CollisionShape3D.new()
	_body.shape = shape
	_body.position.y = shape.height * .50
	add_child(_body)
	add_child(figure)
	figure.build(costume, is_boss, pack_member, pack_appearance)
	if pack_member:
		figure.scale = Vector3(.93, .97, .91)
	elif is_boss and costume == 1:
		figure.scale = Vector3(0.81, 0.93, 0.81)
	elif is_boss and costume == 2:
		figure.scale = Vector3(1.15, 1.05, 1.16)
	elif not is_boss and costume == 3:
		figure.scale = Vector3(0.91, 0.64, 0.97)
	_bones = figure.joints()
	for bone: Node3D in _bones:
		_local_pose.append(bone.transform)
	add_child(voice)
	voice.position.y = shape.height * .8
	voice.max_distance = 24
	voice.unit_size = 4
	voice.volume_db = -9.0 if is_boss else -14.0
	voice.stream = BOSS_GROWL if is_boss else GROWL
	voice.pitch_scale = [.88, 1.13, .76][costume%3] if is_boss else [1.03, 1.18, .86, .95][costume%4]
	home = global_position
	flank_side = -1.0 if get_instance_id()%2 == 0 else 1.0
	sight_refresh = float(get_instance_id()%9)*.013

func _physics_process(delta: float) -> void:
	vehicle_cooldown = maxf(0.0,vehicle_cooldown-delta)
	stumble_cooldown = maxf(0.0,stumble_cooldown-delta)
	vehicle_attention = maxf(vehicle_attention - delta, 0.0)
	if mode == Mode.DEAD:
		return
	if mode == Mode.DOWN:
		_update_fall(delta)
		return
	if mode == Mode.RISE:
		_update_rise(delta)
		return
	if not is_instance_valid(target) or float(target.get("health")) <= 0:
		return
	var offset := target.global_position - global_position
	offset.y = 0
	var distance := offset.length()
	if attention <= 0.0 and distance > (54.0 if is_boss else 44.0) and mode == Mode.IDLE and is_on_floor():
		return
	_update_attention(delta, distance)
	var direction := offset.normalized()
	var speed_now := 0.0
	var windup := 0.0
	var thrust := 0.0
	var hop := false
	timer -= delta
	recovery = maxf(recovery - delta, 0)
	stagger = move_toward(stagger, 0.0, delta * 4.8)
	flinch = move_toward(flinch,0.0,delta*2.9)
	limp_time = maxf(0.0,limp_time-delta)
	balance = maxf(0.0,balance-delta*1.65)
	knock *= exp(-delta * 11.0)
	match mode:
		Mode.IDLE:
			if pack_member:
				if pack_order != PackOrder.WAIT:
					mode = Mode.WALK
					alerted.emit()
			elif attention > 0.0:
				mode = Mode.WALK
				alerted.emit()
			else:
				var return_home := (home-global_position).slide(Vector3.UP)
				if return_home.length_squared() > .75:
					direction = _avoid_wall(return_home.normalized(),delta)
					speed_now = speed*.48
		Mode.WALK:
			var goal := (last_seen-global_position).slide(Vector3.UP)
			if pack_member:
				goal = (pack_goal - global_position).slide(Vector3.UP)
				if pack_order == PackOrder.WAIT:
					mode = Mode.IDLE
				elif pack_order == PackOrder.RUSH and not pack_strike_done and sees_target \
						and distance < reach and recovery <= 0.0 and _in_strike_height():
					_prepare_strike(direction, tell)
				elif goal.length_squared() > .20:
					direction = _avoid_wall(goal.normalized(), delta)
					speed_now = speed * (1.14 if pack_order in [PackOrder.RUSH, PackOrder.CHASE] else .82)
			elif attention <= 0.0:
				mode = Mode.IDLE
			elif sees_target and distance < reach and recovery <= 0.0 and _in_strike_height():
				repeated_rush = false
				_prepare_strike(direction,tell)
			elif goal.length_squared() > .61:
				if chasing_vehicle():
					goal = (vehicle_goal - global_position).slide(Vector3.UP)
					direction = _avoid_wall(goal.normalized(), delta)
					speed_now = maxf(speed, 2.75) if not is_boss else speed * 1.15
				else:
					direction = _approach(goal.normalized(),distance,delta)
					speed_now = speed * (1.0 if sees_target else .86)
			elif not sees_target:
				direction = (-global_basis.z).rotated(Vector3.UP,flank_side*.66)
		Mode.WARN:
			direction = strike_direction
			windup = 1.0-clampf(timer/maxf(.1,tell*(.75 if repeated_rush else 1.0)),0.0,1.0)
			if pack_member and pack_order != PackOrder.RUSH:
				_begin_recovery()
			elif timer <= 0:
				mode = Mode.LUNGE
				timer = lunge_time
				hop = pack_member
		Mode.LUNGE:
			direction = strike_direction
			speed_now = lunge_speed
			thrust = 1.0
			var hit_span: float = [1.73,1.52,1.90][costume%3] if is_boss else (1.45 if costume == 2 else 1.25)
			var arc := .22 if is_boss and costume == 0 else .54
			if distance <= hit_span and strike_direction.dot(offset.normalized()) > arc \
					and _in_strike_height() and _can_reach_target():
				target.call("take_damage", attack_damage)
				_begin_recovery()
			elif timer <= 0 or is_on_wall():
				if is_boss and costume == 1 and not repeated_rush and distance < 5.1 \
						and not is_on_wall() and sees_target:
					repeated_rush = true
					_prepare_strike(offset.normalized(),tell*.75)
				else:
					_begin_recovery()
		Mode.RECOVER:
			thrust = maxf(0.0, timer * .46)
			if pack_member:
				var retreat := -direction.rotated(Vector3.UP, flank_side * .48)
				direction = _avoid_wall(retreat, delta)
				speed_now = speed * .85
			if timer <= 0:
				mode = Mode.WALK
				recovery = .48
	if (mode != Mode.IDLE or speed_now > .0) and direction.length_squared() > .1:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1, delta * 8.0))
	var pace := speed_now * (1.0-stagger*.43)*(1.0-clampf(limp_time,0.0,1.0)*(.15 if is_boss else .32))
	velocity.x = direction.x * pace + knock.x
	velocity.z = direction.z * pace + knock.z
	velocity.y = (2.1 if hop else 0.0) if is_on_floor() else velocity.y - 16.0 * delta
	var incoming := velocity
	var grounded := is_on_floor()
	move_and_slide()
	_check_body_contact(incoming, grounded)
	if mode == Mode.DOWN:
		return
	var effort := .11 if speed_now <= 0.0 else minf(1.35,.5+speed_now*.19)
	gait = lerpf(gait,effort,1.0-exp(-delta*12.0))
	phase += delta * lerpf(1.45,7.8,minf(gait,1.0))
	figure.pose(phase, gait, windup, thrust, stagger, impact_zone, flinch*flinch, flinch_side,
		clampf(limp_time,0.0,1.0))
	figure.rotation.x = -0.18 * stagger
	figure.rotation.z = global_basis.x.dot(knock) * 0.10

func hear_gunshot(at: Vector3) -> void:
	if mode == Mode.DEAD or global_position.distance_squared_to(at) > 27.0*27.0 or sees_target:
		return
	last_seen = at + Vector3(flank_side*.73,0.0,.41*sin(phase))
	attention = maxf(attention,4.8 if not is_boss else 6.5)

func hear_vehicle(at: Vector3, motion: Vector3, radius: float) -> void:
	var separation := global_position - at
	if mode == Mode.DEAD or absf(separation.y) > 6.0 or separation.length_squared() > radius * radius:
		return
	vehicle_attention = .68
	vehicle_speed = motion.length()
	var lead := (motion * .55).limit_length(7.0)
	var side := Vector3.UP.cross(motion.normalized()) * flank_side
	vehicle_goal = at + lead + side * smoothstep(2.2, 8.0, vehicle_speed) * 1.8
	last_seen = at
	attention = maxf(attention, 5.8)

func chasing_vehicle() -> bool:
	return vehicle_attention > 0.0 and vehicle_speed > 2.5

func _update_attention(delta: float, distance: float) -> void:
	attention = maxf(0.0,attention-delta)
	sight_refresh -= delta
	if sight_refresh > 0.0:
		return
	sight_refresh = .13
	var discovery := 32.0 if is_boss else (22.0 if costume in [1,3] else 17.0)
	if attention > 0.0:
		discovery += 8.0
	sees_target = distance < discovery and _can_reach_target()
	if sees_target:
		last_seen = target.global_position
		attention = 6.4 if is_boss else 4.9

func _approach(direction: Vector3, distance: float, delta: float) -> Vector3:
	if sees_target and distance > reach*1.06 and distance < 16.0:
		var flanker := costume == 1 or (costume == 3 and not is_boss)
		if flanker:
			var arc := .32 if costume == 1 else .47 + .13*sin(phase*.55)
			direction = direction.rotated(Vector3.UP,flank_side*arc)
	return _avoid_wall(direction,delta)

func _avoid_wall(direction: Vector3, delta: float) -> Vector3:
	keep_to_side = maxf(0.0,keep_to_side-delta)
	var at := global_position+Vector3.UP*(.51 if costume == 3 else .77)
	var space := get_world_3d().direct_space_state
	var feeler := PhysicsRayQueryParameters3D.create(at,at+direction*1.36,9)
	if space.intersect_ray(feeler).is_empty():
		return direction
	# Keep the chosen side while moving alongside fences, parked cars and facade corners.
	for step: float in [1.0,-1.0]:
		var turn := direction.rotated(Vector3.UP,flank_side*step*.94)
		feeler.to = at+turn*1.47
		if space.intersect_ray(feeler).is_empty():
			if step < 0.0 and keep_to_side <= 0:
				flank_side *= -1.0
			keep_to_side = .42
			return turn
	return direction.rotated(Vector3.UP,flank_side*1.52)

func _prepare_strike(direction: Vector3, duration: float) -> void:
	mode = Mode.WARN
	timer = duration
	strike_direction = direction
	voice.play()

func _in_strike_height() -> bool:
	return not chasing_vehicle() and absf(target.global_position.y-global_position.y) < (1.65 if is_boss else 1.25)

func _can_reach_target() -> bool:
	var origin := global_position + Vector3.UP * (.73 if costume == 3 else 1.12)
	var query := PhysicsRayQueryParameters3D.create(origin, target.global_position + Vector3.UP, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _begin_recovery() -> void:
	if pack_member:
		pack_strike_done = true
	mode = Mode.RECOVER
	timer = reset_time

func take_projectile_hit(amount: float, direction: Vector3, hit_at := Vector3.INF) -> bool:
	if mode == Mode.DEAD or amount <= 0.0:
		return false
	var zone := Figure.HitZone.TORSO
	if hit_at.is_finite():
		var local := to_local(hit_at)
		zone = _zone_at(local)
		flinch_side = 1.0 if local.x >= .0 else -1.0
	return _projectile_response(amount,direction,hit_at,zone)

func take_ragdoll_projectile_hit(amount: float, direction: Vector3, at: Vector3, zone: Figure.HitZone) -> bool:
	return _projectile_response(amount,direction,at,zone)

func _projectile_response(amount: float, direction: Vector3, at: Vector3, zone: Figure.HitZone) -> bool:
	if mode == Mode.DEAD or amount <= 0.0:
		return false
	impact_zone = zone
	flinch = 1.05 if is_boss else 1.2
	if zone == Figure.HitZone.HEAD:
		amount *= 1.15 if is_boss else 1.37
	elif zone == Figure.HitZone.LEG:
		limp_time = 1.35 if is_boss else 2.25
	elif zone == Figure.HitZone.ARM and mode == Mode.WARN and not is_boss:
		_begin_recovery()
	if is_boss and costume == 2 and mode == Mode.WARN:
		amount *= 0.62
	var force := .75 if is_boss else 1.85
	knock = direction.slide(Vector3.UP) * force * (.67 if zone == Figure.HitZone.ARM else 1.0)
	var impulse := (direction + Vector3.UP * .13) * clampf(amount * 1.25, 1.0, 65.0)
	take_hit(amount, impulse, at)
	if mode in [Mode.DOWN, Mode.DEAD]:
		return true
	var weight := 1.65 if zone == Figure.HitZone.LEG else (.82 if zone == Figure.HitZone.ARM else 1.0)
	balance += amount / max_health * weight
	var sprinting := velocity.slide(Vector3.UP).length_squared() > 7.8
	if stumble_cooldown <= 0.0 and balance >= (1.05 if is_boss else .76) \
			and (zone == Figure.HitZone.LEG or sprinting or mode == Mode.RISE):
		_begin_fall(impulse,at)
	return true

func _zone_at(point: Vector3) -> Figure.HitZone:
	var fraction := point.y/maxf(body_height,.01)
	if fraction > .82:
		return Figure.HitZone.HEAD
	if fraction < .42:
		return Figure.HitZone.LEG
	if fraction > .51 and absf(point.x) > body_radius*.61:
		return Figure.HitZone.ARM
	return Figure.HitZone.TORSO

func take_hit(amount: float, impact := Vector3.ZERO, at := Vector3.INF) -> void:
	if mode == Mode.DEAD or amount <= 0:
		return
	alerted.emit()
	health = maxf(health - amount, 0)
	if health <= 0:
		if ragdoll == null:
			_begin_fall(impact,at)
		mode = Mode.DEAD
		voice.stop()
		defeated.emit()
		return
	if mode == Mode.IDLE:
		mode = Mode.WALK
	if is_instance_valid(target):
		last_seen = target.global_position
		attention = maxf(attention,4.0)
	stagger = 0.56 if is_boss else 0.88
	if not is_boss and costume != 2 and mode == Mode.WARN:
		_begin_recovery()

func take_vehicle_impact(speed_mps: float, direction: Vector3, at: Vector3) -> void:
	if speed_mps < 2.3 or vehicle_cooldown > 0.0:
		return
	vehicle_cooldown = .65
	var impact := (direction + Vector3.UP * .24) * clampf(speed_mps * 13.0, 23.0, 180.0)
	if ragdoll:
		ragdoll.impulse(impact,at)
	take_hit(clampf(speed_mps * speed_mps * (.62 if is_boss else .84), 4.0, 225.0),impact,at)
	if mode != Mode.DEAD and ragdoll == null:
		_begin_fall(impact,at)

func receive_zombie_bump(impact: Vector3, at: Vector3) -> void:
	if mode in [Mode.DEAD, Mode.DOWN, Mode.RISE] or stumble_cooldown > 0.0:
		return
	var shove := impact.length()
	if shove < 1.25:
		return
	knock += impact.limit_length(2.5) * .58
	stagger = maxf(stagger, .38)
	if shove >= (4.2 if is_boss else 2.8):
		_begin_fall(impact * 10.0, at)
	else:
		stumble_cooldown = .26

func _check_body_contact(incoming: Vector3, grounded: bool) -> void:
	if stumble_cooldown > 0.0:
		return
	if not grounded and is_on_floor() and incoming.y < -6.6:
		_begin_fall(incoming.slide(Vector3.UP) * 9.0, global_position)
		return
	if incoming.slide(Vector3.UP).length_squared() < 5.0:
		return
	for index in get_slide_collision_count():
		var hit := get_slide_collision(index)
		var other := hit.get_collider()
		if other == null:
			continue
		var normal := hit.get_normal()
		var push := -normal.slide(Vector3.UP).normalized()
		if other.has_method("receive_zombie_bump"):
			var rush := maxf(0.0, (incoming - hit.get_collider_velocity()).dot(push))
			if rush > 1.9:
				other.receive_zombie_bump(push * rush * .82, hit.get_position())
				receive_zombie_bump(-push * rush, hit.get_position())
				return
		elif hit.get_position().y - global_position.y < .34 and normal.y > .12 and normal.y < .61:
			var drive := incoming.dot(push)
			if drive > 3.7:
				_begin_fall(incoming * 10.0,hit.get_position())
				return

func _begin_fall(impact: Vector3, at: Vector3) -> void:
	var momentum := velocity
	mode = Mode.DOWN
	timer = 1.04 if not is_boss else 1.32
	pack_strike_done = pack_member
	collision_layer = 0
	collision_mask = 0
	_set_body_height(body_height)
	velocity = Vector3.ZERO
	ragdoll = Ragdoll.new()
	add_child(ragdoll)
	ragdoll.start(self,figure,momentum,impact,at)

func _update_fall(delta: float) -> void:
	timer -= delta
	if timer > 0.0 or (ragdoll.torso.linear_velocity.length_squared() > 1.4 and timer > -2.6):
		return
	var feet := _clear_ground_near(ragdoll.torso.global_position)
	if not feet.is_finite():
		timer = .25
		return
	_prepare_rise(feet)

func _clear_ground_near(at: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = _body.shape
	shape.collision_mask = 15
	shape.exclude = [get_rid()]
	for index in 9:
		var offset := Vector3.ZERO if index == 0 else Vector3.FORWARD.rotated(Vector3.UP,index * TAU/8.0)*.68
		var from := at + offset + Vector3.UP*.52
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,from-Vector3.UP*1.96,1))
		if ground.is_empty() or ground.normal.y < .69:
			continue
		var feet: Vector3 = ground.position + Vector3.UP*.045
		if index > 0 and not space.intersect_ray(PhysicsRayQueryParameters3D.create(at,at+offset,1)).is_empty():
			continue
		shape.transform = Transform3D(Basis.IDENTITY,feet+Vector3.UP*_body.position.y)
		if space.intersect_shape(shape,1).is_empty():
			return feet
	return Vector3.INF

func _prepare_rise(feet: Vector3) -> void:
	ragdoll.sync_visuals()
	_fallen_pose = _world_pose()
	var facing := ragdoll.torso.global_basis.z.slide(Vector3.UP)
	ragdoll.halt()
	ragdoll.queue_free()
	ragdoll = null
	global_position = feet
	if facing.length_squared() > .20:
		rotation.y = atan2(facing.x,facing.z)
	figure.rotation = Vector3.ZERO
	_restore_pose()
	figure.kneel_for_rise()
	_kneeling_pose = _world_pose()
	_restore_pose()
	figure.pose(phase,.13,0.0,0.0)
	_standing_pose = _world_pose()
	for index in _bones.size():
		_bones[index].global_transform = _fallen_pose[index]
	_set_body_height(maxf(body_radius * 2.0, body_height * .43))
	collision_layer = 2
	mode = Mode.RISE
	timer = 0.0

func _update_rise(delta: float) -> void:
	timer += delta
	var push := smoothstep(0.0, .47, timer)
	var stand := smoothstep(.47, RISE_SECONDS, timer)
	for index in _bones.size():
		var crouch := _fallen_pose[index].interpolate_with(_kneeling_pose[index],push)
		_bones[index].global_transform = crouch.interpolate_with(_standing_pose[index],stand)
	_set_body_height(lerpf(maxf(body_radius * 2.0, body_height * .43), body_height, stand))
	if timer < RISE_SECONDS:
		return
	_restore_pose()
	figure.pose(phase,.13,0.0,0.0)
	collision_layer = 2
	collision_mask = 15 | Ragdoll.LAYER
	apply_floor_snap()
	balance = 0.0
	recovery = .56
	stumble_cooldown = 1.25
	mode = Mode.WALK

func _set_body_height(height: float) -> void:
	(_body.shape as CapsuleShape3D).height = height
	_body.position.y = height * .5

func artifact_drop_position() -> Vector3:
	if ragdoll == null:
		return position
	var chest := ragdoll.torso.global_position
	var scan := PhysicsRayQueryParameters3D.create(chest+Vector3.UP*.9,chest-Vector3.UP*2.8,1)
	var ground := get_world_3d().direct_space_state.intersect_ray(scan)
	return position if ground.is_empty() else get_parent_node_3d().to_local(ground.position+Vector3.UP*.08)

func _world_pose() -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	for bone: Node3D in _bones:
		pose.append(bone.global_transform)
	return pose

func _restore_pose() -> void:
	for index in _bones.size():
		_bones[index].transform = _local_pose[index]
