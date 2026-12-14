extends Node3D

## A simple trigger that can play either the original linear dialogue arrays or
## a branching dialogue graph loaded from JSON.
##
## JSON extras handled here:
##   "wake_up_effect": true        (top level) the opening plays through ui/wake_up_effect.gd:
##                                 eyelids blink open and the blur clears line by line.
##   "action": "<name>" on a node  runs an action; actions this script doesn't know are sent
##                                 out through the action_requested signal (the bakery listens
##                                 for "start_bakery_minigame").
##   branch "when": "progress:bakery" / "!progress:bakery"   checks the Progress autoload.

## Emitted for a dialogue "action" this script doesn't handle itself.
signal action_requested(action: String)

const WakeUpEffect := preload("res://ui/wake_up_effect.gd")

@export_file("*.json") var dialogue_data_path: String
@export var player: CharacterBody3D
@export var dialogues: Array[String] = []
@export var speaker_names: Array[String] = []
@export var speaker: Node3D
@export var character_flag: int = 0
@export var first_conversation_complete: bool = false

# change by alyssa (in case of bugs for rollback)
@export var auto_start_on_load: bool = false
@export var flower_minigame_manager: Node
var _flowers_collected: int = 0
var _total_flowers: int = 0
var _game_over_entry: String = "game_over_check"
# end of change

var _dialogue_ui
var _nodes: Dictionary = {}
var _first_entry: String = "greeting"
var _repeat_entry: String = "repeat_check"
var _post_ending_entry: String = ""
var _post_ending_repeat_entry: String = ""
var _post_ending_outcomes: Array = []
var _post_ending_state_key: String = ""
var _post_ending_agreed: bool = false
var _post_ending_locked: bool = false
# Ending choices (Endings autoload): a different conversation per outcome, e.g.
#   "post_ending_entries": {"free_child": "free_greeting"},
#   "post_ending_repeat_entries": {"free_child": "free_repeat"}
var _post_ending_entries: Dictionary = {}
var _post_ending_repeat_entries: Dictionary = {}
var _outcome_talk: String = ""
var _current_node_id: String = ""
var _current_node: Dictionary = {}
var _dialogue_active: bool = false
var _playing_first_conversation: bool = false
var _legacy_index: int = -1
var _using_legacy: bool = false
var _player_was_physics_processing: bool = true
# Shared by every trigger (the Endings autoload adds more at runtime), so two
# dialogues can't fight over the one dialogue_ui or leave the player frozen.
static var _open_dialogues: int = 0
static var _player_physics_before: bool = true
var _holding_player: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _use_wake_up_effect: bool = false
var _wake_up: Node = null
var _lines_total: int = 0
var _lines_shown: int = 0


## The top of the scene this trigger is in. Usually get_tree().current_scene, but the start
## screen adds the town before it becomes the current scene, so walk up instead.
func _scene_root() -> Node:
	var node: Node = self
	while node.get_parent() != null and node.get_parent() != get_tree().root:
		node = node.get_parent()
	return node


func _ready() -> void:
	var scene := _scene_root()
	_dialogue_ui = scene.get_node_or_null("dialogue_ui")
	if player == null:
		player = scene.get_node_or_null("player") as CharacterBody3D
		if player == null:
			player = scene.get_node_or_null("Player") as CharacterBody3D
	if _dialogue_ui:
		_dialogue_ui.advance_requested.connect(_on_advance_requested)
		_dialogue_ui.choice_selected.connect(_on_choice_selected)
		# A trigger added while another dialogue is open (e.g. by the Endings
		# autoload) must not hide that dialogue's box.
		if _open_dialogues == 0:
			_dialogue_ui.visible = false
	if dialogue_data_path != "":
		_load_dialogue_graph()
	# change by alyssa
	if flower_minigame_manager:
		flower_minigame_manager.game_finished.connect(
		_on_flower_minigame_finished
	)
	if auto_start_on_load:
		# On the start screen the town is only scenery: wait for Play.
		var flow := get_node_or_null("/root/GameFlow")
		if flow and flow.get("on_title"):
			flow.play_started.connect(start_opening_dialogue, CONNECT_ONE_SHOT)
		else:
			call_deferred("start_opening_dialogue")
	# end of change

