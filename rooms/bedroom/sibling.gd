extends Node3D
## The player's little sibling, waiting in the bedroom.
## The character GLBs have no animations, so this lowers the T-pose arms,
## adds a tiny breathing motion, and turns to face the player when they come close.
## Talking is handled by the SiblingTalk dialogue trigger next to this node.

@export var model_path: NodePath = ^"Model"
## Lower the T-pose arms to the sides on start.
@export var lower_arms := true
## Turn to face the player when they are closer than this (metres). 0 turns it off.
@export var face_player_distance := 3.5
@export var turn_speed := 4.0
## How much the model swells and settles while breathing (fraction of its height).
@export var breathe_amount := 0.012
@export var breathe_speed := 2.2

var _model: Node3D
var _player: Node3D
var _rest_yaw := 0.0
var _base_scale := Vector3.ONE
var _time := 0.0


func _ready() -> void:
	_model = get_node_or_null(model_path) as Node3D
	_rest_yaw = rotation.y
	if _model:
		_base_scale = _model.scale
		if lower_arms:
			_lower_arms(_model)
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null and get_tree().current_scene:
		_player = get_tree().current_scene.get_node_or_null("Player") as Node3D


func _process(delta: float) -> void:
	_time += delta
	if _model:
		var breath := sin(_time * breathe_speed) * breathe_amount
		_model.scale = Vector3(_base_scale.x, _base_scale.y * (1.0 + breath), _base_scale.z)

	var target_yaw := _rest_yaw
	if face_player_distance > 0.0 and is_instance_valid(_player) and get_parent() is Node3D:
		var to_player: Vector3 = (get_parent() as Node3D).to_local(_player.global_position) - position
		to_player.y = 0.0
		var dist := to_player.length()
		if dist > 0.05 and dist < face_player_distance:
			# The model faces -Z, so this yaw points it at the player.
			target_yaw = atan2(-to_player.x, -to_player.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _lower_arms(character: Node) -> void:
	var found := character.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skel: Skeleton3D = found[0]
	_rotate_bone_global(skel, "upper_arm.L", deg_to_rad(72.0))
	_rotate_bone_global(skel, "upper_arm.R", deg_to_rad(-72.0))


func _rotate_bone_global(skel: Skeleton3D, bone_name: String, angle: float) -> void:
	var bone := skel.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skel.get_bone_parent(bone)
	var parent_basis := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var rotated := Basis(Vector3.FORWARD, -angle) * skel.get_bone_global_pose(bone).basis
	skel.set_bone_pose_rotation(bone, (parent_basis.inverse() * rotated).get_rotation_quaternion())
