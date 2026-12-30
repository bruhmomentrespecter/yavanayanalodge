# The estate in Godot

A Godot 4.8 project, Mobile renderer. Import `project.godot` and press F5.

It holds a trial so far: the bathhouse, its pool and the garden in front.

- `main.gd`: puts it together, with test buttons and a frame counter
- `estate/estate_scene.gd`: geometry, materials, light and sky
- `estate/pool_mirror.gd`: the reflection
- `estate/walker.gd`, `touch_stick.gd`: walking by touch or keyboard
- `character/`: the character systems, not used in the trial yet

**`estate/bathhouse.glb`, `estate.json` and `tex/` are generated** from the web page by `tools/export-godot.cjs`. Do not edit them by hand: the next export replaces them.

The light is not made of lamps. It is the web page's own light map, read by `estate_light.gdshaderinc`, which costs a phone very little. Things added later that use Godot's ordinary materials will need a lamp, or that shader.
