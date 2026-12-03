extends VBoxContainer

const MousePreferences := preload("res://player/mouse_settings.gd")
@onready var _settings := get_node("/root/MouseSettings") as MousePreferences
var slider := HSlider.new()
var _readout := Label.new()

func _ready() -> void:
	var header := HBoxContainer.new()
	add_child(header)
	var label := Label.new()
	label.text = "Чувствительность мыши"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	header.add_child(_readout)
	slider.name = "MouseSensitivity"
	slider.min_value = MousePreferences.MIN_PERCENT
	slider.max_value = MousePreferences.MAX_PERCENT
	slider.step = 1.0
	slider.scrollable = false
	slider.tooltip_text = "Скорость обзора пешком, при прицеливании и за рулём. Исходная скорость — 100%."
	slider.value_changed.connect(func(value: float) -> void: _settings.percent = value)
	add_child(slider)
	_settings.sensitivity_changed.connect(_display)
	_display(_settings.percent)

func _display(percent: float) -> void:
	slider.set_value_no_signal(percent)
	_readout.text = "%d%%" % roundi(percent)
