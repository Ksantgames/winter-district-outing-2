extends "res://addons/gevp/scripts/vehicle.gd"

const WheelScript := preload("res://addons/gevp/scripts/wheel.gd")
const Frost := preload("res://world/packed_powder.png")
const FrostShader := preload("res://world/car_frost.gdshader")
const EnamelShader := preload("res://world/vehicle_enamel.gdshader")
const VehicleSound := preload("res://world/vehicle_sound.gd")
const SamaraSound := preload("res://relay/samara_audio.gd")
const Hand := preload("res://player/viewmodel_hand.gd")
const STEERING_WHEEL_LOCK := PI
const ASSIST_UPSHIFT_DELAY := 2.0
const ASSIST_DOWNSHIFT_DELAY := .26
const ASSIST_MIN_THROTTLE := .34
const MANUAL_SHIFT_PRIORITY := 1.1
const IMPACT_DAMPING := 15.0
const IMPACT_SPRING := 112.0
const CRUISE_RPM := 2500.0
const POWER_SHIFT_RPM := 5350.0
# Torque lost through the gearbox and differential before it reaches the tires.
const SAMARA_DRIVE_EFFICIENCY := .935
const SHIFT_TAP_WINDOW := .83
const SHIFT_TAP_MAX_PRESS := .20

@export var samara_drivetrain := false

@onready var driver_door: Marker3D = $DriverDoor
@onready var driver_eye: Marker3D = $DriverEye
@onready var beams: Node3D = $Beams
@onready var beam_lights: Array[SpotLight3D] = [$Beams/Left,$Beams/Right]
@onready var cockpit: Node3D = $Cockpit
@onready var steering_wheel: Node3D = cockpit.find_child("SteeringWheel", true, false)
@onready var speed_needle: Node3D = cockpit.find_child("SpeedNeedle", true, false)
@onready var rpm_needle: Node3D = cockpit.find_child("RpmNeedle", true, false)
@onready var grips: Array[Node3D] = [steering_wheel.get_node("GripLeft"), steering_wheel.get_node("GripRight")]
@onready var sleeves: Array[Node3D] = [cockpit.find_child("SleeveLeft", true, false), cockpit.find_child("SleeveRight", true, false)]
@onready var inner_door: Node3D = cockpit.find_child("DriverDoorPanel", true, false)
@onready var impact_area: Area3D = $ImpactArea

var occupied := false
var speed_kmh := 0.0
var wheelspin := 0.0
var slip_angle := 0.0
var full_throttle := false
var shift_tap_left := 0.0
var shift_was_down := false
var filtered_turn := 0.0
var launch_time := -1.0
var launch_shudder := 0.0
var cabin_impact := Vector3.ZERO
var _cabin_impact_velocity := Vector3.ZERO
var _impact_cooldown := 0.0
var _pre_contact_velocity := Vector3.ZERO
var traction_limit := 1.0
var rear_grip := 1.0
var handbrake_pull := 0.0
var limiter_pulse := 0.0
var rev_warning := 0.0
var rev_hold := 0.0
var lug_hold := 0.0
var impact_grace := 0.0
var last_forward_speed := 0.0
var manual_shift_timeout := 0.0
var assist_shift_target := 0
var shift_feedback := ""
var shift_feedback_time := 0.0
var rev_limited := false
var headlight_mode := 0
var redline_rpm: float:
	get:
		return max_rpm
var headlamp: StandardMaterial3D
var tail_lamp: StandardMaterial3D
var cabin_glass: Array[StandardMaterial3D] = []
var door_reach := 0.0
var door_side := -1.0
var vehicle_audio: VehicleSound
var driver_hands: Array[Hand] = []
var grip_rest: Array[Transform3D] = []
var rim_contacts: Array[Dictionary] = []

