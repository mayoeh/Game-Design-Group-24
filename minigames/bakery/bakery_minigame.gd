extends Node3D
## Festival bread minigame for the baker scene.
##
## Walking into the bakery (StartZone) starts a talk with the Baker (dialogue/baker.json,
## through a dialogue_trigger made at runtime as BakerTalk). Her first conversation ends
## with the "start_bakery_minigame" action, which starts this game. Once the bread is baked
## she is an ordinary townsperson: the same trigger gives her repeat lines and, after the
## child, the post-ending talk (she can be convinced to leave, like Annie or Mayor Lewis).
##
## Before every step the Baker explains it in a dialogue box; the step and its timer only
## start once the player clicks Start.
##
## Four timed steps, any of which can be failed:
##   1. Gather   - the baker reads the recipe once; click the 4 right ingredients
##                 from memory before time runs out (wrong item = time penalty).
##   2. Knead    - mash Space / left click to fill the dough meter while it drains.
##   3. Bake     - hold Space / left mouse to stoke the hearth. Keep the heat in the
##                 golden zone long enough; too hot for too long burns the bread.
##   4. Slice    - press when the moving marker is inside the target to cut.
##
## Emits minigame_finished(success) when the player closes the result screen.

signal minigame_finished(success: bool)

const UIStyle := preload("res://ui/ui_style.gd")
const GREY_LIGHT := Color(0.85, 0.85, 0.85)
const GREY_MID := Color(0.5, 0.5, 0.5)
const GREY_BAR := Color(0.12, 0.12, 0.12)
## The orange of the dialogue choices: the only colour in the bakery UI.
const ACCENT := UIStyle.ACCENT

enum Step { IDLE, INTRO, BRIEF, GATHER, KNEAD, BAKE, SLICE, RESULT }

## What the Baker says before each step. The last page's button starts the step.
const BRIEF_GATHER := [
	"First, the ingredients. Listen close, dear, I'll only say this once!",
	"Flour, apples, water and honey. Four things, that's all we need.",
	"Click each one around the kitchen before the oven cools. Pick up the wrong thing and we lose time!",
]
const BRIEF_KNEAD := [
	"That's everything! Into the bowl it goes.",
	"Now the dough wants kneading. Press SPACE or click as fast as you can to fill the bar.",
	"Don't stop to rest, mind. Dough goes slack the moment you do.",
]
const BRIEF_BAKE := [
	"Lovely and smooth! Into the hearth with it.",
	"HOLD SPACE or the left mouse button to stoke the fire. Keep the needle in the orange zone until the loaf is baked.",
	"Stay out of the black or it burns! And watch the wind, it likes to play with the flames.",
]
const BRIEF_SLICE := [
	"Out it comes! Careful, it's hot.",
	"Last of all, one slice for every table. Press SPACE or click when the marker is inside the orange zone.",
	"Three clean slices. Miss more than twice and it crumbles!",
]

const RECIPE: Array[String] = ["Flour", "Apples", "Water", "Honey"]
const LABELS := {
	"Flour": "Sack of flour",
	"Apples": "Barrel of apples",
	"Water": "Bucket of water",
	"Honey": "Bottle of honey",
	"Carrots": "Crate of carrots",
	"Potion": "Strange potion",
	"Cider": "Mug of cider",
}

@export var baker_name := "The Baker"
## Her conversation. Its "start_bakery_minigame" action starts the game.
@export_file("*.json") var baker_dialogue := "res://dialogue/baker.json"
## Optional: the player node to pause while the minigame runs. Left empty, it uses
## whichever body in the "player" group walked into the StartZone.
@export var player_path: NodePath
## The character GLBs have no animations, so they load in a T-pose.
## When on, the baker's arms are lowered to her sides at start.
@export var lower_baker_arms := true

