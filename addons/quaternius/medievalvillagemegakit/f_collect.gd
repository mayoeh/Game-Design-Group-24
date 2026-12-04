extends Area3D

signal flower_collected(has_bee: bool)

@export var has_bee: bool = false
var collected: bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body):
	if collected:
		return
	
	if body.is_in_group("player"):
		collected = true
		flower_collected.emit(has_bee)
		queue_free()

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
