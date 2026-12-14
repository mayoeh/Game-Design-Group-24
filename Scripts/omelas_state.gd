extends Node

signal ending_choice_changed(ending_choice: String)

const LEAVE: String = "leave"
const STAY: String = "stay"
const FREE_CHILD: String = "free_child"

var ending_choice: String = "undecided"
var dialogue_flags: Dictionary = {}


func set_ending_choice(choice: String) -> void:
	var normalized := choice.strip_edges().to_lower()
	if normalized not in [LEAVE, STAY, FREE_CHILD]:
		push_warning("Unknown Omelas ending choice: %s" % choice)
		return
	if normalized != ending_choice:
		dialogue_flags.clear()
	ending_choice = normalized
	ending_choice_changed.emit(ending_choice)


func clear_ending_choice() -> void:
	ending_choice = "undecided"
	dialogue_flags.clear()


func set_dialogue_flag(flag_name: String, value: bool = true) -> void:
	dialogue_flags[flag_name] = value


func get_dialogue_flag(flag_name: String, default_value: bool = false) -> bool:
	return bool(dialogue_flags.get(flag_name, default_value))
