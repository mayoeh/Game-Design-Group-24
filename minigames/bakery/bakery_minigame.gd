extends Node3D
## Festival bread minigame for the baker scene.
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

const GREY_LIGHT := Color(0.85, 0.85, 0.85)
const GREY_MID := Color(0.5, 0.5, 0.5)
const GREY_BAR := Color(0.2, 0.2, 0.2, 0.8)

enum Step { IDLE, INTRO, GATHER_SHOW, GATHER, KNEAD, BAKE, SLICE, RESULT }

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
## Optional: the player node to pause while the minigame runs. Left empty, it uses
## whichever body in the "player" group walked into the StartZone.
@export var player_path: NodePath
## Let the player play again after winning by walking back into the StartZone.
@export var replay_after_win := false
## The character GLBs have no animations, so they load in a T-pose.
## When on, the baker's arms are lowered to her sides at start.
@export var lower_baker_arms := true

@export_group("Gather")
@export var recipe_show_time := 4.0
@export var gather_time := 15.0
@export var wrong_item_penalty := 3.0
@export_group("Knead")
@export var knead_time := 8.0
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
var _zone_armed := true
var _won_once := false

# UI
var _ui: CanvasLayer
var _step_label: Label
var _hint_label: Label
var _timer_bar: ProgressBar
var _meter: Control
var _speech_name: Label
var _speech_text: Label
var _hover_label: Label
var _result_panel: PanelContainer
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
	start_zone.body_exited.connect(_on_start_zone_exited)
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


func _on_start_zone_entered(body: Node3D) -> void:
	if not body.is_in_group("player") or not _zone_armed or step != Step.IDLE:
		return
	if _won_once and not replay_after_win:
		return
	_zone_armed = false
	start(body)


func _on_start_zone_exited(body: Node3D) -> void:
	# The player has to leave the bakery area before it can start again.
	if body.is_in_group("player") and step == Step.IDLE:
		_zone_armed = true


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
	_ui.visible = true
	_go_intro()


## Leave the minigame and hand control back to the player.
func finish() -> void:
	_run_id += 1
	step = Step.IDLE
	_ui.visible = false
	fire_light.light_energy = 0.0
	if is_instance_valid(_player):
		_player.process_mode = Node.PROCESS_MODE_INHERIT
	_player = null
	if _success:
		_won_once = true
	if is_instance_valid(_prev_camera) and _prev_camera != camera:
		_prev_camera.make_current()
	Input.mouse_mode = _prev_mouse_mode
	minigame_finished.emit(_success)


# --------------------------------------------------------------------------
# Flow
# --------------------------------------------------------------------------

func _go_intro() -> void:
	_run_id += 1
	step = Step.INTRO
	_reset_props()
	_set_step("Festival Bread", "Help %s bake bread for the festival." % baker_name)
	_say("Ah, there's my helper! The whole city wants bread for the festival. Ready to bake with me?")
	_timer_bar.visible = false
	_meter.visible = false
	_result_panel.visible = true
	_result_title.text = "Bake with %s" % baker_name
	_result_text.text = "4 steps, each against the clock.\nFail one and the loaf is ruined!"
	_start_button.visible = true
	_retry_button.visible = false
	_done_button.visible = false


func _begin_run() -> void:
	_run_id += 1
	_result_panel.visible = false
	_reset_props()
	_go_gather_show()


func _go_gather_show() -> void:
	step = Step.GATHER_SHOW
	_gathered.clear()
	var names: PackedStringArray = []
	for key in RECIPE:
		names.append(LABELS[key])
	_set_step("Step 1/4: Gather", "Remember these!   " + ",   ".join(names))
	_say("Listen close, I'll only say it once: flour, apples, water and honey.")
	_timer_bar.visible = false
	_meter.visible = false
	var id := _run_id
	await get_tree().create_timer(recipe_show_time).timeout
	if id != _run_id:
		return
	_go_gather()


