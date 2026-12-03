extends "res://player/source_weapon_player.gd"

const SPRINT_LOOK_SCALE := .78
const PISTOL_WORKWEAR := preload("res://relay/assets/v_pist_m9_workwear.res")
const CloseActionView := preload("res://relay/close_action_view.gd")
const LaserSight := preload("res://relay/laser_sight.gd")
const LEAN_DISTANCE := .56
const LEAN_RESPONSE := 15.0
const LEAN_RETURN_RESPONSE := 13.0
const LEAN_HANDOFF_TIME := .05
const LEAN_ROLL := 17.0
const LEAN_WEAPON_ROLL := 6.0
const HEAL_SECONDS := 1.65
const STRIKE_SECONDS := .66
const ADS_FOV_REDUCTION := 39.0
const PISTOL_ADS_PIVOT := Vector3(0.,-.015,-.31)
# Measured from the skinned front blade in the M9 iron-idle clip.
const PISTOL_SIGHT_OFFSET := Vector3(.00006,.00118,0.)
var field_of_view_degrees := 117.0
var relaxed_arms: SkeletonModifier3D
var sight := 0.
var aim_toggled := false
var pistol_ads_requested := false
var ads_world_point := Vector3.INF
var ads_entry_turn := false
var ads_keep_laser_point := false
var hip_world_point := Vector3.INF
var hip_aim_delay := 0.
var carry := 0.
var carry_progress := 0.
var stamina := 1.
var exhausted := false
var pace := 0.
var gait := 0.
var lean := 0.
var lean_velocity := 0.
var lean_depth := 0.
var lean_depth_velocity := 0.
var lean_depth_hold := 0.
var lean_in_motion := false
var last_lean_side := 0.
var prone := false
var stance_time := 0.
var stance_from := 1.60
var landing := 0.
var air := 0.
var vault_time := 0.
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
var body_sway := Vector2.ZERO
var medkits := 0
var healing := 0.0
var strike := 0.0
var close_view: CloseActionView
var laser_enabled := true
var laser: LaserSight

func _ready() -> void:
	walk_speed=3.70
	sprint_speed=5.75
	look_inertia_on_camera=0.
	progressive_free_aim=true
	relay_reload_timing=true
	super._ready()
	# The M9 has fitted workwear. The TOZ uses its imported Source hands and sleeves.
	var workwear:Dictionary={&"v_sleeves":preload("res://relay/foot_jacket.tres"),
			&"v_hands_us":preload("res://relay/foot_gloves.tres")}
	var pistol_rig:=source_model.models[0]
	for part:MeshInstance3D in pistol_rig.find_children("*","MeshInstance3D",true,false):
		if part.name==&"arms_marine":
			part.mesh=PISTOL_WORKWEAR
		for i in part.mesh.get_surface_count():
			var original:=part.mesh.surface_get_material(i)
			if original and workwear.has(original.resource_name):
				part.set_surface_override_material(i,workwear[original.resource_name])
	var rig:=pistol_rig.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	relaxed_arms=preload("res://relay/relaxed_arms.gd").new()
	relaxed_arms.influence=0.
	rig.add_child(relaxed_arms)

	weapons[0].combined_capacity=9
	weapons[1].combined_capacity=5
	close_view=CloseActionView.new()
	head.add_child(close_view)
	close_view.fit()
	laser=LaserSight.new()
	add_child(laser)
	shot_fired.connect(func(_origin:Vector3,_axis:Vector3)->void:
		if ads_keep_laser_point:
			_clear_ads_entry()
		_release_hip_point()
	)
	model.visibility_changed.connect(func()->void:
		if not model.is_visible_in_tree():
			laser.hide()
	)

func _weapon_ads() -> float:
	return sight

func _weapon_prone() -> bool:
	return prone

func _clip_blend(previous: StringName, next: StringName) -> float:
	var sprint_pose := String(next).contains("_down")
	var recover_pose := String(previous).contains("_down") and String(next).contains("_idle")
	if sprint_pose or recover_pose:
		return .34
	return super._clip_blend(previous, next)

