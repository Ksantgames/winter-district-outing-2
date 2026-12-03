extends Control
const ROUTE := Color("#deb46c")
const FOREST := Color("#a4d5a4")
var chart := Control.new()
var distance_text := Label.new()
var task_text := Label.new()
var district: Dictionary
var position_mark := Vector2.ZERO
var fold := Button.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(.025,.047,.061,.96)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(edge,36)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	margin.add_child(column)
	var title := Label.new()
	title.text = "ГСК «Север»  /  Путевой лист № 17"
	title.add_theme_font_size_override("font_size",28)
	column.add_child(title)
	distance_text.add_theme_font_size_override("font_size",17)
	distance_text.add_theme_color_override("font_color",Color("#c3d6d3"))
	column.add_child(distance_text)
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(chart)
	chart.draw.connect(_draw_chart)
	chart.resized.connect(chart.queue_redraw)
	task_text.add_theme_font_size_override("font_size",21)
	task_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(task_text)
	fold.text = "Сложить карту   [M / Esc]"
	fold.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(fold)
	fold.pressed.connect(close)
	hide()

func display(data: Dictionary, who: Vector3, stage: int) -> void:
	district = data
	position_mark = Vector2(who.x,who.z)
	var lengths:Vector2=data.drive_lengths
	var kilometres:="%.2f"%(lengths.y*.001)
	distance_text.text="Лесная колея %d м   ·   Трасса %s км"%[roundi(lengths.x),kilometres.replace(".",",")]
	var tasks:Array=data.survey_tasks
	task_text.text = tasks[clampi(stage,0,tasks.size()-1)]
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	chart.queue_redraw()
	fold.grab_focus()

func close() -> void:
	hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if visible and not event.is_echo() and (event.is_action_pressed("pause") or event.is_action_pressed("district_map") or event.is_action_pressed("vehicle_enter") or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		close()

func _project(p: Vector2) -> Vector2:
	var size:Rect2=district.survey_bounds
	var scale:=minf((chart.size.x-90.)/size.size.x,(chart.size.y-50.)/size.size.y)
	return chart.size*.5+(p-size.get_center())*scale

func _draw_chart() -> void:
	if district.is_empty():
		return
	chart.draw_rect(Rect2(Vector2.ZERO,chart.size),Color("#203239"))
	for path:PackedVector3Array in district.survey_roads:
		var streets:=PackedVector2Array()
		for point:Vector3 in path:
			streets.append(_project(Vector2(point.x,point.z)))
		chart.draw_polyline(streets,Color("#59706e"),1.4,true)
	for section:Array in [[district.drive_forest,FOREST],[district.drive_highway,ROUTE]]:
		var traced := PackedVector2Array()
		for point:Vector3 in section[0]:
			traced.append(_project(Vector2(point.x,point.z)))
		chart.draw_polyline(traced,section[1],3.,true)
	var font := ThemeDB.fallback_font
	for mark in district.survey_markers:
		var pt := _project(mark[0])
		chart.draw_circle(pt,4.,ROUTE,true,-1,true)
		chart.draw_string(font,pt+Vector2(8,-6),mark[1],HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color.WHITE)
	chart.draw_circle(_project(position_mark),7.,Color("#83eee0"),false,2.,true)
	chart.draw_string(font,Vector2(13,25),"С ↑",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color.WHITE)
