class_name MorphInput
extends RefCounted
## Inputs for MorphDriver.drive(): each returns a Callable(delta) -> float.
## State is kept in a Dictionary because GDScript lambdas capture plain numbers by value.


## Metres between two nodes.
static func distance(one: Node3D, other: Node3D) -> Callable:
	return func(_delta: float) -> float:
		if not is_instance_valid(one) or not is_instance_valid(other):
			return INF
		return one.global_position.distance_to(other.global_position)


## How far a node is along the line from start to end, 0..1. Put start and end on a bone socket and it works in any pose.
static func progress(node: Node3D, start: Node3D, end: Node3D) -> Callable:
	return func(_delta: float) -> float:
		return clampf(along(node, start, end), 0.0, 1.0) if is_instance_valid(node) else 0.0


## Builds up while a node moves faster than still (m/s) and drains otherwise; gain and decay are per second. A teleport is not counted.
static func effort(node: Node3D, gain := 0.25, decay := 0.1, still := 0.1, full := 2.0, jump := 20.0) -> Callable:
	var state := {was = null, value = 0.0}
	return func(delta: float) -> float:
		if not is_instance_valid(node):
			return state.value
		var at := node.global_position
		var speed: float = at.distance_to(state.was) / delta if state.was != null and delta > 0.0 else 0.0
		state.was = at
		if speed < jump:
			state.value = clampf(state.value + (gain * minf(speed / full, 1.0) if speed > still else -decay) * delta, 0.0, 1.0)
		return state.value


## Uneven movement from wind, 0..strength. strength is a Callable() -> float, so that weather or a pull can turn it up and down.
static func flutter(strength: Callable, speed := 3.0, seed_value := 0.0) -> Callable:
	var state := {t = seed_value * 7.0}
	return func(delta: float) -> float:
		state.t += delta * speed
		return float(strength.call()) * (0.5 + 0.5 * wander(state.t, seed_value))


## Irregular but smooth, about -1..1.
static func wander(t: float, seed_value := 0.0) -> float:
	return 0.55 * sin(t + seed_value) + 0.3 * sin(t * 2.31 + seed_value * 1.7) + 0.15 * sin(t * 5.13 + seed_value * 2.9)


## Not held to 0..1: below 0 before the start, above 1 past the end.
static func along(node: Node3D, start: Node3D, end: Node3D) -> float:
	var line := end.global_position - start.global_position
	return (node.global_position - start.global_position).dot(line) / line.length_squared() if line.length_squared() > 0.0 else 0.0
