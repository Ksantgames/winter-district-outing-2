extends Node3D

signal impacted(hit: Dictionary, direction: Vector3, damage: float)

const FX := preload("res://player/shot_fx.gd")
const TRACER := preload("res://player/art/tracer.gdshader")
const DISTORTION := preload("res://player/art/projectile_wake.gdshader")
const FLIGHT_SECONDS := 1.24
const PISTOL_SPEED := 104.
const PUMP_MIN_SPEED := 85.
const PUMP_MAX_SPEED := 96.
const CONTACT_MASK := 11 | 16 | 32

static var streak: QuadMesh
static var glint: ShaderMaterial
static var air: QuadMesh
static var wake_material: ShaderMaterial
static var point_mesh: QuadMesh
static var point_material: ShaderMaterial

var launch: Vector3
var direction: Vector3
var speed: float
var damage: float
var travelled := 0.0
var flight_left := FLIGHT_SECONDS
var impact_left := 0.0
var excluded: Array[RID]
var streak_weight := 1.0
var visual: MeshInstance3D
var wake: MeshInstance3D
var tip: MeshInstance3D

func setup(origin: Vector3, heading: Vector3, velocity: float, amount: float, owner_rid: RID,
		streak_intensity: float = 1.0) -> void:
	launch = origin
	direction = heading
	speed = velocity
	damage = amount
	excluded = [owner_rid]
	streak_weight = streak_intensity

func _ready() -> void:
	global_position = launch
	look_at(launch + direction, Vector3.FORWARD if absf(direction.y) > 0.97 else Vector3.UP)
	if streak_weight < .05 or DisplayServer.get_name() == "headless":
		return
	if not streak:
		streak = QuadMesh.new()
		streak.size = Vector2.ONE
		glint = ShaderMaterial.new()
		glint.shader = TRACER
		glint.render_priority = 1
		air = QuadMesh.new()
		air.size = Vector2(1.48,.29)
		wake_material = ShaderMaterial.new()
		wake_material.shader = DISTORTION
		wake_material.render_priority = -1
		point_mesh=QuadMesh.new()
		point_mesh.size=Vector2.ONE
		point_material=ShaderMaterial.new()
		point_material.shader=preload("res://player/art/tracer_tip.gdshader")
	visual = _mesh(streak,glint)
	visual.extra_cull_margin = 1.9
	visual.set_instance_shader_parameter(&"visibility",streak_weight)
	if streak_weight >= .94:
		tip=_mesh(point_mesh,point_material)
		wake = _mesh(air,wake_material)
		wake.position.z = .49
		wake.extra_cull_margin = 1.05

func _mesh(geometry: Mesh, finish: ShaderMaterial) -> MeshInstance3D:
	var trail := MeshInstance3D.new()
	trail.mesh = geometry
	trail.material_override = finish
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.hide()
	add_child(trail)
	return trail

static func impact_surface(hit: Dictionary) -> int:
	return FX.surface_for(hit)

static func trace_segment(world:World3D,origin:Vector3,end:Vector3,ignored:Array[RID]) -> Dictionary:
	var sweep:=PhysicsRayQueryParameters3D.create(origin,end,CONTACT_MASK,ignored)
	return world.direct_space_state.intersect_ray(sweep)

func _physics_process(delta: float) -> void:
	if impact_left > 0.0:
		impact_left -= delta
		if impact_left <= 0.0:
			queue_free()
		return
	flight_left -= delta
	if flight_left <= 0.0:
		queue_free()
		return
	var start := global_position
	var end := start + direction * speed * delta
	var hit := trace_segment(get_world_3d(),start,end,excluded)
	if not hit.is_empty():
		end = hit.position
		impact_left = .044
		if wake:
			wake.hide()
		if tip:
			tip.hide()
		FX.impact(get_parent(),hit,direction,impact_surface(hit))
		impacted.emit(hit, direction, damage)
	global_position = end
	if not visual:
		return
	travelled += start.distance_to(end)
	var span := clampf(travelled-.11, .003, lerpf(1.10,3.8,streak_weight))
	visual.position.z = span * 0.5
	visual.scale.z = span
	# The streak naturally collapses end-on. Its moving tip remains visible.
	var camera := get_viewport().get_camera_3d()
	var angle_weight := 1.0
	var distance := 4.
	if camera:
		var to_round := global_position-camera.global_position
		distance = to_round.length()
		angle_weight = smoothstep(.002,.047,to_round.normalized().cross(direction).length())
	visual.scale.x = clampf(distance*.0094,.029,.27)
	visual.visible = travelled > .23 and angle_weight > .02
	if visual.visible:
		visual.set_instance_shader_parameter(&"visibility",streak_weight*angle_weight)
	if tip and hit.is_empty() and camera:
		var visible_size:=clampf(distance*.009,.019,.285)
		tip.visible=travelled>.43
		tip.scale=Vector3.ONE*visible_size
	if wake and hit.is_empty():
		var intensity := smoothstep(1.16,2.05,travelled)*(1.0-smoothstep(14.0,28.0,travelled))
		wake.visible = intensity > .01
		if wake.visible:
			wake.set_instance_shader_parameter(&"wake_strength",intensity)