@export_group("Gather")
@export var gather_time := 18.0
@export var wrong_item_penalty := 3.0
@export_group("Knead")
@export var knead_time := 10.0
@export var knead_per_press := 0.08
@export var knead_drain_per_sec := 0.2
@export_group("Bake")
@export var bake_time_limit := 20.0
@export var bake_seconds_needed := 6.0
@export var heat_zone_min := 0.55
@export var heat_zone_max := 0.8
@export var burn_heat := 0.9
@export var burn_seconds_allowed := 1.5
@export_group("Slice")
@export var cuts_needed := 3
@export var misses_allowed := 2
@export var slice_speed := 0.9
@export var slice_zone_width := 0.14

@onready var camera: Camera3D = $Camera3D
@onready var ingredients_root: Node3D = $Ingredients
@onready var bowl: Node3D = $Table/Bowl
@onready var spoon_pivot: Node3D = $Table/Bowl/SpoonPivot
@onready var lid: Node3D = $Table/Bowl/Lid
@onready var knife: Node3D = $Table/Knife
@onready var plate_spot: Marker3D = $Table/PlateSpot
@onready var pot_spot: Marker3D = $Hearth/PotSpot
@onready var fire_light: OmniLight3D = $Hearth/FireLight
var start_zone: Area3D

var step: Step = Step.IDLE
var _run_id := 0
var _time_left := 0.0
var _success := false

# gather
var _gathered: Array[String] = []
var _hovered: Area3D = null
var _mouse_pos := Vector2.ZERO
# knead
var _dough := 0.0
# bake
var _heat := 0.2
var _gust := 0.0
var _gust_timer := 2.0
var _baked := 0.0
var _burn := 0.0
# slice
var _marker := 0.0
var _marker_dir := 1.0
var _zone_start := 0.4
var _cuts := 0
var _misses := 0

var _bowl_home: Transform3D
var _knife_home: Transform3D
var _prev_camera: Camera3D
var _prev_mouse_mode := Input.MOUSE_MODE_VISIBLE
var _player: Node = null
var _talk: Node = null                 # BakerTalk dialogue trigger
var _hidden_player_parts: Array = []   # player meshes/UI hidden while the kitchen camera is on
var _won_once := false

# UI
var _ui: CanvasLayer
var _top: Control
var _speech: Control
var _brief_box: Control
var _brief_text: RichTextLabel
var _brief_button: Button
var _brief_pages: Array = []
var _brief_index := 0
var _brief_then: Callable
var _brief_last_button := "Start"
var _step_label: Label
var _hint_label: Label
var _timer_bar: ProgressBar
var _meter: Control
var _speech_name: Label
var _speech_text: Label
var _hover_label: Label
var _result_panel: Control
var _result_title: Label
var _result_text: Label
var _start_button: Button
var _retry_button: Button
var _done_button: Button


func _ready() -> void:
	_bowl_home = bowl.transform
	_knife_home = knife.transform
	_build_ui()
	_ui.visible = false
	if lower_baker_arms:
		_lower_arms(get_node_or_null("Baker"))
	start_zone = get_node_or_null("StartZone")
	if start_zone == null:
		start_zone = _make_default_start_zone()
	start_zone.body_entered.connect(_on_start_zone_entered)
	_setup_baker_talk.call_deferred()
	# The test sky and sun are only for opening this scene on its own (F6).
	# When it is placed inside another scene, remove them so they don't fight the town's lighting.
	if get_tree().current_scene != self:
		for n in ["StandaloneEnvironment/WorldEnvironment", "StandaloneEnvironment/Sun"]:
			var node := get_node_or_null(n)
			if node:
				node.queue_free()


func _make_default_start_zone() -> Area3D:
	# Fallback if the StartZone node was removed: a box in front of the table.
	var zone := Area3D.new()
	zone.name = "StartZone"
	zone.collision_layer = 0
	zone.monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5, 2.5, 3)
	shape.shape = box
	shape.position = Vector3(0, 1.25, 2)
	zone.add_child(shape)
	add_child(zone)
	return zone


