# The estate in Godot

A Godot 4.8 project, Mobile renderer. Import `project.godot` and press F5.

A click locks the mouse for looking and Esc frees it (or drag to look). WASD walks, Shift runs, F sits, C crouches, Z zooms, T talks, 0 to 9 jump to a room, Tab opens the menu. On a touch screen the left thumb walks and the right thumb looks.

- `main.tscn`: the estate itself, every thing a node of its own
- `main.gd`: starts the game: walker, weather, menu
- `estate/estate_scene.gd`: the Manor node: light, water, sky, and what the game has to know of the things in it
- `estate/estate_thing.gd`: one thing: a chair, a lantern, a tree
- `estate/estate_library.gd`: the shapes and surfaces that the things share
- `estate/estate_map.gd`: where one can stand, what is under a roof, which room is where
- `estate/walker.gd`, `touch_stick.gd`: walking, sitting, crouching, zoom
- `estate/plane_mirror.gd`: the pool and the show room's mirror
- `estate/near_lamps.gd`: the light of the two nearest lamps
- `estate/estate_weather.gd`: rain, its sound, mist
- `hud/`: menu, floor plan, buttons, talk
- `folk/`: the characters. Edit `characters.json` and the pictures as `assets/characters/README.md` explains
- `character/`: the character systems for rigged 3D models
- `character_kit/`: the player's hands, and presets that give a model those systems. Its README has a first test

## Changing the house

Open `main.tscn`. Things are sorted by room in the Scene list, under `Manor`. All of them are locked, so a click in the 3D view cannot move them by accident. To change one, find it in the Scene list and click the padlock beside it; then move, turn, scale, copy (Ctrl+D) or delete it, save and press F5. `Tint` in the Inspector changes its colour.

What moves along with a thing: the ground where nobody can walk, its seats, and its lamp's light on whatever is close by.

What does not: the soft glow and shade that are part of the exported light map, floors, steps and the bridge's walkway, and on the lower level the places where one cannot walk.

`main.tscn` was first written by `tools/godot-scene.cjs`. Running that again puts every thing back and loses all changes.

**`estate/world/` and `estate/world_pc/` are generated** from the web page by `tools/export-godot.cjs`. Do not edit them by hand: the next export replaces them. After it, `tools/godot-collision.py` writes `estate/house_collision.tres`, the floors, stairs and walls that stop the player.

There are two versions of the estate. Phones get `world/`; a PC gets `world_pc/`, with sharper pictures, more plants, rounder shapes and four nearby lamps instead of two. To see the phone's on a PC, click the `Main` node in `main.tscn` and tick **Phone Version** in the Inspector.

## Your own models

Make a folder `my_things` in the project, copy a `.glb` into it, and drag it from the FileSystem list onto **My models** or into the 3D view of `main.tscn`. Move, turn and scale it (Page Down drops it onto the floor), save, press F5.

Whatever you place is solid, a plain box included: the player is an ordinary `CharacterBody3D` and bumps into it. A thing without collision gets some when the game starts; a thing with collision of its own keeps that. Characters stay open. To walk through some other thing, add it to the group `walk_through` (Node tab, Groups).

**`main.tscn` is yours.** Updates leave it alone.

Animated models start by themselves with their first animation and repeat it. To choose another, right-click the model, tick **Editable Children**, click its AnimationPlayer and set Autoplay. In the game, N plays the next animation of the nearest model and M stops it.

A `my_things/my_things.tscn` from an earlier version still works: its models appear in the game too.

`my_things/` is not part of the repository, so nothing in it is uploaded. `main.tscn` is, and names the files that are placed in it.

A model saved as `figure/figure.glb`, also left out of the repository, takes the place of the bowing figure in the garden living room.

## Light

The estate's light is the web page's own light map, read by the shaders in `estate/shaders/`, which costs a phone very little. Things with Godot's ordinary materials get a simple light that follows the room and the hour.

## Export

`estate/world/world.bin` is not a file type Godot knows, so an export needs `*.bin` in its list of extra files. For a phone, leave out `estate/world_pc/*`.
