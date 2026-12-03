@abstract
extends Node

signal full_night_changed(enabled: bool)

const SettingsPanel = preload("res://ui/graphics_panel.gd")
const CameraExposure = preload("res://world/bodycam_exposure.gd")
const CameraPreferences = preload("res://player/bodycam_preferences.gd")
const MousePreferences := preload("res://player/mouse_settings.gd")
const SECTION := "graphics"
const DISTANCE_RANGE_VERSION := 3
const PREVIOUS_DISTANCE_LIMITS := {1: 520.0, 2: 1040.0}
const DEFAULTS := {
	&"fog_density": 87.0, &"fog_diffusion": 61.0, &"view_distance": 360.0,
	&"time_of_day": 94.0, &"brightness": 0.0, &"contrast": 0.0, &"sharpness": 0.0,
	&"lens_strength": 100.0, &"aberration_strength": 100.0, &"indirect_light": 0.0,
	&"mount_motion": 100.0, &"sensor_noise": 100.0,
	&"stylization": 0.0, &"exposure": 0.0, &"grain": 0.0,
}
const PRESETS := {
	&"default": "Ночная дымка",
	&"clear": "Чёткая ночь",
	&"retro": "Плёнка PS1",
	&"custom": "Свой",
}
const PRESET_OVERRIDES := {
	&"default": {},
	&"clear": {
		&"fog_density": 59.0, &"view_distance": 440.0, &"time_of_day": 90.0,
	},
	&"retro": {
		&"fog_density": 89.0, &"fog_diffusion": 54.0, &"view_distance": 290.0,
		&"time_of_day": 95.0, &"stylization": 46.0, &"grain": 8.0,
	},
}

var panel := SettingsPanel.new()
var values: Dictionary = DEFAULTS.duplicate()
var preset_labels: Dictionary = PRESETS
var preset_overrides: Dictionary = PRESET_OVERRIDES
var storage_path := "user://district_graphics.cfg"
var full_night_available := false
var full_night := false
var preferred_distance := 0.0
var _environment: Environment
var _sensor: CameraAttributesPractical
var _sky: ShaderMaterial
var _grade := ShaderMaterial.new()
var _dusk: DirectionalLight3D
var _viewport: Viewport
var _cameras: Array[Camera3D]
var _player: CharacterBody3D
var _camera_dirty := false
var _save_timer := Timer.new()
var meter := preload("res://world/bodycam_meter.gd").new()

func initialize_profile(world: WorldEnvironment, walk_camera: Camera3D,
		drive_camera: Camera3D, night_route := false) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_environment = world.environment
	_viewport = walk_camera.get_viewport()
	CameraExposure.configure(world, _viewport, night_route)
	_sensor = world.camera_attributes as CameraAttributesPractical
	_cameras.assign([walk_camera, drive_camera])
	_player = walk_camera.get_parent_node_3d().get_parent_node_3d() as CharacterBody3D
	add_child(meter)
	meter.configure(_viewport, _grade)
	_load()
	values.merge(CameraPreferences.read(values), true)
	full_night_changed.emit(full_night)
	_apply_time()
	_apply_fog()
	_apply_grade()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.35
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)

func attach_panel(parent: Node) -> void:
	parent.add_child(panel)
	panel.configure(values, preset_labels, full_night_available, full_night)
	panel.setting_changed.connect(_change_setting)
	panel.preset_selected.connect(_select_preset)
	panel.full_night_toggled.connect(_set_full_night)
	panel.reset_requested.connect(_reset)
	panel.hide()

func _reset() -> void:
	var mouse_settings := get_node("/root/MouseSettings") as MousePreferences
	mouse_settings.percent = MousePreferences.DEFAULT_PERCENT
	if full_night:
		_set_full_night(false)
	for key: StringName in CameraPreferences.KEYS:
		values[key] = DEFAULTS[key]
	_camera_dirty = true
	_select_preset(&"default")

func _set_full_night(enabled: bool) -> void:
	if not full_night_available or full_night == enabled:
		return
	full_night = enabled
	panel.set_full_night(enabled)
	full_night_changed.emit(enabled)
	_apply_time()
	_save_timer.start()

