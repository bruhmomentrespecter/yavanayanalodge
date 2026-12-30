class_name FloatingHand
extends HandReach
## A hand without an arm, for first person. Make it a child of the camera with the hand model below it.

@export var rest_position := Vector3(0.25, -0.25, -0.45)


func _ready() -> void:
	body = get_parent() as Node3D
	palm = self
	length = 1.1
	top_level = true


func _process(delta: float) -> void:
	advance(delta)
	var home := body.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, rest_position)
	var q := home.basis.get_rotation_quaternion().slerp(goal_turn, influence)
	global_transform = Transform3D(Basis(q), home.origin.lerp(goal, influence))
	arrive()
