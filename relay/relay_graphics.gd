extends "res://fiction/graphics_settings.gd"

const ROUTE_CAMERA_DEFAULTS := {&"field_of_view": 117.0, &"render_scale": 100.0}
var _forward := false
var _road_mix := 0.0
var _canopy := 0.0
var _window_quality: Dictionary = {}
var action_feed:=preload("res://relay/action_camera_feed.gd").new()
var route_time:=42.
var route_profile:="user://relay_graphics.cfg"
var forest_shading:=0.

func configure_route(world: WorldEnvironment, lens: ShaderMaterial, moon: DirectionalLight3D,
		walk_camera: Camera3D, drive_camera: Camera3D) -> void:
	storage_path = route_profile
	panel.extra_image_settings=SettingsPanel.ROUTE_IMAGE
	values.merge(ROUTE_CAMERA_DEFAULTS,true)
	preferred_distance = SettingsPanel.VIEW_DISTANCE_MAX
	full_night_available = true
	preset_labels = {&"default": "Зимние сумерки", &"clear": "Ясный закат", &"retro": "Плёнка PS1", &"custom": "Свой"}
	preset_overrides = PRESET_OVERRIDES.duplicate(true)
	preset_overrides[&"default"] = {&"time_of_day": route_time, &"fog_density": 53.0}
	preset_overrides[&"clear"] = {&"time_of_day": 14.0, &"fog_density": 34.0, &"view_distance": preferred_distance}
	values.merge(preset_overrides[&"default"], true)
	_environment = world.environment
	_sky = _environment.sky.sky_material as ShaderMaterial
	_dusk = moon
	_grade = lens
	_forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	var window := walk_camera.get_viewport()
	# Relay renders directly to the shared window; restore its quality when leaving the run.
	for key: StringName in [&"use_taa", &"screen_space_aa", &"msaa_3d", &"use_debanding",
			&"positional_shadow_atlas_size", &"anisotropic_filtering_level", &"scaling_3d_scale", &"scaling_3d_mode"]:
		_window_quality[key] = window.get(key)
	window.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	if _forward:
		window.positional_shadow_atlas_size = 4096
		_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		_environment.tonemap_agx_contrast = 1.15
		_environment.ssao_enabled = true
		_environment.ssil_enabled = true
		_environment.ssr_enabled = true
	meter.action_sensor = true
	initialize_profile(world, walk_camera, drive_camera, true)
	add_child(action_feed)
	action_feed.configure(window,lens,_player)

func _apply_grade() -> void:
	super._apply_grade()
	_player.set(&"field_of_view_degrees",float(values[&"field_of_view"]))
	_viewport.scaling_3d_scale=float(values[&"render_scale"])*.01
	action_feed.set_strength(float(values[&"lens_strength"])*.01)

func _reset() -> void:
	values.merge(ROUTE_CAMERA_DEFAULTS,true)
	super._reset()

func _exit_tree() -> void:
	flush()
	if is_instance_valid(_viewport):
		for key: StringName in _window_quality:
			_viewport.set(key, _window_quality[key])

func _twilight() -> float:
	return 0.0 if full_night else 1.0 - smoothstep(.10, .94, float(values[&"time_of_day"]) * .01)

func _apply_time() -> void:
	var dusk := _twilight()
	var tree_cover:=_canopy*forest_shading
	_environment.ambient_light_color = Color("#57677e").lerp(Color("#a9acc5").lerp(Color("#8598b5"),_canopy), dusk)
	_environment.ambient_light_energy = lerpf(.057, .31, dusk)*lerpf(1.,.66,_canopy)*lerpf(1.,.46,tree_cover)
	_environment.ambient_light_sky_contribution = lerpf(.025, .16, dusk)
	_environment.fog_light_energy = lerpf(.24, .61, dusk)
	_dusk.light_color = Color("#9badcc").lerp(Color("#ffc69e"), dusk)
	_dusk.light_energy = lerpf(.043, .72, dusk)*lerpf(1.,.50,_canopy)*lerpf(1.,.35,tree_cover)
	_dusk.light_specular = lerpf(.38,.24,dusk)
	# Only hand the shadow light over to the moon after the sunset disk has faded.
	# While the sun is visible, the same bearing drives shadows, sky and river glints.
	var sun_weight := smoothstep(.001, .026, dusk)
	var sun_direction := Vector3(.721, .136, -.679).normalized()
	_dusk.rotation = Vector3(lerpf(deg_to_rad(-28.), -asin(sun_direction.y), sun_weight),
		lerpf(deg_to_rad(-42.), atan2(sun_direction.x, sun_direction.z), sun_weight), 0.)
	_sensor.auto_exposure_scale = lerpf(.081, .25, dusk)*lerpf(1.,.69,tree_cover)
	_sensor.auto_exposure_speed = lerpf(1.15, 2.15, dusk)
	_sky.set_shader_parameter(&"dusk_amount", dusk)
	_update_scattering()

func set_road_weather(mix_value: float, canopy: float) -> void:
	if absf(canopy-_canopy)>.012:
		_canopy=canopy
		_road_mix=mix_value
		_apply_time()
		return
	if not is_equal_approx(_road_mix, mix_value):
		_road_mix = mix_value
		_update_scattering()

func _apply_fog() -> void:
	var distance := float(values[&"view_distance"])
	for camera in _cameras:
		camera.far = distance
	_update_scattering()

func _update_scattering() -> void:
	var density := float(values[&"fog_density"]) * .01
	var diffusion := float(values[&"fog_diffusion"]) * .01
	var distance := float(values[&"view_distance"])
	var dusk := _twilight()
	_environment.fog_enabled = density > 0.
	_environment.fog_density = density * lerpf(.55, .42, _road_mix)
	_environment.fog_depth_begin = distance * lerpf(.25, .085, diffusion)
	_environment.fog_depth_end = distance * lerpf(.76, 1.0, diffusion)
	_environment.fog_depth_curve = lerpf(1.45, .90, diffusion)
	var night_color := Color("#24303c").lerp(Color("#394553"), _road_mix)
	_environment.fog_light_color = night_color.lerp(Color("#aca4c0"), dusk)
	if _forward:
		_environment.volumetric_fog_enabled = density > 0.
		_environment.volumetric_fog_density = .0015 * density
		_environment.volumetric_fog_length = minf(distance, lerpf(53., 96., diffusion))
