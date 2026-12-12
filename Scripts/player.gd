extends CharacterBody3D

@export var move_speed: float = 2.0
@export var mouse_sensitivity: float = 0.002
@export var jump_velocity: float = 3.2
@export var head_bob_amount: float = 0.025
@export var head_bob_frequency: float = 1.8

@onready var camera: Camera3D = $Camera3D
@onready var interaction_ray: RayCast3D = $Camera3D/InteractionRay
@onready var hold_point: Node3D = $Camera3D/HoldPoint
@onready var wall_hit_sound: AudioStreamPlayer = $WallHitSound

var _spawn_yaw: float
var _spawn_pitch: float
var _camera_rest_position: Vector3
var _head_bob_time: float = 0.0
var _was_pushing_wall: bool = false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.add_exception(self)
	_spawn_yaw = rotation.y
	_spawn_pitch = camera.rotation.x
	_camera_rest_position = camera.position

	# --- Ground-hugging settings ---
	floor_snap_length = 0.5                 # how far down it will "reach" for the floor (default 0.1)
	floor_max_angle = deg_to_rad(50.0)      # slopes steeper than this count as walls
	floor_constant_speed = true             # same speed going up and down slopes
	floor_stop_on_slope = true              # don't slide down when standing still
	floor_block_on_wall = true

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
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (global_basis * Vector3(input.x, 0.0, input.y)).normalized()

	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed

	if is_on_floor():
		velocity.y = jump_velocity if Input.is_action_just_pressed("jump") else 0.0
	else:
		velocity += get_gravity() * delta

	move_and_slide()
	_play_wall_collision_sound(direction, input.length() > 0.1)
	_update_head_bob(delta)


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


func _update_head_bob(delta: float) -> void:
	var horizontal_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	var bob_offset := 0.0
	if is_on_floor() and horizontal_speed > 0.1:
		_head_bob_time += delta * head_bob_frequency * TAU
		bob_offset = sin(_head_bob_time) * head_bob_amount
	else:
		_head_bob_time = 0.0

	var target_position := _camera_rest_position
	target_position.y += bob_offset
	camera.position = camera.position.lerp(target_position, 1.0 - exp(-12.0 * delta))