func _unhandled_input(event: InputEvent) -> void:
	if not _active():
		return
	if event.is_action_pressed("aim") and not event.is_echo():
		aim_toggled=not aim_toggled
		get_viewport().set_input_as_handled()
		return
	if (healing>0. or strike>0.) and (event.is_action_pressed("reload")
			or event.is_action_pressed("weapon_1") or event.is_action_pressed("weapon_2")):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_Q or event.physical_keycode==KEY_E:
			last_lean_side=-1. if event.physical_keycode==KEY_Q else 1.
		if event.physical_keycode==KEY_G:
			laser_enabled=not laser_enabled
			return
		if event.physical_keycode==KEY_4:
			pending.append(&"first_aid")
			return
		if event.physical_keycode==KEY_V:
			pending.append(&"close_strike")
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_Z:
		if is_on_floor():
			_toggle_prone()
		return
	# In this build E controls lean and F is the single world-use action.
	if event.is_action("interact"):
		return
	super._unhandled_input(event)

func _toggle_prone() -> void:
	if prone and not _ray(global_position+Vector3.UP*.50,global_position+Vector3.UP*1.78,1).is_empty():
		return
	prone=not prone
	stance_from=head.position.y
	stance_time=.90 if prone else 1.02
	crouching=prone
	var capsule:=body.shape as CapsuleShape3D
	capsule.height=.64 if prone else 1.72
	body.position.y=capsule.height*.5

func _change_stance(wants_crouch: bool) -> void:
	if prone:
		if wants_crouch or &"jump" in pending:
			_toggle_prone()
			pending.erase(&"jump")
		else:
			return
	if _active() and Input.is_action_pressed("sprint") and not _aim_requested():
		wants_crouch=false
	super._change_stance(wants_crouch)

func apply_look(pixels: Vector2) -> void:
	if pixels.is_zero_approx():
		return
	_release_hip_point()
	var turn: Vector2=-pixels*look_sensitivity*lerpf(1.,.73,aiming)*lerpf(1.,SPRINT_LOOK_SCALE,carry)
	var can_swing := not running and not weapons[slot].is_reloading() and stance_time<=0. and vault_time<=0.
	if slot==0 and _aim_requested():
		_clear_ads_entry()
		if sight<1.:
			can_swing=false
	_turn_from_hands(turn, sight, can_swing, 1.55)

func _hand_range(sight_weight:float) -> Vector2:
	var blend:=smoothstep(0.,1.,sight_weight)
	var horizontal:=lerpf(9.8 if slot==0 else 11.5,5.8 if slot==0 else 6.5,blend)
	return deg_to_rad(horizontal)*Vector2(1.,.51)

func _physics_process(dt:float) -> void:
	super._physics_process(dt)
	var active:=laser_enabled and _can_trigger() and not weapons[slot].is_reloading()
	_align_laser_point()
	laser.follow(self,active)

