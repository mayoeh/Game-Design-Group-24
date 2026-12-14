@tool
extends Node3D
## Poses the_kid sitting on the floor with its knees drawn up and its head bowed.
## The model has no animations, so this sets each bone's local rotation once,
## both in the editor and in game. Rotations were worked out from the model's T-pose rest.

const SIT_POSE := {
	"l_thigh_bn_071": Quaternion(0.92969, -0.04181, 0.03150, -0.36461),
	"r_thigh_bn_078": Quaternion(0.92969, 0.04182, -0.03145, -0.36461),
	"l_tibia_bn_072": Quaternion(0.71068, -0.03632, 0.06289, 0.69976),
	"r_tibia_bn_079": Quaternion(0.71068, 0.03632, -0.06285, 0.69976),
	"l_ped_bn_073": Quaternion(-0.38435, -0.01163, 0.00714, 0.92309),
	"r_ped_bn_080": Quaternion(-0.38435, 0.01163, -0.00713, 0.92309),
	"l_skirtfront_bn_076": Quaternion(-0.57323, 0.03026, -0.04336, 0.81768),
	"r_skirtfront_bn_082": Quaternion(-0.57303, -0.03293, 0.05854, 0.81678),
	"c_lumbar_bn_03": Quaternion(0.10287, -0.00000, -0.00000, 0.99469),
	"c_thoracic1_bn_04": Quaternion(0.08598, -0.00000, -0.00000, 0.99630),
	"c_thoracic2_bn_05": Quaternion(0.07329, -0.00000, -0.00000, 0.99731),
	"c_cervical_bn_07": Quaternion(0.02131, -0.00000, -0.00000, 0.99977),
	"c_head_bn_08": Quaternion(0.11412, -0.00000, -0.00000, 0.99347),
	"l_humerus_bn_020": Quaternion(-0.05781, -0.03948, 0.76080, -0.64520),
	"r_humerus_bn_045": Quaternion(0.05781, -0.03947, 0.76080, 0.64520),
	"l_radius_bn_021": Quaternion(0.01773, 0.28550, -0.37603, 0.88135),
	"r_radius_bn_046": Quaternion(0.01773, -0.28550, 0.37603, 0.88135),
}


func _ready() -> void:
	apply_pose()


func apply_pose() -> void:
	var skeleton := _find_skeleton(self)
	if skeleton == null:
		push_warning("the_kid_sitting: no Skeleton3D found under the model")
		return
	for bone_name in SIT_POSE:
		var idx := skeleton.find_bone(bone_name)
		if idx == -1:
			push_warning("the_kid_sitting: bone '%s' not found" % bone_name)
			continue
		skeleton.set_bone_pose_rotation(idx, SIT_POSE[bone_name])


func _find_skeleton(node: Node) -> Skeleton3D:
	for child in node.get_children():
		if child is Skeleton3D:
			return child
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
