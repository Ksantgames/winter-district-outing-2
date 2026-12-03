extends CharacterBody3D

const State = preload("res://player/weapon_state.gd")
const Profile = preload("res://player/weapon_profile.gd")
const Model = preload("res://player/weapon_model.gd")
const Sounds = preload("res://player/weapon_audio.gd")
const MousePreferences := preload("res://player/mouse_settings.gd")
const Projectile = preload("res://player/flight_projectile.gd")
const ShotFX = preload("res://player/shot_fx.gd")
const PISTOL_CASING := preload("res://player/art/spent_pistol.glb")
const PUMP_CASING := preload("res://player/art/spent_pump.glb")
const HOLSTER_TIME := .20
const DRAW_TIME := .29
const CHEST_MOUNT := Vector3(0.048, -0.135, -0.018)

signal died
signal damaged(amount: float)
signal interact_requested
signal shot_fired(origin: Vector3, direction: Vector3)
signal target_hit

@export var pistol: Profile = preload("res://player/pistol.tres")
@export var shotgun: Profile = preload("res://player/shotgun.tres")
@export_range(0.0003, 0.008, 0.0001) var sensitivity := 0.0022
@onready var _mouse_settings := get_node("/root/MouseSettings") as MousePreferences
var look_sensitivity: float:
	get:
		return sensitivity * _mouse_settings.percent / 100.0
@export var walk_speed := 3.8
@export var sprint_speed := 5.6
@export_range(45.0, 100.0) var walk_fov := 78.0
@export_range(0.0, 1.0, 0.05) var mount_motion := 1.0
@export var health := 100.0
var controls_enabled := true:
	set(value):
		controls_enabled = value
		if not value:
			pending.clear()
var weapons: Array[State] = []
var slot := 0
var look_pitch := 0.0
var aiming := 0.0
var free_aim := Vector2.ZERO
var hand_offset := Vector2.ZERO
var recoil := Vector2.ZERO # yaw, pitch relative to the current mouse view
var lag := Vector2.ZERO
var look_inertia_on_camera := 1.0
var progressive_free_aim := false
var wall_blocked := false
var wall_lift := 0.0
var muzzle: Marker3D

@onready var camera: Camera3D = $Head/Camera
@onready var head: Node3D = $Head
@onready var model: Model = $Head/Weapon
@onready var sound: Sounds = $Audio
@onready var body: CollisionShape3D = $Body
var clock_time := 0.0
var step_phase := 0.0
var pushback := 0.0
var camera_impulse := 0.0
var camera_twist := Vector2.ZERO
var shot_motion_time := 12.0
var shot_motion_strength := 0.0
var busy_pose := 0.0
var switch_lift := 0.0
var next_slot := -1
var running := false
var crouching := false
var recoil_count := 0
var sway_move := Vector2.ZERO
var pending: Array[StringName] = []
var shot_rng := RandomNumberGenerator.new()
var mark_material := StandardMaterial3D.new()

func _ready() -> void:
	body.shape = body.shape.duplicate()
	model.configure([pistol,shotgun])
	for config in [pistol,shotgun]:
		var state := State.new(config)
		state.mechanical_event.connect(_mechanic)
		weapons.append(state)
	muzzle = model.muzzles[0]
	mark_material.albedo_color = Color("353a42")
	mark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_update_pose()

func _active() -> bool:
	return controls_enabled and health > 0.0

func reset_shot_feedback() -> void:
	recoil = Vector2.ZERO
	recoil_count = 0
	free_aim = Vector2.ZERO
	hand_offset = Vector2.ZERO
	lag = Vector2.ZERO
	camera_impulse = 0.0
	camera_twist = Vector2.ZERO
	pushback = 0.0
	shot_motion_time = 12.0
	shot_motion_strength = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if not _active():
		return
	if event is InputEventMouseMotion:
		apply_look(event.screen_relative)
	else:
		for action: StringName in [&"fire",&"interact",&"reload",&"weapon_1",&"weapon_2",&"jump"]:
			if event.is_action_pressed(action) and not event.is_echo():
				pending.append(action)
				break

func apply_look(pixels: Vector2) -> void:
	var factor := look_sensitivity * lerpf(1.0,0.73,aiming)
	_turn_from_hands(-pixels * factor, aiming, not running and not weapons[slot].is_reloading(), 1.42)

