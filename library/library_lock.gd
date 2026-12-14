extends Node3D
## Keeps the library's front doors shut until Progress says all three
## minigames are done. Walking up to the locked doors shows a short note.

@export_multiline var locked_text := "The library is closed until the festival preparations are done."
@export_multiline var unlocked_text := "The library doors are open."

@onready var _doors: Node3D = $Doors
@onready var _blocker: CollisionShape3D = $Blocker/Shape
@onready var _porch: Area3D = $PorchZone

var _note: Label
var _layer: CanvasLayer


func _ready() -> void:
	_build_note()
	_porch.body_entered.connect(_on_porch_entered)
	_porch.body_exited.connect(_on_porch_exited)
	var progress := get_node_or_null("/root/Progress")
	if progress == null:
		push_warning("library_lock: no Progress autoload, leaving the library open.")
		_set_locked(false)
		return
	progress.library_unlocked.connect(_on_unlocked)
	_set_locked(not progress.is_library_unlocked())


func _set_locked(locked: bool) -> void:
	_doors.visible = locked
	_blocker.set_deferred("disabled", not locked)
	# The kit doors carry their own collision bodies; switch those too.
	for body in _doors.find_children("*", "CollisionObject3D", true, false):
		body.process_mode = Node.PROCESS_MODE_INHERIT if locked else Node.PROCESS_MODE_DISABLED


func _on_unlocked() -> void:
	_set_locked(false)
	_show_note(unlocked_text, 4.0)


func _on_porch_entered(body: Node3D) -> void:
	if body.is_in_group("player") and _doors.visible:
		_show_note(locked_text, 0.0)


func _on_porch_exited(body: Node3D) -> void:
	if body.is_in_group("player") and _doors.visible:
		_note.visible = false


func _show_note(text: String, seconds: float) -> void:
	_note.text = text
	_note.visible = true
	if seconds > 0.0:
		get_tree().create_timer(seconds).timeout.connect(func() -> void: _note.visible = false)


func _build_note() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_note = Label.new()
	_note.visible = false
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.offset_top = -90.0
	_note.offset_bottom = -50.0
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Times New Roman", "serif"])
	_note.add_theme_font_override("font", font)
	_note.add_theme_font_size_override("font_size", 22)
	_note.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	_note.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.1))
	_note.add_theme_constant_override("outline_size", 6)
	_layer.add_child(_note)
