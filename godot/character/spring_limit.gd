class_name SpringLimit
extends SkeletonModifier3D
## Holds bones within an angle of their rest turn. SpringBoneSimulator3D has no such limit of its own; SecondarySpring adds this when asked.

## Bone index -> radians.
var limits: Dictionary = {}


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for bone: int in limits:
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var turn := skeleton.get_bone_pose_rotation(bone)
		var angle := rest.angle_to(turn)
		if angle > limits[bone]:
			skeleton.set_bone_pose_rotation(bone, rest.slerp(turn, limits[bone] / angle))
