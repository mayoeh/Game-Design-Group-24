extends Node
## Start screen (the project's main scene).
##
## Loads the town (WholeMap) behind the menu and drifts a camera slowly around it. The player
## is switched off and the opening dialogue waits (GameFlow.on_title) until Play is pressed;
## then the menu fades out and the game starts as normal: wake-up eyes and Mom's dialogue.
##
## Credits text lives in ui/credits_data.gd.

const UIStyle := preload("res://ui/ui_style.gd")
const Credits := preload("res://ui/credits_data.gd")

@export_file("*.tscn") var town_scene := "res://addons/quaternius/medievalvillagemegakit/WholeMap.tscn"
@export_group("Camera drift")
@export var orbit_center := Vector3(-8.0, 2.0, -30.0)
@export var orbit_radius := 70.0
@export var orbit_height := 30.0
@export var orbit_seconds := 260.0     ## one full turn around the town
@export var start_angle_degrees := 35.0
## The title camera gets its own copy of the town's Environment with less haze, so the town
## looks bright and colourful behind the menu (the outlined text stays readable on its own).
## The credits page is darker so the long text reads easily. The game itself is untouched.
@export var menu_exposure := 1.0
@export var menu_saturation := 1.15   ## a little extra colour behind the title
@export var credits_exposure := 0.4
@export var title_fog_density := 0.004

var _town: Node
var _player: Node
var _camera: Camera3D
var _angle := 0.0
var _playing := false

var _layer: CanvasLayer
var _menu: Control
var _credits: Control
var _fade: ColorRect
var _title_env: Environment
var _exposure_tween: Tween


func _ready() -> void:
	var flow := get_node_or_null("/root/GameFlow")
	if flow:
		flow.start_title()
	_angle = deg_to_rad(start_angle_degrees)
	_build_ui()
	_load_town.call_deferred()


func _load_town() -> void:
	_town = load(town_scene).instantiate()
	get_tree().root.add_child(_town)
	# The town is the real game scene: everything that looks up current_scene finds it.
	get_tree().current_scene = _town
	_player = _town.get_node_or_null("Player")
	if _player:
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		var hud := _player.get_node_or_null("InteractionUI") as CanvasLayer
		if hud:
			hud.visible = false
	_camera = Camera3D.new()
	_camera.far = 1500.0
	_camera.fov = 60.0
	var world_env := _town.find_children("*", "WorldEnvironment", true, false)
	if not world_env.is_empty() and world_env[0].environment:
		_title_env = world_env[0].environment.duplicate()
		_title_env.adjustment_enabled = true
		_title_env.adjustment_brightness = credits_exposure if _credits.visible else menu_exposure
		_title_env.adjustment_saturation = menu_saturation
		_title_env.volumetric_fog_density = minf(_title_env.volumetric_fog_density, title_fog_density)
		_camera.environment = _title_env
	add_child(_camera)
	_place_camera()
	_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if _playing or _camera == null:
		return
	_angle += TAU * delta / orbit_seconds
	_place_camera()
	if not _camera.current:
		_camera.make_current()
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _place_camera() -> void:
	var offset := Vector3(cos(_angle) * orbit_radius, orbit_height, sin(_angle) * orbit_radius)
	_camera.global_position = orbit_center + offset
	_camera.look_at(orbit_center, Vector3.UP)


# --- Buttons --------------------------------------------------------------------------------

func _on_play() -> void:
	if _playing:
		return
	_playing = true
	var t := create_tween()
	t.tween_property(_fade, "modulate:a", 1.0, 0.9)
	t.tween_callback(_start_game)


func _start_game() -> void:
	_menu.visible = false
	_credits.visible = false
	if _player:
		_player.process_mode = Node.PROCESS_MODE_INHERIT
		var hud := _player.get_node_or_null("InteractionUI") as CanvasLayer
		if hud:
			hud.visible = true
		var cam := _player.get_node_or_null("Camera3D") as Camera3D
		if cam:
			cam.make_current()
	if _camera:
		_camera.queue_free()
		_camera = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var flow := get_node_or_null("/root/GameFlow")
	if flow:
		flow.play()   # the opening dialogue (and its wake-up eyes) starts now
	# The wake-up starts with closed eyes, so the black can simply lift.
	var t := create_tween()
	t.tween_interval(0.2)
	t.tween_property(_fade, "modulate:a", 0.0, 0.6)
	t.tween_callback(queue_free)


func _on_credits() -> void:
	_menu.visible = false
	_credits.visible = true
	_set_exposure(credits_exposure)


func _on_back() -> void:
	_credits.visible = false
	_menu.visible = true
	_set_exposure(menu_exposure)


func _set_exposure(value: float) -> void:
	if _title_env == null:
		return
	if _exposure_tween:
		_exposure_tween.kill()
	_exposure_tween = create_tween()
	_exposure_tween.tween_property(_title_env, "adjustment_brightness", value, 0.4)


func _on_story_link() -> void:
	OS.shell_open(Credits.STORY_URL)


func _on_quit() -> void:
	get_tree().quit()