func _ready() -> void:
	if samara_drivetrain:
		front_torque_split = 1.0
		# The solver subtracts drag from the curve. At full pedal this gives
		# the 1.6-litre Samara about 120 Nm at 3000 rpm and 59.5 kW at 5200 rpm.
		max_torque = 125.5
		motor_drag = .0019
		motor_moment = .16
		shift_time = .30
		throttle_speed = 4.1
	_setup_finishes($Visual/Bodywork)
	front_left_wheel = _mount_wheel($Visual/WheelFL, front_spring_length, front_resting_ratio)
	front_right_wheel = _mount_wheel($Visual/WheelFR, front_spring_length, front_resting_ratio)
	rear_left_wheel = _mount_wheel($Visual/WheelRL, rear_spring_length, rear_resting_ratio)
	rear_right_wheel = _mount_wheel($Visual/WheelRR, rear_spring_length, rear_resting_ratio)
	current_gear = 1
	motor_rpm = idle_rpm
	brake_input = 1.0
	super._ready()
	vehicle_audio=SamaraSound.new() if samara_drivetrain else VehicleSound.new()
	add_child(vehicle_audio)
	beams.hide()
	_setup_driver_hands()
	_set_driver_arms(false)

func _mount_wheel(mesh: Node3D, spring_length: float, compression_ratio: float) -> Wheel:
	var wheel: Wheel = WheelScript.new()
	wheel.name = "%sSuspension" % mesh.name
	wheel.position = mesh.position + Vector3.UP * spring_length * (1.0 - compression_ratio)
	wheel.collision_mask = 1
	wheel.sample_tire_patch = true
	add_child(wheel)
	mesh.reparent(wheel, false)
	mesh.position = Vector3.DOWN * spring_length * (1.0 - compression_ratio)
	wheel.wheel_node = mesh
	return wheel

func _setup_finishes(body: MeshInstance3D) -> void:
	body.layers = 2
	for slot in body.mesh.get_surface_count():
		var original := body.mesh.surface_get_material(slot) as StandardMaterial3D
		if not original:
			continue
		var finish: StandardMaterial3D
		match original.resource_name:
			"Silver grey enamel", "Claret enamel":
				var lacquer := ShaderMaterial.new()
				lacquer.shader = EnamelShader
				lacquer.set_shader_parameter("weather_tex", Frost)
				body.set_surface_override_material(slot, lacquer)
			"Cold glass", "Frosted glass":
				finish = original.duplicate()
				finish.albedo_color = Color(0.13, 0.179, 0.219, .32)
				finish.roughness = 0.23 if original.resource_name == "Cold glass" else 0.34
				finish.metallic_specular = 0.65
				finish.cull_mode = BaseMaterial3D.CULL_DISABLED
				finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				cabin_glass.append(finish)
			"Car powder":
				var roof := ShaderMaterial.new()
				roof.shader = FrostShader
				roof.set_shader_parameter("grain", Frost)
				body.set_surface_override_material(slot, roof)
			"Headlamp fluting":
				finish = original.duplicate()
				finish.emission_enabled = true
				finish.emission = Color(1.0, 0.88, 0.73)
				finish.emission_energy_multiplier = 0.0
				headlamp = finish
			"Tail lamp red":
				finish = original.duplicate()
				finish.emission_enabled = true
				finish.emission = Color(1.0, 0.063, 0.031)
				finish.emission_energy_multiplier = 0.0
				tail_lamp = finish
		if finish:
			body.set_surface_override_material(slot, finish)

