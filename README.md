# Skyline Ronin (working title)

A movement-based action game: a cyber-samurai who runs the walls of a sunset megacity, builds momentum in the air, and converts it into devastating attacks on the ground. This is the first playable slice: one district, four enemy types and a five-wave survival encounter.

**Play it**

- **In your browser:** https://sugnauk.github.io/CyberPunkNinja/ (desktop browser with keyboard and mouse, or a gamepad)
- **Download for Windows or Linux:** the [latest release](https://github.com/sugnauk/CyberPunkNinja/releases/tag/latest)

Every push to `main` rebuilds the game with GitHub Actions, runs a scripted movement test, and publishes the builds. The downloads use Godot's Forward+ renderer (volumetric light, reflections, ambient occlusion); the browser build uses the simpler web renderer.

## The core idea

**Walls are part of your moveset.** Running along buildings, jumping between them and dashing through the air builds **momentum**. Momentum multiplies your damage (Flow, Surge, then Overdrive), and a **dive attack** from height spends it in a shockwave. The ground is where the damage happens, and where the danger is; the walls are where you move, reposition and recover. Neither is enough alone.

Each wall gives less momentum the longer you stay on it, so you can't farm one safe spot: you have to keep finding new lines through the city.

## Controls

| Action | Keyboard and mouse | Gamepad |
| --- | --- | --- |
| Move / look | WASD / mouse | Left stick / right stick |
| Jump (into a wall to wall-run; again to wall-jump) | Space | A / Cross |
| Dash (one in the air; walls and the ground refill it) | Shift | B / Circle |
| Slide (while running) | Ctrl or C | L3 |
| Attack (in the air with a target ahead: zip strike) | Left mouse | X / Square or RT |
| Heavy, a launcher (in the air: dive attack) | Right mouse or E | Y / Triangle |
| Parry (tap just before a hit; returns spitter bolts) | Q or mouse side button | LB / L1 or LT |
| Lock on | Tab or middle mouse | R3 |
| Choose an upgrade | 1 / 2 / 3 | D-pad left / up / right |
| Controls / debug readout / restart | H / F2 / F5 | |

Click the game window to capture the mouse; Esc frees it.

## What's in the slice

- **Movement:** momentum-preserving running, jumps with coyote time and buffering, a double jump that redirects you mid-air, side and vertical wall-runs, running round building corners, wall jumps, an air dash, sliding, a dive attack, and a zip strike that launches you at an enemy.
- **Combat:** a three-hit combo, a heavy that launches enemies into the air, aerial attacks, perfect parries, posture breaks and executions. Executions refill your dashes and jumps.
- **Enemies:** drones that swarm; hunters that leap to intercept you mid-air; spitters that shoot plasma bolts at wall-runners (parry them back); armoured juggernauts that only crack when you break their posture.
- **The encounter:** step under the torii in the plaza to start five escalating waves. Between waves, choose one of three upgrades.
- **The district:** eleven towers from 24 m to 72 m, narrow alleys for wall-to-wall jumps, a traditional dojo, an elevated rail line, neon, billboards and a skyline, all at sunset.

## Where to tune things

- `scripts/player.gd`: every movement and combat number is a named constant at the top.
- `scripts/enemy.gd`: enemy stats (`STATS`) and attacks (`MOVES`).
- `scripts/main.gd`: the waves (`WAVES`) and upgrades (`UPGRADES`).
- `scripts/cam.gd`: camera distance, field of view and sensitivity.
- `scripts/city.gd`: the district layout, sun and lighting.

## Testing

```
./SkylineRonin.x86_64 --headless -- --movetest          # scripted movement run, prints what happened
./SkylineRonin.x86_64 -- --showcase=/path/to/folder     # scripted run that saves screenshots
```
