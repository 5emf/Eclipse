# AK Admin's reanimation against ours

Read from the deobfuscated dump (branch `ccr-83cbed05-mkflit`, `deobf/AKADMIN_deobfuscated.lua`, the `!reanim`
handler, lines 2094-7350) and our pinned engine file. Reading only: nothing here was measured in Roblox. No AK code
is copied.

## How AK's works

1. Clones the character, makes the clone invisible, empties its MeshIds, destroys its Animator, disables its scripts.
2. Turns `ResetOnSpawn` off on every ScreenGui while `Player.Character` changes to the clone, then back on.
3. Fires the game's ragdoll remote three times: `event_rag` with "Hinge" (ours fires "Rod" since build 320, "Ball" before, and asks again only when the body is still jointed), or `Unragdoll`, or
   the game's own `Packets` module.
4. Every Heartbeat copies a prepared list of up to 21 original / clone part pairs, with zero velocity.
5. Animation: keyframes are resolved once per animation (motor, pose and next pose stored together) and kept; a frame
   cursor moves forward. Time is added on Heartbeat, poses are written to `Transform` on PreSimulation.
6. Idle / walk / jump animations are switched by the Humanoid's `StateChanged` / `Running` events.
7. If the clone dies, reanimation is stopped and the real body's joints are broken (a reset).

Window: All, Favs, Binds, Custom, States, Size, Others (hide body parts, snake mode, cover sky / ground), a speed bar
with five key slots. It has no sync, mimic, recording, smoothing, reverse, timeline or live posing.

## Ours, same points

- 1, 2: the same idea; we keep the clone's meshes and Animator (the Animator is needed for Animate, sync and emotes).
- 4: since build 320 a prepared pair list, renewed when parts come or go; velocity is the clone's own (build 253),
  which AK does not do.
- 5: since build 320 animations are prepared once and written to `Transform` on PreSimulation (before: `C0` on
  Heartbeat, joints looked up by name every frame). Sync, mimic and live mode still write `C0`: they follow a body
  read on Heartbeat, and Transform would only show a frame later.
- 6: polled every Heartbeat.
- 7: we heal the clone and refuse the dead / ragdoll states instead.