func _move(input: Vector2,dt: float) -> void:
	var active:=_active()
	_update_close_actions(dt)
	var aiming_now:=_can_aim(active and _aim_requested())
	if stamina<=.025:
		exhausted=true
	elif stamina>=.24:
		exhausted=false
	running=running and is_on_floor() and not prone and not weapons[slot].is_reloading() and not exhausted
	carry_progress=move_toward(carry_progress,float(running),dt/(.34 if running else .37))
	carry=smoothstep(0.,1.,carry_progress)
	stamina=clampf(stamina+dt*(-.21 if running else .16),0.,1.)
	var left:=Input.is_physical_key_pressed(KEY_Q)
	var right:=Input.is_physical_key_pressed(KEY_E)
	var tilt:=last_lean_side if left and right else float(right)-float(left)
	_advance_lean(tilt if active and not running and vault_time<=0. else 0.,dt)
	var speed:=walk_speed
	if prone:
		speed*=.24 if aiming_now else .41
	elif crouching:
		speed*=.39 if aiming_now else .54
	elif carry>0.:
		speed=lerpf(walk_speed,sprint_speed-.35*(1.-stamina),carry)
	elif aiming_now or Input.is_physical_key_pressed(KEY_ALT):
		speed*=.68
	elif weapons[slot].is_reloading():
		speed*=.8
	if healing>0.:
		speed*=.54
	if input.y>.1:
		speed*=.8
	stance_time=maxf(0.,stance_time-dt)
	if stance_time>0.:
		speed=minf(speed,(18.+54.*(1.-stance_time/(.90 if prone else 1.02)))/40.)
	var direction:=basis*Vector3(input.x,0,input.y)
	var planar_velocity:=Vector2(velocity.x,velocity.z)
	var desired_velocity:=Vector2(direction.x,direction.z)*speed
	var momentum:=global_basis.inverse() * Vector3(planar_velocity.x-desired_velocity.x,0.,planar_velocity.y-desired_velocity.y)
	body_sway=body_sway.lerp(Vector2(momentum.x,momentum.z).limit_length(2.)*.012,1.-exp(-dt*9.))
	var response:=18.0 if input.is_zero_approx() else 12.5
	planar_velocity=planar_velocity.move_toward(desired_velocity,response*dt)
	velocity.x=planar_velocity.x
	velocity.z=planar_velocity.y
	var grounded:=is_on_floor()
	if grounded and &"jump" in pending and not crouching:
		if not _start_vault():
			velocity.y=5.
	if vault_time>0.:
		vault_time=maxf(0.,vault_time-dt)
		var phase:=1.-vault_time/.72
		var dest:=vault_from.lerp(vault_to,smoothstep(.15,.88,phase))
		dest.y=lerpf(vault_from.y,vault_to.y,smoothstep(0.,.57,phase))+.18*sin(PI*phase)
		var hit:=move_and_collide(dest-global_position)
		if hit and hit.get_normal().y<.60:
			vault_time=0.
		velocity=Vector3.ZERO
	else:
		if not grounded:
			velocity.y-=18.*dt
		var fall:=velocity.y
		move_and_slide()
		for i in get_slide_collision_count():
			var hit:=get_slide_collision(i)
			var loose:=hit.get_collider() as RigidBody3D
			if loose and loose.is_in_group("Pushable"):
				var shove:=Vector3(-hit.get_normal().x,0.,-hit.get_normal().z)
				var stride:=Vector3(desired_velocity.x,0.,desired_velocity.y)
				if stride.dot(shove)>.15:
					var direction_of_push:=stride.normalized().lerp(shove.normalized(),.25).normalized()
					var approach:=maxf(0.,stride.dot(direction_of_push)-loose.linear_velocity.dot(direction_of_push))
					loose.apply_central_impulse(direction_of_push*loose.mass*minf(1.85,approach*.77))
		if not grounded and is_on_floor() and fall < -1.85:
			landing=.24
	landing=maxf(0.,landing-dt)
	air=lerpf(air,0. if is_on_floor() else clampf(velocity.y/4.,-1.,1.),1.-exp(-12.*dt))
	var planar:=Vector2(velocity.x,velocity.z).length() if is_on_floor() else 0.
	pace=move_toward(pace,clampf(planar/walk_speed,0.,1.3),6.*dt)
	var before:=int(gait/PI)
	gait+=planar/(1.30 if prone else 1.70 if crouching else lerpf(3.25,4.10,carry))*dt*TAU
	if int(gait/PI)!=before:
		var hit:=_ray(global_position+Vector3.UP*.15,global_position-Vector3.UP*.3,1)
		sound.step(preload("res://world/contact_surface.gd").paved(hit),-23. if crouching else -19.)
	var target_y:=.375 if prone else 1.05 if crouching else 1.60
	if stance_time>0.:
		head.position.y=lerpf(stance_from,target_y,smoothstep(0.,1.,1.-stance_time/(.90 if prone else 1.02)))
	else:
		head.position.y=move_toward(head.position.y,target_y,dt*4.)
	_update_hip_point(input,dt)

func _update_hip_point(input:Vector2,dt:float) -> void:
	hip_aim_delay=maxf(0.,hip_aim_delay-dt)
	var lateral:=absf(velocity.dot(global_basis.x))
	var strafe:=absf(input.x)>.1 or (hip_world_point.is_finite() and lateral>.055)
	if not strafe or _aim_requested() or aiming>.01 \
			or lean_in_motion or not is_on_floor() or stance_time>0. or not _can_trigger() \
			or weapons[slot].is_reloading() or running:
		hip_world_point=Vector3.INF
	elif not hip_world_point.is_finite() and hip_aim_delay==0.:
		hip_world_point=laser.aim_reference(self)

