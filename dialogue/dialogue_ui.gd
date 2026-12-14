extends Control

signal advance_requested
signal choice_selected(choice: Dictionary)

const UIStyle := preload("res://ui/ui_style.gd")

@onready var _box: ColorRect = $canvas/background
@onready var _speaker_name: RichTextLabel = %speaker_name
@onready var _dialogue_text: RichTextLabel = %text
@onready var _next_button: Button = %next_button
@onready var _next_column: Control = %NextColumn
@onready var _choices: VBoxContainer = %choices
@onready var _animation: AnimationPlayer = $canvas/AnimationPlayer
@onready var _opening_background: ColorRect = $OpeningBackground

var _has_choices := false
var _esc_hint: Label   # "Esc to free the mouse", shown while the crosshair is still locked


func _ready() -> void:
	add_to_group("dialogue_ui")   # GameFlow.is_player_busy() looks for a visible one
	# Themes don't pass through a CanvasLayer, so the box gets the shared serif theme itself.
	_box.theme = UIStyle.theme()
	_next_button.pressed.connect(_on_next_pressed)
	_animation.animation_finished.connect(_on_animation_finished)
	# A CanvasLayer doesn't inherit visibility from its parent Control,
	# so mirror this node's visibility onto it or the box never hides.
	visibility_changed.connect(func() -> void: $canvas.visible = visible)
	visible = false
	$canvas.visible = false
	_build_esc_hint()


## If the mouse is still locked to the crosshair while a dialogue is open, the player can't
## click Next or a choice. A small note just above the box tells them how to get it back.
func _build_esc_hint() -> void:
	_esc_hint = UIStyle.label("Press Esc to free the mouse", 15, UIStyle.TEXT_DIM, true)
	_esc_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_esc_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_esc_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_esc_hint.offset_right = -12
	_esc_hint.offset_top = -30
	_esc_hint.offset_bottom = -6
	_esc_hint.visible = false
	_box.add_child(_esc_hint)


func _process(_delta: float) -> void:
	if _esc_hint:
		_esc_hint.visible = visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func show_line(speaker: String, text: String, options: Array = [], is_end: bool = false, style: String = "") -> void:
	_speaker_name.text = speaker
	# Actions and thoughts are the same font at the same size, just in italics.
	text = UIStyle.italicise_actions(text)
	_dialogue_text.text = "[i]%s[/i]" % text if style == "thought" else text
	_dialogue_text.visible_ratio = 0.0
	_dialogue_text.scroll_to_line(0)
	_clear_choices()
	_next_column.visible = options.is_empty()
	_next_button.text = "Finish" if is_end else "Next"
	visible = true
	_animation.play("RESET")
	_animation.play("type_writer")
	if not options.is_empty():
		for option in options:
			var button := Button.new()
			button.text = str(option.get("text", "Continue"))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.focus_mode = Control.FOCUS_NONE
			button.add_theme_color_override("font_color", UIStyle.ACCENT)
			button.add_theme_color_override("font_hover_color", UIStyle.ACCENT_HOVER)
			button.add_theme_color_override("font_pressed_color", UIStyle.ACCENT_PRESSED)
			button.add_theme_color_override("font_hover_pressed_color", UIStyle.ACCENT_PRESSED)
			button.pressed.connect(_on_choice_pressed.bind(option))
			_choices.add_child(button)
	_has_choices = not options.is_empty()
	_choices.visible = false


func _on_next_pressed() -> void:
	if _dialogue_text.visible_ratio < 1.0:
		_animation.stop()
		_dialogue_text.visible_ratio = 1.0
		_on_animation_finished(&"type_writer")
		return
	advance_requested.emit()


func _on_choice_pressed(choice: Dictionary) -> void:
	choice_selected.emit(choice)


func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name == "type_writer" and _has_choices:
		_choices.visible = true


func _clear_choices() -> void:
	for child in _choices.get_children():
		child.queue_free()

func show_opening_background():
	_opening_background.visible = true

func hide_opening_background():
	_opening_background.visible = false
