@tool
extends Node3D

const MAZE_NODE_PATH: NodePath = ^"Hedge Maze"
const WALL_COLLISION_PATH: NodePath = ^"Hedge Maze Wall Collision"

func _ready() -> void:
    var scene_root := get_parent() as Node3D
    if scene_root == null or get_node_or_null(WALL_COLLISION_PATH) != null:
        return

    var maze := scene_root.get_node_or_null(MAZE_NODE_PATH) as Node3D
    if maze == null:
        push_warning("Hedge Maze collision setup could not find the maze instance.")
        return

    var collidable_meshes: Array[MeshInstance3D] = []
    _collect_collidable_meshes(maze, collidable_meshes)
    if collidable_meshes.is_empty():
        push_warning("Hedge Maze collision setup found no wall or clubhouse meshes.")
        return

    var body := StaticBody3D.new()
    body.name = "Hedge Maze Wall Collision"
    body.collision_layer = 1
    body.collision_mask = 1
    add_child(body)
    _set_editor_owner(body, scene_root)

    var setup_inverse: Transform3D = global_transform.affine_inverse()
    for mesh_instance in collidable_meshes:
        if mesh_instance.mesh == null:
            continue

        var faces: PackedVector3Array = mesh_instance.mesh.get_faces()
        if faces.is_empty():
            continue

        var mesh_to_setup: Transform3D = setup_inverse * mesh_instance.global_transform
        for i in range(faces.size()):
            faces[i] = mesh_to_setup * faces[i]

        var collision := CollisionShape3D.new()
        collision.name = String(mesh_instance.name) + " Collision"
        var shape := ConcavePolygonShape3D.new()
        shape.backface_collision = true
        shape.set_faces(faces)
        collision.shape = shape
        body.add_child(collision)
        _set_editor_owner(collision, scene_root)

func _collect_collidable_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        var node_name := String(node.name)
        if node_name.contains("Hedge_Maze_Door_and_Stairs") or node_name.contains("Hedge_Maze_Clubhouse"):
            result.append(node)
    for child in node.get_children():
        _collect_collidable_meshes(child, result)

func _set_editor_owner(node: Node, scene_root: Node) -> void:
    if Engine.is_editor_hint():
        node.owner = scene_root