# change by alyssa
func _on_flower_minigame_finished(count: int):
	_flowers_collected = count
	_total_flowers = flower_minigame_manager.get_total_flowers()
	
	# Start Annie's ending dialogue
	start_game_over_dialogue()

func start_game_over_dialogue():
	if _dialogue_ui == null:
		push_warning("No dialogue_ui node was found.")
		return
	
	_dialogue_active = true
	_playing_first_conversation = false
	_using_legacy = false
	
	_previous_mouse_mode = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	_hold_player()
	
	_show_graph_node(_game_over_entry)
	
func start_opening_dialogue():
	if _dialogue_active or _open_dialogues > 0:
		return
	if _dialogue_ui == null:
		push_warning("No dialogue_ui node was found.")
		return
	
	_dialogue_active = true
	_playing_first_conversation = false
	_using_legacy = false
	
	_previous_mouse_mode = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	_hold_player()
	
	if _use_wake_up_effect:
		# Waking up: blurry eyes that blink open instead of the black background.
		_lines_shown = 0
		_wake_up = WakeUpEffect.new()
		_scene_root().add_child(_wake_up)
	else:
		_dialogue_ui.show_opening_background()
	_show_graph_node(_first_entry)
# end of change

func start_dialogue(body: Node3D) -> void:
	if _dialogue_active or body != player or _open_dialogues > 0:
		return
	var use_post_ending := _should_use_post_ending_dialogue()
	if use_post_ending:
		_load_post_ending_progress()
	if use_post_ending and _post_ending_locked:
		return
	if _dialogue_ui == null:
		push_warning("No dialogue_ui node was found in the current scene.")
		return

	_dialogue_active = true
	_playing_first_conversation = not first_conversation_complete and not use_post_ending
	_previous_mouse_mode = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_hold_player()

	if not _nodes.is_empty():
		_using_legacy = false
		var outcome_entry := _outcome_entry()
		if outcome_entry != "":
			_outcome_talk = _current_outcome()
			_current_node_id = outcome_entry
		elif use_post_ending:
			_current_node_id = _post_ending_repeat_entry if _post_ending_agreed else _post_ending_entry
		else:
			_current_node_id = _first_entry if _playing_first_conversation else _repeat_entry
		_show_graph_node(_current_node_id)
	else:
		_using_legacy = true
		_legacy_index = -1
		_advance_legacy()


func end_dialogue() -> void:
	if _playing_first_conversation:
		first_conversation_complete = true
	if _outcome_talk != "":
		_set_state_flag(_outcome_talked_key(_outcome_talk))
		_outcome_talk = ""
	_dialogue_active = false
	if is_instance_valid(_wake_up):
		_wake_up.finish()
	_wake_up = null
	if _dialogue_ui:
		_dialogue_ui.visible = false
		_dialogue_ui.hide_opening_background()
	_release_player()
	Input.set_mouse_mode(_previous_mouse_mode)


func _hold_player() -> void:
	if _holding_player:
		return
	_holding_player = true
	if _open_dialogues == 0 and is_instance_valid(player):
		_player_physics_before = player.is_physics_processing()
	_open_dialogues += 1
	if is_instance_valid(player):
		player.set_physics_process(false)


func _release_player() -> void:
	if not _holding_player:
		return
	_holding_player = false
	_open_dialogues = maxi(_open_dialogues - 1, 0)
	if _open_dialogues == 0 and is_instance_valid(player):
		player.set_physics_process(_player_physics_before)


func _exit_tree() -> void:
	# Scene reloads (restart) shouldn't leave the shared count stuck.
	_release_player()


