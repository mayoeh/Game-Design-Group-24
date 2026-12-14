extends Node3D
## The librarian standing by the dungeon door. The character models have no
## animations and load in a T-pose, so this lowers the arms to the sides.

@export var arm_angle_degrees := 72.0


func _ready() -> void:
	var found := find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skel: Skeleton3D = found[0]
	_rotate_bone_global(skel, "upper_arm.L", deg_to_rad(arm_angle_degrees))
	_rotate_bone_global(skel, "upper_arm.R", deg_to_rad(-arm_angle_degrees))


func _rotate_bone_global(skel: Skeleton3D, bone_name: String, angle: float) -> void:
	var bone := skel.find_bone(bone_name)
	if bone < 0:
		push_warning("librarian: no bone named %s" % bone_name)
		return
	var parent := skel.get_bone_parent(bone)
	var parent_basis := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var rotated := Basis(Vector3.FORWARD, -angle) * skel.get_bone_global_pose(bone).basis
	skel.set_bone_pose_rotation(bone, (parent_basis.inverse() * rotated).get_rotation_quaternion())