func _setup_baker_talk() -> void:
	if baker_dialogue == "" or not FileAccess.file_exists(baker_dialogue):
		return
	_talk = Node3D.new()
	_talk.name = "BakerTalk"
	_talk.set_script(load("res://dialogue/dialogue_trigger.gd"))
	_talk.set("dialogue_data_path", baker_dialogue)
	_talk.set("speaker", get_node_or_null("Baker"))   # the Endings autoload moves her if she leaves with you
	add_child(_talk)
	_talk.action_requested.connect(_on_talk_action)


func _on_start_zone_entered(body: Node3D) -> void:
	if not body.is_in_group("player") or step != Step.IDLE:
		return
	if is_instance_valid(_talk) and _talk.get("_dialogue_ui") != null:
		_talk.start_dialogue(body)
	elif not _won_once:
		start(body)   # no dialogue box (scene opened on its own): straight into the game


func _on_talk_action(action: String) -> void:
	if action == "start_bakery_minigame" and step == Step.IDLE:
		start(_talk.get("player"))


# --------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------

## Begin the minigame: switches to the kitchen camera and pauses the player.
## Called by the StartZone, but you can also call it yourself (e.g. after a dialogue).
func start(player: Node = null) -> void:
	_prev_camera = get_viewport().get_camera_3d()
	camera.make_current()
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player = get_node_or_null(player_path) if not player_path.is_empty() else player
	if _player:
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		_hide_player(_player)
	_ui.visible = true
	add_to_group("hides_task_hud")
	_begin_run()


## Leave the minigame and hand control back to the player.
func finish() -> void:
	_run_id += 1
	step = Step.IDLE
	_ui.visible = false
	fire_light.light_energy = 0.0
	if is_instance_valid(_player):
		_player.process_mode = Node.PROCESS_MODE_INHERIT
	_show_player()
	_player = null
	remove_from_group("hides_task_hud")
	if _success:
		if not _won_once and is_instance_valid(_talk):
			_talk.set("character_flag", int(_talk.get("character_flag")) + 1)
		_won_once = true
	if is_instance_valid(_prev_camera) and _prev_camera != camera:
		_prev_camera.make_current()
	Input.mouse_mode = _prev_mouse_mode
	minigame_finished.emit(_success)


# --------------------------------------------------------------------------
# Flow
# --------------------------------------------------------------------------

func _begin_run() -> void:
	_run_id += 1
	_result_panel.visible = false
	_start_button.visible = false
	_reset_props()
	_brief("Step 1/4: Gather", BRIEF_GATHER, _go_gather)


## The Baker explains the next step in a dialogue box. Nothing is timed until the player
## clicks Start on the last page.
func _brief(title: String, pages: Array, then: Callable, last_button := "Start") -> void:
	step = Step.BRIEF
	_brief_last_button = last_button
	_set_step(title, "")
	_top.visible = false
	_speech.visible = false
	_hover_label.visible = false
	_brief_pages = pages
	_brief_index = 0
	_brief_then = then
	_brief_box.visible = true
	_result_panel.visible = false
	_show_brief_page()


func _show_brief_page() -> void:
	_brief_text.text = UIStyle.italicise_actions(str(_brief_pages[_brief_index]))
	var last := _brief_index >= _brief_pages.size() - 1
	_brief_button.text = _brief_last_button if last else "Next"
	if last:
		UIStyle.make_accent(_brief_button)
	else:
		for c in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			_brief_button.remove_theme_color_override(c)


func _on_brief_next() -> void:
	if step != Step.BRIEF:
		return
	_brief_index += 1
	if _brief_index < _brief_pages.size():
		_show_brief_page()
		return
	_brief_box.visible = false
	_top.visible = true
	_speech.visible = true
	_brief_then.call()


func _go_gather() -> void:
	step = Step.GATHER
	_gathered.clear()
	_time_left = gather_time
	_timer_bar.max_value = gather_time
	_timer_bar.visible = true
	_meter.visible = false
	_update_gather_hint()
	_say("Go on, fetch them! The oven won't wait all day.")


