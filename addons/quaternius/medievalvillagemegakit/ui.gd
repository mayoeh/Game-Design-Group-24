extends CanvasLayer

@onready var timer_bar = $TimerBar
@onready var flower_counter = $FlowerCounter

var time_remaining: float = 30.0
var game_active: bool = true

func update_timer(time_remaining):
	timer_bar.value = time_remaining
	
func update_flower_count(count):
	flower_counter.text = "Flowers: " + str(count)

# Called when the node enters the scene tree for the first time.
func _ready():
	timer_bar.max_value = time_remaining
	timer_bar.value = time_remaining

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if game_active and time_remaining > 0:
		time_remaining -= delta
		timer_bar.value = time_remaining
	
	if time_remaining <= 0 and game_active:
		game_active = false
		end_minigame()

func end_minigame():
	print("Times Up!")
	# TODO: trigger ending scenes with annie instead of pritn statemtn

func flash_timer_red():
	var tween = create_tween()
	
	tween.tween_property(
		timer_bar,
		"modulate",
		Color.RED,
		0.15
	)
	
	tween.tween_property(
		timer_bar,
		"modulate",
		Color.WHITE,
		0.15
	)

	tween.tween_property(
		timer_bar,
		"modulate",
		Color.RED,
		0.15
	)

	tween.tween_property(
		timer_bar,
		"modulate",
		Color.WHITE,
		0.15
	)
