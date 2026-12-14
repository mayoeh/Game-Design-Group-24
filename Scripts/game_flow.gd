extends Node
## Start screen state and the task list in the top-left corner. Autoloaded as "GameFlow".
##
## on_title     true while the start screen shows the town as scenery. The opening dialogue
##              (auto_start_on_load) waits for play_started instead of starting by itself.
## Task list    the three festival games first (ticked off through the Progress autoload),
##              then "visit the library", then whatever the Endings autoload says to do.
##              Hidden on the start screen, while the wake-up effect plays, during the
##              closing cutscene, and while a minigame is running (anything in the
##              "hides_task_hud" group, or anything that called block_hud()).

signal play_started

const UIStyle := preload("res://ui/ui_style.gd")

## The three main tasks, in the order shown. Ids match Progress.MINIGAMES.
const TASKS := [
	["flowers", "Pick flowers with Annie"],
	["bakery", "Bake festival bread with the Baker"],
	["maze", "Find Mayor Lewis in Farmer Hugh's maze"],
]
const LIBRARY_TASK := "Visit the library"

var on_title := false

var _hud_layer: CanvasLayer
var _hud: RichTextLabel
var _blockers: Array = []
var _last_text := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()


func start_title() -> void:
	on_title = true


func play() -> void:
	if not on_title:
		return
	on_title = false
	play_started.emit()


## Something (the wake-up effect, a cutscene) wants the task list out of the way.
func block_hud(who: Object) -> void:
	if who not in _blockers:
		_blockers.append(who)


func unblock_hud(who: Object) -> void:
	_blockers.erase(who)


func _process(_delta: float) -> void:
	_blockers = _blockers.filter(func(b) -> bool: return is_instance_valid(b))
	var show := _should_show()
	_hud_layer.visible = show
	if show:
		var text := _hud_text()
		if text != _last_text:
			_last_text = text
			_hud.text = text


## True while the player is in a dialogue, a minigame, the wake-up effect, the start
## screen or the closing cutscene: notes like "The library doors are open." wait for this
## to turn false.
func is_player_busy() -> bool:
	if on_title or not _blockers.is_empty():
		return true
	if not get_tree().get_nodes_in_group("hides_task_hud").is_empty():
		return true
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		if ui is CanvasItem and ui.is_visible_in_tree():
			return true
	var endings := get_node_or_null("/root/Endings")
	if endings and endings.get("finale_running"):
		return true
	return false


## Once you've spoken to the librarian the task list goes away for good (this run).
const LIBRARIAN_TALK := ^"Library/Librarian/LibrarianTalk"
var _talked_scene: Node = null   # the scene in which the librarian was talked to


func _librarian_talked(scene: Node) -> bool:
	if _talked_scene == scene:
		return true
	var talk := scene.get_node_or_null(LIBRARIAN_TALK)
	if talk and bool(talk.get("_dialogue_active")):
		_talked_scene = scene
		return true
	return false


func _should_show() -> bool:
	if on_title or not _blockers.is_empty():
		return false
	var scene := get_tree().current_scene
	if scene and _librarian_talked(scene):
		return false
	if scene == null or scene.get_node_or_null("Player") == null:
		return false
	if not get_tree().get_nodes_in_group("hides_task_hud").is_empty():
		return false
	var endings := get_node_or_null("/root/Endings")
	if endings and (endings.get("finale_running") or str(endings.get("choice")) != ""):
		return false  # once an ending has been chosen the task list goes away
	return true


func _hud_text() -> String:
	var progress := get_node_or_null("/root/Progress")
	var endings := get_node_or_null("/root/Endings")
	var lines: PackedStringArray = []
	var objective := str(endings.get("objective")) if endings else ""
	var chose := endings != null and str(endings.get("choice")) != ""

	if chose:
		# After the choice the festival tasks don't matter any more.
		lines.append(_heading("Now"))
		for part in objective.split("\n", false):
			lines.append(_item(part, false))
		return "\n".join(lines)

	var done_count := 0
	for task in TASKS:
		if progress != null and progress.is_done(task[0]):
			done_count += 1
	lines.append(_heading("Festival tasks   %d / %d" % [done_count, TASKS.size()]))
	var all_done := true
	for task in TASKS:
		var done: bool = progress != null and progress.is_done(task[0])
		all_done = all_done and done
		lines.append(_item(task[1], done))
	if all_done:
		lines.append("")
		lines.append(_heading("Next"))
		lines.append(_item(LIBRARY_TASK, false))
	return "\n".join(lines)


func _heading(text: String) -> String:
	return "[font_size=16][color=#%s]%s[/color][/font_size]" % [UIStyle.TEXT_DIM.to_html(false), text.to_upper()]


func _item(text: String, done: bool) -> String:
	if done:
		# Done: struck through, grey and with a thinner outline so it sinks back.
		return "[outline_size=2][color=#%s][s]%s[/s][/color][/outline_size]" % [UIStyle.TEXT_DIM.to_html(false), text]
	return "%s" % text


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 5
	_hud_layer.visible = false
	add_child(_hud_layer)
	var root := Control.new()
	root.theme = UIStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_layer.add_child(root)
	_hud = RichTextLabel.new()
	_hud.bbcode_enabled = true
	_hud.fit_content = true
	_hud.scroll_active = false
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.position = Vector2(28, 22)
	_hud.size = Vector2(460, 10)
	_hud.add_theme_font_size_override("normal_font_size", 20)
	_hud.add_theme_constant_override("outline_size", 5)
	_hud.add_theme_constant_override("line_separation", 4)
	root.add_child(_hud)
