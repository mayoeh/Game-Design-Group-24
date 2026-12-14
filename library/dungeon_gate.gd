extends Node3D
## Keeps the doorway down to the dungeon shut until the player has heard the
## librarian out (reached the "visit_the_child" line in dialogue/librarian.json).
## Walking up to the doorway before that shows a short note.

@export var librarian_talk_path: NodePath = ^"../Librarian/LibrarianTalk"
@export var open_after_node := "visit_the_child"
@export_multiline var closed_text := "The librarian is watching that door. Talk to them first."

const UIStyle := preload("res://ui/ui_style.gd")

@onready var _blocker: CollisionShape3D = $Blocker/Shape
@onready var _zone: Area3D = $NoteZone

var _open := false
var _note: Label


func _ready() -> void:
	_note = _make_note()
	_zone.body_entered.connect(func(body: Node3D) -> void:
		if body.is_in_group("player") and not _open:
			_note.text = closed_text
			_note.visible = true)
	_zone.body_exited.connect(func(body: Node3D) -> void:
		if body.is_in_group("player"):
			_note.visible = false)


func _process(_delta: float) -> void:
	if _open:
		return
	var talk := get_node_or_null(librarian_talk_path)
	if talk == null:
		_set_open()
		return
	if str(talk.get("_current_node_id")) == open_after_node:
		_set_open()


func _set_open() -> void:
	_open = true
	_blocker.set_deferred("disabled", true)
	_note.visible = false
	set_process(false)


func _make_note() -> Label:
	# Same bottom-of-screen note as the library doors (library_lock.gd).
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	var root := Control.new()
	root.theme = UIStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var note := UIStyle.bottom_note()
	root.add_child(note)
	return note