func _go_gather() -> void:
	step = Step.GATHER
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
	_say("Now put your back into it! Knead, knead, knead!")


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
	_set_step("Step 3/4: Bake", "HOLD space or left mouse to stoke the fire. Keep the needle in the light zone, out of the black!")
	_say("Into the hearth! Not too cold, not too hot... the wind likes to play with the flames.")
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
	_say("Smells perfect! Now slice it neatly, one slice for every table.")
	var tw := create_tween()
	tw.tween_property(bowl, "global_position", plate_spot.global_position, 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _next_step_after(delay: float, line: String, next: Callable) -> void:
	# Brief pause with a comment from the baker between steps.
	var id := _run_id
	step = Step.IDLE
	_timer_bar.visible = false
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
	_say("Golden as the festival bells! Every table in the city will have a slice. Thank you, little one.")
	_show_result("Festival bread baked!", "%s is proud of you." % baker_name, true)


func _show_result(title: String, text: String, won: bool) -> void:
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
		_next_step_after(1.2, "Out it comes! Careful, it's hot.", _go_slice)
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
	if step == Step.IDLE or step == Step.INTRO or step == Step.RESULT:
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
				_next_step_after(1.0, "Lovely and smooth! Good work.", _go_bake)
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
			_next_step_after(1.0, "That's everything! Into the bowl it goes.", _go_knead)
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


func _lower_arms(character: Node) -> void:
	if character == null:
		return
	var found := character.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skel: Skeleton3D = found[0]
	_rotate_bone_global(skel, "upper_arm.L", deg_to_rad(72.0))
	_rotate_bone_global(skel, "upper_arm.R", deg_to_rad(-72.0))


func _rotate_bone_global(skel: Skeleton3D, bone_name: String, angle: float) -> void:
	var bone := skel.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skel.get_bone_parent(bone)
	var parent_basis := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var rotated := Basis(Vector3.FORWARD, -angle) * skel.get_bone_global_pose(bone).basis
	skel.set_bone_pose_rotation(bone, (parent_basis.inverse() * rotated).get_rotation_quaternion())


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
	_set_step("Step 4/4: Slice", "Press SPACE or click when the marker is in the light zone.   Slices %d / %d   Misses left %d" \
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
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	_ui.add_child(root)

	# Top: step title, hint, timer and meter
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 40
	top.offset_right = -40
	top.offset_top = 20
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)

	_step_label = _make_label(28)
	top.add_child(_step_label)
	_hint_label = _make_label(18)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(_hint_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 14)
	_timer_bar.show_percentage = false
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = GREY_LIGHT
	var bg := StyleBoxFlat.new()
	bg.bg_color = GREY_BAR
	_timer_bar.add_theme_stylebox_override("fill", fill)
	_timer_bar.add_theme_stylebox_override("background", bg)
	top.add_child(_timer_bar)

	_meter = Control.new()
	_meter.custom_minimum_size = Vector2(0, 34)
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.draw.connect(_draw_meter)
	top.add_child(_meter)

	# Bottom: baker speech box
	var speech := PanelContainer.new()
	speech.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	speech.offset_left = 40
	speech.offset_right = -40
	speech.offset_top = -120
	speech.offset_bottom = -20
	speech.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(speech)
	var speech_box := VBoxContainer.new()
	speech_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech.add_child(speech_box)
	_speech_name = _make_label(18)
	speech_box.add_child(_speech_name)
	_speech_text = _make_label(18)
	_speech_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech_box.add_child(_speech_text)

	# Hover tooltip for ingredients
	_hover_label = _make_label(18)
	_hover_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hover_label.add_theme_constant_override("outline_size", 4)
	_hover_label.visible = false
	root.add_child(_hover_label)

	# Center: intro / result panel
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_result_panel = PanelContainer.new()
	_result_panel.custom_minimum_size = Vector2(420, 0)
	_result_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(_result_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_result_panel.add_child(box)
	_result_title = _make_label(26)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_title)
	_result_text = _make_label(18)
	_result_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	_start_button = _make_button("Let's bake!", _begin_run)
	buttons.add_child(_start_button)
	_retry_button = _make_button("Try again", _begin_run)
	buttons.add_child(_retry_button)
	_done_button = _make_button("Done", finish)
	buttons.add_child(_done_button)
	_result_panel.visible = false


func _draw_meter() -> void:
	var w := _meter.size.x
	var h := _meter.size.y
	var bar := Rect2(0, 8, w, h - 16)
	_meter.draw_rect(bar, GREY_BAR)
	match step:
		Step.KNEAD:
			_meter.draw_rect(Rect2(bar.position, Vector2(w * _dough, bar.size.y)), GREY_LIGHT)
		Step.BAKE:
			# Heat gauge: safe zone (light), burn zone (black), heat needle,
			# bake progress along the bottom, burn progress along the top.
			_meter.draw_rect(Rect2(w * heat_zone_min, bar.position.y, w * (heat_zone_max - heat_zone_min), bar.size.y), GREY_LIGHT)
			_meter.draw_rect(Rect2(w * burn_heat, bar.position.y, w * (1.0 - burn_heat), bar.size.y), Color.BLACK)
			_draw_needle(w * _heat, h)
			_meter.draw_rect(Rect2(0, h - 3, w * (_baked / bake_seconds_needed), 3), Color.WHITE)
			_meter.draw_rect(Rect2(0, 0, w * (_burn / burn_seconds_allowed), 3), GREY_MID)
		Step.SLICE:
			_meter.draw_rect(Rect2(w * _zone_start, bar.position.y, w * slice_zone_width, bar.size.y), GREY_LIGHT)
			_draw_needle(w * _marker, h)
	_meter.draw_rect(bar, GREY_MID, false, 1.0)


func _draw_needle(x: float, h: float) -> void:
	_meter.draw_rect(Rect2(x - 3, 0, 6, h), Color.BLACK)
	_meter.draw_rect(Rect2(x - 2, 1, 4, h - 2), Color.WHITE)


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _make_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 36)
	b.pressed.connect(action)
	return b


func _make_theme() -> Theme:
	# Minimal greyscale theme with a plain serif system font.
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif", "DejaVu Serif", "serif"])
	t.default_font = font
	t.default_font_size = 18
	t.set_color("font_color", "Label", Color.WHITE)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(state, "Button", Color.WHITE)
	t.set_stylebox("normal", "Button", _flat(Color(0, 0, 0, 0.6)))
	t.set_stylebox("hover", "Button", _flat(Color(0.25, 0.25, 0.25, 0.8)))
	t.set_stylebox("pressed", "Button", _flat(Color(0.4, 0.4, 0.4, 0.8)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	return t


func _panel_style() -> StyleBoxFlat:
	var s := _flat(Color(0, 0, 0, 0.75))
	s.set_content_margin_all(14)
	return s


func _flat(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = GREY_MID
	s.set_border_width_all(1)
	s.set_content_margin_all(8)
	return s
