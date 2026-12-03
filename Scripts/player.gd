extends CharacterBody3D

@export var move_speed: float = 10.0
@export var mouse_sensitivity: float = 0.002

@onready var camera: Camera3D = $Camera3D
@onready var interaction_ray: RayCast3D = $Camera3D/InteractionRay
@onready var hold_point: Node3D = $Camera3D/HoldPoint

var _spawn_yaw: float
var _spawn_pitch: float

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
		velocity.y = 0.0
	else:
		velocity += get_gravity() * delta

	move_and_slide()
