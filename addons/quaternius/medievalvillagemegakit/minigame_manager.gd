extends Node

const UIStyle := preload("res://ui/ui_style.gd")

# game signals
signal game_started
signal game_finished(flowers_collected: int)

# main game vars
@export var starting_time: float = 30.0
@export var bee_penalty: float = 5.0
## How long the instructions stay up before picking starts by itself.
@export var intro_seconds: float = 3.0
## How long the result stays up before it closes by itself (any key/click closes it sooner).
@export var result_seconds: float = 4.0

var time_remaining: float
var flowers_collected: int = 0
var total_flowers: int = 0
var _good_total: int = 0 # flowers without a bee: picking them all ends the game early

# UI vars
var _ui: CanvasLayer
var _timer_bar: ProgressBar
var _flower_label: Label
var _timer_label: Label

var _result_panel: VBoxContainer
var _result_title: Label
var _result_text: Label

var _hint_label: Label
var _phase_timer: float = 0.0 # counts down the intro / result screens

var _hud: VBoxContainer
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED

# game states
enum State{
	IDLE, # before minigame starts
	INTRO, # when instructions displayed
	PLAYING, # when playing minigame
	RESULTS # when game results displayed
}
var state: State = State.IDLE

# bool flags
var _bee_flash_active: bool = false # to manage overlapping bee penalty anims
var _has_finished: bool = false # to prevent minigame from finishing more than once

func set_flowers_active(active: bool):
	for flower in $"../FlowerField".get_children():
		flower.monitoring = active

func start_minigame():
	if state != State.IDLE:
		return
	
	# Picking is done by walking with the mouse captured for looking, so the game
	# never frees the mouse: no buttons, the intro and result screens run on timers.
	_previous_mouse_mode = Input.MOUSE_MODE_CAPTURED
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	state = State.INTRO
	_phase_timer = intro_seconds
	add_to_group("hides_task_hud")
	_ui.visible = true
	_hud.visible = false
	_result_panel.visible = true
	
	_result_title.text = "Flower Gathering with Annie!"
	_result_text.text = "Pick all %d flowers before time runs out. Watch out for bees!" % _good_total
	
	_hint_label.text = "Get ready..."
	
func _begin_playing():
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	state = State.PLAYING
	_has_finished = false
	
	set_flowers_active(true)
	
	time_remaining = starting_time
	flowers_collected = 0 # reset just in case
	
	_result_panel.visible = false
	_hud.visible = true
	
	_timer_bar.max_value = starting_time
	_timer_bar.modulate = Color.WHITE
	
	_update_ui()
	game_started.emit()

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_build_ui()
	_ui.visible = false
	
	# get tot num flowers and connect each flower's collected signal to manager
	var flowers = $"../FlowerField".get_children()
	total_flowers = flowers.size()
	_good_total = _good_flowers_total()

	for flower in flowers:
		flower.flower_collected.connect(collect_flower)
	
	set_flowers_active(false)
	
## Flowers that count (the bee-free ones): Annie's "more than half" check uses this.
func get_total_flowers() -> int:
	return _good_total

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if state == State.INTRO:
		_phase_timer -= delta
		if _phase_timer <= 0.0:
			_begin_playing()
		return
	if state == State.RESULTS:
		_phase_timer -= delta
		if _phase_timer <= 0.0:
			_finish_minigame()
		return
	if state != State.PLAYING:
		return
	
	time_remaining -= delta
	time_remaining = max(time_remaining, 0)
	
	_update_ui()
	
	if time_remaining <= 0:
		_end_minigame()


func collect_flower(has_bee: bool):
	if state != State.PLAYING:
		return
	
	# A flower with a bee only costs time: it never counts toward the 8.
	if has_bee:
		time_remaining = maxf(time_remaining - bee_penalty, 0.0)
		_flash_timer_red() # player feedback
	else:
		flowers_collected += 1
	
	_update_ui()
	
	# Every bee-free flower picked (all 8): done early, as a success.
	if flowers_collected >= _good_total or _good_flowers_left() == 0:
		_end_minigame()
	elif time_remaining <= 0:
		_end_minigame()