func _go_knead() -> void:
	step = Step.KNEAD
	_dough = 0.0
	_time_left = knead_time
	_timer_bar.max_value = knead_time
	_timer_bar.visible = true
	_meter.visible = true
	_set_step("Step 2/4: Knead", "Mash SPACE or click as fast as you can to knead the dough!")
	_say("Put your back into it! Knead, knead, knead!")


func _go_bake() -> void:
	step = Step.BAKE
	_heat = 0.2
	_gust = 0.0
	_gust_timer = randf_range(1.5, 3.0)
	_baked = 0.0
	_burn = 0.0
	_time_left = bake_time_limit
	_timer_bar.max_value = bake_time_limit
	_timer_bar.visible = true
	_meter.visible = true
	lid.visible = true
	_set_step("Step 3/4: Bake", "HOLD space or left mouse to stoke the fire. Keep the needle in the orange zone, out of the black!")
	_say("Not too cold, not too hot...")
	var tw := create_tween()
	tw.tween_property(bowl, "global_position", pot_spot.global_position, 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _go_slice() -> void:
	step = Step.SLICE
	_cuts = 0
	_misses = 0
	_marker = 0.0
	_marker_dir = 1.0
	_new_slice_zone()
	_timer_bar.visible = false
	_meter.visible = true
	fire_light.light_energy = 0.0
	_update_slice_hint()
	_say("Nice and neat, now.")
	var tw := create_tween()
	tw.tween_property(bowl, "global_position", plate_spot.global_position, 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _next_step_after(delay: float, line: String, next: Callable) -> void:
	# Brief pause with a comment from the baker between steps.
	var id := _run_id
	step = Step.IDLE
	_timer_bar.visible = false
	_meter.visible = false
	_say(line)
	await get_tree().create_timer(delay).timeout
	if id != _run_id:
		return
	next.call()


func _fail(title: String, line: String) -> void:
	_run_id += 1
	step = Step.RESULT
	_success = false
	fire_light.light_energy = 0.0
	_say(line)
	_show_result(title, "The loaf is ruined.", false)


func _win() -> void:
	_run_id += 1
	step = Step.RESULT
	_success = true
	# The Baker says well done in a dialogue box; its Finish button ends the minigame.
	_timer_bar.visible = false
	_meter.visible = false
	_brief("Festival bread baked!", [
		"Good job, little one! Golden as the festival bells.",
		"Every table in the city will have a slice, and it's all thanks to you.",
	], finish, "Finish")


func _show_result(title: String, text: String, won: bool) -> void:
	_brief_box.visible = false
	_top.visible = false
	_timer_bar.visible = false
	_meter.visible = false
	_hover_label.visible = false
	_result_panel.visible = true
	_result_title.text = title
	_result_text.text = text
	_start_button.visible = false
	_retry_button.visible = not won
	_done_button.visible = true
	_done_button.text = "Done" if won else "Give up"


# --------------------------------------------------------------------------
# Per-frame logic
# --------------------------------------------------------------------------

func _process(delta: float) -> void:
	match step:
		Step.GATHER:
			_time_left -= delta
			if _time_left <= 0.0:
				_fail("Out of time!", "Oh dear, we dawdled and the oven's gone cold. Shall we try again?")
		Step.KNEAD:
			_time_left -= delta
			_dough = maxf(_dough - knead_drain_per_sec * delta, 0.0)
			spoon_pivot.rotate_y(delta * (2.0 + _dough * 10.0))
			if _time_left <= 0.0:
				_fail("Too lumpy!", "Hmm, that dough is still lumpy. Bread needs patience and elbow grease.")
		Step.BAKE:
			_process_bake(delta)
		Step.SLICE:
			var speed := slice_speed * (1.0 + 0.35 * _cuts)
			_marker += _marker_dir * speed * delta
			if _marker >= 1.0:
				_marker = 1.0
				_marker_dir = -1.0
			elif _marker <= 0.0:
				_marker = 0.0
				_marker_dir = 1.0
	if _timer_bar.visible:
		_timer_bar.value = maxf(_time_left, 0.0)
	if _meter.visible:
		_meter.queue_redraw()


func _process_bake(delta: float) -> void:
	_time_left -= delta
	var stoking := Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_gust_timer -= delta
	if _gust_timer <= 0.0:
		_gust = randf_range(-0.35, 0.35)
		_gust_timer = randf_range(1.5, 3.0)
	_gust = move_toward(_gust, 0.0, 0.2 * delta)
	_heat += ((0.45 if stoking else -0.3) + _gust) * delta
	_heat = clampf(_heat, 0.0, 1.0)

	if _heat >= heat_zone_min and _heat <= heat_zone_max:
		_baked += delta
	if _heat >= burn_heat:
		_burn += delta

	fire_light.light_energy = 0.5 + _heat * 5.0 + randf() * 0.4
	fire_light.light_color = Color(1.0, 0.75 - _heat * 0.35, 0.35 - _heat * 0.3)

	if _burn >= burn_seconds_allowed:
		_fail("Burnt!", "Smoke! Oh no, oh no... the crust is black as coal. Gently with the fire next time.")
	elif _baked >= bake_seconds_needed:
		lid.visible = false
		_next_step_after(1.2, "Golden! That's done.",
			_brief.bind("Step 4/4: Slice", BRIEF_SLICE, _go_slice))
	elif _time_left <= 0.0:
		_fail("Underbaked!", "It's still doughy in the middle. The hearth needs more care than that.")


func _physics_process(_delta: float) -> void:
	if step != Step.GATHER:
		_set_hovered(null)
		return
	var from := camera.project_ray_origin(_mouse_pos)
	var to := from + camera.project_ray_normal(_mouse_pos) * 50.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var area: Area3D = null
	if hit and hit.collider is Area3D and hit.collider.get_parent() == ingredients_root:
		area = hit.collider
	_set_hovered(area)


# --------------------------------------------------------------------------
# Input
# --------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if step == Step.IDLE or step == Step.INTRO or step == Step.BRIEF or step == Step.RESULT:
		return
	if event is InputEventMouseMotion:
		_mouse_pos = event.position
		_hover_label.position = event.position + Vector2(18, 8)
		return
	var pressed := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_mouse_pos = event.position
		pressed = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		pressed = true
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	match step:
		Step.GATHER:
			if event is InputEventMouseButton and _hovered:
				_pick(_hovered)
		Step.KNEAD:
			_dough = minf(_dough + knead_per_press, 1.0)
			_squash(bowl, 0.12)
			if _dough >= 1.0:
				_next_step_after(1.0, "Lovely and smooth! Good work.",
					_brief.bind("Step 3/4: Bake", BRIEF_BAKE, _go_bake))
		Step.SLICE:
			_try_cut()


func _pick(area: Area3D) -> void:
	var key := String(area.name)
	if key in _gathered:
		return
	if key in RECIPE:
		_gathered.append(key)
		_hop(area)
		if _gathered.size() == RECIPE.size():
			_set_hovered(null)
			_next_step_after(1.0, "That's everything!",
				_brief.bind("Step 2/4: Knead", BRIEF_KNEAD, _go_knead))
			return
		_say("Yes, the %s!" % LABELS[key].to_lower())
	else:
		_time_left -= wrong_item_penalty
		_shake(area)
		_say("%s? That's not in the recipe!  (-%d s)" % [LABELS.get(key, key), int(wrong_item_penalty)])
	_update_gather_hint()


func _try_cut() -> void:
	var tw := create_tween()
	tw.tween_property(knife, "position:y", _knife_home.origin.y + 0.08, 0.06)
	tw.tween_property(knife, "position:y", _knife_home.origin.y, 0.12)
	if _marker >= _zone_start and _marker <= _zone_start + slice_zone_width:
		_cuts += 1
		if _cuts >= cuts_needed:
			_win()
			return
		_say("A clean slice!")
		_new_slice_zone()
	else:
		_misses += 1
		if _misses > misses_allowed:
			_fail("Crumbled!", "Oh, it's all crumbs now. Steady hands, little one.")
			return
		_say("Careful, that one crumbled!")
	_update_slice_hint()


func _new_slice_zone() -> void:
	_zone_start = randf_range(0.05, 0.95 - slice_zone_width)


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

func _reset_props() -> void:
	bowl.transform = _bowl_home
	knife.transform = _knife_home
	lid.visible = false
	fire_light.light_energy = 0.0
	_gathered.clear()


## The kitchen camera can see the player standing in the bakery, so hide the
## player's capsule (and crosshair) while the minigame runs.
func _hide_player(player: Node) -> void:
	_hidden_player_parts.clear()
	for part in player.find_children("*", "", true, false):
		if (part is GeometryInstance3D or part is CanvasLayer) and part.visible:
			part.visible = false
			_hidden_player_parts.append(part)


func _show_player() -> void:
	for part in _hidden_player_parts:
		if is_instance_valid(part):
			part.visible = true
	_hidden_player_parts.clear()


func _lower_arms(character: Node) -> void:
	if character == null:
		return
	preload("res://Scripts/relax_arms.gd").relax(character, 72.0)


func _set_hovered(area: Area3D) -> void:
	if area == _hovered:
		return
	if _hovered:
		_hovered.scale = Vector3.ONE
	_hovered = area
	if _hovered and not String(_hovered.name) in _gathered:
		_hovered.scale = Vector3.ONE * 1.08
		_hover_label.text = LABELS.get(String(_hovered.name), String(_hovered.name))
		_hover_label.visible = true
	else:
		_hover_label.visible = false


func _hop(node: Node3D) -> void:
	var y := node.position.y
	var tw := create_tween()
	tw.tween_property(node, "position:y", y + 0.35, 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "position:y", y, 0.2).set_ease(Tween.EASE_IN)


func _shake(node: Node3D) -> void:
	var x := node.position.x
	var tw := create_tween()
	for i in 3:
		tw.tween_property(node, "position:x", x + 0.05, 0.04)
		tw.tween_property(node, "position:x", x - 0.05, 0.04)
	tw.tween_property(node, "position:x", x, 0.04)


func _squash(node: Node3D, amount: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3(1.0 + amount, 1.0 - amount, 1.0 + amount), 0.05)
	tw.tween_property(node, "scale", Vector3.ONE, 0.1)


func _update_gather_hint() -> void:
	_set_step("Step 1/4: Gather", "Click the ingredients from memory.   Gathered %d / %d" \
		% [_gathered.size(), RECIPE.size()])


func _update_slice_hint() -> void:
	_set_step("Step 4/4: Slice", "Press SPACE or click when the marker is in the orange zone.   Slices %d / %d   Misses left %d" \
		% [_cuts, cuts_needed, misses_allowed - _misses])


func _set_step(title: String, hint: String) -> void:
	_step_label.text = title
	_hint_label.text = hint


func _say(text: String) -> void:
	_speech_name.text = baker_name
	_speech_text.text = text


# --------------------------------------------------------------------------
# UI (built in code so the scene stays simple to drop in)
# --------------------------------------------------------------------------

func _build_ui() -> void:
	# Same look as the dialogue box: plain serif, greyscale with the dialogue's orange accent.
	# No boxes behind floating text, just a thin dark outline.
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	_ui.add_child(root)

	# Top: step title, hint, timer and meter
	var top := VBoxContainer.new()
	_top = top
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 40
	top.offset_right = -40
	top.offset_top = 20
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)

	_step_label = UIStyle.label("", 30)
	top.add_child(_step_label)
	_hint_label = UIStyle.label("", 20)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(_hint_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 12)
	_timer_bar.show_percentage = false
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	_timer_bar.add_theme_stylebox_override("fill", fill)
	top.add_child(_timer_bar)

	_meter = Control.new()
	_meter.custom_minimum_size = Vector2(0, 34)
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.draw.connect(_draw_meter)
	top.add_child(_meter)

	# Bottom: what the baker says while you work (floating text, no box)
	var speech := VBoxContainer.new()
	_speech = speech
	speech.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	speech.offset_left = 40
	speech.offset_right = -40
	speech.offset_top = -110
	speech.offset_bottom = -24
	speech.grow_vertical = Control.GROW_DIRECTION_BEGIN
	speech.alignment = BoxContainer.ALIGNMENT_END
	speech.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(speech)
	_speech_name = UIStyle.label("", 20, UIStyle.TEXT_DIM)
	speech.add_child(_speech_name)
	_speech_text = UIStyle.label("", 24)
	_speech_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech.add_child(_speech_text)

	# Bottom: the Baker's explanation before each step, in the dialogue box style
	_build_brief_box(root)

	# Hover tooltip for ingredients
	_hover_label = UIStyle.label("", 22)
	_hover_label.visible = false
	root.add_child(_hover_label)

	# Center: result (no panel behind it)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	_result_panel = box
	_result_title = UIStyle.label("", 36)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_title)
	_result_text = UIStyle.label("", 22)
	_result_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_result_text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	_start_button = _make_button("Let's bake!", _begin_run)
	buttons.add_child(_start_button)
	_retry_button = _make_button("Try again", _begin_run)
	UIStyle.make_accent(_retry_button)
	buttons.add_child(_retry_button)
	_done_button = _make_button("Done", finish)
	buttons.add_child(_done_button)
	_result_panel.visible = false