# --- UI -------------------------------------------------------------------------------------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	var root := Control.new()
	root.theme = UIStyle.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)

	_menu = _build_menu()
	root.add_child(_menu)
	_credits = _build_credits()
	_credits.visible = false
	root.add_child(_credits)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_fade)


func _build_menu() -> Control:
	var menu := Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	column.offset_left = 90
	column.offset_right = 690
	column.offset_top = -220
	column.offset_bottom = 220
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	menu.add_child(column)

	# Just the game's name here; the story and author credit is on the Credits page.
	var title := UIStyle.label(Credits.GAME_TITLE_LINES, 76)
	UIStyle.strong(title, 14)
	title.add_theme_constant_override("line_spacing", -8)
	column.add_child(title)
	column.add_child(_gap(36))

	# Plain text buttons (no boxes): white, orange on hover; Play is orange.
	for entry in [["Play", _on_play, true], ["Credits", _on_credits, false], ["Quit", _on_quit, false]]:
		var b := UIStyle.flat_button(entry[0], entry[1], 38, entry[2])
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(b)

	column.add_child(_gap(14))
	var link := _story_link("Read about the original short story")
	link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(link)

	menu.add_child(_build_controls_box())
	return menu


func _build_controls_box() -> Control:
	# Just text in the corner: no panel, no border, a heavy outline and shadow instead.
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_right = -48
	box.offset_bottom = -40
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var v := box
	v.add_theme_constant_override("separation", 8)
	var heading := UIStyle.label("CONTROLS", 18, UIStyle.TEXT)
	UIStyle.strong(heading, 8)
	v.add_child(heading)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	# Matches project.godot's input map (move_*, move_up) and what the game actually uses.
	for row in [
		["W A S D", "walk"],
		["Mouse", "look around"],
		["Space", "jump"],
		["Walk up to someone", "talk"],
		["Left click", "choose / play minigames"],
		["Esc", "free the mouse"],
	]:
		var key := UIStyle.label(row[0], 21)
		UIStyle.strong(key, 8)
		grid.add_child(key)
		var what := UIStyle.label(row[1], 21, UIStyle.TEXT, true)
		UIStyle.strong(what, 8)
		grid.add_child(what)
	return box


func _build_credits() -> Control:
	# No box: the town stays behind it, exposed darker (credits_exposure), and the text
	# has a heavy outline and shadow.
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 40
	scroll.offset_bottom = -100
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(760, 0)
	v.add_theme_constant_override("separation", 6)
	center.add_child(v)

	v.add_child(_centered(UIStyle.label("Credits", 48)))
	v.add_child(_gap(14))

	v.add_child(_heading("Made by"))
	for coder in Credits.CODERS:
		v.add_child(_centered(UIStyle.label(coder, 24)))
	v.add_child(_gap(18))

	v.add_child(_heading("Based on"))
	v.add_child(_centered(UIStyle.label("“%s”" % Credits.STORY_TITLE, 24, UIStyle.TEXT, true)))
	v.add_child(_centered(UIStyle.label("by %s" % Credits.STORY_AUTHOR, 22, UIStyle.TEXT_DIM)))
	var link := _story_link("Read about the original short story")
	link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(link)
	v.add_child(_gap(18))

	v.add_child(_heading("Models, art and sound"))
	for asset in Credits.ASSETS:
		v.add_child(_centered(UIStyle.label(asset[0], 21)))
		var by: String = asset[1]
		if str(asset[2]) != "":
			by += "  ·  " + str(asset[2])
		var who := _centered(UIStyle.label(by, 19, UIStyle.TEXT_DIM, true))
		v.add_child(who)
		v.add_child(_gap(4))
	v.add_child(_gap(10))
	v.add_child(_centered(UIStyle.label("Full asset details: ASSET_CREDITS.md", 18, UIStyle.TEXT_DIM)))

	var back := UIStyle.flat_button("Back", _on_back, 32)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size = Vector2(160, 44)
	back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	back.grow_horizontal = Control.GROW_DIRECTION_BOTH
	back.grow_vertical = Control.GROW_DIRECTION_BEGIN
	back.offset_left = -80
	back.offset_right = 80
	back.offset_top = -80
	back.offset_bottom = -36
	page.add_child(back)
	return page


func _story_link(text: String) -> LinkButton:
	var link := LinkButton.new()
	link.text = text
	link.focus_mode = Control.FOCUS_NONE
	link.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	link.add_theme_font_size_override("font_size", 22)
	link.add_theme_color_override("font_color", UIStyle.ACCENT)
	link.add_theme_color_override("font_hover_color", UIStyle.ACCENT_HOVER)
	link.add_theme_color_override("font_pressed_color", UIStyle.ACCENT_PRESSED)
	UIStyle.strong(link, 8)
	link.tooltip_text = Credits.STORY_URL
	link.pressed.connect(_on_story_link)
	return link


func _heading(text: String) -> Control:
	return _centered(UIStyle.label(text.to_upper(), 18, UIStyle.TEXT_DIM))


func _centered(l: Label) -> Label:
	UIStyle.strong(l, 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
