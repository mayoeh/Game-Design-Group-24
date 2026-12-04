extends Node

signal minigame_ended

@export var starting_time: float = 30.0

var time_remaining: float
var flowers_collected: int = 0
var game_active: bool = false

func start_minigame():
	time_remaining = starting_time
	flowers_collected = 0
	game_active = true

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# connect each flower's collected signal with manager
	# FlowerField is a sibling of this node (both are children of FlowerMinigame)
	for flower in $"../FlowerField".get_children():
		flower.flower_collected.connect(collect_flower)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if not game_active:
		return
	
	time_remaining -= delta
	time_remaining = max(time_remaining, 0)

func collect_flower(has_bee: bool):
	if not game_active:
		return
	
	flowers_collected += 1
	
	if has_bee:
		time_remaining = max(time_remaining - 5.0, 0)
		print("Ouch! A bee!")
		
		if time_remaining <= 0:
			end_minigame()

func end_minigame():
	print("Times Up!")
	# TODO: trigger ending scenes with annie instead of pritn statemtn