func _release_hip_point() -> void:
	hip_world_point=Vector3.INF
	hip_aim_delay=.095

func _advance_lean(target:float,dt:float) -> void:
	# Keep the torso lowered during handoff, even as the side angle crosses zero.
	lean_depth_hold=maxf(0.,lean_depth_hold-dt) if target==0. else LEAN_HANDOFF_TIME
	var depth_target:=float(lean_depth_hold>0.)
	var side:=_lean_step(lean,lean_velocity,target,dt)
	var depth:=_lean_step(lean_depth,lean_depth_velocity,depth_target,dt)
	lean=side.x
	lean_velocity=side.y
	lean_depth=depth.x
	lean_depth_velocity=depth.y
	lean_in_motion=lean!=target or lean_depth!=depth_target
	if lean_in_motion:
		_clear_ads_entry()

func _lean_step(position:float,speed:float,target:float,dt:float) -> Vector2:
	var response:=LEAN_RETURN_RESPONSE if target==0. else LEAN_RESPONSE
	var error:=position-target
	var spring:=speed+response*error
	var decay:=exp(-response*dt)
	var next:=Vector2(target+(error+spring*dt)*decay,(speed-response*spring*dt)*decay)
	if absf(next.x-target)<=.002 and absf(next.y)<=.025:
		return Vector2(target,0.)
	return next

func _start_vault() -> bool:
	var fwd:=-basis.z
	var feeler:=global_position+Vector3.UP*.27
	var front:=_ray(feeler,feeler+fwd*1.04,1)
	if front.is_empty() or front.normal.y>.4:
		return false
	var over: Vector3=front.position+fwd*.43
	var top:=_ray(over+Vector3.UP*1.4,over-Vector3.UP*.2,1)
	if top.is_empty() or top.normal.y<.65:
		return false
	var pos: Vector3=top.position+Vector3.UP*.03
	if pos.y-global_position.y < .28 or pos.y-global_position.y > 1.32:
		return false
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=body.shape
	query.transform=Transform3D(Basis.IDENTITY,pos+Vector3.UP*body.position.y)
	query.collision_mask=11
	if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
		return false
	vault_from=global_position
	vault_to=pos
	vault_time=.72
	return true

func _aim_requested() -> bool:
	return aim_toggled

func _can_aim(pressed: bool) -> bool:
	return super._can_aim(pressed) and carry<.13 and stance_time<=0. and vault_time<=0. and healing<=0. and strike<=0.

func _advance_aim(pressed: bool, dt:float) -> void:
	var raise_weapon:=_can_aim(pressed)
	var pistol_ads:=slot==0 and raise_weapon
	if not pistol_ads:
		_clear_ads_entry()
	elif not lean_in_motion and not pistol_ads_requested:
		ads_world_point=laser.aim_reference(self)
		ads_entry_turn=true
		ads_keep_laser_point=true
	pistol_ads_requested=pistol_ads
	var previous_aim:=aiming
	sight=move_toward(sight,float(raise_weapon),dt/(.30 if raise_weapon else .27))
	aiming=smoothstep(0.,1.,sight)
	if ads_entry_turn:
		var turn:=clampf((aiming-previous_aim)/maxf(1.-previous_aim,.0001),0.,1.)
		var direction:=camera.global_position.direction_to(ads_world_point)
		rotation.y=lerp_angle(rotation.y,atan2(-direction.x,-direction.z),turn)
		look_pitch=lerpf(look_pitch,clampf(asin(direction.y),-1.55,1.55),turn)
		free_aim=free_aim.lerp(Vector2.ZERO,turn)
		hand_offset=hand_offset.lerp(Vector2.ZERO,turn)
		ads_entry_turn=sight<1.
		return
	_settle_hand_pose(dt, sight, running or wall_blocked or weapons[slot].is_reloading()
			or stance_time>0. or vault_time>0., 1.55)

func _clear_ads_entry() -> void:
	ads_entry_turn=false
	ads_keep_laser_point=false
	ads_world_point=Vector3.INF

