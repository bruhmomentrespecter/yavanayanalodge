@tool
extends Marker3D
## A place to go to from the menu. You arrive where this marker stands and look along its blue arrow, backwards (-Z).

## Its key on the keyboard: 1 to 10, or 0 for none.
@export var number := 0
## The ground it covers, x and z. The plan in the menu draws it.
@export var areas: Array[Rect2] = []
@export var on_plan := true
## The characters do not stroll here.
@export var private := false


func title() -> String:
	return String(name)


func covers(at: Vector3) -> bool:
	for area in areas:
		if area.has_point(Vector2(at.x, at.z)):
			return true
	return false
