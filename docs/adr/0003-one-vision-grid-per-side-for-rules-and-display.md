# One coarse Vision grid per Side is the single truth for rules and display

Each Side's Vision is one grid of 2 m cells over the 256 m map. Every cell is Visible, Fog or Shroud. Every question about seeing goes through this grid: "does Blue see this Entity?", "is this ground visible?", placement, gather targets, and the fog texture the player sees. A Unit is seen when its centre cell is Visible, and a Structure when any cell of its footprint is. We rejected exact per-Entity distance checks for "is this Entity seen" (with a grid kept only for ground and display). Those checks are more precise, but at the edge of Vision they can disagree with what the fog shows: a tank drawn in the open that the rules refuse to fire at. One coarse truth that matches the screen is worth more than 2 m of precision at RTS scale. It is also cheap. A headless Godot 4.8 run measured about 0.5 ms per Side update (75 Entities, 24 m radius, Fog copied from a permanent Explored image, then Visible discs stamped as native `Image.fill_rect` row spans) and about 0.4 ms for 5,625 "is seen" lookups.

## Consequences

- Seeing is accurate only to one cell (2 m). Ranges stay exact distance checks; only "seen" is coarse.
- Vision lags by up to one update: 5 Hz per Side, with the two Sides on different ticks.
- Only the human Side's grid is drawn: an L8 texture in the global shader uniform `fog_tex`, read by the ground, obstacles and minimap.
