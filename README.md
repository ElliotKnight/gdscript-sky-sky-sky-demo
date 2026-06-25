# sky-sky-sky

A cosy-but-perilous game about an adorable glow-in-the-dark alien sea creature.
Bird's-eye view, underwater, on an alien planet. Swim around eating alien plants
and small critters. A day/night cycle runs continuously — your glow becomes much
more apparent at night.

Built in **Godot 4.7**.

## Run it

1. Open Godot 4.7.
2. Import / open this folder (`sky-sky-sky`) as a project.
3. Press **Play** (F5) — or the ▶ button, top-right.

## Controls

- **Move:** WASD or Arrow keys
- **Toggle fullscreen:** F11 or Alt+Enter
- Eat by swimming into plants and critters. Critters flee when you get close.

## Files

| File | What it is |
|------|------------|
| `project.godot` | Project settings + main scene |
| `Main.tscn` / `Main.gd` | Builds the world, day/night cycle, camera, UI |
| `Player.gd` | The glowing creature: movement, glow light, eating |
| `Prey.gd` | Wandering alien critters that flee |
| `Plant.gd` | Large unique alien plant *cells* (irregular membrane, nucleus, mitochondria, dendrite tails); recycled when off-screen |
| `Flower.gd` | The edible green flowers growing on each cell |

## Status: early prototype

All graphics are placeholder vector shapes drawn in code. The next big step is
swapping these for real pixel-art sprites (and adding sound/music) to land the
"pixely, artsy, cosy" feel.
