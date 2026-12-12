extends Node3D

## Builds static trimesh collision for the current maze GLB at scene startup.

@export var maze_root_path: NodePath = NodePath("Sketchfab_Scene")
@export_range(0.04, 0.5, 0.01) var hedge_wall_collision_margin: float = 0.16


func _ready() -> void:
	var maze_root := get_node_or_null(maze_root_path) as Node3D
	if maze_root == null:
		push_warning("Maze collision builder could not find the maze model.")
		return

	var collision_body := StaticBody3D.new()
	collision_body.name = "MazeCollisionBody"
	_add_mesh_collisions(maze_root, Transform3D.IDENTITY, collision_body)
	if collision_body.get_child_count() == 0:
		push_warning("Maze collision builder found no mesh surfaces to collide with.")
		collision_body.free()
		return
	add_child(collision_body)


func _add_mesh_collisions(node: Node, parent_transform: Transform3D, collision_body: StaticBody3D) -> void:
	var node_transform := parent_transform
	if node is Node3D:
		node_transform *= (node as Node3D).transform

	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh_instance := node as MeshInstance3D
		var shape := mesh_instance.mesh.create_trimesh_shape()
		if shape is ConcavePolygonShape3D:
			shape.backface_collision = true
			if mesh_instance.name.contains("Grass"):
				shape.margin = hedge_wall_collision_margin
			var collision_shape := CollisionShape3D.new()
			collision_shape.name = "%s_Collision" % mesh_instance.name
			collision_shape.shape = shape
			collision_shape.transform = node_transform
			collision_body.add_child(collision_shape)

	for child in node.get_children():
		_add_mesh_collisions(child, node_transform, collision_body)