func _align_laser_point() -> void:
	var from_hip:=hip_world_point.is_finite()
	if from_hip and not _can_trigger():
		_release_hip_point()
		return
	if not from_hip and (not ads_keep_laser_point or not ads_world_point.is_finite()):
		return
	var pivot:=muzzle.global_position
	var emitter:=source_model.laser_mounts[slot].global_position
	var axis:=LaserSight.beam_axis(emitter,muzzle)
	var lens_offset:=emitter-pivot
	var goal:=(hip_world_point if from_hip else ads_world_point)-pivot
	if goal.dot(axis)<=0.:
		if from_hip:
			_release_hip_point()
		else:
			_clear_ads_entry()
		return
	# Find the point on the laser ray at the same distance from the muzzle
	# as the target, then rotate the held weapon about that muzzle.
	var across:=lens_offset.slide(axis)
	var along_squared:=goal.length_squared()-across.length_squared()
	if along_squared<=0.:
		return
	var current:=across+axis*sqrt(along_squared)
	var from:=current.normalized()
	var to:=goal.normalized()
	var cross:=from.cross(to)
	var sine:=cross.length()
	if sine<.0000001:
		return
	var adjust:=Basis(cross/sine,atan2(sine,from.dot(to)))
	var pose:=source_model.global_transform
	if from_hip:
		# Carry the correction into the normal hand angles so letting go of
		# A/D leaves the barrel in its current pose instead of springing back.
		var before:=source_model.rotation
		var after:=(head.global_basis.inverse()*adjust*pose.basis).get_euler()
		var change:=Vector2(angle_difference(before.y,after.y)/1.18,angle_difference(before.x,after.x)/1.10)
		var limit:=_hand_range(0.)
		var next:=hand_offset+change
		if next!=next.clamp(-limit,limit):
			_release_hip_point()
			return
		hand_offset=next
		free_aim=next
	source_model.global_transform=Transform3D(adjust*pose.basis,pivot+adjust*(pose.origin-pivot))

func _can_trigger() -> bool:
	return super._can_trigger() and carry<.24 and vault_time<=0. and healing<=0. and strike<=0.

func _update_close_actions(dt:float) -> void:
	if not _active():
		healing=0.
		strike=0.
		return
	if healing>0.:
		if running or &"fire" in pending or &"close_strike" in pending:
			healing=0.
		else:
			healing=maxf(0.,healing-dt)
			if healing==0.:
				medkits-=1
				health=minf(100.,health+25.)
	if strike>0.:
		var before:=strike
		strike=maxf(0.,strike-dt)
		if before>STRIKE_SECONDS*.54 and strike<=STRIKE_SECONDS*.54:
			var direction:Vector3=-head.global_basis.z
			var start:=head.global_position-Vector3.UP*.18
			var hit:=_ray(start,start+direction*1.25,1|8|16|32)
			if not hit.is_empty():
				var target:Object=hit.collider
				sound.impact(hit.position,Projectile.impact_surface(hit))
				if target.has_method("take_hit") and target is CharacterBody3D:
					target.take_hit(15.,direction*11.,hit.position)
		return
	if running or vault_time>0. or next_slot>=0:
		return
	if &"close_strike" in pending and is_on_floor():
		weapons[slot].cancel_reload()
		strike=STRIKE_SECONDS
	elif &"first_aid" in pending and medkits>0 and health<100. and healing<=0.:
		weapons[slot].cancel_reload()
		healing=HEAL_SECONDS

func _update_clearance() -> void:
	# Test the relaxed bore as well as a shot's actual tip. A lifted weapon
	# should stay lowered at a jamb instead of reopening the same obstruction.
	var bearing:=Basis.from_euler(_input_weapon_angles())
	var grip:=Vector3(.061,-.111,.041) * (.34 if prone else 1.)
	var reach:Vector3=source_model.clearance_tip(slot, aiming)
	var tip:=head.to_global(grip.lerp(CHEST_MOUNT,aiming)+_swing_around_grip(bearing)+bearing*reach)
	wall_blocked=not _ray(head.global_position,tip,1).is_empty()

func _input_weapon_angles() -> Vector3:
	var hip:=1.-aiming
	return Vector3(hand_offset.y*(1.+.10*hip),hand_offset.x*(1.+.18*hip),hand_offset.x*.29*hip)