func _build_brief_box(root: Control) -> void:
	# Mirrors dialogue/dialogue_ui.tscn: black box along the bottom, name, text, Next button.
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bg.offset_top = -225
	bg.offset_bottom = 0
	bg.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bg.visible = false
	root.add_child(bg)
	_brief_box = bg
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_bottom", 18)
	bg.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	row.add_child(left)
	var name_label := Label.new()
	name_label.text = baker_name
	name_label.add_theme_font_size_override("font_size", 30)
	left.add_child(name_label)
	_brief_text = RichTextLabel.new()
	_brief_text.bbcode_enabled = true
	_brief_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_brief_text)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(column)
	_brief_button = _make_button("Next", _on_brief_next)
	_brief_button.custom_minimum_size = Vector2(120, 44)
	column.add_child(_brief_button)


func _draw_meter() -> void:
	var w := _meter.size.x
	var h := _meter.size.y
	var bar := Rect2(0, 8, w, h - 16)
	_meter.draw_rect(bar, GREY_BAR)
	match step:
		Step.KNEAD:
			_meter.draw_rect(Rect2(bar.position, Vector2(w * _dough, bar.size.y)), ACCENT)
		Step.BAKE:
			# Heat gauge: safe zone (orange), burn zone (black), heat needle,
			# bake progress along the bottom, burn progress along the top.
			_meter.draw_rect(Rect2(w * heat_zone_min, bar.position.y, w * (heat_zone_max - heat_zone_min), bar.size.y), ACCENT)
			_meter.draw_rect(Rect2(w * burn_heat, bar.position.y, w * (1.0 - burn_heat), bar.size.y), Color.BLACK)
			_draw_needle(w * _heat, h)
			_meter.draw_rect(Rect2(0, h - 3, w * (_baked / bake_seconds_needed), 3), Color.WHITE)
			_meter.draw_rect(Rect2(0, 0, w * (_burn / burn_seconds_allowed), 3), GREY_MID)
		Step.SLICE:
			_meter.draw_rect(Rect2(w * _zone_start, bar.position.y, w * slice_zone_width, bar.size.y), ACCENT)
			_draw_needle(w * _marker, h)
	_meter.draw_rect(bar, GREY_MID, false, 1.0)


func _draw_needle(x: float, h: float) -> void:
	_meter.draw_rect(Rect2(x - 3, 0, 6, h), Color.BLACK)
	_meter.draw_rect(Rect2(x - 2, 1, 4, h - 2), Color.WHITE)


func _make_button(text: String, action: Callable) -> Button:
	var b := UIStyle.button(text, action)
	UIStyle.outline(b, 4)
	return b
