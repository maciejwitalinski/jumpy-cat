# Jumpy Cat

A cozy endless-climb arcade game made with [Godot 4.3](https://godotengine.org/).
Help a cat hop up an infinite tower of themed shelves — storybook planks, giraffe
necks, barns, plush cat-trees, dollhouse rooms, city streets and more.

**▶ Play in your browser (free, no ads):** https://crazy-coconut.itch.io/jumpy-cat

**☕ Enjoying it? Buy the author a coffee:** https://buycoffee.to/mwitalinski

## Gameplay

- Endless climb through 14 theme stages that loop while the difficulty keeps ramping
- Combos: chain landings with sideways air travel to multiply your score — camera
  shake and flower puffs scale with the combo
- Wall bounces, one-way shelves, floor signs every 10th floor
- 4 playable cats, local highscores
- Desktop + touch, no accounts, no lives (a fall ends the run)

## Controls

| Action | Keyboard | Touch |
| ------ | -------- | ----- |
| Move   | ← / → or A / D | floating stick on the left half |
| Jump   | SPACE / ↑ | hold the right half |
| Pause  | P | pause button |

## Running from source

Requires Godot 4.3 (`tools/godot` is a local, gitignored binary).

```sh
./scripts/verify.sh        # validation gate: headless import + boot, must exit 0
tools/run_desktop.sh       # run the desktop build (indie mode: no lives, no debug)
tools/run_desktop.sh --lives   # run with lives enabled (respawn / revive)
tools/run_desktop.sh --debug   # run with the debug tools (stage jumps, skull)
```

## Export

The `Web` preset is the itch build: no portal SDK, no ads → `build/web/`.
Lives are off by default (`Platform.lives_enabled == false`): a fall ends the
run at once — no paw bar, no revive; `tests/test_no_lives.gd` covers the indie
mode. `--lives` turns them back on.