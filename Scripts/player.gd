extends CharacterBody3D

@export var move_speed: float = 6.5
@export var mouse_sensitivity: float = 0.002

@export var jump_velocity: float = 3.5        ## small hop (about 0.6 m), press Space

@export_group("Walk bob")
@export var steps_per_second: float = 1.9     ## at full walking speed
@export var bob_height: float = 0.11          ## how high the camera bounces each step
@export var bob_sway: float = 0.045           ## side-to-side sway
@export var bob_return_speed: float = 8.0     ## how fast the camera settles when you stop

@export_group("Auto hop")
@export var auto_hop_max_height: float = 0.5  ## highest ledge you hop onto by just walking into it
@export var auto_hop_probe: float = 0.3       ## how far past the ledge must be free to land on
@export var auto_hop_cooldown: float = 0.35   ## seconds between hops

@export_group("Footsteps")
@export var footstep_volume_db: float = 12.0   ## the footstep recording is quiet, so this boosts it
@export var footstep_sounds: Array[AudioStream] = []   ## leave empty to use assets/audio/generic_footstep.mp3
@onready var camera: Camera3D = $Camera3D
@onready var interaction_ray: RayCast3D = $Camera3D/InteractionRay
@onready var hold_point: Node3D = $Camera3D/HoldPoint
@onready var wall_hit_sound: AudioStreamPlayer = $WallHitSound

var _spawn_yaw: float
var _spawn_pitch: float
var _was_pushing_wall: bool = false

var _camera_base: Vector3
var _step_phase: float = 0.0
var _footstep_player: AudioStreamPlayer
var _was_on_floor := true
var _auto_hop_timer: float = 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.add_exception(self)
	_spawn_yaw = rotation.y
	_spawn_pitch = camera.rotation.x

	# --- Ground-hugging settings ---
	floor_snap_length = 0.5                 # how far down it will "reach" for the floor (default 0.1)
	floor_max_angle = deg_to_rad(50.0)      # slopes steeper than this count as walls
	floor_constant_speed = true             # same speed going up and down slopes
	floor_stop_on_slope = true              # don't slide down when standing still
	floor_block_on_wall = true

	_camera_base = camera.position
	_setup_footsteps()

func _setup_footsteps() -> void:
	var sounds := footstep_sounds.duplicate()
	if sounds.is_empty():
		var path := "res://assets/audio/generic_footstep.mp3"
		if ResourceLoader.exists(path):
			sounds.append(load(path))
	if sounds.is_empty():
		return
	var randomizer := AudioStreamRandomizer.new()
	randomizer.random_pitch = 1.12
	randomizer.random_volume_offset_db = 2.0
	for s in sounds:
		randomizer.add_stream(-1, s)
	_footstep_player = AudioStreamPlayer.new()
	_footstep_player.stream = randomizer
	_footstep_player.volume_db = footstep_volume_db
	_footstep_player.max_polyphony = 2   # let a step ring out while the next one starts
	add_child(_footstep_player)

func reset_view() -> void:
	rotation.y = _spawn_yaw
	camera.rotation.x = _spawn_pitch

func _unhandled_input(event: InputEvent) -> void:
	# Esc → free the mouse
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	# Click back into the game → recapture the mouse
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()   # so this click doesn't also trigger an interaction
		return

	# Mouse movement → look around, but only while captured
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.rotate_x(-event.relative.y * mouse_sensitivity)
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-89), deg_to_rad(89))

func _physics_process(delta: float) -> void:
	_auto_hop_timer = maxf(_auto_hop_timer - delta, 0.0)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (global_basis * Vector3(input.x, 0.0, input.y)).normalized()

	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed

	if is_on_floor():
		velocity.y = 0.0
		if Input.is_action_just_pressed("move_up"):   # Space
			velocity.y = jump_velocity
		elif input.length() > 0.1 and _auto_hop_timer <= 0.0:
			_try_auto_hop(direction)
	else:
		velocity += get_gravity() * delta

	move_and_slide()

	# A soft footstep when landing from a jump or a drop.
	if is_on_floor() and not _was_on_floor and _footstep_player:
		_footstep_player.play()
	_was_on_floor = is_on_floor()
	_play_wall_collision_sound(direction, input.length() > 0.1)
	_update_walk_bob(delta)

## Walking into a small ledge (a model edge that sticks up a bit) hops you onto it.
## Real walls are left alone: nothing up to auto_hop_max_height gets you past them.
func _try_auto_hop(direction: Vector3) -> void:
	var blocked := false
	for index in get_slide_collision_count():   # collisions from last frame's move
		var normal := get_slide_collision(index).get_normal()
		if absf(normal.y) < 0.65 and direction.dot(normal) < -0.3:
			blocked = true
			break
	if not blocked:
		return
	var h := 0.1
	while h <= auto_hop_max_height + 0.001:
		var up := Vector3.UP * h
		if not test_move(global_transform, up) \
				and not test_move(global_transform.translated(up), direction * auto_hop_probe):
			velocity.y = sqrt(2.0 * get_gravity().length() * (h + 0.08))
			_auto_hop_timer = auto_hop_cooldown
			return
		h += 0.1


func _update_walk_bob(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var target := _camera_base

	if is_on_floor() and speed > 0.1:
		var before := floori(_step_phase / PI)
		_step_phase += delta * PI * steps_per_second * clampf(speed / move_speed, 0.5, 1.5)
		# One footstep each time the bounce touches down.
		if floori(_step_phase / PI) != before and _footstep_player:
			_footstep_player.play()
		target += Vector3(
			sin(_step_phase) * bob_sway,
			absf(sin(_step_phase)) * bob_height,
			0.0)
	else:
		# Finish on a touch-down so the next walk starts with a fresh step.
		_step_phase = 0.0

	camera.position = camera.position.lerp(target, clampf(delta * bob_return_speed * 2.0, 0.0, 1.0))


func _play_wall_collision_sound(move_direction: Vector3, has_movement_input: bool) -> void:
	var pushing_wall := false
	if has_movement_input:
		for index in get_slide_collision_count():
			var collision := get_slide_collision(index)
			var normal := collision.get_normal()
			if absf(normal.y) < 0.65 and move_direction.dot(normal) < -0.1:
				pushing_wall = true
				break

	if pushing_wall and not _was_pushing_wall and not wall_hit_sound.playing:
		wall_hit_sound.play()
	_was_pushing_wall = pushing_wall
