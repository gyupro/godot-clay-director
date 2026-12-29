# The kit of the cozy films

Films in the manner of CozyClay's own examples, drawn by godot_clay from our own shapes. A film is one folder, `demo/cozy/<film>/`, with a `film.gd` (or `film.json`): a set put up in a few lines, people with motion specs, things that move, shots. `film.gd` of the kit draws it. AGPL-3.0-or-later.

```
bash demo/cozy/run.sh <film> check                                 no window: set, motions, what the checks say, cameras. Motions are kept, only changed ones are compiled again (again=1: all, only=<who>)
bash demo/cozy/run.sh <film> draw frames=0..95:12 size=640x360     out/cc/<film>/draw.png (frames=3,20,41 too; cam=x,y,z,tx,ty,tz,mm looks from a place of your own; cols=3; into=res://out/cc/mine/ writes elsewhere; look= light= floor= theme= in place of the film's)
bash demo/cozy/run.sh <film> sheet                                 out/cc/<film>/both_<sheet>.png: the original's rows above ours; sheet_<sheet>.png: ours alone
bash demo/cozy/run.sh <film> film [part=600] [from= to=]           out/cc/<film>/<film>.mp4, 1280x720
bash demo/cozy/run.sh words essentials                             what a motion spec may say; then: words skills walkTo | words channels | words objects | words goals | words anchors
```

**Changed since the first films** (nothing of a film has to be written anew, but these can be taken out or put right):
- Colours: put `s.light(..)` first and give what you read off a picture through `s.seen(..)`: exact now, not "1.5 times brighter". Take out factors and lights of your own that made up for it (`hemiSky`, tints).
- The cube figure is the original's, box for box: every box whole on its own joint, its two hands (half open; a fist round anything thinner than 10 cm, by itself), lines as thin as all others (`ink_colour` is not needed). `chef_hat` and `apron` are cut after town_3.
- `robot` is the mannequin of the originals now: broad planes, soft edges, balls in the joints. Plates over it are not needed; a whole suit (Head, Spine2, Spine and Hips) takes the place of its own shapes.
- Sculpts (`s.sculpt`, trees, rocks, bushes) are plain, without wood grain, leaf or stone pattern, as CozyClay really draws them. `s.box`, `ball`, `rod` and `sheet` with a `material` keep it.
- Smoke is lit by the lamps beside it and shows on dark ground. Shadows have hard edges in the toon look. Round things have no dark specks any more.

**For an agent:** `mcp.py` gives tools that save, check, draw and answer with the picture in one step, with shorter words (`sketch.gd`, told in `guide.txt`). Set it up as section 11 of `AGENTS.md` says.

Work in this order: `check` until the motions are clean, `draw` at a small size with many frames in one go, `sheet` beside the original, `film` at the end. A first picture takes 5 to 20 s to put up, each further one about 0.1 s small and 0.3 s at 720p.

## A complete film

A new folder, say `demo/cozy/my_film`, with a `film.gd`:

```gdscript
extends RefCounted
## Somebody walks up to a child by a tree.   License: AGPL-3.0-or-later (godot_clay).
static func film(s) -> Dictionary:
	s.ground("lawn", "grass", {"size": [40, 24], "spots": 12})
	s.tree("oak", [-2.0, 0, -3.0], {"height": 4.6}); s.bush("bush", [2.6, 0, -2.6], {"flowers": "#d8486a"}); s.thicket("wood", [0, 0, -12], {"long": 44})
	s.box("crate", [1.35, 0, 0.1], [0.5, 0.42, 0.5], "#b5793a", {"material": "wood", "rot": 18})
	return {
		"frames": 120, "light": "day",
		"cast": {
			"adult": {"at": [-1.9, 0, 0.2], "yaw": 90, "touch": ["crate"], "spec": {"frames": "auto", "label": "walks up", "use": [
				{"skill": "standIdle", "f0": 0, "args": {"at": [-1.9, 0.2], "heading": 90}},
				{"skill": "walkTo", "f0": 8, "args": {"to": [0.2, 0.2], "steps": 5}}]}},
			"child": {"size": 0.6, "head": 1.3, "at": [0.85, 0, 0.25], "yaw": -90, "spec": {"frames": 120, "label": "waits", "use": [
				{"skill": "standIdle", "f0": 0, "args": {"at": [0.85, 0.25], "heading": -90}}]}}},
		"shots": [
			{"name": "wide", "from": 0, "mm": 30, "keys": [{"f": 0, "pos": [0.6, 1.4, 5.2], "aim": [0, 0.8, 0]}, {"f": 69, "pos": [0.3, 1.3, 4.2]}]},
			{"name": "both", "from": 70, "mm": 50, "pos": [-1.5, 1.2, 3.4], "aim": {"of": "adult+child", "lag": 6}, "shake": 0.6}],
		"ref": [{"sheet": "stones_1.jpg", "grid": [3, 2], "frames": [10, 40, 80, 100, 112, 124], "at": [0, 30, 60, 80, 100, 119]}]}
```

