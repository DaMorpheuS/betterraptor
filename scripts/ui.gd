extends RefCounted
## Shared look for all 2D interface elements.

const BRASS := Color(0.88, 0.68, 0.32)
const CREAM := Color(0.97, 0.91, 0.78)
const DARK := Color(0.08, 0.06, 0.05, 0.92)
const AETHER := Color(0.45, 0.92, 1.0)
const RED := Color(0.95, 0.32, 0.22)
const GREEN := Color(0.55, 0.85, 0.4)

static var _font: Font


## Cinzel ships with the game (fonts/), so the lettering is the same on
## every machine. It has no lower case: small letters show as small capitals.
static func font() -> Font:
	if _font == null:
		var f := FontVariation.new()
		f.base_font = load("res://fonts/Cinzel.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
		_font = f
	return _font


static func label(text: String, size: int, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func box(bg: Color, border: Color, bw: int = 2, radius: int = 6, margin: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


static func button(text: String, size: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", BRASS)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.46, 0.4))
	b.add_theme_stylebox_override("normal", box(Color(0.2, 0.14, 0.09, 0.95), BRASS.darkened(0.3), 2, 6, 10))
	b.add_theme_stylebox_override("hover", box(Color(0.32, 0.22, 0.12, 0.98), BRASS, 2, 6, 10))
	b.add_theme_stylebox_override("focus", box(Color(0.32, 0.22, 0.12, 0.6), AETHER, 2, 6, 10))
	b.add_theme_stylebox_override("pressed", box(Color(0.12, 0.09, 0.06, 1.0), BRASS, 2, 6, 10))
	b.add_theme_stylebox_override("disabled", box(Color(0.12, 0.11, 0.1, 0.85), Color(0.3, 0.27, 0.22), 2, 6, 10))
	return b


static func bar(fill: Color, w: float, h: float) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.custom_minimum_size = Vector2(w, h)
	p.max_value = 1.0
	p.step = 0.0
	p.value = 1.0
	p.add_theme_stylebox_override("background", box(Color(0.05, 0.04, 0.04, 0.85), BRASS.darkened(0.2), 2, 4, 0))
	var fb := box(fill, fill.lightened(0.3), 0, 3, 0)
	fb.set_expand_margin_all(-3.0)
	p.add_theme_stylebox_override("fill", fb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p
