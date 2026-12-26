# Third-party material

godot_clay's own code is AGPL-3.0-or-later (see `LICENSE`, and `docs/reference.md` for the CozyClay files each port comes from).
CozyClay: <https://github.com/HaD0Yun/CozyClay>, npm package `cozyclay`, AGPL-3.0-or-later; ported from 3.2.2 and 3.3.10.

The clips below are not committed to this repository: `tools/fetch_anims.sh` downloads them into `assets_src/anim/`
(ignored by git) and checks each archive's SHA-256 first. Download only: no account, no upload, nothing in the
archives is executed (the `.glb` files are read as data by Godot's `GLTFDocument`).

## Animation clips (used by `addons/godot_clay/motion/`)

| Source | Author | Licence | Downloaded from | What is used |
|---|---|---|---|---|
| Universal Animation Library (Standard), 45 clips + T pose | Quaternius | **CC0 1.0** (public domain dedication; commercial use allowed, no attribution required) | https://opengameart.org/content/universal-animation-library (file `universal_animation_librarystandard.zip`, uploaded by the author; pack page https://quaternius.com/packs/universalanimationlibrary.html) | `Godot/AnimationLibrary_Godot_Standard.glb` |
| Universal Animation Library 2 (Standard), 42 clips + T pose | Quaternius | **CC0 1.0** | https://opengameart.org/content/universal-animation-library-2 (file `universal_animation_library_2standard.zip`, uploaded by the author; pack page https://quaternius.com/packs/universalanimationlibrary2.html) | `Unreal-Godot/UAL2_Standard.glb` |

SHA-256 of the archives as downloaded on 2026-11-20:

- `universal_animation_librarystandard.zip` `18ff1a7215f4852b320203e8aaf02a1578b5c8eef9027fbaedfcedc7b85a3ac2`
- `universal_animation_library_2standard.zip` `ec0e40d6d78fe9aaad59e322f40865a8675c22f0745e291622e54520391a9217`

Each archive carries its own `License.txt` (CC0 1.0 Universal, https://creativecommons.org/publicdomain/zero/1.0/).
CC0 asks for no credit; "animations by Quaternius" is a courtesy.

## Looked at and not used

| Source | Why not |
|---|---|
| Mixamo clips (Adobe), and re-uploads of them on other sites | An Adobe account is needed, and Adobe's terms do not allow passing the raw files on. Not downloaded. |
| Quaternius Universal Animation Library "Pro" / "Source" (120+ clips) | Sold / pay-what-you-want on itch.io and Patreon: a manual purchase step. The free Standard files above are the same rig, so those clips drop in if you buy them (`clips.json` "sources"). |
| KayKit Character Animations (CC0) | Distributed on itch.io behind a download click; chibi proportions. Skipped. |
| CMU Graphics Lab Motion Capture Database (free to use, also commercially) | Only BVH / ASF-AMC; Godot has no BVH importer, so it needs a conversion pass through Blender first. Not done. |
| Any CC BY-NC set | Non-commercial terms do not go together with the AGPL, which allows commercial use. |

## Code rewritten in GDScript

| What | Licence | Where |
|---|---|---|
| three.js r187: shapes, extrusion, lofts, hulls, text outlines, tone curves, matrices, the light table | MIT, Copyright © 2010-2026 three.js authors | `look/clay_look.gd`, `look/sculpt_*.gd`, `stage/m4.gd`, `stage/tone.gd`, `stage/build/shapes.gd`, `stage/build/words_node.gd`, and where a file's head says so |
| earcut 3.0.2, as three.js carries it | ISC, Copyright (c) Mapbox (<https://github.com/mapbox/earcut/blob/v3.0.2/LICENSE>); its text is below | `look/sculpt_earcut.gd` |
| three-mesh-bvh 0.9.16: the tree over triangles, the nearest point, the ray | MIT, Copyright (c) 2018 Garrett Johnson | `stage/tri_tree.gd` |

All paths are below `addons/godot_clay/`. The MIT licence of three.js and three-mesh-bvh (below), each under its own copyright line:

> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in
> all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
> THE SOFTWARE.

The ISC licence of earcut, Copyright (c) Mapbox:

> Permission to use, copy, modify, and/or distribute this software for any
> purpose with or without fee is hereby granted, provided that the above
> copyright notice and this permission notice appear in all copies.
>
> THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH
> REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY
> AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT,
> INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM
> LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE
> OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
> PERFORMANCE OF THIS SOFTWARE.

## Contained as a file

| What | Licence | Where |
|---|---|---|
| Skeletons and body measurements of X Bot and Y Bot, the two mannequins CozyClay uses: where the bones are, and per bone a coarse grid (15 mm) of how far the skin is. No mesh, no texture, no animation | AGPL-3.0-or-later, taken over unchanged from CozyClay 3.3.10 (`src/motion3/rigs/`, `src/lowvis/rig17.json`); measured there on Adobe's Mixamo characters, which are not contained | `addons/godot_clay/motion3/rigs/x-bot-tpose*.json`, `y-bot-tpose*.json`, `addons/godot_clay/motion3/figure/rig17.json` |
| Bone names of usual skeletons (Mixamo, Rigify, VRM, Unity, Unreal 5, Daz, CC4) | AGPL-3.0-or-later, taken over unchanged from CozyClay 3.3.10 (`src/motion3/rigs/templates/`) | `addons/godot_clay/motion3/rigs/templates/` |
| Measures of the ready-made props, and what the stage's commands take | AGPL-3.0-or-later, written from CozyClay 3.3.10 (`src/kits/`, its command list) | `addons/godot_clay/stage/data/` |
| The room that shiny materials reflect: three.js' RoomEnvironment, baked with `tools/bake_room/` | MIT, Copyright © 2010-2026 three.js authors; the text is the one above | `addons/godot_clay/look/room_env.res` |
| Helvetiker Bold, the outline font that three.js ships | MgOpen licence, Copyright 2004 MAGENTA Ltd.; its text lies beside the font | `addons/godot_clay/stage/fonts/` |

## Linked into the compiled part (`native/clay_rs`, optional, built by `native/build.sh`)

The built library for Windows (`addons/godot_clay/native/clay_rs.windows.x86_64.dll`) contains code of the first three rows. Their sources are not contained here: Cargo
fetches them from crates.io, the versions and checksums are in `native/clay_rs/Cargo.lock`. Whoever passes a built library on also passes on these links.

| What | Licence | Where |
|---|---|---|
| godot-rust: godot, godot-core, godot-ffi, godot-cell, godot-macros, godot-bindings, godot-codegen 0.5.6, gdextension-api 0.5.2 | MPL-2.0 (<https://www.mozilla.org/MPL/2.0/>), used unchanged | <https://github.com/godot-rust/gdext> |
| glam 0.32.1 | MIT or Apache-2.0, by the glam-rs authors; the MIT text is the one above | <https://github.com/bitshifter/glam-rs> |
| The Rust standard library | MIT or Apache-2.0, Copyright (c) The Rust Project Contributors; the MIT text is the one above | <https://github.com/rust-lang/rust> |
| Only while building: proc-macro2, quote, heck, nanoserde (MIT or Apache-2.0), nanoserde-derive (MIT), unicode-ident ((MIT or Apache-2.0) and Unicode-3.0), venial (MIT) | see left | crates.io |

`pose.rs`, `arm.rs` and `limb.rs` follow CozyClay 3.3.10's `native/pose-rs` (AGPL-3.0-or-later).

## Tables in the code

| What | Licence | Where |
|---|---|---|
| Unicode Character Database 15.1.0, the canonical compositions and combining classes | Unicode License v3 (<https://www.unicode.org/license.txt>), Copyright (c) 1991-present Unicode, Inc.; its text is below | rewritten in base 36 in `addons/godot_clay/stage/nfc.gd`, the letters in `addons/godot_clay/export/names.gd` |

> UNICODE LICENSE V3
>
> COPYRIGHT AND PERMISSION NOTICE
>
> Copyright © 2016-2025 Unicode, Inc.
>
> NOTICE TO USER: Carefully read the following legal agreement. BY
> DOWNLOADING, INSTALLING, COPYING OR OTHERWISE USING DATA FILES, AND/OR
> SOFTWARE, YOU UNEQUIVOCALLY ACCEPT, AND AGREE TO BE BOUND BY, ALL OF THE
> TERMS AND CONDITIONS OF THIS AGREEMENT. IF YOU DO NOT AGREE, DO NOT
> DOWNLOAD, INSTALL, COPY, DISTRIBUTE OR USE THE DATA FILES OR SOFTWARE.
>
> Permission is hereby granted, free of charge, to any person obtaining a
> copy of data files and any associated documentation (the "Data Files") or
> software and any associated documentation (the "Software") to deal in the
> Data Files or Software without restriction, including without limitation
> the rights to use, copy, modify, merge, publish, distribute, and/or sell
> copies of the Data Files or Software, and to permit persons to whom the
> Data Files or Software are furnished to do so, provided that either (a)
> this copyright and permission notice appear with all copies of the Data
> Files or Software, or (b) this copyright and permission notice appear in
> associated Documentation.
>
> THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
> KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
> MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
> THIRD PARTY RIGHTS.
>
> IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE
> BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT OR CONSEQUENTIAL DAMAGES,
> OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS,
> WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION,
> ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THE DATA
> FILES OR SOFTWARE.
>
> Except as contained in this notice, the name of a copyright holder shall
> not be used in advertising or otherwise to promote the sale, use or other
> dealings in these Data Files or Software without prior written
> authorization of the copyright holder.

## Only for comparing with the original (`tests/`)

| What | Licence | How |
|---|---|---|
| CozyClay 3.3.10, the npm package | AGPL-3.0-or-later | `tools/fetch_cozyclay_ref.sh` into `out/ref` (ignored by git), checksum pinned |
| three.js 0.187.0, the npm package | MIT | `tools/fetch_three_ref.sh`, the same way |
| three-bvh-csg 0.0.18 and three-mesh-bvh 0.9.16, the npm packages | MIT, Copyright (c) 2022 and 2018 Garrett Johnson | `tools/fetch_csg_ref.sh`, the same way |

## Not ours, not downloaded here

The mannequin's model files (Mixamo Y Bot / X Bot, `*.fbx`, from Adobe) are read from a CozyClay install (`$COZYCLAY/dist/models`); they are
not part of this repository and no script here fetches them. Only the measurements named above are contained.
CozyClay's own notices say of the two characters that they are Adobe's and not under its licence.

## Used as a yardstick, not contained

Blender 5.2 (GPL) is run in the background by `tests/rig/run.sh`; the tests compare `addons/godot_clay/rig/` with the numbers it writes. None of its
source was read or copied. Methods come from published papers: Baran and Popović, "Automatic Rigging and Animation of 3D Characters" (2007); Meyer,
Desbrun, Schröder and Barr, "Discrete Differential-Geometry Operators for Triangulated 2-Manifolds" (2003); Buss and Kim, "Selectively Damped Least
Squares for Inverse Kinematics" (2005); Gibson, "Constrained Elastic Surface Nets" (1998). What they leave open was measured on Blender's results.
