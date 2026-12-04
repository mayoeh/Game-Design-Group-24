extends Node3D
## Makes the hedge maze solid: when the game starts, every mesh in the maze
## model (hedge walls, door, stairs, clubhouse) gets matching trimesh collision.
## Attach this to the "Hedge Maze Area" node.

@export var maze_path: NodePath = ^"Sketchfab_Scene"


func _ready() -> void:
	var maze := get_node_or_null(maze_path)
	if maze == null:
		push_warning("hedge_maze_collision: could not find the maze at %s" % maze_path)
		return
	_add_collision(maze)


func _add_collision(node: Node) -> void:
	for child in node.get_children():
		_add_collision(child)
	if node is MeshInstance3D and node.mesh != null:
		node.create_trimesh_collision()