func _change_setting(key: StringName, value: float) -> void:
	values[key] = value
	if key in CameraPreferences.KEYS:
		_camera_dirty = true
	values[&"preset"] = &"custom"
	panel.set_values(values)
	if key == &"time_of_day":
		_apply_time()
	elif key in [&"fog_density", &"fog_diffusion", &"view_distance"]:
		_apply_fog()
	else:
		_apply_grade()
	_save_timer.start()

func _select_preset(preset: StringName) -> void:
	if not preset_overrides.has(preset):
		return
	var previous := values
	values = DEFAULTS.duplicate()
	for key: StringName in CameraPreferences.KEYS:
		values[key] = previous[key]
	for option: Array in panel.extra_image_settings:
		values[option[0]] = previous[option[0]]
	values.merge(preset_overrides[preset], true)
	if preset == &"default" and preferred_distance > 0.0:
		values[&"view_distance"] = preferred_distance
	values[&"preset"] = preset
	panel.set_values(values)
	_apply_time()
	_apply_fog()
	_apply_grade()
	_save_timer.start()

func _load() -> void:
	values[&"preset"] = &"default"
	if preferred_distance > 0.0:
		values[&"view_distance"] = preferred_distance
	var config := ConfigFile.new()
	if config.load(storage_path) != OK:
		return
	full_night = full_night_available and config.get_value(SECTION, "full_night", false) == true
	var preset := StringName(str(config.get_value(SECTION, "preset", "custom")))
	var saved_preset := preset_overrides.has(preset)
	if saved_preset:
		values.merge(preset_overrides[preset], true)
		values[&"preset"] = preset
	var previous_limit: float = PREVIOUS_DISTANCE_LIMITS.get(
		config.get_value(SECTION, "distance_range", 1), -1.0)
	var adjustable: Array = panel.extra_image_settings
	if not saved_preset:
		adjustable = adjustable + SettingsPanel.ATMOSPHERE + SettingsPanel.IMAGE
	for definition: Array in adjustable:
		var key: StringName = definition[0]
		var stored: Variant = config.get_value(SECTION, key, values[key])
		if (stored is int or stored is float) and is_finite(float(stored)):
			if key == &"view_distance" and previous_limit > 0.0 and stored == previous_limit:
				stored = definition[3]
			values[key] = clampf(snappedf(float(stored), definition[4]), definition[2], definition[3])
	if not saved_preset:
		values[&"preset"] = &"custom"

func _save() -> void:
	var config := ConfigFile.new()
	config.load(storage_path)
	for key: StringName in values:
		if key not in CameraPreferences.KEYS:
			config.set_value(SECTION, key, values[key])
	if _camera_dirty:
		CameraPreferences.write(values)
		_camera_dirty = false
	config.set_value(SECTION, "distance_range", DISTANCE_RANGE_VERSION)
	if full_night_available:
		config.set_value(SECTION, "full_night", full_night)
	if config.save(storage_path) != OK:
		push_warning("Не удалось сохранить настройки графики.")

func flush() -> void:
	if not _save_timer.is_stopped():
		_save_timer.stop()
		_save()

@abstract func _apply_time() -> void
@abstract func _apply_fog() -> void

func _apply_grade() -> void:
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	if forward:
		var indirect := float(values[&"indirect_light"]) > 0.0
		_environment.sdfgi_cascades = 4
		_environment.sdfgi_min_cell_size = .32
		_environment.sdfgi_use_occlusion = true
		_environment.sdfgi_energy = .65
		_environment.sdfgi_read_sky_light = false
		_environment.sdfgi_enabled = indirect
		_environment.ssil_enabled = not indirect
	_grade.set_shader_parameter("brightness", 1.0 + float(values[&"brightness"]) / 100.0)
	_grade.set_shader_parameter("contrast", 1.0 + float(values[&"contrast"]) / 100.0)
	_grade.set_shader_parameter("exposure", values[&"exposure"])
	CameraPreferences.apply(_grade, _player, values)
	for key: StringName in [&"sharpness", &"stylization", &"grain"]:
		_grade.set_shader_parameter(key, float(values[key]) * (0.0035 if key == &"sharpness" else 0.01))
