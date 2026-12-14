extends Node
## The three endings that follow meeting the child. Autoloaded as "Endings".
##
## When the player walks down to the child's cell, the child dialogue (dialogue/the_child.json)
## asks the choice. Its last line sets "ending_choice" (free_child / leave / stay), which lands
## here through OmelasState (the teammates' autoload, which the NPC dialogue already reads).
##
##   free_child  The child runs. The world drains to the "bad" look (Reveal), everybody gets new
##               lines ("post_ending_entries" in each NPC's JSON). Walk around as long as you
##               like; go home and talk to your sister to finish.
##   leave       Go home and pack (the chest by your bed), say goodbye to your sister, talk
##               people into coming (their convince dialogue). Then take the road out of town.
##   stay        The festival goes on. Every time you finish a conversation the colour dips
##               for a moment and you hear the child. Go home and talk to your sister to finish.
##
## Each ending finishes with a short playable cutscene: black bars come in, lines of text
## appear while you can still walk (slowly), then it fades to an end card.
##
## Nothing here is placed in the scenes by hand: the zones around the child, the chest and the
## town exit are made when the main scene loads, from the positions below, so other people's
## edits to the library, bedroom and map don't collide with this. Move them by editing the
## numbers here.
##
## Dialogue JSON keys this handles (through dialogue_trigger.gd):
##   "ending_choice": "free_child" | "leave" | "stay"   on a node: makes the choice
##   "do": "<action>"                                   on a node: runs an action below
##   "recruit": "<name>"                                on a node: that NPC will leave with you
##   branch "when": "endings:packed" / "endings:said_goodbye" / "endings:recruited"
##
## Debug builds: K = jump to the child's cell, J = jump to the town exit.

signal ending_chosen(choice: String)
signal finale_started(choice: String)

const FREE := "free_child"
const LEAVE := "leave"
const STAY := "stay"

# --- Where things are ---------------------------------------------------------------------
## The child, relative to the main scene.
var child_path := NodePath("Library/Kid/TheKid")
## Zone that starts the choice. Library-local: covers the cell and the bottom of the stairs.
var library_path := NodePath("Library")
var child_zone_center := Vector3(-18.9, 2.57, -147.9)
var child_zone_size := Vector3(10.0, 3.0, 4.4)
## Collision boxes in the library to switch off when the child is freed (missing ones are skipped).
var child_free_collision := [NodePath("Collision/TheKid"), NodePath("Collision/DungeonDoorLeaf")]
## The chest by the player's bed. Bedroom-local.
var bedroom_path := NodePath("House C/Bedroom")
var pack_zone_center := Vector3(-2.55, 0.9, -0.38)
var pack_zone_size := Vector3(2.0, 2.0, 2.0)
## The way out of town, in world space, and which way "out" is. Default: a band across the open
## ground south of the library and flower field (the map ends about 20 m further south).
var town_exit_center := Vector3(10.0, 3.0, 32.0)
var town_exit_size := Vector3(34.0, 6.0, 3.0)
var town_exit_outward := Vector3(0.0, 0.0, 1.0)
## An invisible wall this far past the exit stops the closing walk before the edge of the map.
var finale_wall_distance := 16.0

# --- Feel -----------------------------------------------------------------------------------
var finale_speed_scale := 0.5        ## walking speed during the closing cutscene (on top of the one below)
var ending_walk_scale := 0.7         ## walking speed from the moment you make the choice (1 = normal)
## Freeing the child: the world drains as you walk home. How drained it is when you reach your
## sister (it finishes during the closing cutscene), and the slowest it ever goes if you wander.
var free_drain_at_sister := 0.9
var free_drain_max_seconds := 150.0
var free_drain_sister_radius := 3.0  ## metres from the sister that count as "reached her"
var finale_line_seconds := 4.5       ## how long each closing line stays up
var stay_pulse_peak := 0.6           ## how far the colour dips (0..1 of the drained look)
var stay_pulse_seconds := 3.0
var stay_idle_pulse_range := Vector2(45.0, 80.0)   ## random seconds between unprompted dips
var stay_whispers := [
	"...I'll be good...",
	"...please...",
	"...is someone there?...",
	"...I'll be good. I promise...",
]

# --- State ----------------------------------------------------------------------------------
var choice := ""
var packed := false
var said_goodbye := false
var recruits: Array[Dictionary] = []    ## {name, node}
var finale_running := false
## What the player should do now. The GameFlow task list (top left) shows it; this script's
## own label is only used if there is no GameFlow autoload.
var objective := ""