func _load_dialogue_graph() -> void:
	if not FileAccess.file_exists(dialogue_data_path):
		push_warning("Dialogue file not found: %s" % dialogue_data_path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dialogue_data_path))
	if not parsed is Dictionary or not parsed.get("nodes", {}) is Dictionary:
		push_warning("Dialogue file must contain a 'nodes' dictionary.")
		return
	_nodes = parsed["nodes"]
	_first_entry = str(parsed.get("first_entry", "greeting"))
	_repeat_entry = str(parsed.get("repeat_entry", "repeat_check"))
	_post_ending_entry = str(parsed.get("post_ending_entry", ""))
	_post_ending_repeat_entry = str(parsed.get("post_ending_repeat_entry", ""))
	_post_ending_outcomes = parsed.get("post_ending_outcomes", [])
	_post_ending_state_key = str(parsed.get("post_ending_state_key", ""))
	_post_ending_entries = parsed.get("post_ending_entries", {})
	_post_ending_repeat_entries = parsed.get("post_ending_repeat_entries", {})
	# change by alyssa
	_game_over_entry = str(parsed.get("game_over_entry", "game_over_check"))
	# end of change
	_use_wake_up_effect = bool(parsed.get("wake_up_effect", false))
	_lines_total = 0
	for node in _nodes.values():
		if node is Dictionary and node.has("text"):
			_lines_total += 1


func _should_use_post_ending_dialogue() -> bool:
	if _outcome_entry() != "":
		return true
	if _post_ending_entry == "" or _post_ending_outcomes.is_empty():
		return false
	var omelas_state := get_node_or_null("/root/OmelasState")
	if omelas_state == null:
		return false
	return _post_ending_outcomes.has(str(omelas_state.get("ending_choice")))


func _load_post_ending_progress() -> void:
	var omelas_state := get_node_or_null("/root/OmelasState")
	if omelas_state == null or _post_ending_state_key == "":
		return
	_post_ending_agreed = bool(omelas_state.get_dialogue_flag(_post_ending_state_key + "_agreed"))
	_post_ending_locked = bool(omelas_state.get_dialogue_flag(_post_ending_state_key + "_locked"))


func _save_post_ending_flag(suffix: String) -> void:
	var omelas_state := get_node_or_null("/root/OmelasState")
	if omelas_state != null and _post_ending_state_key != "":
		omelas_state.set_dialogue_flag(_post_ending_state_key + suffix)


# --- Ending choices -------------------------------------------------------------------------

func _current_outcome() -> String:
	var omelas_state := get_node_or_null("/root/OmelasState")
	return str(omelas_state.get("ending_choice")) if omelas_state else ""


func _outcome_talked_key(outcome: String) -> String:
	var key := _post_ending_state_key if _post_ending_state_key != "" else dialogue_data_path.get_file()
	return "%s_%s_talked" % [key, outcome]


func _outcome_entry() -> String:
	var outcome := _current_outcome()
	if not _post_ending_entries.has(outcome):
		return ""
	var omelas_state := get_node_or_null("/root/OmelasState")
	if _post_ending_repeat_entries.has(outcome) and omelas_state \
			and omelas_state.get_dialogue_flag(_outcome_talked_key(outcome)):
		return str(_post_ending_repeat_entries[outcome])
	return str(_post_ending_entries[outcome])


func _set_state_flag(flag_name: String) -> void:
	var omelas_state := get_node_or_null("/root/OmelasState")
	if omelas_state:
		omelas_state.set_dialogue_flag(flag_name)


## Keys on a dialogue node that reach the Endings autoload:
##   "ending_choice": "free_child" | "leave" | "stay",  "do": "<action>",  "recruit": "<name>"
func _apply_ending_keys(node: Dictionary) -> void:
	var endings := get_node_or_null("/root/Endings")
	if node.has("ending_choice"):
		if endings:
			endings.choose(str(node["ending_choice"]))
		else:
			var omelas_state := get_node_or_null("/root/OmelasState")
			if omelas_state:
				omelas_state.set_ending_choice(str(node["ending_choice"]))
	if node.has("recruit") and endings:
		endings.recruit(str(node["recruit"]), self)
	if node.has("do") and endings:
		endings.do_action(str(node["do"]), self)


