# The estate in Godot

A Godot 4.8 project, Mobile renderer. Import `project.godot` and press F5.

A click locks the mouse for looking and Esc frees it (or drag to look). WASD walks, Shift runs, F sits, C crouches, Z zooms, T talks, 0 to 9 jump to a room, Tab opens the menu. On a touch screen the left thumb walks and the right thumb looks.

- `main.gd`: puts everything together
- `estate/estate_scene.gd`: geometry, materials, light and sky
- `estate/estate_map.gd`: where one can stand, what is under a roof, which room is where
- `estate/walker.gd`, `touch_stick.gd`: walking, sitting, crouching, zoom
- `estate/plane_mirror.gd`: the pool and the show room's mirror
- `estate/near_lamps.gd`: the light of the two nearest lamps
- `estate/estate_weather.gd`: rain, its sound, mist
- `hud/`: menu, floor plan, buttons, talk
- `folk/`: the characters. Edit `characters.json` and the pictures as `assets/characters/README.md` explains
- `character/`: the character systems for rigged 3D models, ready for use but not attached to anything yet

**`estate/world/` and `estate/world_pc/` are generated** from the web page by `tools/export-godot.cjs`. Do not edit them by hand: the next export replaces them.

There are two versions of the estate. Phones get `world/`; a PC gets `world_pc/`, with sharper pictures, more plants, rounder shapes and four nearby lamps instead of two. To see the phone's on a PC, click the `Main` node in `main.tscn` and tick **Phone Version** in the Inspector.

## Your own models

Press F5 once: that makes `my_things/my_things.tscn`. Open it, and the 3D view shows the estate with a marker in every room. Copy a `.glb` into `my_things/` and drag it onto a room in the Scene list; it lands on that room's floor. Move, turn and scale it, save, press F5.

Animated models start by themselves with their first animation and repeat it. To choose another, right-click the model, tick **Editable Children**, click its AnimationPlayer and set Autoplay. In the game, N plays the next animation of the nearest model and M stops it.

`my_things/` is not part of the repository, so nothing in it is uploaded.

A model saved as `figure/figure.glb`, also left out of the repository, takes the place of the bowing figure in the garden living room.

## Light

The estate's light is the web page's own light map, read by the shaders in `estate/shaders/`, which costs a phone very little. Things with Godot's ordinary materials get a simple light that follows the room and the hour.

## Export

`estate/world/world.bin` is not a file type Godot knows, so an export needs `*.bin` in its list of extra files. For a phone, leave out `estate/world_pc/*`.