var _scene: Node
var _player: CharacterBody3D
var _dialogue_ui: Control
var _child_talker: Node
var _pack_zone: Area3D
var _exit_zone: Area3D
var _idle_pulse_left := 0.0
var _whisper_index := 0
var _card_shown := false
var _waiting_after_dialogue: Array[Callable] = []
var _free_draining := false
var _drain := 0.0
var _drain_start_dist := 1.0
var _sister: Node3D

var _ui: CanvasLayer
var _objective: Label
var _whisper: Label
var _caption: Label
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _fade: ColorRect
var _card: VBoxContainer
var _card_title: Label
var _card_body: Label
var _note: Label
var _note_timer: SceneTreeTimer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		call_deferred("_bind_scene", scene)
	if _free_draining and not finale_running:
		_update_free_drain(delta)
	if choice == STAY and not finale_running:
		_idle_pulse_left -= delta
		if _idle_pulse_left <= 0.0:
			_stay_pulse()
	if not _waiting_after_dialogue.is_empty() and not _dialogue_open():
		var waiting := _waiting_after_dialogue.duplicate()
		_waiting_after_dialogue.clear()
		for c: Callable in waiting:
			c.call()


# ============================================================================================
#  Called from dialogue
# ============================================================================================

func choose(new_choice: String) -> void:
	if new_choice not in [FREE, LEAVE, STAY] or new_choice == choice:
		return
	choice = new_choice
	var state := get_node_or_null("/root/OmelasState")
	if state:
		state.set_ending_choice(new_choice)
	ending_chosen.emit(new_choice)
	print("[Endings] chose ", new_choice)
	# Let the last line of the child's dialogue finish before anything happens.
	_after_dialogue(_begin_choice)


func do_action(action: String, from: Node = null) -> void:
	match action:
		"packed":
			packed = true
			_set_objective("Say goodbye to your sister. Ask anyone who might come with you.\nWhen you're ready, take the road out of town.")
		"said_goodbye":
			said_goodbye = true
		"finale":
			_after_dialogue(start_finale)
		_:
			push_warning("[Endings] unknown action '%s' from %s" % [action, from])


func recruit(npc_name: String, from: Node = null) -> void:
	for r in recruits:
		if r["name"] == npc_name:
			return
	var npc: Node3D = null
	if from:
		npc = from.get("speaker") as Node3D
		if npc == null:
			npc = from.get_parent() as Node3D
	recruits.append({"name": npc_name, "node": npc})
	print("[Endings] %s will leave with you" % npc_name)


func check(condition: String) -> bool:
	match condition:
		"packed": return packed
		"said_goodbye": return said_goodbye
		"recruited": return not recruits.is_empty()
	return false


# ============================================================================================
#  The three paths
# ============================================================================================

func _begin_choice() -> void:
	if _player and "move_speed" in _player:
		_player.move_speed *= ending_walk_scale
	match choice:
		FREE:
			_fade_blink(_free_the_child)
			_set_objective("Something has gone wrong in Omelas.\nGo home to your sister when you're ready.")
		LEAVE:
			# No packing step any more (Emma): straight to saying goodbye to your sister.
			packed = true
			_set_objective("Say goodbye to your sister. Ask anyone who might come with you.\nWhen you're ready, take the road out of town.")
			_make_exit_zone()
		STAY:
			_set_objective("Go back to the festival.\nGo home to your sister when you're ready.")
			_idle_pulse_left = randf_range(stay_idle_pulse_range.x, stay_idle_pulse_range.y) * 0.5


func _free_the_child() -> void:
	var child := _scene.get_node_or_null(child_path) as Node3D if _scene else null
	if child:
		child.visible = false
	var library := _scene.get_node_or_null(library_path) if _scene else null
	if library:
		for p in child_free_collision:
			var shape := library.get_node_or_null(p) as CollisionShape3D
			if shape:
				shape.set_deferred("disabled", true)
	# The world drains while you walk home: by the time you reach your sister it is almost gone.
	var bedroom := _scene.get_node_or_null(bedroom_path) if _scene else null
	_sister = bedroom.get_node_or_null("Sibling") as Node3D if bedroom else null
	_drain = 0.0
	_drain_start_dist = maxf(_dist_to_sister() - free_drain_sister_radius, 1.0) if _sister and _player else 1.0
	_free_draining = true


func _dist_to_sister() -> float:
	if _sister == null or _player == null:
		return 0.0
	return _player.global_position.distance_to(_sister.global_position)


