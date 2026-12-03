extends RefCounted

const TEXT := Color("#f4f1e8")
const MUTED := Color("#aabbbd")
const GOLD := Color("#e9bb79")
const BACK := Color("#121e25")
const BORDER := Color("#52686c")

static func font(names: PackedStringArray, weight: int = 400) -> SystemFont:
	var face := SystemFont.new()
	face.font_names = names
	face.font_weight = weight
	return face

static func surface(fill: Color, border: Color, stroke: int, inset: float = 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(stroke)
	box.content_margin_left = inset
	box.content_margin_right = inset
	return box

static func menu_button(button: Button, primary: bool, face: Font) -> void:
	var ink := Color("#152126") if primary else TEXT
	var tones := [GOLD, Color("#ffcf88"), Color("#c69659")] if primary else [
		Color(.07,.12,.15,.78), Color("#263c43"), Color("#192b32")]
	var stroke := Color("#b89767") if primary else BORDER
	for index in 3:
		button.add_theme_stylebox_override(["normal", "hover", "pressed"][index],
			surface(tones[index], stroke, 1, 17.0))
	var focus := surface(Color.TRANSPARENT, TEXT, 2)
	focus.expand_margin_left = 3.0
	focus.expand_margin_right = 3.0
	focus.expand_margin_top = 3.0
	focus.expand_margin_bottom = 3.0
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_font_override("font", face)
	button.add_theme_font_size_override("font_size", 17)
