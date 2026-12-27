# benbox

A physics playground full of **Bens**, made with **Godot 4.8**, for **Windows, Linux, Android phones and VR** (Meta Quest, or a PC headset).
Grab, throw, shoot, bat and blow things up across 8 challenge levels, or in a free sandbox with 5 maps.

## What's in it
- **8 challenge levels**, each scoring 1–3 stars:
  - First Steps
  - Rooftop Rumble
  - One Shot
  - Batting Cage
  - Handle With Care
  - Bank Shot
  - Strike!
  - Pest Control
- **5 maps** for the sandbox:
  - The Yard: a huge lawn with a build pad, a workshop with a ramp to its roof, an 8 m launch tower, a halfpipe, a pool where things float, and a domino run
  - Room
  - Rooftop
  - Warehouse
  - Playground
- **Talking Ben NPCs** (a third-party fan model in `models/`). They wander, flee from gunshots, chase you in some levels, get knocked over or dizzy, catch fire, and can be knocked out.
- **Items**:
  - Gun
  - Grenade
  - Explosive barrel
  - Baseball bat
  - Crate
  - Ball
  - Block
  - Beach ball
  - Trampoline
  - Fan
  - Big Ben
- **Free sandbox**: every map, item and tool is open from the start. No goals, just mess around. Stars are only for the levels.
- **Walk anywhere**: on PC and phone you walk up ramps and onto platforms, and fall off edges.

- **Title screen, level select, settings** (volumes, mouse sensitivity, fullscreen, controls help) and a **save file** that keeps stars, best times and settings.
- Music and sound effects are generated in code, so there are no audio files.
- **Floppy ragdoll Bens:** knocked over, grabbed or knocked out, Ben goes limp with his head, arms and legs flopping, and he gets back up afterwards.
- **Hit feedback:** a short freeze on big hits, camera kick, sparks, floating damage numbers, "KO!" popups, KO combos ("DOUBLE KO!") and slow-mo when one blast takes out 3 or more Bens.
- Particles and screen shake.