func _update_free_drain(delta: float) -> void:
	var reveal := get_node_or_null("/root/Reveal")
	if reveal == null:
		return
	# Never goes back. Grows with how close you've got to your sister, and slowly with time
	# so it still happens if you wander off.
	var target := _drain + free_drain_at_sister * delta / free_drain_max_seconds
	if _sister and _player:
		var closer := 1.0 - (_dist_to_sister() - free_drain_sister_radius) / _drain_start_dist
		target = maxf(target, free_drain_at_sister * clampf(closer, 0.0, 1.0))
	_drain = minf(maxf(_drain, target), free_drain_at_sister)
	if reveal.has_method("set_amount"):
		reveal.set_amount(_drain)
	else:
		reveal.set_revealed(true)
		_free_draining = false


func _stay_pulse() -> void:
	_idle_pulse_left = randf_range(stay_idle_pulse_range.x, stay_idle_pulse_range.y)
	var reveal := get_node_or_null("/root/Reveal")
	if reveal and reveal.has_method("pulse"):
		reveal.pulse(stay_pulse_peak, stay_pulse_seconds)
	_show_whisper(stay_whispers[_whisper_index % stay_whispers.size()])
	_whisper_index += 1


func _on_dialogue_ui_visibility() -> void:
	# Staying: every conversation that ends leaves a little of the child behind.
	if choice == STAY and not finale_running and _dialogue_ui and not _dialogue_ui.visible:
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if choice == STAY and not finale_running and not _dialogue_open():
				_stay_pulse())


# ============================================================================================
#  Closing cutscene and end card
# ============================================================================================

func start_finale() -> void:
	if finale_running:
		return
	finale_running = true
	finale_started.emit(choice)
	if _free_draining:
		_free_draining = false
		var reveal := get_node_or_null("/root/Reveal")
		if reveal:
			reveal.set_revealed(true, 4.0 / maxf(1.0 - _drain, 0.05))  # last bit over ~4 s
	_set_objective("")
	if _player and "move_speed" in _player:
		_player.move_speed *= finale_speed_scale
	if choice == LEAVE:
		_place_companions()
		_make_finale_wall()
	var lines := _finale_lines()
	var t := create_tween()
	t.tween_property(_bar_top, "custom_minimum_size:y", 90.0, 1.5)
	t.parallel().tween_property(_bar_bottom, "custom_minimum_size:y", 90.0, 1.5)
	for line in lines:
		t.tween_callback(_caption.set_text.bind(line))
		t.tween_property(_caption, "modulate:a", 1.0, 1.0)
		t.tween_interval(finale_line_seconds - 1.8)
		t.tween_property(_caption, "modulate:a", 0.0, 0.8)
	t.tween_property(_fade, "modulate:a", 1.0, 2.5)
	t.tween_callback(_show_card)


func _finale_lines() -> Array[String]:
	match choice:
		LEAVE:
			var names := recruits.map(func(r: Dictionary) -> String: return r["name"])
			var company := "You go alone. The road is very quiet."
			if names.size() == 1:
				company = "%s walks beside you. Neither of you says anything for a long time." % names[0]
			elif names.size() > 1:
				company = "%s and %s walk beside you. Nobody says anything for a long time." % [", ".join(names.slice(0, -1)), names[-1]]
			return [
				"You don't look back.",
				company,
				"Behind you, the festival bells are still ringing.",
				"You don't know where this road goes. Only where it doesn't.",
			]
		FREE:
			return [
				"The rain started that night. It didn't stop.",
				"Nobody in Omelas knew how to be unhappy. They are learning.",
				"Somewhere out there, a child is standing in the sun for the first time.",
			]
		STAY:
			return [
				"You tell yourself it's the price of all this.",
				"Everyone else tells themselves the same thing. It helps, mostly.",
				"Some nights you still hear it, under the music.",
				"Years from now, you will be the one who takes her down the stairs.",
			]
	return []


func _card_text() -> Array[String]:
	match choice:
		LEAVE: return ["You walked away from Omelas.", "Some people do."]
		FREE: return ["You opened the door.", "Omelas will never be what it was."]
		STAY: return ["You stayed.", "The festival was lovely this year."]
	return ["", ""]


func _show_card() -> void:
	_card_shown = true
	var text := _card_text()
	_card_title.text = text[0]
	_card_body.text = text[1]
	_card.visible = true
	_card.modulate.a = 0.0
	create_tween().tween_property(_card, "modulate:a", 1.0, 2.0)
	if _player:
		_player.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _card_shown:
		match event.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER:
				restart()
			KEY_Q:
				get_tree().quit()
		get_viewport().set_input_as_handled()
		return
	if OS.is_debug_build() and _player:
		match event.physical_keycode:
			KEY_K:
				var library := _scene.get_node_or_null(library_path) as Node3D
				if library:
					_player.global_position = library.to_global(child_zone_center + Vector3(2.5, 0.0, 0.0))
			KEY_J:
				_player.global_position = town_exit_center - town_exit_outward * 8.0