func _hand_range(sight: float) -> Vector2:
	var edge := deg_to_rad(7.0 if slot == 0 else 8.5) * (1.0 - smoothstep(0.0, 1.0, sight))
	return Vector2(edge, edge * 0.44)

func _turn_from_hands(turn: Vector2, sight: float, can_swing: bool, pitch_limit: float) -> void:
	var previous := free_aim
	var limit := _hand_range(sight)
	if can_swing:
		if progressive_free_aim:
			# Blend into the turn before the hand reaches its limit. Sample each
			# increment so the same motion feels similar at different mouse rates.
			var count:=clampi(ceili(turn.length() / deg_to_rad(.65)),1,64)
			var increment:=turn/float(count)
			var safe_limit:=limit.max(Vector2.ONE*.0001)
			for i in count:
				var field:Vector2=(free_aim+increment*.5)*increment.sign()/safe_limit
				# Even at the middle, pass a little movement to the body.
				# The share rises smoothly as the hands travel outward.
				var grip:=.90*Vector2(1.-smoothstep(0.,1.,field.x),1.-smoothstep(0.,1.,field.y))
				free_aim=(free_aim+increment*grip).clamp(-limit,limit)
		else:
			free_aim = (free_aim + turn).clamp(-limit, limit)
	var look := turn - (free_aim - previous)
	lag = (lag - look * lerpf(0.63,0.30,sight)).clamp(Vector2(-0.12,-0.10),Vector2(0.12,0.10))
	rotation.y = wrapf(rotation.y + look.x, -PI, PI)
	look_pitch = clampf(look_pitch + look.y, -pitch_limit, pitch_limit)
	head.rotation.x = look_pitch

func _settle_hand_pose(delta: float, sight: float, lowered: bool, pitch_limit: float) -> void:
	var previous := free_aim
	if lowered:
		var rate := deg_to_rad(32.0) * delta
		free_aim.x = move_toward(free_aim.x, 0.0, rate)
		free_aim.y = move_toward(free_aim.y, 0.0, rate)
	var limit := _hand_range(sight)
	free_aim = free_aim.clamp(-limit, limit)
	# Transfer the lost hand angle to the body while raising the sights.
	if not lowered or not progressive_free_aim:
		rotation.y += previous.x - free_aim.x
		look_pitch = clampf(look_pitch + previous.y - free_aim.y, -pitch_limit, pitch_limit)
	hand_offset = hand_offset.lerp(free_aim, 1.0-exp(-delta/(0.026 if sight > 0.8 else 0.049)))

func _physics_process(delta: float) -> void:
	clock_time += delta
	shot_motion_time += delta
	var active := _active()
	if not active:
		pending.clear()
	var movement := Input.get_vector("move_left","move_right","move_forward","move_back") if active else Vector2.ZERO
	var ads_pressed := active and _aim_requested()
	var wants_crouch := active and Input.is_action_pressed("crouch")
	_change_stance(wants_crouch)
	running = active and Input.is_action_pressed("sprint") and movement.y < -0.2 and not ads_pressed and not crouching
	_move(movement,delta)
	_advance_equip(delta)
	var state := weapons[slot]
	state.tick(delta)
	recoil *= exp(-state.profile.recoil_return * delta)
	lag *= exp(-delta * lerpf(13.5,16.0,aiming))
	camera_impulse *= exp(-delta * 12.5)
	camera_twist *= exp(-delta * 14.0)
	pushback *= exp(-delta * 15.0)
	if recoil.length() < 0.004:
		recoil_count = 0
	_update_clearance()
	_advance_aim(ads_pressed, delta)
	wall_lift = lerpf(wall_lift,float(wall_blocked),1.0-exp(-delta*16.0))
	busy_pose = lerpf(busy_pose,float(state.is_reloading()),1.0-exp(-delta*13.0))
	_update_pose()
	for action in pending:
		match action:
			&"fire":
				pull_trigger()
			&"reload":
				if next_slot == -1 and switch_lift < .08:
					weapons[slot].reload_weapon()
			&"weapon_1", &"weapon_2":
				_request_equip(0 if action == &"weapon_1" else 1)
			&"interact":
				interact_requested.emit()
	pending.clear()
	model.animate(weapons[slot],delta)

