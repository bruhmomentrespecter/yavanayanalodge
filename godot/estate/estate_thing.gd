extends MeshInstance3D
## Only for the old main.tscn, so that it still opens. The things of the house are ordinary nodes in house/house.tscn now.

@export var shape: StringName
@export var tint := Color.WHITE
@export var full_version_only := false
@export var blocks := PackedVector2Array()
@export var seats := PackedVector3Array()
@export var lamps := PackedInt32Array()
@export var lamps_at := PackedVector3Array()
