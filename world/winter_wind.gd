extends Node3D

# Time between fronts and the ground-level wind vector (east, south), in m/s.
const INTERVALS := [7.8, 6.4, 9.3, 7.1]
const FRONTS := [Vector2(2.9, -0.75), Vector2(-3.7, 0.9), Vector2(1.8, 2.6), Vector2(-2.8, -2.0)]
const GUST_DURATION := 1.45
const MAX_SNOW_ROOFS := 16
const WIND_AUDIO := preload("res://audio/wind.wav")
const DISTANT_AUDIO := preload("res://audio/winter_air.wav")
@export_range(200, 16000, 100) var flake_count := 4800
@export_range(0.2, 2.0, 0.05) var flake_visibility := 1.0
@export_range(25.0, 90.0) var emitter_span := 34.0
@export var lit_lamps: PackedVector3Array
@export var snow_shelter: AABB

@onready var flakes: GPUParticles3D = $Flakes
var wind: Vector2 = FRONTS[0]
var front := 0
var elapsed := 0.0
var gust_time := GUST_DURATION
var gust_strength := 0.0
var observer: Node3D
var streak_material: ShaderMaterial
var wind_audio: AudioStreamPlayer
var distant_audio: AudioStreamPlayer
var roofs: Array[AABB] = []
var vehicle_lights_on := false
var acoustic_cover := 0.

func _ready() -> void:
	if flakes.amount != flake_count:
		flakes.amount = flake_count
	flakes.process_material = flakes.process_material.duplicate()
	(flakes.process_material as ShaderMaterial).set_shader_parameter("emitter_span", emitter_span)
	var crystal := flakes.draw_pass_1.duplicate() as QuadMesh
	streak_material = crystal.material.duplicate()
	streak_material.set_shader_parameter("snow_strength", flake_visibility)
	if snow_shelter.has_volume():
		streak_material.set_shader_parameter("shelter_enabled", true)
		streak_material.set_shader_parameter("shelter_start", snow_shelter.position)
		streak_material.set_shader_parameter("shelter_end", snow_shelter.end)
	set_weather_regions(lit_lamps, PackedVector3Array(), PackedVector3Array())
	crystal.material = streak_material
	flakes.draw_pass_1 = crystal
	wind_audio = _ambience(WIND_AUDIO, -24.0)
	distant_audio = _ambience(DISTANT_AUDIO, -32.0)
	_update_origin()

func set_weather_regions(lamps: PackedVector3Array, minima: PackedVector3Array, maxima: PackedVector3Array,
		colors := PackedColorArray()) -> void:
	roofs.clear()
	for i in mini(minima.size(),maxima.size()):
		roofs.append(AABB(minima[i],maxima[i]-minima[i]))
	var padded_lamps := lamps.duplicate()
	padded_lamps.resize(12)
	var packed_colors := PackedVector3Array()
	for index in 12:
		var tint := colors[index] if index < colors.size() else Color("#ffe4c6")
		packed_colors.append(Vector3(tint.r, tint.g, tint.b))
	streak_material.set_shader_parameter("lamp_colors", packed_colors)
	var padded_minima := minima.duplicate()
	var padded_maxima := maxima.duplicate()
	padded_minima.resize(MAX_SNOW_ROOFS)
	padded_maxima.resize(MAX_SNOW_ROOFS)
	streak_material.set_shader_parameter("lit_lamps", padded_lamps)
	streak_material.set_shader_parameter("lit_lamp_count", mini(lamps.size(), 12))
	streak_material.set_shader_parameter("roof_minima", padded_minima)
	streak_material.set_shader_parameter("roof_maxima", padded_maxima)
	streak_material.set_shader_parameter("roof_count", mini(MAX_SNOW_ROOFS, mini(minima.size(), maxima.size())))

func configure_ground_flow(samples:ImageTexture, origin:=Vector2(-222.,-162.)) -> void:
	var motion:=flakes.process_material as ShaderMaterial
	motion.set_shader_parameter(&"ground_grid",samples)
	motion.set_shader_parameter(&"ground_origin",origin)
	motion.set_shader_parameter(&"follow_terrain",true)
	motion.set_shader_parameter(&"powder_fraction",.18)
	streak_material.set_shader_parameter(&"ground_flow",true)
	streak_material.set_shader_parameter(&"powder_fraction",.18)

func set_acoustic_cover(cover:float) -> void:
	acoustic_cover=clampf(cover,0.,1.)