func _aim_requested() -> bool:
	return Input.is_action_pressed("aim")

func _can_aim(pressed: bool) -> bool:
	return pressed and not wall_blocked and weapons[slot].phase in [State.Phase.READY, State.Phase.EJECT, State.Phase.FEED] \
			and next_slot == -1 and switch_lift < .10

func _advance_aim(pressed: bool, delta: float) -> void:
	aiming = lerpf(aiming, float(_can_aim(pressed)),
			1.0 - exp(-weapons[slot].profile.ads_speed * delta))

func _change_stance(wants_crouch: bool) -> void:
	if wants_crouch == crouching:
		return
	if not wants_crouch:
		var clearance := _ray(global_position+Vector3.UP*1.10,global_position+Vector3.UP*1.76,3)
		if not clearance.is_empty():
			return
	crouching = wants_crouch
	var height_m := 1.16 if crouching else 1.72
	(body.shape as CapsuleShape3D).height = height_m
	body.position.y = height_m * 0.5

func _move(input: Vector2, delta: float) -> void:
	_settle_hand_pose(delta, aiming, running or weapons[slot].is_reloading(), 1.42)
	var speed := sprint_speed if running else walk_speed
	if crouching or aiming > 0.5:
		speed *= 0.60
	var wish := global_basis * Vector3(input.x,0,input.y) * speed
	velocity.x = move_toward(velocity.x,wish.x,22.0*delta)
	velocity.z = move_toward(velocity.z,wish.z,22.0*delta)
	if not is_on_floor():
		velocity.y -= 18.0*delta
	elif &"jump" in pending and not crouching:
		velocity.y = 5.0
	move_and_slide()
	if wish.length_squared() > 0.1:
		for index in get_slide_collision_count():
			var collision := get_slide_collision(index)
			var prop := collision.get_collider() as RigidBody3D
			if prop and prop.is_in_group("pushable_street_prop"):
				var push := -collision.get_normal().slide(Vector3.UP)
				var strength := clampf(wish.dot(push), 0.0, 7.0)
				var contact := collision.get_position() - prop.global_position
				prop.apply_impulse(push * strength * minf(prop.mass, 1.7) * delta * 8.0, contact)

	var pace := Vector2(velocity.x,velocity.z).length() if is_on_floor() else 0.0
	var last_step := int(step_phase / PI)
	step_phase += pace*delta*2.55
	if int(step_phase / PI) != last_step:
		var floor_hit := _ray(global_position + Vector3.UP * .18, global_position + Vector3.DOWN * .30, 1)
		var road:=preload("res://world/contact_surface.gd").paved(floor_hit)
		sound.step(road, -25.0 if crouching else (-17.0 if running else -20.0))
	var local_speed := global_basis.inverse() * velocity
	sway_move = sway_move.lerp(Vector2(local_speed.x,pace),1.0-exp(-7.0*delta))
	head.position.y = lerpf(head.position.y,1.05 if crouching else 1.60,1.0-exp(-12.0*delta))

func _ray(start: Vector3, finish: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start,finish,mask,[get_rid()])
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query)

func _update_clearance() -> void:
	var profile := weapons[slot].profile
	var hip := profile.hip_position.lerp(profile.sight_position,aiming)
	var rest_tip := head.to_global(hip + model.to_local(muzzle.global_position))
	var beyond := rest_tip - head.global_basis.z * 0.11
	wall_blocked = not _ray(head.global_position,beyond,1).is_empty() or not _ray(head.global_position,muzzle.global_position,1).is_empty()

