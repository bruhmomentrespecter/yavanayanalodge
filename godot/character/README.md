# Character systems

Two versions with the same parts and the same numbers:

- **`js/character/`** runs now, in three.js. Try it at `examples/character.html`.
- **`godot/character/`** is the port, for **Godot 4.6 or later** (`TwoBoneIK3D` arrived there), and part of the project in `godot/`.

The JS has been run and tested. The GDScript has been parsed, and its engine calls compared with the 4.8 class list, but **it has not been run in Godot**. Expect to fix small things on first import.

| Part | JS | Godot | Built on |
|---|---|---|---|
| Character | `CharacterRig` | `character_rig.gd` | `Skeleton3D`, `AnimationPlayer` |
| Loose chains | `SecondarySpring`, `gusts` | `secondary_spring.gd`, `spring_chain.gd`, `spring_limit.gd` | `SpringBoneSimulator3D` |
| Hands | `HandIK`, `FloatingHand`, `Clasp` | `hand_reach.gd`, `hand_ik.gd`, `hand_turn.gd`, `floating_hand.gd`, `hand_clasp.gd` | `TwoBoneIK3D`, `BoneAttachment3D` |
| Blend shapes | `MorphDriver`, `MorphPull`, `distance`, `progress`, `effort`, `flutter` | `morph_driver.gd`, `morph_pull.gd`, `morph_input.gd` | `MeshInstance3D` |
| Poses | `PoseMachine`, `ClipLayer`, `breathe` | `pose_machine.gd`, `breathing.gd` | `AnimationTree` |
| Correctives | `CorrectiveMorphs` | `corrective_morphs.gd` | `SkeletonModifier3D` |
| Interaction | `Interactor` | `interactor.gd`, `interactable.gd` | `ShapeCast3D`, `Area3D` |
| Contact with the world | none | `loose_physics.gd` | `PhysicalBoneSimulator3D` |

Bones and shapes are found by name, passing over punctuation and case (`Hair.001`, `Hair001` and `hair_001` are the same). A name that is not there gives one message and is skipped.

## Scene

```
Character            Node3D, character_rig.gd
├─ Model             the imported .glb
│  └─ … Skeleton3D
│     ├─ Body        MeshInstance3D, and any others
│     ├─ …_IK        TwoBoneIK3D            ┐
│     ├─ …_Turn      HandTurn               │ added by the script,
│     ├─ SecondarySpring                    │ run from top to bottom
│     ├─ SpringLimit                        │
│     └─ CorrectiveMorphs                   ┘
├─ HandIK_left, HandIK_right                ┐
├─ MorphDriver                              │ added by the script
└─ PoseMachine       AnimationTree          ┘

Camera3D
├─ Interactor        interactor.gd
└─ FloatingHand      floating_hand.gd, only if the player has no body

Thing                RigidBody3D, or any node
└─ Interactable      Area3D, interactable.gd, with a CollisionShape3D
```

**Order matters:** animation, then hands, then springs, then correctives, then blend shapes. Springs have to see where the hand put the arm, and correctives have to see the finished pose. Both versions keep this order.

## Setting one up

JS:

```js
const rig = new CharacterRig(gltf.scene, gltf.animations);
rig.poses.define({idle: {clip: 'Idle'}, walk: {clip: 'Walk'}, sit: {}}).go('idle');   // sit: placeholder
const right = rig.add(new HandIK(rig, {side: 'right', upper: 'UpperArm.R', lower: 'LowerArm.R', hand: 'Hand.R', palm: [0, .08, 0]}));
const loose = rig.add(new SecondarySpring(rig, [{root: 'Hair.001', stiffness: .6, drag: .25, gravity: .8}]));
rig.add(new CorrectiveMorphs(rig));
// each frame
rig.update(dt);
```

Godot:

```gdscript
@onready var rig: CharacterRig = $Character

func _ready() -> void:
	rig.poses.define({idle = {clip = "Idle"}, walk = {clip = "Walk"}, sit = {}})   # sit: placeholder
	rig.poses.go("idle")
	var right := rig.add_hand(&"right", "UpperArm.R", "LowerArm.R", "Hand.R", Vector3(0, 0.08, 0))
	var loose := rig.add_springs([SpringChain.make("Hair.001", {stiffness = 0.6, drag = 0.25, gravity = 0.8})])
	rig.add_correctives()
```

`palm` is in the hand bone's own axes. In a file from Blender that is usually +Y, along the bone.

## Loose chains

