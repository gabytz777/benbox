# benbox roadmap

## Done ✅
- **Game structure:** title screen, level select, map select, settings, pause, results.
- **Save file** (`user://save.cfg`) holds stars, best times and settings.
- **8 challenge levels** with 1–3 stars each (24 in total) and best times.
- **Free sandbox:** every map, item and tool open from the start.
- **5 maps:** The Yard, Room, Rooftop, Warehouse, Playground.
- **Walkable heights** on PC and phone: ramps, platforms and falling off edges.
- **Smarter Bens** (the Talking Ben model). Bens have:
  - moods: idle, wander, flee, chase, knocked, dizzy
  - fire
  - a grey tint and "RIP" when knocked out
- **New items:** trampoline, fan, and a breakable vase (used in levels).
- **Polish:**
  - generated music (title and in-game) and sound effects
  - separate volume settings
  - explosion debris and puffs
  - screen shake
  - level intro cards and hints
- **Tests:**
  - `--screens-test`
  - `--levels-test`
  - `--autoplay-test`
  - `--npc-test`
  - `--grenade-test`
  - `--touch`

## Next
- [ ] Rebuild the Windows .exe and the phone APK, and play them on a real PC and phone.
- [ ] Check the Windows icon shows on the .exe (`modify_resources` is on).
- [ ] Balance the star times after real play.
- [ ] More levels and maps (ideas: a moving-platform map, an escort level, a domino level).
- [ ] Recorded sound effects (CC0) to replace some of the generated ones.
- [ ] Before any public release (Play Store, itch.io): Talking Ben belongs to Outfit7, so the model would need replacing or permission.

## Future (not now)
- **Meta Quest (VR) release.** The VR code is kept (hands, punches, wrist picker, turning), but menus and levels are PC/phone only. A headset starts in the sandbox with everything unlocked.
  To release it still needs:
  - menus you can point at in VR
  - VR versions of the levels
  - testing on a real headset
- **itch.io page.**
