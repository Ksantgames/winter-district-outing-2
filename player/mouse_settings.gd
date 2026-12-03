extends Node

signal sensitivity_changed(percent: float)

const PATH := "user://controls.cfg"
const MIN_PERCENT := 10.0
const MAX_PERCENT := 300.0
const DEFAULT_PERCENT := 100.0

var percent := DEFAULT_PERCENT:
	set(value):
		var bounded := clampf(roundf(value), MIN_PERCENT, MAX_PERCENT)
		if percent == bounded:
			return
		percent = bounded
		sensitivity_changed.emit(percent)
		_dirty = true
		_save_timer.start()

var _config := ConfigFile.new()
var _save_timer := Timer.new()
var _dirty := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.one_shot = true
	_save_timer.wait_time = .25
	add_child(_save_timer)
	_save_timer.timeout.connect(_save)
	if _config.load(PATH) == OK:
		var stored: Variant = _config.get_value("mouse","sensitivity_percent",DEFAULT_PERCENT)
		if (stored is float or stored is int) and is_finite(float(stored)):
			percent = float(stored)
			_dirty = false

func _save() -> void:
	if _dirty:
		_config.set_value("mouse","sensitivity_percent",percent)
		_dirty = _config.save(PATH) != OK
		if _dirty:
			push_warning("Не удалось сохранить чувствительность мыши.")

func _exit_tree() -> void:
	_save()
