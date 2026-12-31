@tool
class_name EstateThing
extends MeshInstance3D
## One thing of the estate: a chair, a lantern, a tree, a piece of wall. Move, turn, scale, copy, hide or delete it like any other node.
## Its shape comes from the exported files and is not saved in the scene.

## Which shape it has. Two things with the same name here look the same.
@export var shape: StringName:
	set(value):
		shape = value
		_dress_again()
## White leaves the colours as they are.
@export_color_no_alpha var tint := Color.WHITE:
	set(value):
		tint = value
		_dress_again()
## Phones leave it out.
@export var full_version_only := false

@export_group("What the game knows of it")
## The ground it takes up, where nobody can walk: groups of four corners, x and z.
@export var blocks := PackedVector2Array()
## Places to sit: pairs of the seat and where one looks from it.
@export var seats := PackedVector3Array()
## Its lamps, by their numbers in estate.json, and where they are.
@export var lamps := PackedInt32Array()
@export var lamps_at := PackedVector3Array()

var _pieces: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	_dress_again()


func _validate_property(property: Dictionary) -> void:
	if property.name == "mesh":      # comes from the library, so it is not kept in the scene
		property.usage = property.usage & ~PROPERTY_USAGE_STORAGE


func dress(library: EstateLibrary) -> void:
	for piece in _pieces:
		piece.queue_free()
	_pieces.clear()
	if not library.has(shape):
		mesh = null
		return
	mesh = library.mesh(shape, tint)
	for many: MultiMesh in library.crowds(shape):
		var piece := MultiMeshInstance3D.new()
		piece.multimesh = many
		add_child(piece, false, INTERNAL_MODE_BACK)
		_pieces.append(piece)


## Whether nothing was changed on it that a bunch of its kind could not show.
func is_plain() -> bool:
	if get_child_count() > 0 or material_override != null or material_overlay != null or transparency > 0.0:
		return false
	return get_script() == EstateThing


## The ground it takes up, in the world: groups of four corners, x and z.
func ground() -> PackedVector2Array:
	var there := PackedVector2Array()
	for corner in blocks:
		var at := global_transform * Vector3(corner.x, 0.0, corner.y)
		there.append(Vector2(at.x, at.z))
	return there


func _dress_again() -> void:
	# only in the editor: in the game the manor dresses its things, all at once
	if Engine.is_editor_hint() and is_node_ready() and EstateLibrary.shared != null:
		dress(EstateLibrary.shared)
