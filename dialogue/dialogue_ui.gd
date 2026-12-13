extends Control

signal advance_requested
signal choice_selected(choice: Dictionary)

@onready var _speaker_name: RichTextLabel = $canvas/speaker_name
@onready var _dialogue_text: RichTextLabel = $canvas/text
@onready var _next_button: Button = $canvas/next_button
@onready var _choices: VBoxContainer = $canvas/choices
@onready var _animation: AnimationPlayer = $canvas/AnimationPlayer
@onready var _opening_background: ColorRect = $OpeningBackground


func _ready() -> void:
	_next_button.pressed.connect(_on_next_pressed)
	_animation.animation_finished.connect(_on_animation_finished)
	# A CanvasLayer doesn't inherit visibility from its parent Control,
	# so mirror this node's visibility onto it or the box never hides.
	visibility_changed.connect(func() -> void: $canvas.visible = visible)
	visible = false
	$canvas.visible = false


func show_line(speaker: String, text: String, options: Array = [], is_end: bool = false, style: String = "") -> void:
	_speaker_name.text = speaker
	_dialogue_text.offset_right = 760.0 if not options.is_empty() else 914.0
	_dialogue_text.text = "[i][font_size=20]%s[/font_size][/i]" % text if style == "thought" else text
	_dialogue_text.visible_ratio = 0.0
	_clear_choices()
	_next_button.visible = options.is_empty()
	_next_button.text = "Finish" if is_end else "Next"
	visible = true
	_animation.play("RESET")
	_animation.play("type_writer")
	if not options.is_empty():
		for option in options:
			var button := Button.new()
			button.text = str(option.get("text", "Continue"))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_color_override("font_color", Color("#f5a623"))
			button.add_theme_color_override("font_hover_color", Color("#ffc45e"))
			button.add_theme_color_override("font_pressed_color", Color("#ffdc9a"))
			button.pressed.connect(_on_choice_pressed.bind(option))
			_choices.add_child(button)
		_choices.visible = false
	else:
		_choices.visible = false


func _on_next_pressed() -> void:
	if _dialogue_text.visible_ratio < 1.0:
		_animation.stop()
		_dialogue_text.visible_ratio = 1.0
		return
	advance_requested.emit()


func _on_choice_pressed(choice: Dictionary) -> void:
	choice_selected.emit(choice)


func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name == "type_writer" and _choices.get_child_count() > 0:
		_choices.visible = true


func _clear_choices() -> void:
	for child in _choices.get_children():
		child.queue_free()

func show_opening_background():
	_opening_background.visible = true

func hide_opening_background():
	_opening_background.visible = false
