class_name HandTurn
extends SkeletonModifier3D
## Turns one bone to a direction in the world. HandIK puts it after its TwoBoneIK3D, which only places the wrist.

var bone := -1
var goal := Quaternion.IDENTITY


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var above := skeleton.global_basis.get_rotation_quaternion()
	if parent >= 0:
		above = above * skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, (above.inverse() * goal).normalized())
