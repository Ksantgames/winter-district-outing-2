extends SpotLight3D

const REST_TILT := Basis(Vector3.RIGHT, -5.5 * PI / 180.0)
const MAX_LAG := 9.0 * PI / 180.0
const AIM_RESPONSE := 18.0
const PROBE_INTERVAL := .05
const SURFACE_CLEARANCE := .14

@onready var _bounce: SpotLight3D = $SurfaceBounce
@onready var _beam_energy := light_energy
@onready var _spill_energy := $Spill.light_energy as float
var _observer: Camera3D
var _probe := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.FORWARD, 1 | 8 | 16)
var _aim := Quaternion.IDENTITY
var _tracking := false
var _snow: ShaderMaterial
var _probe_time := 0.0
var _near_gain := 1.0
var _near_goal := 1.0
var _reflected_energy := 0.0
var _compatibility := false

func _ready() -> void:
	set_physics_process(false)

func bind_observer(camera: Camera3D) -> void:
	_observer = camera
	_compatibility = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if _compatibility:
		# The 16-bit OpenGL atlas self-shadows distant surfaces in the long cone.
		camera.get_viewport().positional_shadow_atlas_16_bits = false

func bind_snow(material: ShaderMaterial) -> void:
	_snow = material
	_snow.set_shader_parameter(&"headlamp_active", visible)

func set_lit(enabled: bool) -> void:
	if visible == enabled:
		return
	visible = enabled
	_tracking = false
	_probe_time = 0.0
	_near_gain = .20
	_near_goal = _near_gain
	_bounce.hide()
	set_physics_process(enabled)
	if _snow:
		_snow.set_shader_parameter(&"headlamp_active", enabled)
	if enabled:
		follow_head(0.0)

func follow_head(delta: float) -> void:
	if not visible:
		return
	var mount_basis := get_parent_node_3d().global_basis.orthonormalized()
	var target := (mount_basis * REST_TILT).get_rotation_quaternion()
	if not _tracking:
		_aim = target
		_tracking = true
	else:
		var lag_angle := target.angle_to(_aim)
		if lag_angle > MAX_LAG:
			_aim = target.slerp(_aim, MAX_LAG / lag_angle)
		_aim = _aim.slerp(target, 1.0 - exp(-delta * AIM_RESPONSE)).normalized()
	global_basis = Basis(_aim)
	_near_gain = lerpf(_near_gain, _near_goal, 1.0 - exp(-delta * 14.0))
	light_energy = _beam_energy * _near_gain
	$Spill.light_energy = _spill_energy * lerpf(.48, 1.0, _near_gain)
	if _bounce.visible:
		_bounce.light_energy = lerpf(_bounce.light_energy, _reflected_energy, 1.0 - exp(-delta * AIM_RESPONSE))
	if _snow:
		_snow.set_shader_parameter(&"headlamp_origin", global_position)
		_snow.set_shader_parameter(&"headlamp_direction", -global_basis.z)

func _physics_process(delta: float) -> void:
	if get_tree().paused or not is_instance_valid(_observer):
		return
	_probe_time -= delta
	if _probe_time > 0.0:
		return
	_probe_time += PROBE_INTERVAL
	var space := get_world_3d().direct_space_state
	var axis := -global_basis.z
	_probe.from = global_position
	_probe.to = _probe.from + axis * spot_range
	var hit := space.intersect_ray(_probe)
	if hit.is_empty():
		_near_goal = 1.0
		if _compatibility:
			shadow_bias = .40
		_bounce.hide()
		return
	var normal: Vector3 = hit.normal
	var surface: Vector3 = hit.position
	var distance := global_position.distance_to(surface)
	if _compatibility:
		shadow_bias = lerpf(.045, .53, smoothstep(17.0, 61.0, distance))
	_near_goal = lerpf(.20, 1.0, smoothstep(1.4, 6.8, distance)) \
		* lerpf(.30, 1.0, smoothstep(.35, 1.4, distance))
	var facing := normal.dot(-axis)
	if facing <= .055:
		_bounce.hide()
		return
	var tint := _surface_tint(hit.collider as Node)
	var source_energy := _beam_energy * _near_goal * _incident_gain(distance)
	var reflected := minf(source_energy * sqrt(facing) * tint.a * .53, 1.50)
	if reflected < .065:
		_bounce.hide()
		return
	var origin := surface + normal * SURFACE_CLEARANCE
	_probe.from = _observer.global_position
	_probe.to = origin
	if not space.intersect_ray(_probe).is_empty():
		_bounce.hide()
		return
	if not _bounce.visible or _bounce.global_position.distance_squared_to(origin) > .81:
		_bounce.light_energy = 0.0
	var up := Vector3.FORWARD if absf(normal.y) > .94 else Vector3.UP
	_bounce.look_at_from_position(origin, origin + normal, up)
	_bounce.light_color = Color(tint.r, tint.g, tint.b)
	_reflected_energy = reflected
	_bounce.show()

func _incident_gain(distance: float) -> float:
	var cutoff := maxf(1.0 - pow(distance / spot_range, 4.0), 0.0)
	return cutoff * cutoff * pow(maxf(distance, .16), -spot_attenuation)

func _surface_tint(body: Node) -> Color:
	if body == null:
		return Color(.88,.82,.74,.36)
	if body.is_in_group("Road"):
		return Color(.66,.75,.85,.24)
	var title := String(body.name).to_lower()
	if body.is_in_group("snow_surface") or "snow" in title:
		return Color(.85,.93,1.0,.78)
	if "vehicle" in title or "fence" in title or "gate" in title or "rail" in title or "steel" in title:
		return Color(.77,.82,.86,.30)
	return Color(.88,.82,.74,.36)
