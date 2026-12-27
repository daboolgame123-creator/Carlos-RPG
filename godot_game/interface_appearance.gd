extends RefCounted

## Shared presentation for menus, HUD and atlas. No game state or commands belong here.
const ROLES := {
	Color("#132720f5"): &"ink", Color("#172d24"): &"panel",
	Color("#0c1f18"): &"inset", Color("#0d211a"): &"inset",
	Color("#748366"): &"edge", Color("#b9a46a"): &"edge",
	Color("#f0d998"): &"accent", Color("#e6e9d1"): &"text",
	Color("#bdc9af"): &"muted", Color("#465235"): &"selection",
	Color("#10271f"): &"inset", Color("#193d30"): &"inset", Color("#273c36"): &"panel",
	Color("#49634b"): &"map_land", Color("#365848"): &"map_land", Color("#606647"): &"map_land",
	Color("#9c9362"): &"edge", Color("#b5a37a"): &"edge", Color("#dce1c6"): &"text",
	Color("#ebd292"): &"accent", Color("#b8ed85"): &"position",
}

var theme: Theme

func color(tone: Color) -> Color:
	if theme == null or not ROLES.has(tone):
		return tone
	return theme.get_color(ROLES[tone], &"CarlosInterface")

func overlay(tone: Color) -> Color:
	if theme == null:
		return tone
	return Color(theme.get_color(&"scrim", &"CarlosInterface"), tone.a)

func box(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color(fill)
	style.border_color = color(border)
	style.set_border_width_all(1)
	style.anti_aliasing = false
	return style

func apply_button(button: BaseButton) -> void:
	if theme == null:
		return
	for state in [&"normal", &"hover", &"pressed", &"disabled"]:
		button.add_theme_stylebox_override(state, theme.get_stylebox(state, &"Button"))
	for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_disabled_color"]:
		button.add_theme_color_override(state, theme.get_color(state, &"Button"))