| For | Settings to start from |
|---|---|
| Hair in the wind | `stiffness .6, drag .25, gravity .8`, no centre |
| Cloth or a strap | `stiffness 1.5, drag .5, gravity .6`, `anchor` if its first bone shares skin with the body |
| A scabbard that rattles | `anchor, stiffness 2.5, drag .15, limit 15–30`, centre `Hips` |

**So that a chain does not drift:**

1. Parent its first bone to the bone it belongs to (head, hips) in the file. Only turns are ever written, so the root cannot leave its parent.
2. Set `anchor` if the skin at the root is shared with the body. Its turn is then held too, and swinging starts one bone later.
3. Set the centre to `Hips` if it should not trail behind when the character walks. Leave it out if it should.
4. Call `reset()` after a teleport. The JS version also notices one by itself.

**Colliders** are balls or capsules on bones, seen only by the springs. Use `LoosePhysics` only if a chain has to touch the world, and never on a bone that `SecondarySpring` also moves. List only the bones that fall: the one they hang from stays with the animation and holds them.

## Blend shapes driven by a hand, or by nothing

One hood with two shapes, `Hood_Down` and `Hood_Flutter`. Two sockets on the head bone mark where the rim is when up and when down.

```gdscript
var up := rig.add_socket("Head", Vector3(-0.1, 0.24, 0.05))
var down := rig.add_socket("Head", Vector3(-0.14, 0.06, -0.2))
var hood := MorphPull.new(up, down)

# pulled by a hand: stays where it is left
rig.morphs.drive("Hood_Down", hood.input)
handle.held.connect(func(hand: HandReach) -> void: hood.grab(hand.palm))   # handle: an Interactable at the rim
handle.let_go.connect(func(_hand: HandReach) -> void: hood.release())

# (a hand that is locked to the rim does not move away from it: res://character_kit/ measures the pull for you)

# moved by the wind, with no hand near it, and less once it is down
rig.morphs.drive("Hood_Flutter", MorphInput.flutter(func() -> float: return wind * (1.0 - hood.value), 6.0))

# gives way as a hand comes near: 0 at 15 cm, 1 at 2 cm
rig.morphs.drive("Sleeve_Press", MorphInput.distance(hand.palm, spot), Vector2(0.15, 0.02))
```

In JS the same calls take `{from: [.15, .02]}`; `examples/character.html` has the hood working.

A blend shape moves the same region the same way whatever touches it. For a dent that follows a finger about, make several shapes with a spot each, or use a shader.

## Hands together

```gdscript
var clasp := HandClasp.new()
clasp.first = player_right
clasp.second = npc_right
clasp.shake = 0.03          # 0 to hold hands
add_child(clasp)
clasp.start()               # false if they are too far apart; lets go by itself when they part
```

To follow someone's hand without them taking part: `my_hand.reach(their_hand.palm)`.

## Correctives

`extras.jcmDrivers` is read on the mesh or any node, as a list, a dictionary or JSON text:

`{morph, bone, axis, in0, in1, out0, out1, scale, min, max}`. Angles are radians from rest, in XYZ order, which means the same in both engines.

`unused` lists the rules whose bone or shape was not found. Look at it first after an import. In Godot angles count from the skeleton's rest, so export with the armature in its rest position.

## Import notes

**From Blender:** switch on *Shape Keys*, *Shape Key Normals*, *Custom Properties* (this writes the extras), and *Use Sparse Accessor if better*.

**In Godot's import dialog:** check these on your version; they come from general knowledge, not from a test here.

- Extras are kept as metadata: `node.get_meta("extras")`, and the same on the mesh. If they are missing, pass the rules to `add_correctives()`.
- Sparse storage makes the *file* small. In memory every shape is stored for every vertex, so remove those you do not use before exporting. This matters most on a phone.
- Split off the head or clothing that has many shapes, so that the rest of the body does not carry them.
- If fine shapes look stepped, reimport with mesh compression disabled.
- Keep the skeleton and its parents at scale 1. Spring bones do not work properly on a scaled skeleton.

## Differences to know about

- `limit` counts from the pose in JS and from rest in Godot, where `SpringLimit` adds it, because the built-in springs have no limit.
- The elbow takes the pose's own side in JS. In Godot it points at a pole, set by `elbow`.
- `ClipLayer` is `poses.set_override()` in Godot, and holds one clip at a time.
- Breathing is a function layer in JS. In Godot use an additive clip (`poses.set_breath`) or put a `Breathing` modifier first under the skeleton.
