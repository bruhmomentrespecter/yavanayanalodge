# The estate in Godot

A Godot 4.8 project, Mobile renderer. Import `project.godot` and press F5.

A click locks the mouse for looking and Esc frees it (or drag to look). WASD walks, Shift runs, F sits, C crouches, Z zooms, T talks, 0 to 9 jump to a room, Tab opens the menu. On a touch screen the left thumb walks and the right thumb looks.

- `lodge.tscn`: **the game.** Your own models go in here, under **My models**
- `lodge.gd`: starts the game: player, weather, menu
- `house/house.tscn`: the house and garden, all ordinary nodes sorted by room
- `house/meshes/`, `materials/`, `textures/`, `shaders/`: what they are made of
- `house/player.tscn`: the player, a `CharacterBody3D` with a capsule and a camera
- `house/weather.tscn`, `house/hours/`: rain, and the light of each time of day and weather
- `estate/`: the scripts for walking, lamps, mirrors, rain and rooms
- `main.tscn`: the old scene, only kept so that you can copy your models out of it
- `hud/`: menu, floor plan, buttons, talk
- `folk/`: the characters. Edit `characters.json` and the pictures as `assets/characters/README.md` explains
- `character/`: the character systems for rigged 3D models
- `character_kit/`: the player's hands, and presets that give a model those systems. Its README has a first test

## Your own models

Copy a model into a folder `my_things`, open `lodge.tscn`, and drag it from the FileSystem list into the 3D view or onto **My models**. Move, turn and scale it (Page Down drops it onto the floor), save, press F5.

Whatever you place is solid. A thing without collision gets some when the game starts; a thing with collision of its own keeps that. Characters (anything with a skeleton) stay open. To walk through some other thing, add it to the group `walk_through` (Node tab, Groups).

Godot's own lights work too: an `OmniLight3D` or `SpotLight3D` shines on the house and on your models.

The game starts where the **Player** node stands, looking the way it is turned.

Animated models start by themselves with their first animation and repeat it. To choose another, right-click the model, tick **Editable Children**, click its AnimationPlayer and set Autoplay. In the game, N plays the next animation of the nearest model and M stops it.

**`lodge.tscn` is yours.** Updates leave it alone.

## Changing the house

Open `house/house.tscn`. Furniture, lanterns, trees and rocks can be moved, turned, copied (Ctrl+D) and deleted. Collision, seats and lamps are nodes inside each thing and move along with it. `Shade`, under Instance Shader Parameters in the Inspector, changes a thing's colour. Walls and floors are locked. Ferns and small stones are drawn in bunches (`MultiMeshInstance3D`).

In `lodge.tscn` the whole house is one locked node, so a click cannot move it by accident.

Two things do not follow: the soft glow and shade on walls and floors, which are painted into `house/light_map.res`, and `Floors and walls`, the collision of the building itself.

**Rooms** in `house.tscn` holds a marker for each place in the menu. You arrive where it stands.

A lantern's lamp is an `OmniLight3D` in the group `lamps`. It is hidden in the editor; in the game the four nearest are lit, or two on a phone.

`house/` was converted once from the web page. Nothing generates it any more.

`my_things/` is not part of the repository, so nothing in it is uploaded. `lodge.tscn` is, and names the files that are placed in it.

A model saved as `figure/figure.glb`, also left out of the repository, takes the place of the bowing figure in the garden living room.

## On a phone

A phone leaves out some plants, uses rougher shapes further away and lights two lamps. To see that on a PC, click the first node in `lodge.tscn` and tick **Phone Version**.
