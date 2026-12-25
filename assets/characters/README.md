# Characters

Everything here is a placeholder. Edit `characters.json` and swap the pictures; `index.html` does not need touching.

## Words

Each character has a `name`, a `greeting`, and `choices`. A choice is a `label` (the button) and a `text` (what it reveals).

## Pictures

Upload your picture to this folder and put its file name in `image` under `sprites`. PNG or WebP with a see-through background.
To give one character their own look, add another entry under `sprites` and use its name in that character's `sprite`.

A picture is a sheet of equal cells:

- **Columns are directions**, for a character seen from:
  1 front, 2 front-left, 3 left side, 4 back-left, 5 back, 6 back-right, 7 right side, 8 front-right.
  "Left" is the character's own left, so in column 3 they face the left edge of the picture.
- **Rows are movement.** Row 1 is standing still. Rows 2 and up are the walking steps, played in order.
- `directions` and `rows` say how many there are. A single flat picture works too: use 1 and 1.
- `metres` is how tall one cell is in the house. The placeholder cells are 2 m, with the feet near the bottom edge.
- `"flat": true` is for lying down: the picture is centred on the body instead of standing on its bottom edge.
- `"pixel": true` keeps pixel art crisp.

The placeholder sheets are 128 x 256 per cell (walking, 8 x 5) and 256 x 256 per cell (lying, 8 x 1).

## Places

`at` is where they are: metres east, metres south. `facing` is in degrees: 0 south, 90 east, 180 north, 270 west (for lying, where the
head points). `"wander": true` makes them stroll around the house. Add or delete characters freely.
