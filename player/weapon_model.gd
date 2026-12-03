@abstract
extends Node3D

const State = preload("res://player/weapon_state.gd")
const Profile = preload("res://player/weapon_profile.gd")
const FLASH := preload("res://player/art/muzzle_flash.tscn")
const VIEWMODEL_LAYER := 1 << 4

var models: Array[Node3D] = []
var muzzles: Array[Marker3D] = []
var flashes: Array[Node3D] = []
var flash_scale: Array[Vector3] = []
var slot := 0
var flash_remaining := 0.0
var flash_duration := .052
var flash_light: OmniLight3D
var flash_beam: SpotLight3D

@abstract func configure(profiles: Array[Profile]) -> void
@abstract func ejection_port() -> Node3D
@abstract func animate(state: State, delta: float) -> void

func _attach_flash(tip: Node3D) -> void:
	var burst := tip.get_node_or_null("Flash") as Node3D
	if not burst:
		burst = FLASH.instantiate() as Node3D
		tip.add_child(burst)
	if burst is GeometryInstance3D:
		burst.layers = VIEWMODEL_LAYER
	flashes.append(burst)
	flash_scale.append(burst.scale)

func _configure_flash_lights() -> void:
	flash_light = OmniLight3D.new()
	flash_beam = SpotLight3D.new()
	add_child(flash_light)
	add_child(flash_beam)
	for lamp: Light3D in [flash_light, flash_beam]:
		lamp.top_level = true
		lamp.hide()
	flash_light.light_color = Color(1.0, 0.63, 0.34)
	flash_light.omni_attenuation = 1.25
	flash_light.light_volumetric_fog_energy = .11
	flash_beam.light_color = Color(1.0, .77, .47)
	flash_beam.spot_angle = 48.0
	flash_beam.spot_angle_attenuation = 2.0
	flash_beam.spot_attenuation = 1.30
	flash_beam.light_volumetric_fog_energy = .21
	flash_beam.shadow_enabled = true
	flash_beam.shadow_bias = .03

func equip(index: int) -> void:
	slot = index
	flash_remaining = 0.0
	for i in models.size():
		models[i].visible = i == slot
		flashes[i].hide()
	flash_light.hide()
	flash_beam.hide()

func flash(origin: Vector3, direction: Vector3) -> void:
	var pump:=slot == 1
	flash_duration = .064 if pump else .052
	flash_remaining = flash_duration
	flashes[slot].rotation.z += 1.91
	flashes[slot].scale = flash_scale[slot]*(1.65 if pump else 1.17)
	flashes[slot].show()
	var start := origin + direction*.04
	flash_light.global_position = start
	flash_beam.global_position = start
	flash_beam.look_at(start + direction, Vector3.FORWARD if absf(direction.y) > .97 else Vector3.UP)
	flash_light.omni_range = 4.2 if pump else 3.4
	flash_beam.spot_range = 7.5 if pump else 6.0
	_flash_lighting(1.0)

func _flash_lighting(life: float) -> void:
	flash_light.visible = life > 0.0
	flash_beam.visible = life > 0.0
	var pulse := life * life
	var pump:=slot == 1
	flash_light.light_energy = (5.5 if pump else 3.8)*pulse
	flash_beam.light_energy = (14.5 if pump else 9.8)*pulse

func _advance_flash(delta: float) -> void:
	flash_remaining -= delta
	flashes[slot].visible = flash_remaining > 0.0
	if flash_light.visible or flash_remaining > 0.0:
		var life := clampf(flash_remaining/flash_duration, 0.0,1.0)
		_flash_lighting(life)
		var pump:=slot == 1
		flashes[slot].scale = flash_scale[slot]*lerpf(.70, 1.65 if pump else 1.17, life)
