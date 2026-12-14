extends Node
## Gives Emma's library model (exported from Roblox, no collision of its own) solid
## walls and floors when the game starts: every mesh gets matching trimesh collision.
## Stairs are skipped here because the player can't climb individual steps; the
## library scene has smooth ramp boxes for them under "Collision" instead.

@export var model_path: NodePath = ^"../Models/LibraryFull"
## Any mesh with one of these in its own name or a parent's name gets no collision.
@export var skip_names: PackedStringArray = [
	"EntranceStairs", "Stairs_Exterior_Straight", "Stair_Interior",
	"Chandelier", "Book_Stack", "HoleCover", "Door_8_Round",
]


func _ready() -> void:
	var model := get_node_or_null(model_path)
	if model == null:
		push_warning("library_collision: could not find the model at %s" % model_path)
		return
	_add_collision(model, false)


func _add_collision(node: Node, skipped: bool) -> void:
	if not skipped:
		for word in skip_names:
			if word in String(node.name):
				skipped = true
				break
	for child in node.get_children():
		_add_collision(child, skipped)
	if not skipped and node is MeshInstance3D and node.mesh != null:
		node.create_trimesh_collision()