func command(forward: float, reverse: float, turn: float, handbrake: bool, boost: bool) -> void:
	var forward_speed := linear_velocity.dot(-global_basis.z)
	var steer_limit := lerpf(1.0, 0.48, smoothstep(8.4, 23.0, absf(forward_speed)))
	steering_input = turn * steer_limit * (0.72 if current_gear < 0 else 1.0)
	handbrake_input = float(handbrake)
	var boost_started := boost and not shift_was_down and occupied and reverse < .01 and not handbrake
	shift_was_down = boost
	if samara_drivetrain:
		if forward < .01 or reverse > .01 or handbrake:
			shift_tap_left = 0.0
		elif boost_started and not is_shifting and current_gear > 0 and current_gear < gear_ratios.size():
			if _road_rpm(current_gear) >= 2180.0 and _road_rpm(current_gear+1) >= idle_rpm+370.0:
				shift_tap_left = SHIFT_TAP_WINDOW
		elif shift_was_down and shift_tap_left <= SHIFT_TAP_WINDOW - SHIFT_TAP_MAX_PRESS:
			shift_tap_left = 0.0
	if boost_started and current_gear == 1 and speed_kmh < 5.0 and get_wheel_contact_count() >= 2:
		launch_time = 0.0
	full_throttle = (boost or shift_tap_left > .0) and reverse < .01 and occupied
	throttle_input = 0.0
	brake_input = 0.0
	if not occupied:
		hold_position()
		return

	var pedal := .68
	if samara_drivetrain and current_gear > 0:
		# Lift off smoothly as wheel-coupled RPM reaches the cruise target.
		# On a grade gravity and engine braking still act on the body.
		var loaded_rpm := maxf(motor_rpm, _road_rpm(current_gear))
		pedal = clampf(.13 + (CRUISE_RPM - loaded_rpm) * .00165, .0, .52)
	var throttle_forward := 1.0 if full_throttle else forward * pedal
	var wants_reverse := reverse > 0.01
	if forward < .01 and not full_throttle and not wants_reverse:
		return
	var desired_direction := -1 if wants_reverse else 1
	var speed_in_direction := forward_speed * desired_direction
	if speed_in_direction < -.28:
		brake_input = clampf(reverse if wants_reverse else (1.0 if full_throttle else forward),.14,1.0)
	elif signi(current_gear) != desired_direction:
		brake_input = .62
		shift(desired_direction - current_gear)
	elif wants_reverse:
		throttle_input = reverse * 0.69 * (1.0 - smoothstep(3.6,5.1,-forward_speed))
	else:
		throttle_input = throttle_forward

func hold_position() -> void:
	throttle_input = 0.0
	steering_input = 0.0
	brake_input = 1.0
	handbrake_input = 1.0
	full_throttle = false
	shift_tap_left = 0.0
	shift_was_down = false

func process_steering(delta: float) -> void:
	if samara_drivetrain:
		var turn_rate := 3.65 if signf(steering_input) != signf(filtered_turn) else 2.85
		filtered_turn = move_toward(filtered_turn, steering_input, turn_rate * delta)
		steering_input = filtered_turn
	super.process_steering(delta)

func request_gear_change(step: int) -> bool:
	if not occupied or (is_shifting and assist_shift_target == 0) or current_gear < 1 or absi(step) != 1:
		return false
	var next := current_gear + step
	if next < 1 or next > gear_ratios.size():
		return false
	var predicted := _road_rpm(next)
	var spinning_rpm := _driven_rpm(next)
	if maxf(predicted,spinning_rpm if step < 0 else 0.0) >= redline_rpm*.97:
		_signal_shift("Слишком высокая скорость")
		return false
	if step > 0 and predicted < idle_rpm+390.0:
		_signal_shift("Сначала разгонитесь")
		return false
	manual_shift_timeout = MANUAL_SHIFT_PRIORITY
	rev_hold = 0.0
	lug_hold = 0.0
	assist_shift_target = 0
	if is_shifting:
		requested_gear = next
		is_up_shifting = step > 0
	else:
		shift(step)
	return is_shifting

func _road_rpm(gear: int) -> float:
	var forward_speed := absf(linear_velocity.dot(global_basis.z))
	return forward_speed / maxf(.01,average_drive_wheel_radius) * absf(get_gear_ratio(gear)) * ANGULAR_VELOCITY_TO_RPM

func _driven_rpm(gear: int) -> float:
	return absf(get_drivetrain_spin()*get_gear_ratio(gear)*ANGULAR_VELOCITY_TO_RPM)

