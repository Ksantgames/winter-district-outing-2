extends CanvasLayer
signal resume_requested
signal load_requested
signal restart_requested
signal menu_requested
signal graphics_requested
const Look:=preload("res://ui/demo_theme.gd")
var tip:=Label.new()
var prompt:=Label.new()
var vitals:=Label.new()
var drive:=Label.new()
var overlay:=ColorRect.new()
var heading:=Label.new()
var resume:=Button.new()
var restore:=Button.new()
var graphics_button:=Button.new()
var graphics_open := false

func _ready() -> void:
	layer=4
	process_mode=Node.PROCESS_MODE_ALWAYS
	for label in [tip,prompt,vitals,drive]:
		add_child(label)
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font",Look.font(["Segoe UI","Arial"]))
		label.add_theme_font_size_override("font_size",19)
		label.add_theme_color_override("font_color",Color("#eee6d0"))
		label.add_theme_color_override("font_shadow_color",Color("#14191f"))
		label.add_theme_constant_override("shadow_offset_x",1)
		label.add_theme_constant_override("shadow_offset_y",2)
	tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	tip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tip.offset_left=-425
	tip.offset_right=425
	tip.offset_top=43
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	prompt.offset_left=-350
	prompt.offset_right=350
	prompt.offset_top=-100
	vitals.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	vitals.offset_left=34
	vitals.offset_top=-58
	drive.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	drive.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	drive.offset_left=-570
	drive.offset_right=-34
	drive.offset_top=-58
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color=Color(.023,.037,.052,.87)
	var center:=CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var list:=VBoxContainer.new()
	list.custom_minimum_size.x=344.
	list.add_theme_constant_override("separation",10)
	center.add_child(list)
	heading.add_theme_font_size_override("font_size",29)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(heading)
	list.add_child(preload("res://ui/mouse_sensitivity_control.gd").new())
	for pair in [[resume,"Продолжить",resume_requested],[restore,"Загрузить сохранение",load_requested],
			[graphics_button,"Графика   ·   F2 / F12",graphics_requested],
			[Button.new(),"Начать рейс заново",restart_requested],[Button.new(),"Главное меню",menu_requested]]:
		var button: Button=pair[0]
		list.add_child(button)
		button.text=pair[1]
		button.custom_minimum_size.y=41.
		var result: Signal=pair[2]
		button.pressed.connect(result.emit)
		Look.menu_button(button,button==resume,Look.font(["Segoe UI","Arial"]))
	overlay.hide()

func show_menu(title: String,can_resume: bool,has_save: bool) -> void:
	heading.text=title
	resume.visible=can_resume
	restore.visible=has_save
	overlay.show()
	for button: Button in overlay.find_children("*","Button",true,false):
		if button.visible:
			button.grab_focus()
			break

func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("graphics_settings") or (graphics_open and event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		graphics_requested.emit()
	elif overlay.visible and resume.visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		resume_requested.emit()
