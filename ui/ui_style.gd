extends RefCounted
## The one look every UI in the game shares: minimal, greyscale, plain serif.
## The only colour is the orange accent used for dialogue choices (and the bakery bars).
##
## Use it with:   const UIStyle := preload("res://ui/ui_style.gd")
##                some_control.theme = UIStyle.theme()
##                var l := UIStyle.label("Hello", 22)            # outlined, for text over the 3D world

const FONT_NAMES := ["Georgia", "Times New Roman", "Liberation Serif", "DejaVu Serif", "serif"]
const FONT_SIZE := 22

const TEXT := Color(0.92, 0.92, 0.92)
const TEXT_DIM := Color(0.62, 0.62, 0.62)
const TEXT_FAINT := Color(0.45, 0.45, 0.45)
const OUTLINE := Color(0.04, 0.04, 0.04)
const BAR_BG := Color(0.12, 0.12, 0.12)
## The orange of the dialogue choice options, and its hover / pressed shades.
const ACCENT := Color("#f5a623")
const ACCENT_HOVER := Color("#ffc45e")
const ACCENT_PRESSED := Color("#ffdc9a")

static var _font: SystemFont
static var _italic: SystemFont
static var _bold: SystemFont
static var _bold_italic: SystemFont
static var _theme: Theme


static func font() -> SystemFont:
	if _font == null:
		_font = _make_font(false, false)
	return _font


static func italic_font() -> SystemFont:
	if _italic == null:
		_italic = _make_font(true, false)
	return _italic


static func bold_font() -> SystemFont:
	if _bold == null:
		_bold = _make_font(false, true)
	return _bold


static func bold_italic_font() -> SystemFont:
	if _bold_italic == null:
		_bold_italic = _make_font(true, true)
	return _bold_italic


static func _make_font(italic: bool, bold: bool) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(FONT_NAMES)
	f.font_italic = italic
	f.font_weight = 700 if bold else 400
	return f


## Shared theme. Put it on the first Control under each CanvasLayer
## (themes don't pass through a CanvasLayer).
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = FONT_SIZE

	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", OUTLINE)

	# Rich text: italics/bold are the same family at the same size, so *actions* only slant.
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_color("font_outline_color", "RichTextLabel", OUTLINE)
	t.set_font("normal_font", "RichTextLabel", font())
	t.set_font("italics_font", "RichTextLabel", italic_font())
	t.set_font("bold_font", "RichTextLabel", bold_font())
	t.set_font("bold_italics_font", "RichTextLabel", bold_italic_font())
	for size_name in ["normal_font_size", "italics_font_size", "bold_font_size", "bold_italics_font_size", "mono_font_size"]:
		t.set_font_size(size_name, "RichTextLabel", FONT_SIZE)

	for type in ["Button", "LinkButton"]:
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_focus_color", type, TEXT)
		t.set_color("font_hover_pressed_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, TEXT_FAINT)
		t.set_color("font_outline_color", type, OUTLINE)
	t.set_stylebox("normal", "Button", _box(Color(0, 0, 0, 0), Color(0.55, 0.55, 0.55)))
	# No fill at all (never a see-through box): only the thin border brightens on hover.
	t.set_stylebox("hover", "Button", _box(Color(0, 0, 0, 0), Color(0.9, 0.9, 0.9)))
	t.set_stylebox("pressed", "Button", _box(Color(0, 0, 0, 0), Color.WHITE))
	t.set_stylebox("hover_pressed", "Button", _box(Color(0, 0, 0, 0), Color.WHITE))
	t.set_stylebox("disabled", "Button", _box(Color(0, 0, 0, 0), Color(0.3, 0.3, 0.3)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = BAR_BG
	bar_bg.border_color = Color(0.5, 0.5, 0.5)
	bar_bg.set_border_width_all(1)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = TEXT
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	_theme = t
	return t


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


## A label for text that floats over the 3D world: no box behind it, a thin dark outline instead.
static func label(text: String = "", size: int = FONT_SIZE, colour: Color = TEXT, italic := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", italic_font() if italic else font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	outline(l)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A short note along the bottom of the screen (library doors, dungeon gate...): plain
## outlined text, no box. Add it under a CanvasLayer.
static func bottom_note() -> Label:
	var note := label("", FONT_SIZE)
	note.visible = false
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	note.offset_left = 40
	note.offset_right = -40
	note.offset_top = -84
	note.offset_bottom = -36
	note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return note


static func outline(c: Control, size: int = 6) -> void:
	c.add_theme_color_override("font_outline_color", OUTLINE)
	c.add_theme_constant_override("outline_size", size)


## Heavier outline plus a solid drop shadow, for text over a bright, busy background
## (the start screen's town).
static func strong(c: Control, size: int = 10) -> void:
	outline(c, size)
	c.add_theme_color_override("font_shadow_color", Color.BLACK)
	c.add_theme_constant_override("shadow_offset_x", 2)
	c.add_theme_constant_override("shadow_offset_y", 3)
	c.add_theme_constant_override("shadow_outline_size", size)


## A button that is only text: no box or border. Hover turns it the orange accent.
static func flat_button(text: String, on_press: Callable, size: int = FONT_SIZE, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	empty.content_margin_top = 2
	empty.content_margin_bottom = 2
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, empty)
	b.add_theme_font_size_override("font_size", size)
	var base := ACCENT if accent else TEXT
	b.add_theme_color_override("font_color", base)
	b.add_theme_color_override("font_focus_color", base)
	b.add_theme_color_override("font_hover_color", ACCENT_HOVER if accent else ACCENT)
	b.add_theme_color_override("font_pressed_color", ACCENT_PRESSED)
	b.add_theme_color_override("font_hover_pressed_color", ACCENT_PRESSED)
	strong(b, 8)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


static func button(text: String, on_press: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(120, 40)
	if accent:
		make_accent(b)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


## Orange text, exactly like the dialogue choice options.
static func make_accent(b: Button) -> void:
	b.add_theme_color_override("font_color", ACCENT)
	b.add_theme_color_override("font_focus_color", ACCENT)
	b.add_theme_color_override("font_hover_color", ACCENT_HOVER)
	b.add_theme_color_override("font_pressed_color", ACCENT_PRESSED)
	b.add_theme_color_override("font_hover_pressed_color", ACCENT_PRESSED)


## Turns *action text* into italics (same font and size). Text already inside [i]...[/i]
## is left alone.
static func italicise_actions(text: String) -> String:
	var tagged := RegEx.create_from_string("\\[i\\].*?\\[/i\\]")
	var action := RegEx.create_from_string("\\*([^*\\n]+)\\*")
	var out := ""
	var pos := 0
	for m in tagged.search_all(text):
		out += action.sub(text.substr(pos, m.get_start() - pos), "[i]*$1*[/i]", true)
		out += m.get_string()
		pos = m.get_end()
	out += action.sub(text.substr(pos), "[i]*$1*[/i]", true)
	return out
