# PLAN — Jumpy Cat (Godot 4.3, GDScript)

A cat jumps up an endless vertical climb of shelves. The shelves change theme as you go higher (storybook planks → plush cat-tree → dollhouse → …). The biggest challenge is **faithful cat motion** (jump, run, flip on a wall bounce) and the art pipeline needed to get it.

The project forked from an Icy Tower clone (backed up separately by the user). The code in `scripts/` and `scenes/` is the inherited base; the ice-themed art and docs are obsolete. Git is intentionally NOT used for now; tests are deferred. All code and docs are in English.

## Roadmap
| # | stage | outcome |
|---|---|---|
| 0 | cleanup + rename | docs reset, project name `jumpy_cat` (done) |
| 1 | cat animation feasibility | can SwarmUI/qwen-image make a consistent cat as sprite sheets? — decided the art approach (done) |
| 2 | cat in the game | replace the hero: idle / run / jump / fall / wall-flip animations, cat-sized hitbox |
| 3 | shelf theme 1 (planks, storybook) | first themed shelves + wall + background; remove ice/icy-tower leftovers |
| 4 | shelf themes 2–3 | plush cat-tree shelves, dollhouse |
| 5 | more themes, audio, juice | to be invented |

Stage 1 is the gate: if cats cannot be generated consistently, stage 2+ moves to a different art approach (reference/edit workflow, hand-posed bones, or a different model).

## Context model

Grep the code deliberately before changing it; keep code and docs in English.
