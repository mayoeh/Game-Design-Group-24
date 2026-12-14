extends Node
## Lowers a character model's arms out of the T-pose (the character GLBs have no
## animations). Add it as a child of an NPC: in _ready it finds the first Skeleton3D
## under its parent and rotates upper_arm.L / upper_arm.R down by arm_angle_degrees.
##
## Other scripts can use the same helper directly:
##   const RelaxArms := preload("res://Scripts/relax_arms.gd")
##   RelaxArms.relax(character_node)

@export var arm_angle_degrees := 72.0


func _ready() -> void:
	relax(get_parent(), arm_angle_degrees)


## Lowers both arms of the first Skeleton3D under `character`. Returns false if none.
static func relax(character: Node, angle_degrees := 72.0) -> bool:
	if character == null:
		return false
	var skel: Skeleton3D = character if character is Skeleton3D else null
	if skel == null:
		var found := character.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return false
		skel = found[0]
	rotate_bone_global(skel, "upper_arm.L", deg_to_rad(angle_degrees))
	rotate_bone_global(skel, "upper_arm.R", deg_to_rad(-angle_degrees))
	return true


## Rotates a bone around the skeleton's forward axis, in skeleton space.
static func rotate_bone_global(skel: Skeleton3D, bone_name: String, angle: float) -> void:
	var bone := skel.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skel.get_bone_parent(bone)
	var parent_basis := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var rotated := Basis(Vector3.FORWARD, -angle) * skel.get_bone_global_pose(bone).basis
	skel.set_bone_pose_rotation(bone, (parent_basis.inverse() * rotated).get_rotation_quaternion())
