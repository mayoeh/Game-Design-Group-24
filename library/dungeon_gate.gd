extends Node3D
## Keeps the doorway down to the dungeon shut until the player has heard the
## librarian out (reached the "visit_the_child" line in dialogue/librarian.json).
## Walking up to the doorway before that shows a short note.

@export var librarian_talk_path: NodePath = ^"../Librarian/LibrarianTalk"
@export var open_after_node := "visit_the_child"
@export_multiline var closed_text := "The librarian is watching that door. Talk to them first."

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
	var layer := CanvasLayer.new()
	add_child(layer)
	var note := Label.new()
	note.visible = false
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.offset_top = -90.0
	note.offset_bottom = -50.0
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Times New Roman", "serif"])
	note.add_theme_font_override("font", font)
	note.add_theme_font_size_override("font_size", 22)
	note.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	note.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.1))
	note.add_theme_constant_override("outline_size", 6)
	layer.add_child(note)
	return note
