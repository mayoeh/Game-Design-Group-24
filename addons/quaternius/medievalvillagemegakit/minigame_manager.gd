extends Node

# game signals
signal game_started
signal game_finished(flowers_collected: int)

# main game vars
@export var starting_time: float = 30.0
@export var bee_penalty: float = 5.0

var time_remaining: float
var flowers_collected: int = 0

# UI vars
var _ui: CanvasLayer
var _timer_bar: ProgressBar
var _flower_label: Label
var _timer_label: Label

var _result_panel: PanelContainer
var _result_title: Label
var _result_text: Label

var _start_button: Button
var _done_button: Button

var _hud: VBoxContainer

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

func start_minigame():
	if state != State.IDLE:
		return
	
	state = State.INTRO
	_ui.visible = true
	_hud.visible = false
	_result_panel.visible = true
	
	_result_title.text = "Flower Gathering with Annie!"
	_result_text.text = "Collect as many flowers as you can before time runs out. Watch out for bees!"
	
	_start_button.visible = true
	_done_button.visible = false
	
func _begin_playing():
	state = State.PLAYING
	_has_finished = false
	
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
	
	# connect each flower's collected signal with manager
	# FlowerField is a sibling of this node (both are children of FlowerMinigame)
	for flower in $"../FlowerField".get_children():
		flower.flower_collected.connect(collect_flower)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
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
	
	flowers_collected += 1
	
	if has_bee:
		time_remaining = maxf(time_remaining - bee_penalty, 0.0)
		_flash_timer_red() # player feedback
	
	_update_ui()
	if time_remaining <= 0:
		_end_minigame()


func _end_minigame():
	if _has_finished:
		return
	
	_has_finished = true
	state = State.RESULTS
	
	_hud.visible = false
	_result_panel.visible = true
	_result_title.text = "Time's Up!"
	_result_text.text = "You collected %d flowers for Annie" % flowers_collected
	
	_start_button.visible = false
	_done_button.visible = true
	

# on done button click, clean up scene
func _finish_minigame():
	_ui.visible = false
	state = State.IDLE
	
	game_finished.emit(flowers_collected)
	_has_finished = false
	
	# TODO: trigger ending dialogue scenes with annie

func _update_ui():
	_timer_bar.value = time_remaining
	_timer_label.text = "%.1f s" % time_remaining
	
	_flower_label.text = "Flowers: %d" % flowers_collected


func _flash_timer_red():
	if _bee_flash_active:
		return
	_bee_flash_active = true
	
	var tween = create_tween()
	tween.tween_property(
		_timer_bar,
		"modulate",
		Color.RED,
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
	# main UI layer
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	
	# fullscreen root container
	var root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(root)
	
	# top gameplay HUD
	_hud = VBoxContainer.new()
	_hud.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hud.offset_left = 40
	_hud.offset_right = -40
	_hud.offset_top = 25
	_hud.add_theme_constant_override("separation", 8)
	root.add_child(_hud)
	
	# title & flower counter
	var top_row = HBoxContainer.new()
	_hud.add_child(top_row)
	
	var title = Label.new()
	title.text = "Flower Gathering"
	title.add_theme_font_size_override("font_size", 24)
	top_row.add_child(title)
	
	# push flower counter to the right
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)
	
	_flower_label = Label.new()
	_flower_label.text = "Flowers: 0"
	_flower_label.add_theme_font_size_override("font_size", 22)
	top_row.add_child(_flower_label)
	
	# timer label
	_timer_label = Label.new()
	_timer_label.text = "30.0 s"
	_timer_label.add_theme_font_size_override("font_size", 20)
	_hud.add_child(_timer_label)
	
	# timer bar
	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 18)
	_timer_bar.show_percentage = false
	_timer_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	# timer bar colors
	var fill = StyleBoxFlat.new()
	fill.bg_color = Color(0.45, 0.75, 0.4)
	
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.2, 0.15, 0.8)
	
	_timer_bar.add_theme_stylebox_override("fill", fill)
	_timer_bar.add_theme_stylebox_override("background", bg)
	
	_hud.add_child(_timer_bar)
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
