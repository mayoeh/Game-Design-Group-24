extends Node3D
## Keeps the library's front doors shut until Progress says all three
## minigames are done. Walking up to the locked doors shows a short note.
## Both notes sit along the bottom of the screen. "The library doors are open." waits
## until the player is out of any dialogue or minigame (GameFlow.is_player_busy()).

@export_multiline var locked_text := "The library is closed until the festival preparations are done."
@export_multiline var unlocked_text := "The library doors are open."

@onready var _doors: Node3D = $Doors
@onready var _blocker: CollisionShape3D = $Blocker/Shape
@onready var _porch: Area3D = $PorchZone

const UIStyle := preload("res://ui/ui_style.gd")

var _note: Label
var _layer: CanvasLayer
var _open_note_pending := false
var _free_for := 0.0     # seconds the player has been free while the open note waits
var _hide_timer: SceneTreeTimer


func _ready() -> void:
	_build_note()
	set_process(false)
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
	# The last game usually finishes mid-minigame or mid-dialogue: show it once they're free.
	_open_note_pending = true
	_free_for = 0.0
	set_process(true)


func _process(delta: float) -> void:
	if not _open_note_pending:
		set_process(false)
		return
	if _player_busy():
		_free_for = 0.0
		_note.visible = false
		return
	_free_for += delta
	if _free_for >= 0.6:   # a breath after the last box closes
		_open_note_pending = false
		set_process(false)
		_show_note(unlocked_text, 4.0)


func _player_busy() -> bool:
	var flow := get_node_or_null("/root/GameFlow")
	return flow != null and flow.has_method("is_player_busy") and flow.is_player_busy()


func _on_porch_entered(body: Node3D) -> void:
	if body.is_in_group("player") and _doors.visible:
		_show_note(locked_text, 0.0)


func _on_porch_exited(body: Node3D) -> void:
	if body.is_in_group("player") and _doors.visible:
		_note.visible = false


func _show_note(text: String, seconds: float) -> void:
	_note.text = text
	_note.visible = true
	_hide_timer = null
	if seconds > 0.0:
		var timer := get_tree().create_timer(seconds)
		_hide_timer = timer
		timer.timeout.connect(func() -> void:
			if _hide_timer == timer:
				_note.visible = false)


func _build_note() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	var root := Control.new()
	root.theme = UIStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(root)
	# Along the bottom of the screen (where the dialogue box would be: the notes only
	# show when no dialogue is open).
	_note = UIStyle.bottom_note()
	root.add_child(_note)
