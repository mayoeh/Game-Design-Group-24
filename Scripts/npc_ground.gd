extends Node
## Keeps an NPC standing upright on the ground. Add it as a child of the NPC's root node.
##
## On start it straightens the NPC (keeps which way it faces and its size, removes any
## tilt), then every physics frame it lets the NPC fall with gravity until its feet
## touch whatever is below (terrain, floors, the maze...). If the ground under it
## changes, it settles onto the new ground.

@export var gravity_scale := 1.0
## How far above the feet the ground check starts, so feet slightly sunk in still find it.
@export var probe_up := 0.6

var _npc: Node3D
var _feet_offset := 0.0      # NPC origin height above its lowest point (feet)
var _fall_speed := 0.0
var _exclude: Array[RID] = []
var _first_check := true     # first check looks further up, in case the NPC was placed sunk into the ground


func _ready() -> void:
	_npc = get_parent() as Node3D
	if _npc == null:
		set_physics_process(false)
		return
	set_physics_process(false)
	_stand_upright()
	for body in _npc.find_children("*", "CollisionObject3D", true, false):
		_exclude.append((body as CollisionObject3D).get_rid())
	if _npc is CollisionObject3D:
		_exclude.append((_npc as CollisionObject3D).get_rid())
	# Measure where the feet are once the model is in its final pose.
	await get_tree().process_frame
	_feet_offset = _npc.global_position.y - _lowest_point()
	set_physics_process(true)


func _stand_upright() -> void:
	var b := _npc.global_transform.basis
	var size := b.get_scale().y
	var forward := b.z
	forward.y = 0.0
	if forward.length() < 0.001:
		forward = Vector3.BACK
	var yaw := atan2(forward.x, forward.z)
	_npc.global_transform.basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)


func _lowest_point() -> float:
	var lowest := INF
	for mesh in _npc.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		var box := mi.global_transform * mi.get_aabb()
		lowest = minf(lowest, box.position.y)
	return _npc.global_position.y if lowest == INF else lowest


func _physics_process(delta: float) -> void:
	if _npc == null:
		return
	var space := _npc.get_world_3d().direct_space_state
	var feet := _npc.global_position - Vector3(0, _feet_offset, 0)
	var from := feet + Vector3.UP * (3.0 if _first_check else probe_up)
	_first_check = false
	var to := feet + Vector3.DOWN * maxf(_fall_speed * delta + 0.05, 0.05)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = _exclude
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_fall_speed += ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * gravity_scale * delta
		_npc.global_position.y -= _fall_speed * delta
		if _npc.global_position.y < -200.0:  # fell through the world: give up
			set_physics_process(false)
	else:
		_fall_speed = 0.0
		_npc.global_position.y += hit.position.y - feet.y