More to copy from: `park` (stream, trees, two people), `town_stage`, `town_move`, `town_shoot` (an evening square in three cameras; its set is `town/`), `truck` (night, a cab, a driver), `pillar_jump` (a leap written as a motion spec).

## Words of a film

| word | what |
|---|---|
| `frames`, `fps` 24, `size` [1280, 720] | length and picture |
| `look` | `toon` (lines and steps of light, the 3.3 films; default), `clay` (soft), `greybox` (soft, light floor: the older films) |
| `light` | (or `s.light(..)`, see Colours) `day studio overcast golden dusk night interior stage`, or `{"preset": "golden", ..fields of the lighting}`: hemiSky, hemiGround, fog .. |
| `keyLight` | `{x, y, z, intensity, color}` over the preset's: where the sun stands |
| `floor` | `true` the engine's floor (dark: the band at the horizon; white with `greybox` or `"theme": "light"`), a colour for it, `"grid"` only its lines, `false` none |
| `scene` | a CozyClay scene file (`.json`, beside film.gd) instead of or under the set |
| `set` | film.json only: rows `["tree", "oak", [x, y, z], {..}]`, the pieces below by name |
| `cast`, `move`, `levels`, `show`, `shots`, `ref` | below |
| `theme` `far` `shadow_distance` `repair` `note` | dark or light floor, how far the camera sees (200), how far shadows go (40), repair rounds of the motion compiler, a word for yourself |

A word that is not known is told by `check`.

### Places, sizes, turns
Metres, +Y up. A place is `[x, y, z]`, the middle of the thing's **underside**, or `[x, z]` on the floor. Degrees; yaw 0 looks along +Z, + turns towards +X. A second "tree" gets the id `tree-2`. 
### Colours: say the light first, then read them off the original
A stage of CozyClay does not show a hex as it is: a white floor comes out `#e0eafd` by day, `#f6c7be` at the golden hour, `#5f6d8b` at night, and the same wall is another colour in the sun, in a shadow and on its other side. The engine draws exactly what CozyClay draws, so a hex of one of its scene files is right as it is. A colour *read off a picture* has to be worked back:

```gdscript
	s.light("golden", {"x": 10, "y": 5.6, "z": 10})            # first line of the film: it takes the place of the words light, keyLight and look
	s.sheet("square", [0, 0], [30, 30], s.seen("#d09173"))     # read off the sunlit floor: comes out as #d09173 to the last digit
	s.box("wall", .., s.seen("#f0a868", "front"))              # read off a wall that looks along +Z; "right" +X, "back", "left", "down", degrees of yaw or a direction
	s.box("road", .., s.seen("#8c736f", "up", false))          # read off where it lies in a shadow
```
Read off near the camera (far things turn into the haze) and away from lamps. Without `s.light` the old guess for daylight holds (1.55 times). In a file of your own: `Paint.paint(hex, Paint.light(..), normal, in_the_sun)` and `Paint.shown(..)` of `kit/paint.gd`.

### The set: `s.` ..
Every line answers the id of what it made; options left out have good values, the first comment line of each function in `nature.gd`, `town.gd` and `set.gd` names them all.

