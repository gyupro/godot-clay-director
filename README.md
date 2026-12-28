# Clay Director

Fast clay previs in Godot 4, made for AI agents. &nbsp; **English** · [한국어](README.ko.md)

> **This is not a finished project.** There are still a lot of things to be developed. What is left is in [TODO.md](TODO.md), and help is welcome.

## Why this is open

Godot is easy for an AI to understand: scenes, scripts and settings are all plain text. It is also quick to work with: it starts in seconds, checks run without a window, and pictures come from the graphics card in real time.

This code is open so that we can build a **fast clay** on top of that. "Clay" here means what [CozyClay](https://github.com/HaD0Yun/CozyClay) does: plain figures, a set, lights and a film camera, to see a shot before it is made. You tell an AI what happens in the shot, it writes a short text file, and a simple scene is there to look at in less than a minute.

## Examples beside CozyClay

Left: CozyClay's own pictures, loaded from its repository and package. Right: ours, built again from looking at theirs. Work in progress.

| CozyClay | Clay Director |
|---|---|
| **Truck at night**<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/truck-greybox-poster.jpg" width="355" alt="CozyClay: truck at night"><br>Theirs after Seedance:<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/truck-seedance-poster.jpg" width="355" alt="CozyClay: truck at night, Seedance"> | [demo/cozy/truck](demo/cozy/truck/film.gd)<br><img src="docs/img/cozy/truck.gif" width="355" alt="Clay Director: truck at night"> |
| **Pillar jump**<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/cozyclay-seedance-vs-greybox-poster.jpg" width="355" alt="CozyClay: pillar jump"> | [demo/cozy/pillar_jump](demo/cozy/pillar_jump/film.gd)<br><img src="docs/img/cozy/pillars.gif" width="355" alt="Clay Director: pillar jump"> |
| **Stepping stones**<br><img src="https://raw.githubusercontent.com/HaD0Yun/CozyClay/v3.3.10/docs/images/readme/scene-stones.gif" width="355" alt="CozyClay: stepping stones"> | [demo/cozy/stepping_stones](demo/cozy/stepping_stones/film.gd)<br><img src="docs/img/cozy/stones.gif" width="355" alt="Clay Director: stepping stones"> |
| **Town square**<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/step-shoot-poster.jpg" width="355" alt="CozyClay: town square"> | [demo/cozy/town_shoot](demo/cozy/town_shoot/film.gd), [town_stage](demo/cozy/town_stage/film.gd), [town_move](demo/cozy/town_move/film.gd)<br><img src="docs/img/cozy/town.gif" width="355" alt="Clay Director: town square"> |

The photo-like parts of CozyClay's pictures come from a video AI (Seedance) that was given the clay film. We have not made that part.

## What it does

- **Figures** that stand, walk, sit, reach, take and carry things, jump. You write where and when; the engine works out the steps and checks for sliding feet, bent elbows and hands that miss.
- **Hair and cloth** that swing with the body and in the wind, and stay off the body and the floor.
- **Camera**: dolly, follow, rail, handheld shake, lenses in mm, cuts.
- **Sets**: trees, houses, shops, streets, water, lamps, smoke, clay and cartoon looks.
- **Rigging**: bones, automatic weights, constraints, IK, layers, GLB in and out.
- **Shots out**: shot list, cut list (OTIO), USD camera, depth, reference clips and prompts for video AIs.

![materials and figures](docs/img/look.jpg)

Times on a GeForce RTX 3050 6 GB, Windows 10, Godot 4.7.2, for a whole command:

| Job | First command | Next ones |
|---|---|---|
| Camera framing as numbers, no picture | about 2 s | 0.6 s |
| An 11 s movement (sit down, stand up), worked out and checked | about 9 s | 1 s |
| All movements of the truck example (30 s, two people), with the Rust part | about 22 s | 8 s |
| The truck example checked again, its movements kept | about 16 s | 2 s |
| 3 pictures at 960x540 | about 3 s | 0.7 s |
| 240 pictures at 1920x1080, a scene with 20 things | about 9 s | 3.7 s |

**Godot stays open.** Reading all the scripts is most of the first command, so Godot stays open in the background and the next command begins at once. You use the same commands as always. Changing a film does not restart it; changing the engine does, by itself. It ends after 10 minutes without work and takes about 0.2 GB of memory for numbers, 0.6 to 0.9 GB for pictures.

- `CLAY_STAY=0` in `.clay.env`: a new Godot for every command. Another number: how many seconds it waits for work.
- `bash addons/godot_clay/bin/stay.sh end` closes it now.

**PNG or WebP.** Pictures are PNG. `CLAY_PICTURES=webp` in `.clay.env` makes them WebP. Both keep every pixel. PNG is saved faster: 240 pictures at 1920x1080 take 3.4 s and 112 MB, as WebP 4.9 s and 74 MB.

**Shapes are kept.** Trees, food, lamps and other clay shapes are worked out once and kept in `.godot/clay_shapes`. The next Godot reads them from there. The things of a town square (182) take 6.6 s to build the first time and about 1.4 s after that. When a shape or the engine's code changes, it is worked out again. The folder may be deleted at any time; `CLAY_SHAPES=0` switches this off. In films of the kit (`demo/cozy`), only things that can move are placed again for each picture.

**Films are packed on the graphics card.** With an NVIDIA card and an ffmpeg that can use it, the card makes the mp4; otherwise the processor does. Packing 222 pictures at 1920x1080 took 2.6 s instead of 6.3 s. The picture is about equally good, but the file is larger: 1.5 to 1.8 times in two films. For the smaller file, write `CLAY_GPU=0` in `.clay.env`. AMD and Intel cards are not used for this yet.

There is no side-by-side timing against Blender yet. For final, photo-like quality Blender is the better tool.

## Start

You need [Godot 4.4 or later](https://godotengine.org/download) (tested with 4.8: the test scripts and all seven example films), Git Bash on Windows, and [ffmpeg](https://ffmpeg.org/) for mp4 files.

```bash
git clone https://github.com/gyupro/godot-clay-director.git
cd godot-clay-director
cp clay.env.example .clay.env                   # open it and write where your Godot is

bash demo/cozy/run.sh park check                # numbers only, no graphics card
bash demo/cozy/run.sh park draw                 # pictures: out/cc/park/draw.png
bash demo/cozy/run.sh park film                 # out/cc/park/park.mp4
```

The other films: `stepping_stones`, `truck`, `pillar_jump`, `town_stage`, `town_move`, `town_shoot`.

**The Rust part.** The slowest calculations (movement, and the lumpy clay surface of trees, bushes and rocks) are also written in Rust: the same result to the last bit, only faster.

- **Windows:** nothing to do. The built file is in the repository.
- **Build it yourself** (Linux, macOS, or after a change): install [Rust](https://rustup.rs/) and run `bash native/build.sh`. Linux and macOS are not tried yet.
- **Without it** everything still works, only slower. `CLAY_NATIVE=0` switches it off.

The rules for changing the code are in [CODING.md](CODING.md).

To use it in your own project, copy the folder `addons/godot_clay`.

## With an AI agent

Open this folder in Claude Code or a similar agent and say, for example:

> Read AGENTS.md and demo/cozy/kit/README.md. Copy demo/cozy/park and let the child walk to the grown-up instead. Check the numbers first, then show me pictures.

## What does not work yet

- Walking is usable, but the head glides, the shoulders hardly move, and a raised hand sometimes freezes.
- Figures only, no people with faces.
- Only checked on Windows with Direct3D 12. Linux, macOS and Vulkan are untested.
- No editor yet: selecting and moving things by hand, and chatting about what is selected, is in [TODO.md](TODO.md). CozyClay has an editor and runs in a browser.
- Everything goes through text files and one command, `clay.sh`. An AI agent that can run commands, such as Claude Code or Codex, needs no MCP server; a chat app that cannot run commands is not supported yet.
- The first command takes 3 to 13 seconds longer than the next ones: Godot reads the scripts.
- `docs/reference.md`, the full manual, is in Korean.

The whole list is in [TODO.md](TODO.md).

## Goal

Say "film this scene", and an AI finishes it with natural movement, in minutes, without anybody touching a mouse.

## Join in

Pick something from [TODO.md](TODO.md), open an issue so that nobody does it twice, and send a pull request. You may use an AI agent; please look at the result yourself first. Telling us which frame looks wrong, or trying it on another computer, helps just as much.

## Documents

| | |
|---|---|
| [demo/cozy/kit/README.md](demo/cozy/kit/README.md) | how to write a film |
| [AGENTS.md](AGENTS.md) | for AI agents: order of work, recipes, traps |
| [docs/acting.md](docs/acting.md) | bodies written in code: walks, looks, gestures |
| [docs/reference.md](docs/reference.md) | everything in detail (Korean) |

`bash tests/run_all.sh --no-gpu` runs the checks. Those that compare with the original need Node and an installed CozyClay.

## License

[AGPL-3.0-or-later](LICENSE), because it contains code ported from [CozyClay](https://github.com/HaD0Yun/CozyClay) (AGPL-3.0-or-later). What you send in goes under the same license. Everything else that was used is named in [THIRD_PARTY.md](THIRD_PARTY.md). This project is not connected with CozyClay, Godot or Blender.