func _assist_transmission(delta: float) -> void:
	var forward_speed := linear_velocity.dot(-global_basis.z)
	var lost_speed := last_forward_speed - forward_speed
	last_forward_speed = forward_speed
	manual_shift_timeout = maxf(0.0,manual_shift_timeout-delta)
	impact_grace = maxf(0.0,impact_grace-delta)
	var driving_forward := occupied and current_gear > 0 and forward_speed > -.25
	var applying_power := throttle_input >= ASSIST_MIN_THROTTLE and brake_input < .05 and brake_amount < .10
	var stable := handbrake_input < .05 and handbrake_pull < .12 and get_wheel_contact_count() >= 3 and absf(slip_angle) < 17.0
	if not driving_forward or not applying_power or not stable:
		impact_grace = 0.0
	var shift_busy := is_shifting or manual_shift_timeout > 0.0 or delta_time-last_shift_delta_time < .62
	if not driving_forward or not applying_power or not stable or shift_busy:
		rev_hold = 0.0
		lug_hold = 0.0
		return
	if lost_speed > .58 and forward_speed >= -.15:
		impact_grace = .72
	var road_rpm := _road_rpm(current_gear)
	if samara_drivetrain:
		# A tap in the cruise band completes one shift under load. A held
		# pedal continues through the gears once road speed supports each one.
		if full_throttle and current_gear < gear_ratios.size() and clutch_amount < .15:
			var ready := motor_rpm >= POWER_SHIFT_RPM and road_rpm >= POWER_SHIFT_RPM*.94
			if shift_tap_left > .0 and not shift_was_down:
				ready = motor_rpm >= 2640.0 and road_rpm >= 2350.0 and _road_rpm(current_gear+1) >= idle_rpm+370.0
			rev_hold = rev_hold + delta if ready else 0.0
			if rev_hold >= .12:
				_start_assisted_shift(current_gear + 1)
		if full_throttle and current_gear > 1 and road_rpm < 1400.0:
			lug_hold += delta
			if lug_hold >= ASSIST_DOWNSHIFT_DELAY:
				var recovery := _recovery_gear()
				if recovery > 0:
					_start_assisted_shift(recovery)
		else:
			lug_hold = 0.0
		return
	var current_threshold := (.885 if rev_hold > 0.0 else .90) * redline_rpm
	var near_limit := motor_rpm >= current_threshold and road_rpm >= redline_rpm*.84 and clutch_amount < .15
	if current_gear < gear_ratios.size() and near_limit:
		rev_hold += delta
		if rev_hold >= ASSIST_UPSHIFT_DELAY:
			_start_assisted_shift(current_gear + 1)
			return
	else:
		rev_hold = 0.0
	var needs_torque := road_rpm < 1680.0 and motor_rpm < 1910.0
	lug_hold = lug_hold + delta if current_gear > 1 and (impact_grace > 0.0 or needs_torque) else 0.0
	if lug_hold >= ASSIST_DOWNSHIFT_DELAY:
		var lower := _recovery_gear()
		if lower > 0:
			_start_assisted_shift(lower)

func _recovery_gear() -> int:
	# Keep useful RPM while allowing a skip when speed has fallen by several gears.
	for lower in range(current_gear - 1,0,-1):
		var predicted := _road_rpm(lower)
		if maxf(predicted,_driven_rpm(lower)) >= redline_rpm*.89:
			continue
		if predicted >= 2100.0 or lower == 1:
			return lower
	return 0

func _start_assisted_shift(target: int) -> void:
	assist_shift_target = target
	rev_hold = 0.0
	lug_hold = 0.0
	impact_grace = 0.0
	shift(target-current_gear)

func _signal_shift(message: String) -> void:
	shift_feedback = message
	shift_feedback_time = 1.3

func complete_shift() -> void:
	var previous := current_gear
	super.complete_shift()
	shift_tap_left = 0.0
	if previous > 0 and current_gear > 0:
		motor_rpm = lerpf(clampf(_road_rpm(current_gear),idle_rpm,redline_rpm),motor_rpm,.08)
		if assist_shift_target == current_gear:
			_signal_shift("Автоподбор · %d" % current_gear)
	assist_shift_target = 0
	vehicle_audio.gear_change()