func _swing_around_grip(bearing:Basis) -> Vector3:
	# Swivel the firearm around its grip instead of around the camera mount.
	# The front and rear move opposite ways while the hands guide the angle.
	var raised_pivot:=Vector3(0.,-.015,-.42) if slot==1 else PISTOL_ADS_PIVOT
	var pivot:=Vector3(0.,-.088,-.62 if slot==1 else -.405).lerp(raised_pivot,aiming)
	return pivot-bearing*pivot

func _hold_ads_point() -> void:
	# The resting bore swivels about the grip. Intersect the deliberately
	# chosen ray once and store a world position, independent of the hit object.
	var pivot:=PISTOL_ADS_PIVOT
	pivot.y=SourceModel.IRON[0].y/40.
	var origin:=head.to_global(camera.position+PISTOL_SIGHT_OFFSET+pivot)
	if not ads_world_point.is_finite():
		var axes:=head.global_basis*Basis.from_euler(Vector3(free_aim.y,free_aim.x,0.))
		var far_point:=origin-axes.z*camera.far
		var hit:=_ray(origin,far_point,1|8|16|32)
		ads_world_point=hit.get("position",far_point)
		return
	var direction:=head.global_basis.inverse()*(ads_world_point-origin)
	if direction.z>=-.05:
		_clear_ads_entry()
		return
	var angles:=Vector2(atan2(-direction.x,-direction.z),atan2(direction.y,Vector2(direction.x,direction.z).length()))
	var limit:=_hand_range(1.)
	var bounded:=angles.clamp(-limit,limit)
	# Translation changes the hand bearing, never the player's look direction.
	# Preserve any remaining mouse-settling lag rather than pulling on the sights.
	hand_offset+=bounded-free_aim
	free_aim=bounded
	if not angles.is_equal_approx(bounded):
		_clear_ads_entry()

func capture_fov(ads: float = 0.) -> float:
	var horizontal := deg_to_rad(field_of_view_degrees-ADS_FOV_REDUCTION*ads)
	return rad_to_deg(2.0 * atan(tan(horizontal * .5) / (16.0 / 9.0)))