- plain: `box ball rod sheet stick(from, to, thick) add(kind, ..) words(name, text, at, height, colour) group copies(id, [[x, z, yaw, scale], ..])`, `sculpt(name, at, [s.part(id, shape, size, middle, colour, {..}), ..])` for props of your own (parts: box blob cylinder lathe tube extrude loft convex torus; `repeat`, `mirror: true`, `op: "subtract"` with `parent`). At most 48 parts in one sculpt.
- in one frame: `s.frame_in([x, y, z], yaw, func() -> void: ...)` turns and moves all that is made inside. `"parent": id` hangs a thing under a group, and it goes along.
- nature: `tree bush thicket rock slab water ground(name, "grass|sand|earth|snow|paving", {size, at, top, spots}) bank tufts heap`
- town: `house shop awning lantern paving street road_lamp block pole cables steps bench table planter fountain wheel`. `shop` stands on a `house` with `"front": "none"` at the same place and turn.
- light and air: `lantern` and `road_lamp` with `"light": true` really shine; `lamp(name, "point|spot|directional", at, {color, intensity, angle, range, shadow, aim})`; at most 16 lamps shine in a film, 4 with a shadow. `effect(name, "smoke|exhale|steam|fire|sparks|dust|rain|snow|trail", at, {rate, size, life, speed, color, opacity}, {parent, rot})` blows along its own +Y. Any thing may glow: `{"glow": {"color": "#ff2a1a", "intensity": 2, "halo": 2}}`.
- pieces of a piece carry its id: `lamp-2-glass` (what glows), `lamp-2-light` (what shines), `cafe-sign`, `bakery-lit`.

A square is `paving` + three `house` + `shop` + `lantern` + `fountain`; a night street is `street` + `block` left (`rot` 90) and right (`rot` -90) + `road_lamp` + `pole` + `cables`, about ten lines each. Light that comes near the originals:

```
day      "light": "day"
evening  "light": "golden"                   as it is: the examples do not touch hemiSky, hemiGround, colour or strength, only where the sun stands ("keyLight": {"x", "y", "z"})
night    "light": {"preset": "night", "fog": 0.1, "hemiSky": "#5a6a94"}, "keyLight": {"intensity": 0.5}
pillars  "look": "greybox", "floor": "#d3d0c0", "light": {"preset": "studio", "sky": "#ecf2ee", "hemiSky": "#fffaf0", "hemiGround": "#6a6456"}, "keyLight": {"x": 4, "y": 12, "z": 6, "intensity": 1.3, "color": "#fff4e0"}, a robot with "colour": "#dcd4c2"
maze     "look": "toon", "theme": "light", "light": "studio"
truck    "look": "clay" with the night light above
```

### People: `cast`
`"who": {..}` with

- `figure` `cube` (default), `robot` (the grey jointed mannequin), `man woman block capsule stick`, `x-bot` (the real file, only where COZYCLAY names an installed CozyClay; else the robot)
- `size` 1 = 1.75 m; a child `"size": 0.6, "head": 1.3`. `colour`, `joints` (the robot's balls), `paint {"Hand": "#222", "UpLeg": ..}`, `hands` of the cube `stiff` (the original's) | `mitten` | `fingers` (these two follow the fingers of the take)
- `wear`: `chef_hat apron sunglasses helmet cap backpack scarf`, or your own `{"bone": "Head", "parts": [..], "at": [x, y, z]}`
- `at`, `yaw`: where they stand when the film begins. On raised ground give the height in `at` and leave the spec at height 0: a spec counts from the ground its actor stands on (`floor` says another height).
- what they do, one of:
  - `spec`: a motion spec of motion3 (`"frames": "auto"`, `use` skills, `keys`, `objects`, `goals`). Places in it are the world's.
  - `acts`: several, `[{"from": 0, "spec": ..}, {"from": 205, "blend": 10, "spec": ..}]`. Each begins at its film frame, and is blended out of the one before; begin it where the last one ended (`at`, `heading`). What is in a hand stays there until an act moves it. Keep the fingers closed with `{"f": 0, "set": {"fingers_l": {"grip": 1}}}`.
  - `poses`: `[{"f": 0, "pose": {"LeftArm": [0, 0, -60]}, "hips": [0, -0.1, 0]}, ..]` or one `pose`: degrees round the world's axes from the T-pose, for people in the background and riders