func process_axle_drive(axle: Axle, torque: float, drive_inertia: float, delta: float) -> void:
	var service_brake := brake_force
	var installed_handbrake := axle.handbrake
	axle.handbrake = installed_handbrake and handbrake_force > .01
	if samara_drivetrain and axle.is_drive_axle and torque * current_gear > 0.0:
		torque *= SAMARA_DRIVE_EFFICIENCY
	super.process_axle_drive(axle,torque,drive_inertia,delta)
	# GEVP adds handbrake force while driving an axle. Restore the service force for the front axle.
	brake_force = service_brake
	axle.handbrake = installed_handbrake

func process_braking(delta: float) -> void:
	super.process_braking(delta)
	handbrake_force = handbrake_pull * max_handbrake_force * 1.21

func process_motor(delta: float) -> void:
	limiter_pulse = maxf(0.0,limiter_pulse-delta)
	if limiter_pulse > 0.0:
		throttle_amount = 0.0
	else:
		var warning_pulse := .5 + .5 * sin(delta_time * TAU * 11.0)
		throttle_amount *= 1.0 - .027 * rev_warning * warning_pulse
	super.process_motor(delta)
	if motor_rpm >= redline_rpm:
		motor_rpm = redline_rpm
		limiter_pulse = .047
	rev_limited = limiter_pulse > 0.0

func set_driver(present: bool) -> void:
	if present and not occupied:
		vehicle_audio.start_engine()
		headlight_mode = 1
	elif not present:
		headlight_mode = 0
	occupied = present
	_sync_headlights()
	$CabinLight.visible = present
	_set_driver_arms(present)
	for finish in cabin_glass:
		var tint := finish.albedo_color
		tint.a = .085 if present else .32
		finish.albedo_color = tint
		finish.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if present else BaseMaterial3D.SPECULAR_SCHLICK_GGX
	if not present:
		rev_hold = 0.0
		lug_hold = 0.0
		impact_grace = 0.0
		pose_door(0.0, -1.0)
		hold_position()

func cycle_headlights() -> void:
	if occupied:
		headlight_mode = (headlight_mode+1)%3
		_sync_headlights()

func _sync_headlights() -> void:
	beams.visible = occupied and headlight_mode > 0
	if headlamp:
		headlamp.emission_energy_multiplier = 0.0 if not beams.visible else (1.53 if headlight_mode == 2 else .98)
	if not beams.visible:
		return
	var high := headlight_mode == 2
	for lamp in beam_lights:
		lamp.rotation_degrees.x = -2.0 if high else -7.2
		lamp.spot_range = 61.0 if high else 30.0
		lamp.spot_angle = 17.2 if high else 30.0
		lamp.spot_attenuation = .39 if high else 1.24
		lamp.light_energy = 4.05 if high else 1.91
		lamp.light_volumetric_fog_energy = .42 if high else .12

func _set_driver_arms(shown: bool) -> void:
	for i in grips.size():
		grips[i].visible = shown
		sleeves[i].visible = shown

func _setup_driver_hands() -> void:
	for i in grips.size():
		var side := -1.0 if i == 0 else 1.0
		var radial := Vector3(side*.88,.475,0).normalized()
		var tangent := Vector3(-side*radial.y,.88,0).normalized()
		var forward := (tangent*.87 - radial*.30 + Vector3.FORWARD*.39).normalized()
		var thumb := (-radial + forward * radial.dot(forward)).normalized()
		var wrist := radial*.171 - tangent*.036 + Vector3.BACK*.047
		grips[i].transform = Transform3D(Basis(thumb.cross(-forward),thumb,-forward),wrist)
		grip_rest.append(grips[i].transform)
		driver_hands.append(Hand.new(grips[i],i == 0))
		var contacts := {0: [
			radial*.149 + tangent*-.009 + Vector3.BACK*.023,
			radial*.140 + tangent*.004 + Vector3.BACK*.010,
			radial*.145 + tangent*.012 + Vector3.FORWARD*.003]}
		for digit in range(1,5):
			var stagger := tangent * (.038 - (digit-1)*.018)
			contacts[digit] = [
				radial*.185 + stagger + Vector3.BACK*.018,
				radial*.184 + stagger + Vector3.FORWARD*.006,
				radial*.167 + stagger + Vector3.FORWARD*.020]
		rim_contacts.append(contacts)