func restart() -> void:
	choice = ""
	packed = false
	said_goodbye = false
	recruits.clear()
	finale_running = false
	_free_draining = false
	_card_shown = false
	_card.visible = false
	_fade.modulate.a = 0.0
	_caption.modulate.a = 0.0
	_bar_top.custom_minimum_size.y = 0.0
	_bar_bottom.custom_minimum_size.y = 0.0
	_set_objective("")
	var state := get_node_or_null("/root/OmelasState")
	if state:
		state.clear_ending_choice()
	var reveal := get_node_or_null("/root/Reveal")
	if reveal:
		reveal.set_revealed(false, 0.0)
	var progress := get_node_or_null("/root/Progress")
	if progress and "completed" in progress:
		progress.completed = {}
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().reload_current_scene()


# ============================================================================================
#  Scene hookup: zones made at runtime
# ============================================================================================

func _bind_scene(scene: Node) -> void:
	_player = null
	_dialogue_ui = null
	_child_talker = null
	_pack_zone = null
	_exit_zone = null
	if scene == null:
		return
	_player = scene.get_node_or_null("Player") as CharacterBody3D
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	_dialogue_ui = scene.get_node_or_null("dialogue_ui") as Control
	if _dialogue_ui:
		_dialogue_ui.visibility_changed.connect(_on_dialogue_ui_visibility)
	var library := scene.get_node_or_null(library_path) as Node3D
	if library and _player:
		_child_talker = _make_talker("res://dialogue/the_child.json", library, "ChildChoiceTalk")
		_make_zone(library, "ChildChoiceZone", child_zone_center, child_zone_size,
				func() -> void: _child_talker.start_dialogue(_player))
	if choice == LEAVE:
		packed = true
		_make_exit_zone()


func _make_pack_zone() -> void:
	if _pack_zone or _scene == null:
		return
	var bedroom := _scene.get_node_or_null(bedroom_path) as Node3D
	if bedroom == null:
		push_warning("[Endings] no bedroom at %s; packing is skipped." % bedroom_path)
		packed = true
		return
	var talker := _make_talker("res://dialogue/pack_belongings.json", bedroom, "PackTalk")
	_pack_zone = _make_zone(bedroom, "PackZone", pack_zone_center, pack_zone_size,
			func() -> void:
				if choice == LEAVE and not packed:
					talker.start_dialogue(_player))


func _make_exit_zone() -> void:
	if _exit_zone or _scene == null:
		return
	_exit_zone = _make_zone(_scene, "TownExitZone", town_exit_center, town_exit_size, _on_exit_entered)


func _on_exit_entered() -> void:
	if choice != LEAVE or finale_running:
		return
	if not packed:
		_show_note("You can't go with nothing. Go home and pack first.")
		return
	if not said_goodbye:
		_show_note("You haven't said goodbye to your sister.")
		return
	start_finale()


func _place_companions() -> void:
	# The people who agreed to come are waiting a little way down the road.
	var side := town_exit_outward.cross(Vector3.UP).normalized()
	var i := 0
	for r in recruits:
		var npc := r["node"] as Node3D
		if not is_instance_valid(npc):
			continue
		var offset := side * (2.0 if i % 2 == 0 else -2.0) * (1 + i / 2)
		var spot := town_exit_center + town_exit_outward * (6.0 + 1.5 * i) + offset
		npc.global_position = Vector3(spot.x, _ground_y(spot, npc.global_position.y), spot.z)
		npc.look_at(npc.global_position + town_exit_outward, Vector3.UP)
		i += 1


func _make_finale_wall() -> void:
	if _scene == null:
		return
	var wall := StaticBody3D.new()
	wall.name = "FinaleWall"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 40.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	_scene.add_child(wall)
	wall.global_position = town_exit_center + town_exit_outward.normalized() * finale_wall_distance
	wall.look_at(wall.global_position + town_exit_outward, Vector3.UP)


func _ground_y(at: Vector3, fallback: float) -> float:
	if _scene == null or not (_scene is Node3D):
		return fallback
	var space := (_scene as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 20.0, at + Vector3.DOWN * 30.0)
	if _player:
		q.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(q)
	return hit["position"].y if hit else fallback