- `touch`: things and groups of the set the motion must know (not walk through, reach, sit on). What the spec itself names is known anyway. `people`: others it must know, who have to be written before this one.
- `with`: the thing they ride on: all of them goes along with it.
- `show`: `[[0, 95], [140, 200]]` frames they are seen in.

A thing a spec carries or turns (`"objects": {"lantern": {"prop": "handleGrip", "grab": 30}}`) moves in the film by itself.

### Things that move: `move`, `levels`, `show`
```
"move": {
  "cart":  {"keys": [{"f": 0, "pos": [0, 0, 4]}, {"f": 60, "by": [0, 0, -9], "rot": 20}], "ease": "linear"},     pos in the world or by from where it was put
  "car":   {"way": [[3, 3], [3, -1], [0, -3]], "at": [[0, 0], [90, 0.7, "easeOut"], [120, 1]]},                   along a curve, looking ahead; share of the way, or metres with "metres": true
  "wheel": {"roll": 0.35, "steer": [[0, 0], [30, 20]], "skid": [[80, 95]]},                                       turns by the way its car takes it (its radius)
  "fan":   {"spin": [0, 180, 0]},                                                                                 degrees a second
  "leaf":  {"fn": func(f: int) -> Transform3D: return ..}},
"levels": {"lamp-2-light": [[0, 1], [30, 1], [31, 0]], "lamp-2-glass": [[0, 1], [31, 0]]},                        strength of a lamp, a glow, an effect: 0 to 4
"show":   {"parcel": [[0, 90]]}
```
Rows go straight; a third value `easeInOut easeIn easeOut hold` says otherwise. A car is a `group` with everything of it as `parent`.

### Cameras: `shots`
One after the other, each from its `from` on; a new one is a cut.

- still: `{"from": 0, "mm": 35, "pos": [x, y, z], "aim": ..}`
- dolly: `"keys": [{"f": 0, "pos": .., "aim": .., "mm": .., "roll": ..}, ..]`, `"smooth": true` for one curve through all of them, `"ease": "linear"`. A key says only what changes.
- `aim` (and `pos`) is a place, `"who"` (the chest), `"who:Head"`, a thing's id, `"a+b"` (between them), or `{"of": "who", "add": [0, 0.3, 0], "lag": 8}`, which trails softly.
- by hand: `"shake": 0.6`. Riding: `"with": "cart"` takes the camera along.
- a part cut out of a wider picture: `"shift": [0.1, -0.05]`, the lens looks at a place that far right and down of the middle (parts of the width and the height). Upright things stay upright, unlike with a turned camera.
- the engine's: `"follow": {"who", "distance" 3, "height" 1.6, "orbit" 0 (behind; 180 in front), "response" 0.7, "lead", "pitch", "mm"}`, `"rail": {"points": [[x, z], ..], "height" or "heights": [[0, 1.2], [1, 2.4]], "aim": id or place, "who", "mm", "roll"}`

### Beside the original: `ref`
`[{"sheet": "town_2.jpg", "grid": [3, 2], "frames": [4, 50, ..], "at": [ours, ..]}]`: the sheet lies in `out/cc/ref`, `frames` are the numbers in its little pictures, `at` ours when they differ. `"cell": [w, h]` and `"step": [x, y]` when its pictures are not 16:9.

## Good to know
- `walkTo` wants about 0.4 m for each step: give `steps` that fit the way, and `"frames": "auto"`. A spec that ends early holds its last pose.
- A take that says `REACH` or `GRAB n cm` did not get there: move the thing or the feet, not the numbers of the check.
- The toon look needs ground of the set's own around the people; the engine's dark floor is meant for the horizon.
- One picture program at a time: `run.sh` waits in line for the graphics card by itself (`CLAY_WRAP`).
- A set is quick to test alone: `check` tells every refused part and every unknown word.