func _steering_hands() -> void:
	var angle := steering_wheel.rotation.z
	var turn := absf(angle)
	for i in grips.size():
		var side := -1.0 if i == 0 else 1.0
		# Alternate regrips at large turns. The other hand stays on the rim.
		var leads := side == signf(angle)
		var regrip_start := .52 if leads else .96
		var second_start := 1.60 if leads else 2.17
		var first := smoothstep(regrip_start,regrip_start+.43,turn)
		var second := smoothstep(second_start,second_start+.54,turn)
		var reset := first*1.04 + second*1.23
		var lift := maxf(sin(first*PI),sin(second*PI))
		var reach := door_reach if side == door_side else 0.0
		var roll := Transform3D(Basis(Vector3.BACK,-signf(angle)*reset),Vector3.BACK*lift*.025)
		var grip := roll * grip_rest[i]
		var handle := steering_wheel.to_local(to_global(Vector3(side*.681,.376,-.231)))
		var opened := grip.basis * Basis.from_euler(Vector3(.40,side*.16,side*-.34))
		grip.origin = grip.origin.lerp(handle,reach)
		grip.basis = grip.basis.slerp(opened,reach)
		grips[i].transform = grip
		driver_hands[i].pose(PackedFloat32Array([.18,.24,.29,.31,.34]),1.0)
		driver_hands[i].fit_digits(rim_contacts[i],(1.0-lift*.84)*(1.0-reach))
		var shoulder := Vector3(-.568 if i == 0 else -.155, .315, .282)
		var wrist := to_local(grips[i].to_global(Vector3(0,0,-.004)))
		var span := wrist-shoulder
		var up := span.normalized()
		var across := up.cross(Vector3.BACK).normalized()
		sleeves[i].transform = Transform3D(Basis(across, span, across.cross(up)), (shoulder+wrist)*.5)

func seated_camera(look: Vector2) -> Transform3D:
	var seated := driver_eye.global_transform.orthonormalized()
	var tremor := sin(delta_time * TAU * 12.0) * launch_shudder
	seated.origin += seated.basis.y * (tremor * .004)
	seated.origin += global_basis.orthonormalized() * cabin_impact
	seated.basis *= Basis.from_euler(Vector3(look.y + cabin_impact.z*.52,
		look.x + cabin_impact.x*.18, tremor*.004 - cabin_impact.x*.58))
	return seated

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	super._integrate_forces(state)
	var before := _pre_contact_velocity
	_pre_contact_velocity = state.linear_velocity
	if is_in_group("City2Vehicle") and occupied and before.length_squared()>4.:
		for i in state.get_contact_count():
			var obstacle:=state.get_contact_collider_object(i) as Node
			if obstacle and obstacle.has_method("vehicle_strike"):
				var speed:=before.slide(Vector3.UP).length()
				var heading:=before.slide(Vector3.UP).normalized()
				obstacle.vehicle_strike.call_deferred(speed,heading,state.get_contact_collider_position(i))
	if not occupied or _impact_cooldown > 0.0 or state.get_contact_count() == 0:
		return
	# Use the horizontal change in chassis velocity. Wheel forces and vertical
	# suspension impacts do not count as a strike against the bodywork.
	var loss := (before - state.linear_velocity).slide(Vector3.UP)
	if loss.length_squared() < 1.65 * 1.65:
		return
	var axes := state.transform.basis.orthonormalized()
	_cabin_impact_velocity += (axes.inverse() * loss * .39).limit_length(2.6)
	_impact_cooldown = .10
	if vehicle_audio is SamaraSound:
		var contact:=state.get_contact_local_position(0)
		(vehicle_audio as SamaraSound).body_impact.call_deferred(contact,loss.length())

func pose_door(weight: float, side: float) -> void:
	door_reach = weight
	door_side = side
	if inner_door:
		inner_door.rotation.y = -weight*.49 if side < 0.0 else 0.0

