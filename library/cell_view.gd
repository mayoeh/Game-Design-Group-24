extends Node3D
## The cell door stays shut. When the child's dialogue starts (the player reaches the
## bottom of the dungeon stairs), the view cuts to this camera inside the cell so you
## see the child's state through the dialogue, then cuts back to the player.
## If the child is freed, the cell door swings open.

@export var talker_name := "ChildChoiceTalk"     ## made under the Library by endings.gd
@export var look_at_point := Vector3(-14.8, 1.35, -147.9)   ## library-local: the child
@export var door_name := "Door_8_Round"
@export var door_open_degrees := 90.0

@onready var _camera: Camera3D = $Camera3D

var _previous_camera: Camera3D
var _door_opened := false


func _ready() -> void:
	var library := get_parent() as Node3D
	_camera.look_at(library.to_global(look_at_point), Vector3.UP)
	var state := get_node_or_null("/root/OmelasState")
	if state and state.has_signal("ending_choice_changed"):
		state.ending_choice_changed.connect(_on_choice)


func _process(_delta: float) -> void:
	var talker := get_parent().get_node_or_null(talker_name)
	var talking := talker != null and bool(talker.get("_dialogue_active"))
	if talking and not _camera.current:
		_previous_camera = get_viewport().get_camera_3d()
		_camera.make_current()
	elif not talking and _camera.current:
		_camera.clear_current(false)
		if is_instance_valid(_previous_camera):
			_previous_camera.make_current()


func _on_choice(choice: String) -> void:
	if choice != "free_child" or _door_opened:
		return
	var door := get_parent().find_child(door_name, true, false) as Node3D
	if door == null:
		return
	_door_opened = true
	var target := door.rotation + Vector3(0.0, deg_to_rad(door_open_degrees), 0.0)
	create_tween().tween_property(door, "rotation", target, 1.5).set_trans(Tween.TRANS_SINE)
