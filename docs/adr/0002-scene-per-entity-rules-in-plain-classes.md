# One scene per Entity, rules in plain classes, one gate for every Side action

Each Unit and Structure is its own Godot scene that owns its state and its navigation nodes, and the game rules (damage multipliers, target priority, Build menu, Supply accounting, placement checks) live in plain `RefCounted` classes the nodes call; a visuals-only `View` child reacts to signals and is never read by logic. We rejected a data-oriented simulation with nodes as views only, because the pathfinding approach puts a `NavigationAgent3D` with RVO on every Unit (scene-tree nodes), and because the benchmark showed node-based Units cost ~2 ms/frame at 150, so data-oriented would buy nothing in GDScript.

## Consequences

- The simulation tick is Godot's 60 Hz physics tick. Gameplay runs only in `_physics_process`; expensive scans (target acquisition, AI, Side vision) run at slower, staggered rates. No custom tick loop (no determinism needed, per ADR-0001).
- A `Skirmish` scene owns all match state (Sides, Entity lists, Supply caches, map). No autoload holds match state, so a test can build a Skirmish and play it headless.
- The human's input and the AI act only through one validating gate per Side, so the AI obeys the same rules by construction. Issued actions are applied immediately.
- Unit/Structure stats live in one type `Resource` per type, not in scenes.
- Moving to raw `NavigationServer3D` agent RIDs later (the deferred pathfinding upgrade) stays inside the Unit movement module and does not change this shape.