func _process(delta: float) -> void:
	if not occupied:
		return
	var steer_angle := (front_left_wheel.rotation.y+front_right_wheel.rotation.y)*.5
	var lock := clampf(steer_angle / max_steering_angle,-1.0,1.0) * STEERING_WHEEL_LOCK
	steering_wheel.rotation.z = lerpf(steering_wheel.rotation.z, lock, 1.0-exp(-delta*16.0))
	speed_needle.rotation.z = deg_to_rad(126.0-speed_kmh*1.69)
	rpm_needle.rotation.z = deg_to_rad(126.0-motor_rpm*.037)
	_steering_hands()

func _physics_process(delta: float) -> void:
	shift_tap_left = maxf(0.0, shift_tap_left - delta)
	_impact_cooldown = maxf(_impact_cooldown - delta, 0.0)
	if occupied:
		_cabin_impact_velocity += (-cabin_impact * IMPACT_SPRING - _cabin_impact_velocity * IMPACT_DAMPING) * delta
		cabin_impact = (cabin_impact + _cabin_impact_velocity * delta).limit_length(.14)
	else:
		cabin_impact = Vector3.ZERO
		_cabin_impact_velocity = Vector3.ZERO
	shift_feedback_time = maxf(0.0,shift_feedback_time-delta)
	if shift_feedback_time <= 0.0:
		shift_feedback = ""
	var release_cancels := not samara_drivetrain and throttle_input < ASSIST_MIN_THROTTLE
	if assist_shift_target > 0 and (release_cancels or brake_input > .05 or handbrake_input > .05):
		requested_gear = current_gear
		assist_shift_target = 0
		is_shifting = false
		is_up_shifting = false
	handbrake_pull = move_toward(handbrake_pull,handbrake_input, delta*(16.0 if handbrake_input > .0 else 10.0))
	var slide := handbrake_pull * smoothstep(.7,3.6,speed)
	var snow_surface := rear_left_wheel.surface_type != "Road" or rear_right_wheel.surface_type != "Road"
	var rear_target := 1.0-slide*(.73 if snow_surface else .65)
	var restore := 9.6 if throttle_input > .20 or slide > .0 else 6.4
	rear_grip = move_toward(rear_grip, rear_target, delta * restore)
	rear_left_wheel.grip_multiplier = rear_grip
	rear_right_wheel.grip_multiplier = rear_grip
	super._physics_process(delta)
	_check_zombie_impacts()
	if motor_rpm > redline_rpm:
		motor_rpm = redline_rpm
		limiter_pulse = maxf(limiter_pulse,.025)
		rev_limited = true
	speed_kmh = linear_velocity.slide(Vector3.UP).length() * 3.6
	slip_angle = rad_to_deg(atan2(local_velocity.x, maxf(0.2, absf(local_velocity.z))))
	var loaded := smoothstep(.22,.64,throttle_input)
	rev_warning = smoothstep(.882,.942,motor_rpm/redline_rpm) * loaded if occupied and not is_shifting else 0.0
	_assist_transmission(delta)
	wheelspin = 0.0
	for wheel in drive_wheels:
		if wheel.has_tire_contact():
			wheelspin = maxf(wheelspin, absf(wheel.spin_velocity_diff))
	var launch_load := 0.0
	if launch_time >= 0.0:
		launch_load = maxf(smoothstep(1850.0, 4500.0, motor_rpm), smoothstep(0.8, 4.5, wheelspin))
	launch_shudder = lerpf(launch_shudder, launch_load, 1.0-exp(-delta*13.0))
	var lateral_scrub := absf(local_velocity.x) if get_wheel_contact_count() >= 2 else 0.0
	var rear_scrub := maxf(absf(rear_left_wheel.spin_velocity_diff),absf(rear_right_wheel.spin_velocity_diff))*slide
	var camera := get_viewport().get_camera_3d()
	var cabin_view := camera != null and camera.global_position.distance_squared_to(driver_eye.global_position) < .72
	if vehicle_audio is SamaraSound:
		(vehicle_audio as SamaraSound).sample_contacts(
				[front_left_wheel,front_right_wheel,rear_left_wheel,rear_right_wheel])
	vehicle_audio.update_mix(delta, occupied, motor_rpm, throttle_amount, speed_kmh/3.6,
		maxf(maxf(wheelspin,lateral_scrub),rear_scrub), snow_surface, rev_limited, is_shifting,
		redline_rpm, cabin_view, rev_warning, .5 + .5*sin(delta_time*TAU*11.0))
	if tail_lamp:
		tail_lamp.emission_energy_multiplier = (1.72 if maxf(brake_amount,handbrake_pull) > 0.1 else 0.32) if occupied else 0.0
	_show_tire_powder($PowderLeft, drive_wheels[0])
	_show_tire_powder($PowderRight, drive_wheels[1])

