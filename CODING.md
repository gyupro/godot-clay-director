# Coding rules

[한국어](CODING.ko.md) · For people and for AI agents. How to *use* the engine is in `AGENTS.md`; this is how to *change* it.
Rules have numbers so that a review can name them. A rule that stands in the way is changed here first, then in the code.

## 1. The core is Rust, everything else is Godot

**1.1** The core is what works out movement: numbers in, numbers out. It belongs in `native/clay_rs`. Everything else is GDScript in `addons/godot_clay`.

| Rust | Godot (GDScript) |
|---|---|
| Posing a body: trunk, legs, arms, elbows, fingers | Reading JSON, specs and scene files; saying what is wrong in them |
| How near a body comes to itself, the floor, things | What happens when: acts, cues, order of repairs |
| Curves: walks, hips, hands, smoothing | Sets, things, lights, cameras, shots |
| Searches: grips, elbow angles, where a foot goes | Drawing, shaders, smoke, looks |
| Checks that go over every frame and every point | Commands, files, export, tests |

**1.2** Not sure? Ask: does it run for every frame and every joint or point, and does it need only numbers? Yes twice: Rust. Otherwise Godot.

**1.3** Rust never touches nodes, resources, files, the clock, the screen or chance. It gets numbers and gives numbers back.

**1.4** Cross the border rarely: once for a take or a frame, with packed arrays, never once for a joint. A call costs more than a small calculation.

**1.5** Until the library is handed out ready for Windows, Linux and macOS, each compiled calculation has a twin in GDScript, and everything works without the library. Both give the same result **to the last bit**. Change both in one commit or neither, then run `bash tests/motion3/run.sh native`. The built Windows library goes into the same commit: `native/built.txt` says which sources it was made from.

**1.6** When what is handed over changes, raise `VERSION` in `native.gd` and `lib.rs` together. An old library is then left alone.

**1.7** Bad input is refused at the door and the script does the work. No `panic!`, no `unwrap()` on what comes from outside, no `unsafe` but the one line Godot needs.

**1.8** Sine, cosine, powers and 32-bit vectors come from `num.rs`, not from Rust's own library: those differ in the last bit. Never change the order of a sum to make it faster.

**1.9** Some of the core is still only in GDScript: hand targets, moving things that are held, the search for repairs, part of the checks. Who works on one of these moves it.

**1.10** Every class Rust gives to Godot is called `ClayNative…`. A script constant with the name of such a class does not open in the editor; `tests/test_opens.gd` looks for that.

## 2. Same frame, same picture

**2.1** Everything is a function of the frame number. Nothing remembers the frame before. A still of frame 120 is frame 120 of the film.

**2.2** No clock, no unseeded chance. Whatever looks random comes from a seed and the frame.

**2.3** Same input, same output, on one thread or twelve. What several takes share is only read.

## 3. Units

**3.1** Metres, kilograms, 24 frames a second unless the film says otherwise.

**3.2** +Y is up and the floor is y 0. Yaw 0 looks along +Z, positive yaw turns toward +X, the figure's left is +X.

**3.3** Degrees in files that people or an AI write, radians in calculations. Turn them once, where the file is read.

**3.4** A thing's `y` in a set is its underside.

## 4. GDScript

**4.1** Types on every argument and every result. Tabs. New lines at most 160 characters.

**4.2** One file, one job. New files stay under 300 lines. The first lines say what it does, where it comes from and its licence.

**4.3** `const X := preload(...)`, no `class_name`: the folder is copied into other people's projects and must not take their names.

**4.4** Loading scripts is the slowest part of a short run. What only a rare path needs is loaded there with `load()`, not with `preload` at the top.

**4.5** A function that can fail returns `{"error": "..."}` and the text says what to change, with the name and the number. Nothing is skipped in silence.

**4.6** Comments say why, not what. Short and in plain English. No commented-out code.

**4.7** A function kept in an object must not hold that object: it is never freed.

**4.8** Fix the cause where it is, once, for every film. No special case for one shot in the engine.

## 5. Numbers first, then pictures

**5.1** `check` before `draw`, `draw` before `film`. A check needs no graphics card.

**5.2** Read every warning, not only the worst. Each is mended, or you looked at exactly those frames and can say why it is right.

**5.3** Never loosen a check to make it pass.

**5.4** Look at your own pictures, movement too: strips of every second to fourth frame. Feet that slide, elbows that bend the wrong way, hands beside what they hold, bodies in each other.

**5.5** Movement follows weight. Somebody in the air falls at 9.8 m/s², a planted foot stays, speed does not jump from one frame to the next.

## 6. Speed

**6.1** Measure before you change something for speed, and after. Write down both numbers and the computer.

**6.2** The largest part first. Below about 3 % of the whole, leave it.

**6.3** First leave out work nobody needs, then reuse what is known, then Rust.

**6.4** One program at a time on the graphics card (`tools/gpu_queue.sh`), and only while it draws: load and calculate before you take it.

**6.5** Side by side is fine without a window. Leave the computer some room for its owner.

**6.6** What is kept for reuse knows everything it depends on. When in doubt it is made anew.

## 7. Tests

| You changed | Run |
|---|---|
| Rust or its twin | `bash native/build.sh`, `bash tests/motion3/run.sh native`, `tests/test_swing.gd`, `tests/test_detail.gd`, `tests/test_opens.gd` |
| Movement | `bash tests/motion3/run.sh <set>`, the sets are in `AGENTS.md` |
| Sets, things, lights | `bash tests/stage/run.sh <set>` |
| The kit of the examples | `check` and one `draw` of each film in `demo/cozy` |
| Anything, before it goes out | `bash tests/run_all.sh`, and one example in a fresh copy |

**7.1** A mended fault leaves a test behind that failed before.

**7.2** A change for speed alone must give the same results to the last bit.

## 8. Examples

**8.1** One folder for one film, `demo/cozy/<film>/film.gd`. What two films need goes into `demo/cozy/kit`.

**8.2** Beside an original: the same frames next to each other, measured, not remembered. Say what is still different.

**8.3** A film is done when it is complete, its warnings are explained and somebody other than its maker has looked at it.

## 9. What comes in

**9.1** The licence is AGPL-3.0-or-later. Code taken from elsewhere must allow that; its name, version and licence stand in the file and in `THIRD_PARTY.md`.

**9.2** No models, textures, sounds, logos or characters of others. Shapes and pictures are made by the code.

**9.3** No private paths, names, keys or mail addresses.

**9.4** A new dependency needs a reason. Today there is one: `godot` for Rust.

## 10. Commits

**10.1** One thing at a time. The first line says what is different for the one who uses it.

**10.2** No films, no `out/`, and no built files but the library of the core (1.5). Small pictures for the README are fine.

**10.3** Changed how something is used? Change its page in the same commit.

**10.4** Say only what was measured or seen. Not finished means "not finished". Plain words, no slogans.

## 11. Several agents at once

**11.1** One owner for one folder. What you need from another's folder, ask for; do not change it.

**11.2** Large changes in a git worktree of their own, joined when their tests pass.

**11.3** Report what does not work as clearly as what does.

## Before you commit

- [ ] Movement calculation in Rust with its twin, the rest in Godot (1.1, 1.5)
- [ ] Same frame, same picture (2.1)
- [ ] Types, one job for a file, licence line (4.1, 4.2)
- [ ] Every warning read, pictures looked at (5.2, 5.4)
- [ ] The tests of the table in 7 pass
- [ ] Nothing private, nothing of others without its licence (9)
