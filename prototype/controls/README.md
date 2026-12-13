# PROTOTYPE: controls feel test (throwaway)

Answers [Do selection, moving and the camera feel right?](https://github.com/EdibHamzaArslan/command_conquer_game2/issues/11).
Lives only on the `prototype/controls` branch and is never merged. No tests, no structure (ADR-0002 is ignored on purpose).

Run: `godot --path prototype/controls`

| Key | Does |
|---|---|
| F1 / F2 / F3 | Camera A fixed angle / B rotate + zoom tilts pitch / C steep overhead, faster pan |
| Wheel | Zoom |
| Middle-mouse drag | Grab-the-ground pan (camera B: Alt+drag rotates) |
| Q / E | Rotate (camera B only) |
| Screen edges | Edge pan; F4 toggles it (on = mouse confined to the window; alt-tab to escape) |
| F6 | Key scheme: **WASD** (WASD+arrows pan, attack-move = Ctrl+RMB, stop = X) vs **classic** (arrows pan, A then LMB = attack-move, S = stop) |
| LMB / drag | Click select / box select; Shift adds (Shift-click toggles) |
| Double-click | Every on-screen Unit of that type |
| RMB | Move (red marker = attack-move) |
| F5 | Group move: same point (RVO sorts it out) / keep relative offsets / box formation facing the move |
| Ctrl+N, Shift+N, N, N N | Set control group, add to group, recall, double-tap centres the camera |
| F8 | 30 ↔ 150 Units |
| Esc | Cancel attack-move, else deselect |