func _check_zombie_impacts() -> void:
	var motion := linear_velocity.slide(Vector3.UP)
	if motion.length_squared() < 2.3 * 2.3:
		return
	for body: Node3D in impact_area.get_overlapping_bodies():
		if not body.has_method("take_vehicle_impact"):
			continue
		var outward := (body.global_position-global_position).slide(Vector3.UP).normalized()
		var closing := motion.dot(outward)
		if closing >= 2.3:
			body.take_vehicle_impact(closing, motion.normalized(), body.global_position)

func _show_tire_powder(powder: GPUParticles3D, wheel: Wheel) -> void:
	var slip := maxf(absf(wheel.spin_velocity_diff) - 1.45, absf(wheel.local_velocity.x) - 1.25)
	var show_powder := occupied and slip > 0.0 and wheel.has_tire_contact() \
		and (wheel.surface_type != "Road" or handbrake_pull > .45)
	if powder.emitting != show_powder:
		powder.emitting = show_powder
	if show_powder:
		powder.global_position = wheel.last_collision_point + Vector3.UP * 0.054
		powder.amount_ratio = clampf(slip * 0.39, 0.12, 1.0)

func process_throttle(delta: float) -> void:
	super.process_throttle(delta)
	if not full_throttle or is_shifting or speed > 5.0 or launch_time >= 0.92:
		launch_time = -1.0
	if is_shifting:
		return
	var engagement := smoothstep(idle_rpm + 45.0, clutch_out_rpm, motor_rpm)
	var allowed_spin := minf((1.62 if full_throttle else 1.20) + speed * 0.12, 3.0)
	if launch_time >= 0.0:
		launch_time += delta
		if launch_time < 0.12 and not motor_is_redline:
			throttle_amount = maxf(throttle_amount, smoothstep(0.0, 0.06, launch_time))
		# A brief slip at clutch bite gives feedback without leaving a standing launch coasting.
		var bite := smoothstep(0.04, 0.24, launch_time) * 0.71
		var lock_up := smoothstep(0.20, 0.42, launch_time) * 0.29
		engagement *= bite + lock_up
		allowed_spin = lerpf(4.5, allowed_spin, smoothstep(0.24, 0.57, launch_time))
	# Limit continued power slip while preserving the initial breakaway on the rear axle.
	var power_slip := 0.0
	for wheel in drive_wheels:
		if wheel.has_tire_contact():
			power_slip = maxf(power_slip,wheel.spin_velocity_diff * signf(float(current_gear)))
	var turning := smoothstep(.10,.50,absf(steering_input)) * smoothstep(.7,5.0,speed)
	allowed_spin *= 1.0 - .27 * turning
	var ice := drive_wheels[0].surface_type == "Ice" or drive_wheels[1].surface_type == "Ice"
	var grip_target := lerpf(1.0, .26 if ice else .52, smoothstep(allowed_spin, allowed_spin + 2.3, power_slip))
	var correction_speed := 16.0 if grip_target < traction_limit else 4.2
	traction_limit = lerpf(traction_limit, grip_target, 1.0-exp(-delta*correction_speed))
	throttle_amount = minf(throttle_amount, traction_limit)
	# Disengage the clutch as the handbrake locks the driven wheels.
	clutch_amount = maxf(clutch_input, 1.0 - engagement)
	if not samara_drivetrain:
		clutch_amount = maxf(clutch_amount, smoothstep(.05,.55,handbrake_pull))
