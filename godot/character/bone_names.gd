class_name BoneNames
extends RefCounted
## Finds bones and blend shapes by name. Importers respell names (Godot turns "a:b" into "a_b"), so punctuation and case are passed over.

static var _other: RegEx


static func tidy(text: String) -> String:
	if _other == null:
		_other = RegEx.create_from_string("[^\\p{L}\\p{N}]")
	return _other.sub(text.to_lower(), "", true)


## Index of a bone, or -1. Never an error, so a character without that bone still loads.
static func find(skeleton: Skeleton3D, bone: String) -> int:
	var index := skeleton.find_bone(bone)
	if index >= 0 or bone.is_empty():
		return index
	var wanted := tidy(bone)
	for i in skeleton.get_bone_count():
		if tidy(skeleton.get_bone_name(i)) == wanted:
			return i
	return -1


## Bones from one down to another, both included; empty if they are not in one line. Without an end: down to the first fork.
static func chain(skeleton: Skeleton3D, from: String, to: String = "") -> PackedInt32Array:
	var out := PackedInt32Array()
	var first := find(skeleton, from)
	if first < 0:
		return out
	if to.is_empty():
		var at := first
		while at >= 0:
			out.append(at)
			var next := skeleton.get_bone_children(at)
			at = next[0] if next.size() == 1 else -1
		return out
	var bone := find(skeleton, to)
	while bone >= 0:
		out.append(bone)
		if bone == first:
			out.reverse()
			return out
		bone = skeleton.get_bone_parent(bone)
	return PackedInt32Array()