func set_ground_lighting(sources:Array[OmniLight3D],daylight:float) -> void:
	if roofs.size()>MAX_SNOW_ROOFS and is_instance_valid(observer):
		var at:=observer.global_position
		roofs.sort_custom(func(a:AABB,b:AABB)->bool:
			return at.distance_squared_to(at.clamp(a.position,a.end))<at.distance_squared_to(at.clamp(b.position,b.end)))
		var starts:=PackedVector3Array()
		var ends:=PackedVector3Array()
		for i in MAX_SNOW_ROOFS:
			starts.append(roofs[i].position)
			ends.append(roofs[i].end)
		streak_material.set_shader_parameter(&"roof_minima",starts)
		streak_material.set_shader_parameter(&"roof_maxima",ends)
	var positions:=PackedVector3Array()
	var tints:=PackedVector3Array()
	var power:=PackedFloat32Array()
	var ranges:=PackedFloat32Array()
	positions.resize(12); tints.resize(12); power.resize(12); ranges.resize(12)
	for i in sources.size():
		var light:=sources[i]
		var c:=light.light_color.srgb_to_linear()
		positions[i]=light.global_position
		tints[i]=Vector3(c.r,c.g,c.b)
		power[i]=clampf(light.light_energy,0.,4.)
		ranges[i]=light.omni_range
	streak_material.set_shader_parameter(&"lit_lamp_count",sources.size())
	streak_material.set_shader_parameter(&"lit_lamps",positions)
	streak_material.set_shader_parameter(&"lamp_colors",tints)
	streak_material.set_shader_parameter(&"local_power",power)
	streak_material.set_shader_parameter(&"local_radius",ranges)
	streak_material.set_shader_parameter(&"daylight",daylight)

func set_vehicle_snow_lights(beams:Array[SpotLight3D]) -> void:
	var enabled:=not beams.is_empty() and beams[0].is_visible_in_tree() and beams[0].light_energy>.01
	if enabled != vehicle_lights_on:
		vehicle_lights_on=enabled
		streak_material.set_shader_parameter(&"vehicle_beams",enabled)
	if not enabled: return
	streak_material.set_shader_parameter(&"beam_sources",PackedVector3Array([beams[0].global_position,beams[1].global_position]))
	streak_material.set_shader_parameter(&"beam_axis",-beams[0].global_basis.z.normalized())
	streak_material.set_shader_parameter(&"beam_shape",Vector3(cos(deg_to_rad(beams[0].spot_angle)),beams[0].spot_range,beams[0].light_energy))
	var tint:=beams[0].light_color.srgb_to_linear()
	streak_material.set_shader_parameter(&"beam_tint",Vector3(tint.r,tint.g,tint.b))

func _physics_process(delta: float) -> void:
	elapsed += delta
	if elapsed >= INTERVALS[front]:
		elapsed -= float(INTERVALS[front])
		front = (front+1) % FRONTS.size()
		gust_time = 0.0
	gust_time = minf(gust_time + delta, GUST_DURATION)
	gust_strength = smoothstep(0.0, .27, gust_time) * (1.0-smoothstep(.67, GUST_DURATION, gust_time))
	var desired: Vector2 = FRONTS[front] * lerpf(1.0, 2.85, gust_strength)
	wind = wind.lerp(desired, 1.0-exp(-delta*6.8))
	var motion := flakes.process_material as ShaderMaterial
	motion.set_shader_parameter("wind_velocity", wind)
	motion.set_shader_parameter("gust_strength", gust_strength)
	streak_material.set_shader_parameter("wind_velocity", wind)
	streak_material.set_shader_parameter("gust_strength", gust_strength)
	var hearing := 1.0-exp(-delta*4.5)
	var near_wind := lerpf(-26.0,-16.5,gust_strength)
	if is_instance_valid(observer) and snow_shelter.has_point(observer.global_position):
		near_wind -= 12.0
	near_wind-=15.*acoustic_cover
	wind_audio.volume_db = lerpf(wind_audio.volume_db, near_wind, hearing)
	wind_audio.pitch_scale = lerpf(wind_audio.pitch_scale, .92+gust_strength*.14, hearing)
	distant_audio.volume_db=lerpf(distant_audio.volume_db,-32.-12.*acoustic_cover,hearing)
	_update_origin()

func _ambience(sample: AudioStreamWAV, level: float) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	var loop := sample.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(sample.get_length()*sample.mix_rate)
	audio.stream = loop
	audio.volume_db = level
	add_child(audio)
	audio.play()
	return audio

func _update_origin() -> void:
	if not is_instance_valid(observer):
		observer = get_tree().get_first_node_in_group("player") as Node3D
	if observer:
		var at := observer.global_position
		# Spawn upwind of the camera. Individual flakes keep their world positions.
		flakes.global_position = Vector3(at.x-wind.x*.82, at.y-.25, at.z-wind.y*.82)