## Download
Get the latest build from [Releases](https://github.com/gabytz777/benbox/releases):
- **Windows:** `benbox-windows.zip`. Unzip it and run `benbox.exe`.
- **Linux:** `benbox-linux.tar.gz`. Extract it and run `./benbox.x86_64`.
- **Android:** `benbox-phone.apk`.
- **Meta Quest 2 / 3 / 3S / Pro:** `benbox-quest.apk`. See [Play in VR](#play-in-vr).
- **PC VR** (SteamVR, Quest Link, Virtual Desktop, Windows Mixed Reality): the normal Windows or Linux download.

## Play in VR
**On a Quest, no PC needed to play:**
1. Turn on Developer Mode for the headset in the Meta Horizon phone app.
2. Plug the Quest into a computer, open [SideQuest](https://sidequestvr.com) and drag `benbox-quest.apk` onto it (or run `adb install -r benbox-quest.apk`).
3. In the headset, open **Library > Unknown Sources > benbox**.

**On a PC headset:** start SteamVR (or Quest Link) with the headset on, then run `benbox.exe`. It starts in VR when it finds a headset, and on the screen when it doesn't. To force the screen, run `benbox.exe --xr-mode off`.

Everything is in VR: the menus, all 8 levels and the sandbox.

| Input | Action |
|---|---|
| Point + trigger | press menu buttons |
| Grip (or trigger) | grab; point at something up to 4 m away to pull it to you |
| Swing and let go | throw |
| Fists | punch Bens |
| Gun | the trigger shoots where the laser dot is; let go of the grip to drop it |
| Bat | hold with the grip and swing |
| Left stick | walk (click it to run) |
| Right stick | turn |
| Menu button or Y | pause |

Sandbox only:

| Input | Action |
|---|---|
| B | spawn menu |
| A | spawn the item shown on your left wrist |
| X | next item |
| Right stick click | slow-mo |

Settings has smooth or snap turning, the gun's laser sight, darker edges while you move (against motion sickness) and a seated mode that makes you taller. Vive wands have no A/B/X/Y buttons, so use the menu button and spawn things from the pause menu.

Releases are built by GitHub Actions (`.github/workflows/release.yml`). To make one, bump the version in `project.godot` and `export_presets.cfg`, then push a tag such as `v0.2.3`. The workflow builds all four files and publishes the release. The phone and Quest builds are signed with the key in the `ANDROID_KEYSTORE_BASE64` repo secret, so a new APK installs over the old one.

## Play it / work on it
1. Download **Godot 4.8 (standard, not .NET)** from https://godotengine.org/download
2. Clone this repo, open Godot, click **Import** and pick `vr_sandbox/project.godot`.
3. Press **F5** to run it.

### PC controls
| Input | Action |
|---|---|
| Mouse | look |
| WASD / Shift | walk / run |
| Left click (hold) | right hand grab (pulls what the crosshair points at) |
| Right click (hold) | left hand grab |
| Let go while flicking the mouse | throw |
| E / Q | throw what the right / left hand holds |
| Gun | stays in your hand; each click shoots |
| Bat | stays in your hand; aim at a Ben and swing the mouse sideways |
| Grenade | let go or throw it; it explodes 2.5 s later |
| Scroll | hand reach |
| R | restart the level (reset the map in the sandbox) |
| Esc | pause menu |

Sandbox only:

| Input | Action |
|---|---|
| Tab | spawn menu |
| F / G / B | spawn toy / grenade / Ben |
| C | clear everything |
| T | slow-mo |
| N | day / night |

### Phone (Android) controls
- Drag on the left side to walk with the joystick, and drag anywhere else to look.
- Aim the **+** at something and hold **GRAB RIGHT** or **GRAB LEFT**.
- With a gun, tap GRAB again to shoot.
- **THROW** throws what you're holding.
- In the sandbox, **SPAWN**, **SLOW** and **CLEAR** are also on screen.
- **RESET** restarts, and **MENU** (or the Android back gesture) pauses.

Build it with the **Phone** export preset (no Gradle needed), then install it:

```bash
adb install -r benbox-phone.apk
```

## Files (`vr_sandbox/`)
- `main.gd`: game modes (title, sandbox, level), player, spawning (`spawn_item`), guns, explosions, effects, sound
- `game.gd`: autoload `Game`, which holds the save file, settings and stars
- `ui.gd`: title, level select, maps, settings, pause, spawn and results screens; the HUD
- `levels.gd`: the 8 levels; `challenge.gd`: the base class they share
- `maps.gd`: builds the five maps and the sandbox layouts
- `ben.gd`: the Ben NPC (moods, health, fire, hits); `models/`: the Ben model
- `hand.gd`: hands, grabbing, throwing, held guns and bats, VR buttons
- `touch_ui.gd`: on-screen phone controls
- `vr_ui.gd`: the menus and HUD in VR, the pointer, the menu buttons and the comfort vignette
- Items: `barrel.gd`, `grenade.gd`, `trampoline.gd`, `fan.gd`, `vase.gd`
- `ragdoll.gd`: cuts the Ben model into body parts for the ragdoll; `juice.gd`: hit feedback (freeze, popups, combos, slow-mo)
- Other: `impact.gd` (turns physics contacts into hit speeds), `sfx.gd` (generated sounds and music), `tests.gd` (scripted test runs)

## Test runs
Each run plays a scripted sequence, prints `TEST` lines and saves screenshots next to the output path.
`--fresh-save` keeps the run away from your real save file.

Menus and the sandbox maps:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --screens-test --fresh-save
```

Load each level, win it, and check stars:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --levels-test --fresh-save
```

Actually play several levels, and test the trampoline and fan:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --autoplay-test --fresh-save
```

Bens walk, flee, and die from the gun and bat; barrels chain-explode:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --npc-test --fresh-save --unlock-all
```

Bens go floppy when hit and get back up; a grenade in a crowd gives KO combos and slow-mo:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --ragdoll-test --fresh-save --unlock-all
```

Carry the vase through level 5 and set it down:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --vase-test --fresh-save
```

Walk around The Yard: climb the tower and the workshop ramp, fall off an edge, float a crate in the pool:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --yard-test --fresh-save
```

Throw a grenade:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --grenade-test --fresh-save --unlock-all
```

Phone controls:

```bash
godot4.8 --path vr_sandbox -- --shot /tmp/out.png --touch --fresh-save
```

VR with a fake headset and controllers: clicks through the menus, plays the tutorial and loads every level:

```bash
godot4.8 --path vr_sandbox --xr-mode off --fixed-fps 60 -- --shot /tmp/out.png --vr-sim --fresh-save
```

Other launch flags:
- `--level <id>` starts a level directly.
- `--sandbox [map]` starts the sandbox.
- `--unlock-all` opens every level.

## Future
- **itch.io page.** Not now.
