extends PanelContainer

signal setting_changed(key: StringName, value: float)
signal preset_selected(key: StringName)
signal full_night_toggled(enabled: bool)
signal reset_requested
signal close_requested

const PAPER := Color("#f2efe2")
const MUTED := Color("#b7c4bf")
const AMBER := Color("#f7be68")
const MINT := Color("#9bd5c2")
const LINE := Color("#385052")
const VIEW_DISTANCE_MAX := 1650.0
const ATMOSPHERE := [
	[&"fog_density", "Плотность тумана", 0.0, 100.0, 1.0, "%", "Насколько густой будет дальняя дымка. При 0% туман выключен."],
	[&"fog_diffusion", "Рассеивание тумана", 0.0, 100.0, 1.0, "%", "Чем выше значение, тем мягче переход от ясного переднего плана к дымке."],
	[&"view_distance", "Дальность прорисовки", 85.0, VIEW_DISTANCE_MAX, 5.0, " м", "Дальность камеры. Чтобы лучше видеть дальние холмы, уменьшите плотность тумана."],
	[&"time_of_day", "Время суток", 0.0, 100.0, 1.0, "%", "От светлых сумерек до глубокой ночи."],
]
const IMAGE := [
	[&"lens_strength", "Радиальная дисторсия", 0.0, 100.0, 1.0, "%", "Изгиб прямых линий у периферии изображения."],
	[&"aberration_strength", "Цветная кайма", 0.0, 100.0, 1.0, "%", "Расхождение каналов у края объектива."],
	[&"sensor_noise", "Шум матрицы", 0.0, 100.0, 1.0, "%", "Зернистость тёмных деталей на нательной камере."],
	[&"mount_motion", "Покачивание камеры", 0.0, 100.0, 1.0, "%", "Смещение камеры от шага и инерции крепления."],
	[&"indirect_light", "Отражённый свет SDFGI", 0.0, 1.0, 1.0, "", "Для Forward+. 0 — экранный непрямой свет, 1 — освещение от статического окружения."],
	[&"brightness", "Яркость", -30.0, 30.0, 1.0, "%", "Осветляет или затемняет изображение."],
	[&"contrast", "Контраст", -35.0, 45.0, 1.0, "%", "Меняет разницу между тёмными и светлыми участками."],
	[&"sharpness", "Чёткость", 0.0, 100.0, 1.0, "%", "Подчёркивает границы деталей в игровом кадре."],
	[&"stylization", "Стилизация PS1", 0.0, 100.0, 1.0, "%", "Интенсивность палитры и пиксельного узора."],
	[&"exposure", "Экспозиция", -2.0, 2.0, 0.1, " EV", "Компенсация экспозиции в ступенях."],
	[&"grain", "Зерно", 0.0, 100.0, 1.0, "%", "Интенсивность экранного шума."],
]
const ROUTE_IMAGE := [
	[&"field_of_view", "Поле зрения в 16:9", 100.0, 122.0, 1.0, "°", "Горизонтальный угол камеры в обычной стойке и за рулём."],
	[&"render_scale", "Масштаб 3D", 50.0, 100.0, 5.0, "%", "Внутреннее разрешение мира, рук и автомобиля. HUD остаётся в разрешении окна."],
]
var extra_image_settings: Array = []

var _preset := OptionButton.new()
var _full_night := CheckButton.new()
var _preset_keys: Array[StringName] = []
var _sliders: Dictionary[StringName, HSlider] = {}
var _values: Dictionary[StringName, Label] = {}
var _units: Dictionary[StringName, String] = {}
var _mono := SystemFont.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_mono.font_names = PackedStringArray(["IBM Plex Mono", "Consolas", "DejaVu Sans Mono"])
	theme = _make_theme()
	add_theme_stylebox_override("panel", _box(Color(0.045, 0.081, 0.089, 0.97), LINE, 1))
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	get_viewport().size_changed.connect(_resize_to_view)
	_resize_to_view()

	var margins := MarginContainer.new()
	for side in [&"left", &"right", &"top", &"bottom"]:
		margins.add_theme_constant_override("margin_" + side, 16)
	add_child(margins)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 11)
	margins.add_child(body)

	var header := HBoxContainer.new()
	body.add_child(header)
	var title := _label("Графика", 24, PAPER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := _button("Закрыть")
	close.tooltip_text = "Закрыть панель (F2 или F12)"
	close.pressed.connect(close_requested.emit)
	header.add_child(close)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 12)
	body.add_child(preset_row)
	preset_row.add_child(_label("Режим", 14, MUTED))
	_preset.custom_minimum_size.y = 34
	_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_preset.tooltip_text = "Применить готовый набор параметров."
	_preset.item_selected.connect(_select_preset)
	preset_row.add_child(_preset)
	_full_night.text = "Полная ночь"
	_full_night.tooltip_text = "Редкие яркие фонари, тёплые окна и северное сияние. T включает налобный фонарь."
	_full_night.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_full_night.toggled.connect(full_night_toggled.emit)
	_full_night.hide()
	body.add_child(_full_night)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	body.add_child(scroll)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 6)
	scroll.add_child(controls)
	controls.add_child(preload("res://ui/mouse_sensitivity_control.gd").new())
	_add_section(controls, "Атмосфера", ATMOSPHERE)
	_add_section(controls, "Изображение", extra_image_settings + IMAGE)

	var reset := _button("Сбросить настройки")
	reset.custom_minimum_size.y = 34
	reset.tooltip_text = "Вернуть настройки режима по умолчанию."
	reset.pressed.connect(reset_requested.emit)
	body.add_child(reset)