## Bee-free flowers still in the field. A picked flower is flagged `collected`
## before it frees itself, so it no longer counts.
func _good_flowers_left() -> int:
	var left := 0
	for flower in $"../FlowerField".get_children():
		if not flower.get("collected") and not flower.get("has_bee"):
			left += 1
	return left


func _good_flowers_total() -> int:
	var n := 0
	for flower in $"../FlowerField".get_children():
		if not flower.get("has_bee"):
			n += 1
	return n


func _end_minigame():
	if _has_finished:
		return
	
	_has_finished = true
	state = State.RESULTS
	
	set_flowers_active(false)
	
	_phase_timer = result_seconds
	
	_hud.visible = false
	_result_panel.visible = true
	
	
	if _good_flowers_left() == 0:
		_result_title.text = "All %d Flowers Collected!" % _good_total
	else:
		_result_title.text = "Time's Up!"
	_result_text.text = "You collected %d of %d flowers for Annie" % [flowers_collected, _good_total]
	_hint_label.text = "Press any key to continue"
	

# Any key or click closes the result screen early (works with the mouse captured).
func _input(event: InputEvent) -> void:
	if state != State.RESULTS or _phase_timer > result_seconds - 0.6:
		return # ignore keys still held from playing
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
			or (event is InputEventMouseButton and event.pressed)
	if pressed:
		get_viewport().set_input_as_handled()
		_finish_minigame()


# result screen closed: clean up scene
func _finish_minigame():
	if state != State.RESULTS:
		return
	_ui.visible = false
	state = State.IDLE
	remove_from_group("hides_task_hud")
	
	Input.set_mouse_mode(_previous_mouse_mode)
	
	game_finished.emit(flowers_collected)
	_has_finished = false
	

func _update_ui():
	_timer_bar.value = time_remaining
	_timer_label.text = "%.1f s" % time_remaining
	
	_flower_label.text = "Flowers: %d / %d" % [flowers_collected, _good_total]


func _flash_timer_red():
	if _bee_flash_active:
		return
	_bee_flash_active = true
	
	var tween = create_tween()
	tween.tween_property(
		_timer_bar,
		"modulate",
		UIStyle.ACCENT * 1.4,
		0.15
	)
	tween.tween_property(
		_timer_bar,
		"modulate",
		Color.WHITE,
		0.15
	)
	
	tween.tween_callback(func(): _bee_flash_active = false)


func _build_ui():
	# Same look as the dialogue box: plain serif, greyscale, no boxes behind the text
	# (a thin dark outline keeps it readable over the meadow).
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	
	# fullscreen root container
	var root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	_ui.add_child(root)
	
	# top gameplay HUD
	_hud = VBoxContainer.new()
	_hud.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hud.offset_left = 40
	_hud.offset_right = -40
	_hud.offset_top = 25
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_constant_override("separation", 8)
	root.add_child(_hud)
	
	# title & flower counter
	var top_row = HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(top_row)
	
	# centre: intro instructions and game results (no panel behind them)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_result_panel = VBoxContainer.new()
	_result_panel.custom_minimum_size = Vector2(620, 0)
	_result_panel.add_theme_constant_override("separation", 16)
	center.add_child(_result_panel)
	var panel_contents = _result_panel

	# panel title
	_result_title = UIStyle.label("Flower Gathering with Annie!", 34)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_contents.add_child(_result_title)

	# instructions / results text
	_result_text = UIStyle.label("Collect as many flowers as you can!", 22)
	_result_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_contents.add_child(_result_text)

	# small italic hint under the text ("Get ready..." / "Press any key to continue")
	_hint_label = UIStyle.label("", 18)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_color_override("font_color", UIStyle.ACCENT)
	_hint_label.add_theme_font_override("font", UIStyle.italic_font())
	panel_contents.add_child(_hint_label)

	# initially hide the panel
	_result_panel.visible = false
	
	var title = UIStyle.label("Flower Gathering", 28)
	top_row.add_child(title)
	
	# push flower counter to the right
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)
	
	_flower_label = UIStyle.label("Flowers: 0", 24)
	top_row.add_child(_flower_label)
	
	# timer label
	_timer_label = UIStyle.label("30.0 s", 20)
	_hud.add_child(_timer_label)
	
	# timer bar (greyscale, from the shared theme)
	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 14)
	_timer_bar.show_percentage = false
	_timer_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_timer_bar)
