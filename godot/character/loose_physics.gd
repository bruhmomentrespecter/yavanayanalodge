class_name LoosePhysics
extends PhysicalBoneSimulator3D
## Only for chains that have to touch the world, such as a scabbard that knocks against a door frame. SecondarySpring is steadier and cheaper
## for all else. Make this a child of the Skeleton3D and put one PhysicalBone3D with a shape on each bone of the chain, and one on the
## bone it hangs from; the editor's Skeleton3D menu can create them, delete the rest.

## The bones that fall. Not the one they hang from: left out, it follows the animation and holds the chain in place.
@export var loose_bones: PackedStringArray = []


func begin() -> void:
	var skeleton := get_skeleton()
	var names: Array[StringName] = []
	for bone in loose_bones:
		var index := BoneNames.find(skeleton, bone)
		if index >= 0:
			names.append(skeleton.get_bone_name(index))
	if not names.is_empty():   # an empty list would make the whole body fall
		physical_bones_start_simulation(names)


func end() -> void:
	physical_bones_stop_simulation()
