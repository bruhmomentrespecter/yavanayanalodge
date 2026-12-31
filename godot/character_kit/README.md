# Character kit

Glue between the systems in `res://character/` and the game: the player's hands, points on a character that a hand can use, and presets that set a character up without a script. **None of it has been run in Godot yet.** Start with the test below.

## First test

Open `main.tscn`, click **Main**, tick **Kit Test** in the Inspector and press F5. A figure of boxes stands in front of you, set up by `templates/npc_preset_template.json`. Click once to lock the mouse.

| Input | Does |
|---|---|
| Left, right mouse button | use with that hand, or let go |
| G | use with the nearer hand, or let go |
| R | let go with both hands |
| V | hold both hands out in front, or take them back |

1. **Prop** (red cube, on your left): click it. A hand takes it. Look elsewhere and click again with that button: it falls to the floor and stays there.
2. **Knob** (on the chest): click it, then turn slowly to the right. It stretches along and the hand stays on it. Step closer and it flattens. The figure's head turns while you hold it. Let go: the stretch stays, the rest goes back.
3. **Hand** (hanging down on your left): step close, look down at it and click. The two hands meet between you and the figure leans. Let go, or walk away: it stands as before.
4. **Chain** (hanging down on your right): press V and walk into it slowly. The links give way.
5. **Zone** (green ball, further left; step up to it): click it. The figure steps back, leans, and puts its hand on a mark in the air. Click again: it comes back.

Copy whatever is red in the Output panel, and say which number it was at. Untick **Kit Test** afterwards.

## A character of your own

1. Put the model under **My models**. Right-click it, **Add Child Node**, choose `NPCKitAgent`.
2. Copy `templates/npc_preset_template.json` into `my_things/`, which is not uploaded, and write your model's names in it. Delete the parts that you do not need.
3. Choose that file as **Preset File** of the agent.

A bone, shape or animation that is not there gives one yellow message with its name, and the rest goes on. Without `states` the model plays its first animation.

A preset can also be an `NPCKitPreset` made in the Inspector and saved as `.tres`; it has the same settings.

## Points

Each entry of `points` is one `BodyInteractionPoint`: a ball on a bone that the player can look at. These parts go together in any combination:

| Key | Does |
|---|---|
| `bone`, `offset`, `turn`, `radius` | where it is: metres and degrees, in the bone's own axes |
| `side`, `carry`, `match_turn`, `reaches` | as in `Interactable` |
| `pull` | `{morph, to, rate, settle, stays}`: a part that goes along with the hand from the point towards `to`. `settle`: on to the nearer end. `stays: false`: back to the start |
| `press` | `{morph, axis, depth, weight, rate}`: 0 to 1 as the hand pushes along `axis` |
| `morphs` | a list of `{morph, input, when, from, to, rate}`. `input` is `distance` (metres to the player's nearest hand that is out), `progress` (along `path`), `effort` (builds up with movement) or `flutter`. `when` is `held` or `always` |
| `clasp` | `{limb, lead, drop, shake}`: holds hands with one of the character's `limbs` instead of the grip |
| `reaction` | `{pose, override, breath}` while it is held. Several points at once: the last one taken counts |
| `fade` | seconds in which effects come and go |

Every effect has a source name of its own in `MorphDriver`, so points that share a shape add up. From code: `agent.points["id"]` has the signals `began(hand)` and `ended`.

**How pulling works.** The hand is locked to the point, so it cannot show where you want to go. The kit measures where the hand *would* be if it only followed your view and steps, and moves the point, with the hand on it, that way.

## Pose zones

Add a `PoseZone` with `Marker3D` children: one where the character's origin goes, facing as the character should, and others for hands. Set **Pose** to a state of the preset and **Limbs** to `limb name: marker name`. Choose it as **Zone** of an agent to start there, or call `agent.enter_zone(zone)` and `agent.leave_zone()`.

## Good to know

- The manor has no collision shapes. `FloorRest` holds everything that can be carried still, and lets it fall to the walkable floor when dropped. It does not know tables. A carried prop does not bump into things.
- Something behind a wall is not offered, as far as the floor plan knows the wall. On the lower level only the rooms are told apart.
- Hand models of your own: `my_things/hand_left.glb` and `my_things/hand_right.glb`. Without them the hands are plain capsules.
- There are no touch buttons for this yet.
- If a clasp never closes, the character's arm is too short for the meeting point: bring `lead` nearer to 1.