func _make_talker(json_path: String, parent: Node, node_name: String) -> Node:
	var talker := Node3D.new()
	talker.name = node_name
	talker.set_script(load("res://dialogue/dialogue_trigger.gd"))
	talker.set("dialogue_data_path", json_path)
	talker.set("player", _player)
	parent.add_child(talker)
	return talker


func _make_zone(parent: Node, node_name: String, center: Vector3, size: Vector3, on_enter: Callable) -> Area3D:
	var zone := Area3D.new()
	zone.name = node_name
	zone.monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	zone.add_child(shape)
	parent.add_child(zone)
	zone.position = center
	zone.body_entered.connect(func(body: Node3D) -> void:
		if body == _player and not finale_running and not _dialogue_open():
			on_enter.call())
	return zone


# ============================================================================================
#  Small helpers
# ============================================================================================

func _dialogue_open() -> bool:
	return is_instance_valid(_dialogue_ui) and _dialogue_ui.visible


func _after_dialogue(c: Callable) -> void:
	if _dialogue_open():
		_waiting_after_dialogue.append(c)
	else:
		c.call()


func _fade_blink(mid: Callable) -> void:
	var t := create_tween()
	t.tween_property(_fade, "modulate:a", 1.0, 0.8)
	t.tween_callback(mid)
	t.tween_interval(1.2)
	t.tween_property(_fade, "modulate:a", 0.0, 1.5)


func _set_objective(text: String) -> void:
	objective = text
	_objective.visible = get_node_or_null("/root/GameFlow") == null
	_objective.text = text
	_objective.modulate.a = 0.0
	if text != "":
		create_tween().tween_property(_objective, "modulate:a", 1.0, 1.0)


func _show_whisper(text: String) -> void:
	_whisper.text = text
	var t := create_tween()
	t.tween_property(_whisper, "modulate:a", 0.75, 0.8)
	t.tween_interval(1.6)
	t.tween_property(_whisper, "modulate:a", 0.0, 1.6)


func _show_note(text: String) -> void:
	_note.text = text
	_note.visible = true
	_note_timer = get_tree().create_timer(3.5)
	var timer := _note_timer
	timer.timeout.connect(func() -> void:
		if _note_timer == timer:
			_note.visible = false)


# --- UI: greyscale, serif, nothing fancy ---

func _serif() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif", "serif"])
	return f


func _label(size: int, colour: Color, italic := false) -> Label:
	var l := Label.new()
	var font := _serif()
	if italic:
		font.font_italic = true
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	l.add_theme_constant_override("outline_size", 6)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)

	var bars := VBoxContainer.new()
	bars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_theme_constant_override("separation", 0)
	_ui.add_child(bars)
	_bar_top = ColorRect.new()
	_bar_top.color = Color.BLACK
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(_bar_top)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(gap)
	_bar_bottom = ColorRect.new()
	_bar_bottom.color = Color.BLACK
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(_bar_bottom)

	_objective = _label(20, Color(0.85, 0.85, 0.85))
	_objective.position = Vector2(28, 22)
	_objective.size = Vector2(560, 80)
	_ui.add_child(_objective)

	_whisper = _label(22, Color(0.75, 0.75, 0.75), true)
	_whisper.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_whisper.offset_left = -400
	_whisper.offset_right = 400
	_whisper.offset_top = -330
	_whisper.offset_bottom = -290
	_whisper.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_whisper.modulate.a = 0.0
	_ui.add_child(_whisper)

	_note = _label(22, Color(0.9, 0.9, 0.9))
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_note.offset_left = -400
	_note.offset_right = 400
	# Along the bottom of the screen, like the library door notes.
	_note.offset_top = -84
	_note.offset_bottom = -36
	_note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.visible = false
	_ui.add_child(_note)

	_caption = _label(26, Color(0.92, 0.92, 0.92), true)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.offset_left = -480
	_caption.offset_right = 480
	_caption.offset_top = -86
	_caption.offset_bottom = -10
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.modulate.a = 0.0
	_ui.add_child(_caption)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	_ui.add_child(_fade)

	_card = VBoxContainer.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_theme_constant_override("separation", 18)
	_card.visible = false
	_ui.add_child(_card)
	_card_title = _label(40, Color(0.95, 0.95, 0.95))
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(_card_title)
	_card_body = _label(24, Color(0.7, 0.7, 0.7), true)
	_card_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(_card_body)
	var hint := _label(18, Color(0.5, 0.5, 0.5))
	hint.text = "\n\nEnter: play again      Q: quit"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(hint)
