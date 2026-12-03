extends RefCounted

const PATH := "user://bodycam_camera.cfg"
const KEYS := [&"lens_strength", &"aberration_strength", &"sensor_noise", &"mount_motion"]

static func read(local_defaults: Dictionary = {}) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		config.load("user://district_graphics.cfg")
	var result := {}
	for key: StringName in KEYS:
		var fallback: float = local_defaults.get(key, 100.0)
		var value: Variant = config.get_value("graphics", key, fallback)
		result[key] = clampf(float(value), 0.0, 100.0) if (value is float or value is int) and is_finite(float(value)) else fallback
	return result

static func write(values: Dictionary) -> void:
	var config := ConfigFile.new()
	for key: StringName in KEYS:
		config.set_value("graphics", key, values[key])
	if config.save(PATH) != OK:
		push_warning("Не удалось сохранить настройки камеры.")

static func apply(material: ShaderMaterial, player: CharacterBody3D, values: Dictionary) -> void:
	for key: StringName in [&"lens_strength", &"aberration_strength", &"sensor_noise"]:
		material.set_shader_parameter(key, float(values[key]) * 0.01)
	player.set(&"mount_motion", float(values[&"mount_motion"]) * 0.01)