func _update_pose() -> void:
	head.rotation.x = look_pitch
	var rise := smoothstep(.012,.052,shot_motion_time)*(1.0-smoothstep(.058,.24,shot_motion_time))
	var kick_arc := rise*shot_motion_strength
	var brace := lerpf(1.0,0.32,aiming)
	var step_weight := minf(sway_move.y / walk_speed,1.4) * brace
	var strap := step_weight * mount_motion
	var swing := sin(step_phase)
	var rise_step := cos(step_phase * 2.0)
	camera.position = CHEST_MOUNT + Vector3(swing * .009, -rise_step * .008, swing * .002) * strap
	var turn_lag := lag * lerpf(1.5, .15, aiming) * mount_motion * look_inertia_on_camera
	camera.rotation = Vector3(camera_impulse + kick_arc*.11 + turn_lag.y - rise_step*.006*strap,
		camera_twist.x + turn_lag.x, camera_twist.y + swing*.012*strap)
	camera.fov = lerpf(walk_fov, walk_fov - 10.0, aiming) + camera_impulse*11.0
	var breath := Vector2(sin(clock_time*1.28)*0.0014,sin(clock_time*1.77)*0.0016) * brace
	var rhythm := Vector2(sin(step_phase)*0.013, sin(step_phase*2.0)*0.008)*step_weight
	var height := wall_lift
	var stow := smoothstep(0.0, 1.0, switch_lift)
	var profile := weapons[slot].profile
	var rest := profile.hip_position.lerp(profile.sight_position,aiming)
	model.position = CHEST_MOUNT * aiming + rest + Vector3(rhythm.x*.40-busy_pose*.094+stow*.048,
		busy_pose*.065-stow*.365+rhythm.y*.36, pushback+height*.12+stow*.052-busy_pose*.028)
	var yaw := hand_offset.x + (0.010 * (1.0-aiming)) + recoil.x + lag.x + breath.x + rhythm.x - sway_move.x*0.002
	var pitch := hand_offset.y + 0.009 * (1.0-aiming) + recoil.y + kick_arc*.56 + lag.y + breath.y + rhythm.y + height*1.04
	var service_roll := -.46 if profile.mechanism == 1 else -.32
	var hip_roll := (-.14 if profile.mechanism == 1 else -.08) * (1.0-aiming) * (1.0-busy_pose)
	model.rotation = Vector3(pitch + busy_pose*.02 - stow*.31 - float(running)*.10,
		yaw + busy_pose*.29 - stow*.14, hip_roll + busy_pose*service_roll + stow*.24 + rhythm.x*1.5 - recoil.x*.63)

func _request_equip(index: int) -> void:
	if index == slot:
		next_slot = -1
		return
	if index < 0 or index >= weapons.size() or index == next_slot:
		return
	weapons[slot].cancel_reload()
	next_slot = index

func _advance_equip(delta: float) -> void:
	if next_slot >= 0:
		switch_lift = move_toward(switch_lift, 1.0, delta / HOLSTER_TIME)
		if switch_lift >= 1.0:
			equip(next_slot)
	else:
		switch_lift = move_toward(switch_lift, 0.0, delta / DRAW_TIME)

func equip(index: int) -> void:
	if index < 0 or index >= weapons.size() or index == slot:
		return
	weapons[slot].cancel_reload()
	next_slot = -1
	slot = index
	model.equip(index)
	muzzle = model.muzzles[index]
	switch_lift = 1.0
	aiming = 0.0
	model.animate(weapons[slot], 0.0)
	_update_pose()

func pull_trigger() -> bool:
	if not _can_trigger():
		return false
	# Check the actual tip too, including the current pose during a transition.
	if not _ray(head.global_position,muzzle.global_position,9).is_empty():
		return false
	var state := weapons[slot]
	if not state.trigger():
		return false
	var origin := muzzle.global_position
	var axes := muzzle.global_basis.orthonormalized()
	var axis := -axes.z
	shot_fired.emit(origin,axis)
	for i in state.profile.pellets:
		var direction := axis
		if state.profile.spread_degrees > 0.0:
			var radius := sqrt(shot_rng.randf()) * tan(deg_to_rad(state.profile.spread_degrees))
			var angle := shot_rng.randf() * TAU
			direction = (axis + radius*(axes.x*cos(angle) + axes.y*sin(angle))).normalized()
		var projectile := Projectile.new()
		var flight_speed := Projectile.PISTOL_SPEED if slot == 0 else shot_rng.randf_range(Projectile.PUMP_MIN_SPEED, Projectile.PUMP_MAX_SPEED)
		var streak := 1.0 if i == 0 else (.31 if i % 3 == 0 else 0.0)
		projectile.setup(origin,direction,flight_speed,state.profile.damage,get_rid(),streak)
		projectile.impacted.connect(_projectile_impact)
		get_parent().add_child(projectile)
	# Every projectile leaves along the pre-impulse bore.
	var kick := deg_to_rad(state.profile.recoil_up_degrees) * lerpf(1.0,0.84,aiming)
	var side := deg_to_rad(state.profile.recoil_side_degrees)
	if recoil_count > 0:
		side *= (1.0 if recoil_count % 3 == 1 else -.70) * shot_rng.randf_range(.68,1.16)
	recoil_count += 1
	recoil = (recoil + Vector2(side,kick)).clamp(Vector2(-0.22,0.0),Vector2(0.22,0.52))
	shot_motion_time = 0.0
	shot_motion_strength = kick
	camera_impulse = minf(camera_impulse + kick*.55,0.116)
	camera_twist = Vector2(side*.32, -signf(side)*kick*.16)
	pushback = maxf(pushback,0.085 if slot == 0 else 0.136)
	model.flash(origin,axis)
	ShotFX.muzzle_burst(get_parent(),origin,axis,slot == 1)
	sound.play(&"pistol" if slot == 0 else &"shotgun",-6.0 if slot == 0 else -4.0)
	_update_pose()
	return true

