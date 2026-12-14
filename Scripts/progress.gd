extends Node
## Tracks the three festival minigames and unlocks the library once all are done.
## Autoloaded as "Progress".
##
## It finds the minigames by itself as the main scene loads, so the minigame
## scripts don't need to know about it:
##   - "flowers": every flower without a bee in the flower field is picked
##                (anything with a flower_collected(has_bee) signal).
##   - "bakery":  the bakery minigame emits minigame_finished(true).
##   - "maze":    the player finishes the first talk with Mayor Lewis, who is
##                lost in the hedge maze (dialogue trigger using mayor_lewis.json).
## Other code can also call Progress.complete("flowers") etc. directly.
##
## In debug builds, U marks everything done (for testing the library).

signal minigame_completed(id: String)
signal library_unlocked

const MINIGAMES: Array[String] = ["flowers", "bakery", "maze"]
const MAZE_DIALOGUE := "mayor_lewis.json"

var completed: Dictionary = {}

var _flowers_needed: int = 0
var _flowers_picked: int = 0
var _maze_triggers: Array[Node] = []


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func complete(id: String) -> void:
	if completed.get(id, false):
		return
	completed[id] = true
	print("Progress: %s done (%d/%d)" % [id, completed_count(), MINIGAMES.size()])
	minigame_completed.emit(id)
	if is_library_unlocked():
		library_unlocked.emit()


func is_done(id: String) -> bool:
	return completed.get(id, false)


func completed_count() -> int:
	var n := 0
	for id in MINIGAMES:
		if is_done(id):
			n += 1
	return n


func is_library_unlocked() -> bool:
	return completed_count() == MINIGAMES.size()


func reset() -> void:
	completed.clear()
	_flowers_picked = 0


func _on_node_added(node: Node) -> void:
	if node.has_signal("flower_collected"):
		if not bool(node.get("has_bee")):
			_flowers_needed += 1
		node.flower_collected.connect(_on_flower_collected)
	elif node.has_signal("minigame_finished"):
		node.minigame_finished.connect(_on_bakery_finished)
	elif "dialogue_data_path" in node and str(node.get("dialogue_data_path")).ends_with(MAZE_DIALOGUE):
		_maze_triggers.append(node)


func _on_flower_collected(has_bee: bool) -> void:
	if has_bee:
		return
	_flowers_picked += 1
	if _flowers_needed > 0 and _flowers_picked >= _flowers_needed:
		complete("flowers")


func _on_bakery_finished(success: bool) -> void:
	if success:
		complete("bakery")


func _process(_delta: float) -> void:
	if is_done("maze"):
		return
	for trigger in _maze_triggers:
		if is_instance_valid(trigger) and trigger.get("first_conversation_complete"):
			complete("maze")
			return


func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed \
			and not event.echo and event.keycode == KEY_U:
		for id in MINIGAMES:
			complete(id)