func configure(settings: Dictionary, presets: Dictionary, night_available := false, night_enabled := false) -> void:
	_preset.clear()
	_preset_keys.clear()
	for id: Variant in presets:
		var key := StringName(id)
		_preset_keys.append(key)
		_preset.add_item(String(presets[id]))
		if key == &"custom":
			_preset.set_item_disabled(_preset.item_count - 1, true)
	set_values(settings)
	_full_night.visible = night_available
	set_full_night(night_enabled)

func set_full_night(enabled: bool) -> void:
	_full_night.set_pressed_no_signal(enabled)
	_sliders[&"time_of_day"].editable = not enabled

func set_values(settings: Dictionary) -> void:
	for key: StringName in _sliders:
		var slider := _sliders[key]
		slider.set_value_no_signal(float(settings.get(key, slider.value)))
		_update_readout(key, slider.value)
	var index := _preset_keys.find(StringName(settings.get("preset", "default")))
	if index >= 0:
		_preset.select(index)

func _resize_to_view() -> void:
	var width := get_viewport_rect().size.x
	var margin := clampf(width * 0.017, 8.0, 22.0)
	var panel_width := minf(clampf(width * 0.29, 305.0, 390.0), width - margin * 2.0)
	offset_left = -panel_width - margin
	offset_right = -margin
	offset_top = margin
	offset_bottom = -margin

func _add_section(parent: VBoxContainer, title: String, settings: Array) -> void:
	var caption := _label(title, 15, AMBER)
	caption.custom_minimum_size.y = 24
	parent.add_child(caption)
	for setting: Array in settings:
		_add_slider(parent, setting)

func _add_slider(parent: VBoxContainer, setting: Array) -> void:
	var key: StringName = setting[0]
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	parent.add_child(row)
	var header := HBoxContainer.new()
	row.add_child(header)
	var label := _label(setting[1], 14, PAPER)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	var value := _label("", 13, MINT)
	value.add_theme_font_override("font", _mono)
	header.add_child(value)

	var slider := HSlider.new()
	slider.name = String(key)
	slider.min_value = float(setting[2])
	slider.max_value = float(setting[3])
	slider.step = float(setting[4])
	slider.custom_minimum_size.y = 17
	slider.scrollable = false
	slider.tooltip_text = setting[6]
	slider.value_changed.connect(_change_setting.bind(key))
	row.add_child(slider)
	_sliders[key] = slider
	_values[key] = value
	_units[key] = setting[5]

func _select_preset(index: int) -> void:
	preset_selected.emit(_preset_keys[index])

func _change_setting(value: float, key: StringName) -> void:
	_update_readout(key, value)
	setting_changed.emit(key, value)

func _update_readout(key: StringName, value: float) -> void:
	var unit := _units[key]
	var number := "%+.1f" % value if key == &"exposure" else str(roundi(value))
	_values[key].text = number + unit

func _label(caption: String, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	return label

func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button

func _make_theme() -> Theme:
	var style := Theme.new()
	var sans := SystemFont.new()
	sans.font_names = PackedStringArray(["Inter", "Segoe UI", "Noto Sans"])
	style.default_font = sans
	style.default_font_size = 14
	for type in [&"Button", &"OptionButton"]:
		style.set_color("font_color", type, PAPER)
		style.set_color("font_hover_color", type, PAPER)
		style.set_color("font_pressed_color", type, AMBER)
		style.set_color("font_focus_color", type, PAPER)
		style.set_stylebox("normal", type, _box(Color("#172a2d"), LINE, 1, 8))
		style.set_stylebox("hover", type, _box(Color("#203b3d"), MINT, 1, 8))
		style.set_stylebox("pressed", type, _box(Color("#1c3537"), AMBER, 1, 8))
		style.set_stylebox("focus", type, _box(Color.TRANSPARENT, AMBER, 2))
	style.set_stylebox("panel", "PopupMenu", _box(Color("#142528"), LINE, 1, 6))
	style.set_stylebox("hover", "PopupMenu", _box(Color("#294344"), MINT, 1, 6))
	style.set_color("font_color", "PopupMenu", PAPER)
	style.set_color("font_hover_color", "PopupMenu", PAPER)
	style.set_color("font_disabled_color", "PopupMenu", MUTED)
	style.set_stylebox("slider", "HSlider", _box(LINE, Color.TRANSPARENT, 0, 0, 2))
	style.set_stylebox("grabber_area", "HSlider", _box(MINT, Color.TRANSPARENT, 0, 0, 2))
	style.set_stylebox("grabber_area_highlight", "HSlider", _box(AMBER, Color.TRANSPARENT, 0, 0, 2))
	style.set_icon("grabber", "HSlider", _thumb(MINT))
	style.set_icon("grabber_highlight", "HSlider", _thumb(AMBER))
	return style

func _box(fill: Color, border: Color, stroke: int, horizontal_padding := 0, vertical_padding := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(stroke)
	box.content_margin_left = horizontal_padding
	box.content_margin_right = horizontal_padding
	box.content_margin_top = vertical_padding
	box.content_margin_bottom = vertical_padding
	return box

func _thumb(color: Color) -> ImageTexture:
	var thumb := Image.create_empty(9, 14, false, Image.FORMAT_RGBA8)
	thumb.fill(color)
	thumb.fill_rect(Rect2i(2, 2, 5, 10), Color("#213536"))
	return ImageTexture.create_from_image(thumb)
