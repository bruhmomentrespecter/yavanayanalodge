class_name CorrectiveMorphs
extends SkeletonModifier3D
## Corrective shapes (JCMs): reads how far bones are turned from rest and sets the shapes that repair the skin there.
## Has to be the skeleton's last modifier, so that it sees the pose after hands and springs.
##
## A rule: {morph = "Elbow_90_L", bone = "LowerArm.L", axis = "x", in0 = 0.0, in1 = 1.57, out0 = 0.0, out1 = 1.0, scale = 1.0, min = 0.0, max = 1.0}
## Angles are radians, in XYZ order. Of several rules for one shape the strongest counts.

## Replace the file's own rules for the same shape.
@export var rules: Array[Dictionary] = []
## Read extras.jcmDrivers from the nodes and meshes below source.
@export var from_file := true
@export var source: Node
@export var morphs: MorphDriver

## Rules without a bone or shape in this figure, for checking an import.
var unused: Array[Dictionary] = []

var _by_shape: Dictionary = {}


func _ready() -> void:
	configure()


func configure() -> void:
	_by_shape.clear()
	unused.clear()
	var skeleton := get_skeleton()
	if skeleton == null or morphs == null:
		return
	var own := {}
	var all: Array[Dictionary] = []
	for rule in rules:
		own[BoneNames.tidy(str(rule.get("morph", "")))] = true
		all.append(rule)
	if from_file and source != null:
		for rule in rules_below(source):
			if not own.has(BoneNames.tidy(str(rule.morph))) and not all.has(rule):
				all.append(rule)
	for rule in all:
		var bone := BoneNames.find(skeleton, str(rule.get("bone", "")))
		var morph := str(rule.get("morph", ""))
		if bone < 0 or not morphs.has_shape(morph):
			unused.append(rule)
			continue
		if not _by_shape.has(morph):
			_by_shape[morph] = []
		_by_shape[morph].append([rule, bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion().inverse()])


## The importer keeps glTF extras as metadata called "extras".
static func rules_below(root: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nodes: Array[Node] = [root]
	nodes.append_array(root.find_children("*", "", true, false))
	for node in nodes:
		out.append_array(read_rules(node.get_meta("extras", {})))
		if node is MeshInstance3D and node.mesh != null:
			out.append_array(read_rules(node.mesh.get_meta("extras", {})))
	return out


## jcmDrivers may be a list, a dictionary of rules, or either as JSON text.
static func read_rules(extras: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var value: Variant = extras.get("jcmDrivers") if extras is Dictionary else null
	if value is String:
		value = JSON.parse_string(value)
	if value is Dictionary:
		value = [value] if value.has("morph") else value.values()
	if value is Array:
		for item: Variant in value:
			for rule: Variant in (item if item is Array else [item]):
				if rule is Dictionary and rule.has("morph") and rule.has("bone"):
					out.append(rule)
	return out


static func rule_weight(rule: Dictionary, delta: Quaternion) -> float:
	var euler := Basis(delta).get_euler(EULER_ORDER_XYZ)
	var axis := maxi(["x", "y", "z"].find(str(rule.get("axis", "x")).to_lower()), 0)
	var angle: float = euler[axis] * float(rule.get("scale", 1.0))
	var in0 := float(rule.get("in0", 0.0))
	var in1 := float(rule.get("in1", 1.0))
	var share := clampf((angle - in0) / (in1 - in0), 0.0, 1.0) if in1 != in0 else (1.0 if angle >= in0 else 0.0)
	return clampf(lerpf(float(rule.get("out0", 0.0)), float(rule.get("out1", 1.0)), share), float(rule.get("min", 0.0)), float(rule.get("max", 1.0)))


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for morph: String in _by_shape:
		var best := 0.0
		var first := true
		for entry: Array in _by_shape[morph]:
			var weight := rule_weight(entry[0], entry[2] * skeleton.get_bone_pose_rotation(entry[1]))
			if first or absf(weight) > absf(best):
				best = weight
			first = false
		morphs.set_value(morph, best, &"corrective")