func _place_viewmodel() -> void:
	camera.fov=capture_fov(aiming)
	var gait_weight:=pace*(1.-.63*aiming)*(.55 if prone else 1.)
	var lift:=-cos(gait*2.)*.83*gait_weight
	var lean_amount:=sin(lean*PI*.5)
	var offset:=basis.x*lean_amount*LEAN_DISTANCE
	var bend:=lean_depth
	if is_inside_tree() and not offset.is_zero_approx():
		var hit:=_ray(head.global_position,head.global_position+offset+offset.normalized()*.13,1)
		if not hit.is_empty():
			var clearance:=maxf(0.,head.global_position.distance_to(hit.position)-.13)
			var allowed:=minf(1.,clearance/offset.length())
			lean_amount*=allowed
			bend*=allowed
	var shoulder_offset := Vector3(lean_amount*LEAN_DISTANCE, -bend*.13, 0)
	var lean_roll:=-deg_to_rad(lean_amount*LEAN_ROLL)
	var lean_basis:=Basis(Vector3.BACK,lean_roll-deg_to_rad(lean_amount*LEAN_WEAPON_ROLL))
	camera.position=shoulder_offset + CHEST_MOUNT * (.34 if prone else 1.0) + Vector3(
		sin(gait)*.62*.55*gait_weight/40.+body_sway.x*.46, lift*.60/40.,body_sway.y*.28) * mount_motion
	camera.rotation.z+=lean_roll+deg_to_rad(sin(gait)*.52*gait_weight*mount_motion)
	var phase:=1.-stance_time/(.90 if prone else 1.02)
	var stance_wave:=sin(PI*smoothstep(0.,1.,phase)) if stance_time>0. else 0.
	var vault:=sin(PI*smoothstep(0.,1.,1.-vault_time/.72)) if vault_time>0. else 0.
	var land:=landing/.24*sin(PI*landing/.24)
	camera.rotation.x-=deg_to_rad(lift*.25+(8. if prone else -4.5)*stance_wave+6.*vault+4.*land-air*1.5)*mount_motion
	camera.rotation.z+=deg_to_rad((-6.5 if prone else 4.)*stance_wave-3.*vault)*mount_motion
	if pistol_ads_requested and sight>=1. and not lean_in_motion:
		_hold_ads_point()
	var breath := Vector2(sin(clock_time*1.28),sin(clock_time*1.77)) * lerpf(.0013,.0018,aiming)
	if slot==0:
		breath*=1.-.83*aiming
	var gait_sway := Vector2(sin(gait)*.004,cos(gait*2.)*.003) * gait_weight
	var follow := recoil + breath + gait_sway + lag*.24*aiming
	var input_angles:=_input_weapon_angles()
	var rot := input_angles+Vector3(follow.y+deg_to_rad(-17.)*carry+wall_lift*.78,
			follow.x,deg_to_rad(-4.)*carry+body_sway.x*.48)
	var weapon_basis:=lean_basis*Basis.from_euler(rot)
	rot=weapon_basis.get_euler()
	var hanging := Vector3(.061,-.111,.041) * (.34 if prone else 1.0)
	var hand_anchor := (shoulder_offset + hanging).lerp(camera.position,aiming)
	if slot==0:
		hand_anchor+=camera.basis*PISTOL_SIGHT_OFFSET*aiming
	hand_anchor+=Vector3(0.,-.043,.020)*bend
	hand_anchor+=lean_basis*_swing_around_grip(Basis.from_euler(input_angles))
	var holster:=.27*smoothstep(0.,1.,switch_lift) if slot==1 else 0.
	if close_view:
		var strike_phase:=1.-strike/STRIKE_SECONDS
		close_view.display(strike_phase if strike>0. else -1.)
		if strike>0.:
			holster=maxf(holster,.64*smoothstep(0.,.18,strike_phase)*(1.-smoothstep(.81,1.,strike_phase)))
		elif healing>0.:
			var aid_phase:=1.-healing/HEAL_SECONDS
			holster=maxf(holster,.55*smoothstep(0.,.12,aid_phase)*(1.-smoothstep(.87,1.,aid_phase)))
	var reload_lift:=.085*busy_pose if slot==1 else 0.
	var lateral_sway:=body_sway.x*.55*(1.-aiming if slot==0 else 1.)
	source_model.place(hand_anchor,rot-Vector3(holster*1.35,0.,0.),aiming,
			Vector3(lateral_sway,-.095*carry-holster+reload_lift,pushback))
	if slot!=0 or not relaxed_arms:
		_align_laser_point()
		return
	var fit:=relaxed_arms
	var reach:float=(1.-aiming)*(1.-carry)*(1.-wall_lift)
	# The assigned clip name survives the interval between finishing and
	# the animation update.
	var clip:=String(source_model.animators[0].assigned_animation).trim_prefix("m9_")
	var holding:=clip.begins_with("idle") or clip.begins_with("walk") or clip.begins_with("shoot") or clip.begins_with("fire")
	if weapons[slot].is_reloading() or not holding or holstering:
		fit.influence=0.
	else:
		fit.influence=move_toward(fit.influence,reach,get_physics_process_delta_time()*6.)
	# Translate the entire resting rig along its viewing ray. Its muzzle projection
	# stays fixed as the lower part of the frame reveals the elbows and cuffs.
	var bore:=muzzle.global_position
	var along_view:Vector3=(bore-camera.global_position)*fit.influence*reach
	source_model.global_position+=along_view*.245
	# Traces and the wall clearance use the original gameplay marker.
	muzzle.global_position=bore+along_view*.165
	_align_laser_point()

func take_damage(amount: float) -> void:
	if controls_enabled:
		if amount>0.:
			healing=0.
		super.take_damage(amount)

func reset_shot_feedback() -> void:
	super.reset_shot_feedback()
	sight=0.
	aim_toggled=false
	pistol_ads_requested=false
	_clear_ads_entry()
	hip_world_point=Vector3.INF
	hip_aim_delay=0.
	carry=0.
	carry_progress=0.
	lean=0.
	lean_velocity=0.
	lean_depth=0.
	lean_depth_velocity=0.
	lean_depth_hold=0.
	lean_in_motion=false
	body_sway=Vector2.ZERO
	healing=0.
	strike=0.
