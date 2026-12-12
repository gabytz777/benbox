# Next up: make it a real sandbox

> **Status:** sections 1–4 are done, along with the test runs in section 5
> (`--npc-test`, `--menu-test`) and an Esc pause menu. Still to do: rebuild the
> Windows .exe and the phone APK, and test on a real Quest and phone. VR-only
> parts (punches, wrist picker, stick-click slow-mo) have not been tried on a headset yet.

Goal: a proper ragdoll-playground sandbox with Ben in it. It stays a **sandbox**,
with no waves, game over or wave-survival mode.

## 1. Living Ben NPCs ✅ (`ben_npc.gd`, `class BenNPC extends ShootTarget`)
- States: **idle** (stand 1–3 s), **wander** (walk to a random spot), **flee** (run
  away from a gunshot or explosion for ~3 s, faster), **knocked** (grabbed, thrown or
  blasted: rotation unlocked, stands back up after ~1.5 s if alive), **dead**.
- While standing: `axis_lock_angular_x/z = true` so they stay upright. Steer with
  `linear_velocity` on x/z, turn to face the walk direction with `angular_velocity.y`,
  and add a little side-to-side walk wobble on the mesh.
- Health: 100, shown as an HP label only after the first hit.
  - Bullet: ~34 damage (3 shots).
  - Explosion: up to ~120 × falloff.
  - Impacts: turn on `contact_monitor`. In `body_entered`, damage from relative speed
    over ~4 m/s, scaled by the other object's mass (thrown crates, bat swings).
    A fall or throw into the floor above ~6 m/s also hurts.
  - Punches in VR: the hand tracks its palm velocity, and a palm hit over ~2.5 m/s
    does damage.
- Death: unlock rotation, give a small impulse so it collapses, tint it grey and
  show "RIP". It stays as a prop you can drag around until Clear.
- Gunshots (`fire_gun`) and explosions call `main.alert(pos, radius)`, so nearby
  Bens flee.
- Sounds (synthesized like the others): "oof" when hurt, a falling tone when they die.
- Replace the 3 static target Bens in `spawn_layout()` with wandering NPC Bens.

## 2. New items ✅
- **Explosive barrel** (`barrel.gd`): a red cylinder. Explodes when shot or hit hard
  (impact over ~7 m/s). Uses `main.explode(pos, power)`, so `explode()` needs a
  `power` parameter (radius and force scale with it).
- **Baseball bat**: a long cylinder with its handle at the origin. Held with a fixed
  pose like the gun: aim basis × `Basis.from_euler(Vector3(deg_to_rad(55), 0, 0))`
  so it points up and forward. Damage comes from impact speed.
- **Crate**: the existing 0.4 m box.
- Also in the spawn list: Ben, Big Ben (2.4 m), Gun, Grenade, Ball, Block, Beach ball.
- One `spawn_item(name, pos)` registry in `main.gd` that all spawn paths use.

## 3. Spawn menu ✅
- **PC:** Tab opens a grid of item buttons (frees the mouse). Click an item to spawn
  it in front of you and close the menu.
- **Phone:** a SPAWN button opens the same grid; tap an item. Touch input is
  hit-tested by hand, because `emulate_mouse_from_touch` is off. While the menu is
  open, `TouchUI` has to ignore touches.
- **VR:** X (left) cycles the selected item, shown on a Label3D on the left wrist.
  A (right) spawns it. B/Y resets. Pressing the right thumbstick toggles slow-mo.
- Phone top row becomes SPAWN, SLOW, CLEAR, RESET (TOY/GRENADE/BEN move into
  the spawn menu).

## 4. Sandbox tools ✅
- **Slow-mo:** `Engine.time_scale` 1.0 ↔ 0.3 (PC key **T**, phone SLOW). Also scale
  sound pitch to match.
- **Clear all:** free everything in `toys` (PC **C**, phone CLEAR).
- **Day / night:** keep references to `env`, `sun` and `sky_mat` from
  `_build_environment()` and tween between day and a dark red-sky night with fog
  (PC **N**).
- Update the in-world sign, the PC help text and the README with the new controls.

## 5. Test and ship (tests ✅, shipping still to do)
- Extend the `--shot` test runs: spawn Bens, check they walk, flee from a gunshot,
  die from 3 shots and from a bat hit, and that a barrel chain-explodes.
- Rebuild the Windows .exe and the phone APK (Phone preset), install on the phone
  with `adb install -r`, commit and push.