func _can_trigger() -> bool:
	return _active() and not wall_blocked and next_slot < 0 and switch_lift <= .04 and not running

func _projectile_impact(hit: Dictionary, direction: Vector3, damage: float) -> void:
	var target: Object = hit.collider
	var surface := Projectile.impact_surface(hit)
	sound.impact(hit.position,surface)
	if target.has_method("take_projectile_hit"):
		var damaged_target: Variant = target.call("take_projectile_hit",damage,direction,hit.position)
		if not damaged_target is bool or damaged_target:
			target_hit.emit()
	elif target.has_method("take_hit"):
		target.call("take_hit", damage)
		target_hit.emit()
	elif surface != ShotFX.Surface.SNOW and DisplayServer.get_name() != "headless":
		_mark(hit.position, hit.normal)

func _mark(pos: Vector3, normal: Vector3) -> void:
	if normal.length_squared() < 0.5:
		return
	var mark := MeshInstance3D.new()
	var disk := CylinderMesh.new()
	disk.radial_segments = 7
	disk.rings = 0
	disk.height = 0.003
	disk.top_radius = 0.044
	disk.bottom_radius = 0.034
	mark.mesh = disk
	mark.material_override = mark_material
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mark)
	mark.global_position = pos + normal * 0.004
	mark.quaternion = Quaternion(Vector3.UP,normal.normalized())
	mark.create_tween().tween_callback(mark.queue_free).set_delay(16.0)

func _mechanic(event: StringName) -> void:
	if event == &"eject":
		_eject_case()
		sound.play(&"pump" if slot == 1 else &"eject",-12.0 if slot == 1 else -21.0)
	elif event == &"feed" and slot == 1:
		if weapons[slot].phase == State.Phase.RACK:
			sound.play(&"rack", -12.0)
	else:
		sound.play(event,-12.0 if event == &"dry" else -15.0)

func _eject_case() -> void:
	var shotgun := weapons[slot].profile.mechanism == 1
	var casing: PackedScene = PUMP_CASING if shotgun else PISTOL_CASING
	var port := model.ejection_port()
	var origin := port.global_position if port else model.to_global(Vector3(.055,-.035,-.081))
	var pose := Transform3D(model.global_basis.orthonormalized(), origin)
	var toss := pose.basis.x * 1.72 + Vector3.UP*1.46 + pose.basis.z*.48 + velocity*.24
	ShotFX.drop_case(get_parent(),casing,pose,toss,pose.basis*Vector3(14.0,4.6,7.5),shotgun,sound.case_contact)

func give_ammo(index: int, count: int) -> void:
	if index >= 0 and index < weapons.size():
		weapons[index].reserve += maxi(0,count)

func take_damage(amount: float) -> void:
	if health <= 0.0 or amount <= 0.0:
		return
	health = maxf(0.0,health - amount)
	damaged.emit(amount)
	if health <= 0.0:
		died.emit()

func get_hud_state() -> Dictionary:
	var state := weapons[slot]
	var action := "СТВОЛ У СТЕНЫ" if wall_blocked else state.action_name()
	return {"weapon":state.profile.display_name,"slot":slot,"loaded":state.loaded,
		"chambered":state.chambered,"reserve":state.reserve,"action":action,"aiming":aiming,"health":health}