func _show_graph_node(node_id: String) -> void:
	var safety_count := 0
	while safety_count < 32:
		safety_count += 1
		if not _nodes.has(node_id):
			push_warning("Dialogue graph has no node named '%s'." % node_id)
			end_dialogue()
			return
		_current_node_id = node_id
		_current_node = _nodes[node_id]
		if _current_node.get("lock_post_ending", false):
			_post_ending_locked = true
			_save_post_ending_flag("_locked")

		if _current_node.has("branches"):
			var branch_target := _resolve_branch(_current_node["branches"])
			if branch_target == "":
				push_warning("No matching branch from dialogue node '%s'." % node_id)
				end_dialogue()
				return
			node_id = branch_target
			continue
		
		# change by alyssa
		character_flag += int(_current_node.get("flag_delta", 0))
		# end of change
		_apply_ending_keys(_current_node)

		if _current_node.get("complete_first_conversation", false):
			first_conversation_complete = true
		#if _current_node.get("end", false) and not _current_node.has("text"):
			#end_dialogue()  # updated (kept in case of issues)
			#return
		#change by alyssa
		#check for an action node
		if _current_node.has("action"):
			var action = str(_current_node["action"])
			if _current_node.get("end", false):
				end_dialogue()
			_run_dialogue_action(action)
			return
		if _current_node.get("end", false) and not _current_node.has("text"):
			end_dialogue()
			return
		#end of change

		_dialogue_ui.visible = true
		if is_instance_valid(_wake_up):
			_lines_shown += 1
			_wake_up.set_progress(float(_lines_shown) / maxf(_lines_total, 1.0))
		_dialogue_ui.show_line(
			str(_current_node.get("speaker", "")),
			str(_current_node.get("text", "")),
			_current_node.get("choices", []),
			bool(_current_node.get("end", false)),
			str(_current_node.get("style", ""))
		)
		return

	push_warning("Dialogue graph followed too many automatic branches.")
	end_dialogue()

#change by alyssa
func _run_dialogue_action(action: String):
	match action:
		"start_flower_minigame":
			if flower_minigame_manager:
				flower_minigame_manager.start_minigame()
			else:
				push_warning("flower minigame manager not assigned")
		_:
			action_requested.emit(action)
#end of change


func _resolve_branch(branches: Array) -> String:
	for branch in branches:
		if _condition_matches(str(branch.get("when", ""))):
			var chance := clampf(float(branch.get("chance", 1.0)), 0.0, 1.0)
			if chance < 1.0 and randf() >= chance:
				continue
			return str(branch.get("next", ""))
	return ""


func _condition_matches(condition: String) -> bool:
	var normalized := condition.replace(" ", "")
	if normalized.begins_with("progress:") or normalized.begins_with("!progress:"):
		var progress := get_node_or_null("/root/Progress")
		var done: bool = progress != null and progress.is_done(normalized.get_slice(":", 1))
		return done if normalized.begins_with("progress:") else not done
	if normalized.begins_with("endings:"):
		var endings := get_node_or_null("/root/Endings")
		return endings != null and endings.check(normalized.trim_prefix("endings:"))
	if normalized == "character_flag>0":
		return character_flag > 0
	if normalized == "character_flag<1":
		return character_flag < 1
	if normalized == "character_flag>=0":
		return character_flag >= 0
	if normalized == "character_flag<0":
		return character_flag < 0
	if normalized == "character_flag<=0":
		return character_flag <= 0
	# change by alyssa
	if normalized == "flowers_collected_more_than_half":
		return _flowers_collected > _total_flowers / 2.0
	if normalized == "flowers_collected_half_or_less":
		return _flowers_collected <= _total_flowers / 2.0
	# end of change
	return false


func _on_choice_selected(choice: Dictionary) -> void:
	if not _dialogue_active:
		return
	character_flag += int(choice.get("flag_delta", 0))
	if choice.get("mark_post_ending_agreed", false):
		_post_ending_agreed = true
		_save_post_ending_flag("_agreed")
	var next_id := str(choice.get("next", ""))
	if next_id == "":
		end_dialogue()
	else:
		_show_graph_node(next_id)


func _on_advance_requested() -> void:
	if not _dialogue_active:
		return
	if _using_legacy:
		_advance_legacy()
		return
	if _current_node.get("end", false):
		end_dialogue()
		return
	var next_id := str(_current_node.get("next", ""))
	if next_id == "":
		end_dialogue()
	else:
		_show_graph_node(next_id)


func _advance_legacy() -> void:
	_legacy_index += 1
	if _legacy_index >= dialogues.size():
		end_dialogue()
		return
	var current_speaker := ""
	if _legacy_index < speaker_names.size():
		current_speaker = speaker_names[_legacy_index]
	_dialogue_ui.visible = true
	_dialogue_ui.show_line(current_speaker, dialogues[_legacy_index], [], false)
