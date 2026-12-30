class_name Breathing
extends SkeletonModifier3D
## Rocks a few bones by a degree or so, for a figure without a breathing clip. Put it first among the skeleton's modifiers.

@export var bones: PackedStringArray = []
@export var degrees := 1.0
@export var per_minute := 14.0
## In each bone's own space.
@export var axis := Vector3.RIGHT

var _time := 0.0


func _process_modification_with_delta(delta: float) -> void:
	_time += delta
	var skeleton := get_skeleton()
	var angle := sin(_time * per_minute / 60.0 * TAU) * deg_to_rad(degrees) / maxi(bones.size(), 1)
	for bone in bones:
		var index := BoneNames.find(skeleton, bone)
		if index >= 0:
			skeleton.set_bone_pose_rotation(index, skeleton.get_bone_pose_rotation(index) * Quaternion(axis.normalized(), angle))
