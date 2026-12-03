extends Control

const CITY2 := "res://city2/raid.tscn"
const COVER := "res://ui/art/winter_district_cover.webp"
const Look := preload("res://ui/demo_theme.gd")

var body := Look.font(["Segoe UI", "Inter", "Noto Sans"])
var heading := Look.font(["Bahnschrift", "DIN Alternate", "Segoe UI"], 750)
var mono := Look.font(["Consolas", "IBM Plex Mono", "Noto Sans Mono"])
var content := VBoxContainer.new()
var help := VBoxContainer.new()
var start_button: Button
var help_button: Button
var back_button: Button
var message: Label
var progress := ProgressBar.new()
var launching := false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var backdrop := TextureRect.new()
	backdrop.texture = load(COVER) as Texture2D if ResourceLoader.exists(COVER) else null
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.0,.32,.69,1.0])
	shade.gradient.colors = PackedColorArray([Color("#080f14"), Color(.03,.055,.077,.92),
		Color(.03,.05,.07,.20), Color(.03,.05,.07,.03)])
	shade.width = 384
	shade.height = 16
	shade.fill_to = Vector2.RIGHT
	var scrim := TextureRect.new()
	scrim.texture = shade
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(content)
	add_child(help)
	content.add_theme_constant_override("separation", 9)
	help.add_theme_constant_override("separation", 13)
	_build_home()
	_build_help()
	help.hide()
	resized.connect(_reflow)
	_reflow()
	start_button.grab_focus()
func _build_home() -> void:
	var nameplate := _label(content, "ЗИМНИЙ\nРАЙОН", heading, 72, Look.TEXT)
	nameplate.add_theme_constant_override("line_spacing", -11)
	var rule := ColorRect.new()
	rule.color = Look.GOLD
	rule.custom_minimum_size = Vector2(58,3)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(rule)
	var brief := _label(content, "Вылазка 2.0. Выезжайте из ГСК «Север» за аккумулятором. После спуска в город ищите ТЦ «Маяк».", body, 19, Look.MUTED)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_space(content, 13)
	start_button = _button(content, "Начать вылазку", true, _launch)
	help_button = _button(content, "Управление", false, _show_help.bind(true))
	_button(content, "Выйти", false, get_tree().quit)
	message = _label(content, "Загрузка района…", body, 15, Look.MUTED)
	message.hide()
	progress.custom_minimum_size.y = 3.0
	progress.add_theme_stylebox_override("background", Look.surface(Look.BACK, Look.BORDER, 1))
	progress.add_theme_stylebox_override("fill", Look.surface(Look.GOLD, Look.GOLD, 0))
	progress.indeterminate = true
	progress.show_percentage = false
	content.add_child(progress)
	progress.hide()

func _build_help() -> void:
	_label(help, "Как играть", heading, 40, Look.TEXT)
	help.add_child(preload("res://ui/mouse_sensitivity_control.gd").new())
	_help_section("ПЕШКОМ", "WASD — движение, Shift — бег, Ctrl — присесть\nЛКМ — огонь, ПКМ — прицел, R — перезарядка\nQ / E — наклон, G — лазер, T — фонарь, 1 / 2 — оружие. ПКМ включает и выключает прицел, F — взять груз или открыть путевой лист у доски.")
	_help_section("ЗА РУЛЁМ", "F — сесть или выйти. W — держать передачу до 2500 об/мин. W + Shift — газ в пол и разгон с повышением передачи.\nS — тормоз / задний ход, C / X — переключить вручную.\nH / L — фары, пробел — ручник.")
	_help_section("ОРИЕНТИРОВАНИЕ", "M — карта, F2 / F12 — графика, Esc — пауза")
	_space(help, 7)
	back_button = _button(help, "Назад", true, _show_help.bind(false))

func _help_section(title: String, controls: String) -> void:
	_label(help, title, mono, 13, Look.GOLD)
	var notes := _label(help, controls, body, 17, Look.TEXT)
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _reflow() -> void:
	var margin := clampf(size.x * .076, 30.0, 126.0)
	var column_width := minf(418.0, size.x - margin*2.0)
	var cover_height := maxf(content.get_combined_minimum_size().y, 430.0)
	var help_height := maxf(help.get_combined_minimum_size().y, 354.0)
	content.position = Vector2(margin, maxf(19.0, (size.y-cover_height)*.48))
	content.size = Vector2(column_width, cover_height)
	help.position = Vector2(margin, maxf(19.0, (size.y-help_height)*.48))
	help.size = Vector2(column_width, help_height)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and help.visible:
		_show_help(false)
		get_viewport().set_input_as_handled()

func _show_help(open: bool) -> void:
	help.visible = open
	content.visible = not open
	(back_button if open else help_button).grab_focus()

func _launch() -> void:
	if launching:
		return
	launching = true
	message.text = "Загрузка вылазки…"
	message.show()
	progress.show()
	await get_tree().process_frame
	await get_tree().process_frame
	if get_tree().change_scene_to_file(CITY2) != OK:
		launching = false
		progress.hide()
		message.text = "Не удалось открыть сцену. Попробуйте ещё раз."

func _label(parent: VBoxContainer, value: String, face: Font, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _space(parent: VBoxContainer, height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gap)

func _button(parent: VBoxContainer, title: String, primary: bool, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 49 if primary else 43
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Look.menu_button(button, primary, heading)
	parent.add_child(button)
	button.pressed.connect(callback)
	return button
