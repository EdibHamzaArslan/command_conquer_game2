# Research: pathfinding and movement for ~150 Units in Godot 4.8

Ticket: #6. Engine: Godot **4.8-stable** (`6b1d9928d`), GDScript, desktop, single-player (ADR-0001).

## Answer

**Use a hybrid built on `NavigationServer3D`:**

- **Paths** come from a baked navmesh.
- **Unit-vs-Unit avoidance** comes from the engine's RVO.
- **Group orders and formations** are a thin GDScript layer on top.

Do not make `AStarGrid2D` or a GDScript flow field the primary Unit pathfinder.

In more detail:

1. **Paths.** Use one or more `NavigationRegion3D`s with a baked `NavigationMesh`, split into **chunks** (`filter_baking_aabb` + `border_size`). Then a new Structure rebakes only the chunk it touches, on a background thread. Chunking cuts the *bake* time only. The map iteration id is per map, so any chunk rebake still makes every agent on that map re-path in the same frame (§2).
2. **Movement and avoidance.** Each Unit gets a `NavigationAgent3D` with `avoidance_enabled = true` and `use_3d_avoidance = false` (2D RVO on the XZ plane). It moves along the agent's path using `safe_velocity`. Tune `neighbor_distance` down from its default of 50 m.
3. **Structures in avoidance space.** Each placed Structure also gets a static `NavigationObstacle3D`: `vertices` set, `avoidance_enabled = true`, and optionally `affect_navigation_mesh = true` so the rebake carves it. Avoidance ignores the navmesh, so without this obstacle RVO can push Units into a Structure until the rebake lands.
4. **Group moves and formations** are our own code (no engine feature):
   - one move order produces one formation layout;
   - each Unit gets its own slot target;
   - path queries are spread across frames.

   Keep this behind a single "Unit movement" module. Then, if needed, it can later move from `NavigationAgent3D` to raw `NavigationServer3D` agent RIDs plus our own path-query budget without touching callers.
5. **`AStarGrid2D`** is still the right tool for the **Structure placement grid** (footprint occupancy). Updating it is effectively free (0.001 ms). It is the wrong tool for Unit paths: ~13–20x slower than navmesh queries on the test map.
6. **A flow field** is a possible later optimisation for "many Units to one point" orders. In GDScript one 256×256 field costs ~20 ms, which is a visible hitch for each distinct destination. It is not worth it at 150 Units.

Measured on the target engine (details in [Benchmark](#benchmark-godot-48-headless)):

- **Steady state:** 150 avoiding `CharacterBody3D` Units cost **~2 ms/frame**.
- **Structure placement:** placing a Structure triggers a **re-path of all 150 Units in one frame**. That frame took 8.5–11.5 ms on a fast CPU, and **~20 ms with 300 Units**. This burst is the main scaling risk, and the reason the raw-RID route with staggered queries is the planned upgrade. Navmesh bake cost depends on the bake area: ~180 ms for the full 256 m map on a background thread, ~10 ms for a 64 m chunk.

## Options compared

| Approach | Path query cost (150 long paths, 256 m map) | New Structure | Unit-vs-Unit avoidance | Fit |
|---|---|---|---|---|
| **Navmesh + `NavigationAgent3D` + RVO** | **~5 ms** total (C++, synchronous) | Async rebake (~10 ms for a chunk, ~180 ms full map, off-thread) + every agent re-paths next frame | Built in (RVO2, C++, multi-threaded) | **Recommended** |
| `AStarGrid2D` (1 m cells) | ~80–97 ms (`jumping_enabled` was *slower*: ~175–190 ms) | `fill_solid_region` 0.001 ms, no rebake | None. Use RVO via raw server agents or write your own | Placement grid only |
| Flow field (GDScript) | ~15 ms integration + ~5.5 ms direction pass **per destination** | Recompute affected fields | None. Needs separate steering | Not at this scale |
| Hybrid: grid paths + raw `NavigationServer3D` RVO agents | As `AStarGrid2D` | As `AStarGrid2D` | RVO without navmesh | Possible, but loses navmesh query speed |

## Findings

### 1. Pathfinding: navmesh queries are fast but synchronous

- `NavigationServer3D.query_path()` runs the search **on the calling thread**. The `callback` parameter is only invoked after the search finishes, inside the same call, so there is no async path query in 4.8. Sources: [`nav_mesh_queries_3d.cpp` L148–L230](https://github.com/godotengine/godot/blob/4.8-stable/modules/navigation_3d/3d/nav_mesh_queries_3d.cpp#L148-L230) and the [`query_path` class ref](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/NavigationServer3D.xml).
- **Search cost scales with polygon and edge count, not world size.** Unreachable targets are the worst case because the search cannot exit early ([Optimizing Navigation Performance](https://github.com/godotengine/godot-docs/blob/4.8/tutorials/navigation/navigation_optimizing_performance.rst)).
  - `NavigationPathQueryParameters3D.path_search_max_polygons` (default 4096) caps this cost.
- **The pathfinding radius is baked into the navmesh.** It is not taken from the agent: "To change an actor's pathfinding radius bake NavigationMesh resources with a different `agent_radius` property and use different navigation maps for each actor size" ([`NavigationAgent3D.radius`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/NavigationAgent3D.xml)).
  - **Design consequence:** pick 1–2 Unit size classes (e.g. infantry, vehicle). Each class needs its own navigation map and bake, or every Unit uses the largest radius.
- **AStarGrid2D notes from the class ref** ([`AStarGrid2D.xml`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/AStarGrid2D.xml)):
  - `fill_solid_region` needs no `update()`.
  - `update()` clears all solidity and weights.
  - `jumping_enabled` disables weight scaling.

### 2. Dynamic obstacles: newly placed Structures

- **Runtime baking belongs on a background thread.** The docs say: "Even small sized navigation meshes can take far longer to bake than what is possible to squeeze into a single frame" ([Optimizing Navigation Performance](https://github.com/godotengine/godot-docs/blob/4.8/tutorials/navigation/navigation_optimizing_performance.rst)).
  - `NavigationRegion3D.bake_navigation_mesh(on_thread = true)` does this, and so does `NavigationServer3D.bake_from_source_geometry_data_async`.
- **Parse physics collision shapes, not visual meshes.** Mesh parsing must read from the RenderingServer and "can severely impact framerate" (same page; also the `bake_navigation_mesh` class ref).
  - In the benchmark, parsing ~40 box colliders took ~0.2 ms.
- **Bake cost depends on the area and `cell_size`.** Measured:

  | Bake | Time |
  |---|---|
  | 256 m map, `cell_size` 0.25 | ~175–195 ms |
  | 256 m map, `cell_size` 0.5 | ~40–45 ms |
  | 64 m chunk (`filter_baking_aabb`) | ~10 ms |

  - Chunking is the documented way to keep runtime rebakes local. Chunks use `filter_baking_aabb` + `border_size` so their edges line up ([Using NavigationMeshes → "Baking navigation mesh chunks for large worlds"](https://github.com/godotengine/godot-docs/blob/4.8/tutorials/navigation/navigation_using_navigationmeshes.rst); demo: [`3d/navigation_mesh_chunks`](https://github.com/godotengine/godot-demo-projects/tree/master/3d/navigation_mesh_chunks)).
- **A rebake changes the map, and every agent re-paths in the same frame.** This is the main hitch risk for Structure placement.
  - `NavigationAgent3D` re-queries when `agent_is_map_changed()` is true ([`navigation_agent_3d.cpp` L819–L852](https://github.com/godotengine/godot/blob/4.8-stable/scene/3d/navigation/navigation_agent_3d.cpp#L819-L852)), and that flag flips for every agent when the map's iteration id changes ([`nav_agent_3d.cpp` L115](https://github.com/godotengine/godot/blob/4.8-stable/modules/navigation_3d/nav_agent_3d.cpp#L115-L123)).
  - Measured: **150 re-paths in one frame**, in a frame of 8.5–11.5 ms (300 Units: ~20.6 ms). That frame is roughly ~5 ms of path queries (measured separately: 150× `map_get_path`) plus map sync and the normal ~2 ms frame.
  - **Chunking does not prevent this burst.** The iteration id belongs to the whole map, so rebaking any chunk triggers it.
  - The docs advise splitting agents into update groups so they do not all query in the same frame. `NavigationAgent3D` gives no control over the map-changed re-path, so staggering it requires the raw-RID option in the Answer.
- **`NavigationObstacle3D` with `affect_navigation_mesh` still needs a rebake.** It only discards source geometry during baking. On its own it does nothing to an existing navmesh ([`NavigationObstacle3D.xml`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/NavigationObstacle3D.xml), [Using NavigationObstacles](https://github.com/godotengine/godot-docs/blob/4.8/tutorials/navigation/navigation_using_navigationobstacles.rst)).
- **Static avoidance obstacles are cheap to add rarely but bad to move.** They "can not change their position. They can only be warped to a new position and rebuilt from scratch". In 4.8 the avoidance world still rebuilds the *whole* static-obstacle tree whenever any obstacle is dirty. `_update_rvo_simulation` calls `_update_rvo_obstacles_tree_2d` on `obstacles_dirty` ([`nav_map_3d.cpp` L485–L563, L586–L589](https://github.com/godotengine/godot/blob/4.8-stable/modules/navigation_3d/nav_map_3d.cpp#L485-L589)). This was first flagged as a known issue in [PR #69988](https://github.com/godotengine/godot/pull/69988).
  - That is fine for Structures, which are placed rarely and never move.
  - They work only for agents using 2D avoidance.
  - If one is warped on top of Units, those Units can get stuck. Place the obstacle only once the footprint is clear, or push Units out first.
- **Known engine bug (open), reproduced on 4.8-stable: [#125820](https://github.com/godotengine/godot/issues/125820).**
  - **Symptom:** a navmesh assigned to a region 1–3 physics frames after it enters the tree, or while a previous async region iteration is still running, is silently lost.
  - **Trigger in our flow:** the async-bake callback "tends to land inside that window".
  - **Reproduction here:** baking one frame after `add_child` gave a map that never returned a path. With `navigation/world/region_use_async_iterations=false`, every case worked.
  - **Mitigations:**
    - Set that project setting to `false`, or
    - after each rebake, verify the map actually changed (wait for `NavigationServer3D.map_changed` and check a known probe path), and re-assign or re-bake if it did not.

### 3. Unit-vs-Unit avoidance (RVO)

- **Avoidance runs in C++ and in parallel.**
  - It uses the RVO2 library with KD-trees, and per-agent steps run as a `WorkerThreadPool` group task. Settings: `navigation/avoidance/thread_model/avoidance_use_multiple_threads`, default `true`.
  - Sources: [`nav_map_3d.cpp` L586–L640](https://github.com/godotengine/godot/blob/4.8-stable/modules/navigation_3d/nav_map_3d.cpp#L586-L640), [`ProjectSettings.xml`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/ProjectSettings.xml).
  - Measured: at 150 agents the extra cost of avoidance was **within run-to-run noise (≤ ~0.6 ms/frame)**. Per run, A minus B was +0.56, +0.39 and −0.16 ms.
- **Avoidance knows nothing about the navmesh or physics.** "Using the modified velocity directly may move an agent outside of the traversable area" ([`NavigationServer3D.xml`](https://github.com/godotengine/godot/blob/4.8-stable/doc/classes/NavigationServer3D.xml)). "Avoidance does not affect the pathfinding" ([Using NavigationAgents](https://github.com/godotengine/godot-docs/blob/4.8/tutorials/navigation/navigation_using_navigationagents.rst)).
  - This is why Structures also need static avoidance obstacles (§2), and why Units should still move with `move_and_slide` or be clamped to the navmesh.
- **Tuning knobs**, all on `NavigationAgent3D` (same doc page):
  - `neighbor_distance` (default **50.0**) and `max_neighbors` (default 10) set the cost. "A lower value reduces processing cost."
  - `time_horizon_agents` and `time_horizon_obstacles` set how far ahead agents predict.
  - `avoidance_layers` and `avoidance_mask` filter which agents avoid each other.
  - `avoidance_priority` lets important Units, such as harvesters, ignore lower-priority ones.
- **Documented failure modes:**
  - RVO assumes natural passing sides. Agents meeting head-on with exactly opposite velocities can fail (Using NavigationAgents).
  - Agents can get stuck in an endless loop "when the target position is occupied by another avoidance agent or obstacle that the pathfinding is not aware of" ([PR #69988](https://github.com/godotengine/godot/pull/69988), reported for 4.1 and not re-verified on 4.8).
  - This is why Units in a group need distinct target slots (§4).
- **`NavigationAgent3D` requires a `target_position` even when used only for avoidance.** Without one, `safe_velocity` is always zero (Using NavigationAgents).

### 4. Group movement and formations (design inference, not an engine feature)

Godot has no group, formation or flocking navigation. The closest proposal is [godot-proposals#2380](https://github.com/godotengine/godot-proposals/issues/2380), which is still open. Suggested design, built from the facts above:

- **Planning.** On a move order:
  1. Compute a formation layout at the destination, such as a box or line oriented along the approach direction.
  2. Snap each slot with `map_get_closest_point`.
  3. Give each Unit a **unique** slot as its `target_position`. Unique slots avoid the occupied-target loop.
- **Path queries.** 150 slot targets cost ~5 ms of queries if they all start in one frame. Issue them over a few frames (e.g. 30 per frame).
  - Alternative: query one leader path and have followers steer to `leader_path_point + rotated_offset`. This needs only 1 query per group but more custom steering.
- **Per-frame movement.** Use RVO `safe_velocity` for local separation. Give leaders or harvesters a higher `avoidance_priority`.
- **Arrival.** Set `target_desired_distance` generously, and stop Units that are blocked near their slot instead of letting them re-path forever.
- **Shoving idle Units out of the way** is custom RTS behaviour and is not provided by RVO.

### 5. Performance limits in GDScript

- **Do the heavy work in C++ and keep GDScript thin.** The docs describe GDScript as designed for ease of use rather than raw speed, and recommend moving hot loops to C++ or C# ([CPU optimization → Languages](https://github.com/godotengine/godot-docs/blob/4.8/tutorials/performance/cpu_optimization.rst)). Engine-side (C++) work: path search, navmesh baking, RVO. GDScript side: per-Unit `_physics_process` plus one callback.
  - The measured GDScript flow field (≈20 ms for one 256×256 field) shows what happens when grid algorithms are written in GDScript.
- **Physics, not navigation, is the largest steady cost.**
  - 150 avoiding `CharacterBody3D` Units using `move_and_slide` (run A): 1.6–2.2 ms/frame.
  - The same Units as `Node3D`s moved directly (run C): ~0.6 ms/frame.
  - So the physics share is roughly 1.0–1.5 ms/frame.
  - Real maps with complex collision make this worse: [#93184](https://github.com/godotengine/godot/issues/93184) reports "terrible performance" with 60+ `CharacterBody3D`s in a complex level.
  - Options:
    - Keep Unit collision shapes simple.
    - Optionally exclude Unit-vs-Unit physics collision and let RVO separate Units. This is a behaviour choice: run A2 measured no speedup from it.
    - Consider Jolt, which the ProjectSettings doc says "is generally faster" than the default GodotPhysics3D.
    - For ground Units on a heightmap, move them kinematically with a height lookup instead of `move_and_slide`.
- **Do not re-query every frame.**
  - Set `target_position` only when an order changes, not every frame (e.g. when chasing a moving enemy).
  - Avoid `is_target_reachable()` checks in a loop. Each one is equivalent to a path query ([Optimizing Navigation Performance](https://github.com/godotengine/godot-docs/blob/4.8/tutorials/navigation/navigation_optimizing_performance.rst)).

## Benchmark (Godot 4.8 headless)

**Setup.**

- Machine: Intel i9-13980HX (32 threads), Linux.
- Command: `godot --headless --fixed-fps 60`.
- Frame time is the wall time between consecutive `physics_frame` signals, so it covers physics, navigation sync, avoidance and scripts, with no rendering.
- Results are the range over 3 runs.

**Map.**

- 256×256 m flat box floor plus 40 box Structures (8×8×5 m).
- Navmesh: `agent_radius` 0.75, `cell_size` 0.25, parsing `STATIC_COLLIDERS`.
- Units wander between random reachable points.

| Measurement | Result |
|---|---|
| Full-map navmesh bake, sync (cell 0.25 / 0.5) | 172–194 ms / 40–46 ms, 700 / 557 polys |
| 64 m chunk bake (`filter_baking_aabb`) | 9.5–11.5 ms |
| Source-geometry parse (41 box colliders) | 0.1–0.2 ms |
| 150× `map_get_path` (avg 22 points) | 4.7–5.9 ms |
| **A:** 150 `CharacterBody3D` + `move_and_slide` + RVO | avg 1.6–2.2 ms, p95 2.7–3.1 ms |
| **A2:** as A, Units not colliding with each other | avg 2.1–2.3 ms |
| **B:** as A, avoidance off | avg 1.3–1.7 ms |
| **C:** `Node3D` moved directly + RVO | avg 0.56–0.66 ms |
| Structure placed during A: `bake_navigation_mesh(true)` call on main thread | 0.4–0.5 ms |
| …async bake completes | 330–425 ms wall (off-thread) |
| …new Structure visible to path queries | 3 frames after `bake_finished` |
| …worst frame in the next 3 s (coincides with the 150-agent re-path burst; includes map sync) | **8.5–11.5 ms** |
| 300 Units, same scenario: steady (A) / worst frame after rebake | 3.2 ms / 20.6 ms (single run) |
| `AStarGrid2D` 256×256: `update()` + fill 40 Structures | ~1.5 ms |
| 150× `AStarGrid2D.get_id_path` (`jumping` off / on) | 77–97 ms / 172–189 ms |
| `AStarGrid2D.fill_solid_region` 10×10 (new Structure) | 0.001 ms |
| GDScript flow field 256×256 (BFS integration + direction pass) | 14.5–17.5 ms + 5.3–5.8 ms |

**Caveats.**

- A fast desktop CPU with no rendering. *My estimate, not measured:* mid-range hardware is likely 2–3x slower, which would push the re-path frame to ~20–30 ms (a dropped frame at 60 fps). Re-measure on target hardware.
- Flat map with box colliders. Terrain and complex colliders raise both physics and bake cost.

<details>
<summary>Benchmark script (run: <code>godot --headless --fixed-fps 60 --path &lt;dir&gt; -s main.gd [-- n=300]</code>)</summary>

The directory needs only a `project.godot` containing `config_version=5`. `unit_node.gd` is `unit_body.gd` with `extends Node3D` plus `var velocity := Vector3.ZERO`, and with `move_and_slide()` replaced by `global_position += velocity * get_physics_process_delta_time()`.

`main.gd`
```gdscript
extends SceneTree
func _initialize() -> void:
	var w := Node3D.new()
	w.set_script(load("res://world.gd"))
	root.add_child(w)
```

`unit_body.gd`
```gdscript
extends CharacterBody3D
var agent: NavigationAgent3D
var speed := 6.0
var avoid := true
var world

func setup(w, target: Vector3, avoid_on: bool) -> void:
	world = w
	avoid = avoid_on
	agent = NavigationAgent3D.new()
	agent.radius = 0.6
	agent.max_speed = speed
	agent.avoidance_enabled = avoid_on
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = 1.5
	add_child(agent)
	agent.path_changed.connect(world.on_path_changed)
	if avoid_on:
		agent.velocity_computed.connect(_on_vel)
	agent.target_position = target

func _physics_process(_delta: float) -> void:
	if agent.is_navigation_finished():
		agent.target_position = world.random_point()
		return
	var next := agent.get_next_path_position()
	var v := next - global_position
	v.y = 0.0
	v = v.normalized() * speed
	if avoid:
		agent.velocity = v
	else:
		_on_vel(v)

func _on_vel(v: Vector3) -> void:
	velocity = v
	move_and_slide()
```

`world.gd`
```gdscript
extends Node3D
const MAP := 256.0
var N := 150
var region: NavigationRegion3D
var map_rid: RID
var rng := RandomNumberGenerator.new()
var repaths := 0
var units: Array = []
var structures: Array[Rect2] = []

func on_path_changed() -> void:
	repaths += 1

func path_len(a: Vector3, b: Vector3) -> float:
	var pp := NavigationServer3D.map_get_path(map_rid, a, b, true)
	var L := 0.0
	for i in range(1, pp.size()): L += pp[i].distance_to(pp[i - 1])
	return L

func random_point() -> Vector3:
	var p := Vector3(rng.randf_range(4, MAP - 4), 0, rng.randf_range(4, MAP - 4))
	return NavigationServer3D.map_get_closest_point(map_rid, p)

func add_box(parent: Node, pos: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.position = pos
	parent.add_child(sb)

func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func measure(n: int) -> Dictionary:
	var times := PackedInt64Array()
	await get_tree().physics_frame
	var last := Time.get_ticks_usec()
	for i in n:
		await get_tree().physics_frame
		var now := Time.get_ticks_usec()
		times.append(now - last)
		last = now
	var arr := Array(times)
	arr.sort()
	var s := 0
	for t in arr: s += t
	return {"avg_ms": snappedf(s / float(n) / 1000.0, 0.01), "p95_ms": snappedf(arr[int(n * 0.95)] / 1000.0, 0.01), "max_ms": snappedf(arr[-1] / 1000.0, 0.01)}

func spawn(script_path: String, avoid_on: bool) -> void:
	for u in units: u.queue_free()
	units.clear()
	await wait_frames(2)
	var scr = load(script_path)
	for i in N:
		var u
		if script_path.ends_with("unit_body.gd"):
			u = CharacterBody3D.new()
			var cs := CollisionShape3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.5
			cs.shape = cap
			cs.position.y = 1.0
			u.add_child(cs)
			u.collision_layer = 2
			u.collision_mask = 3
		else:
			u = Node3D.new()
		u.set_script(scr)
		add_child(u)
		u.global_position = random_point()
		u.setup(self, random_point(), avoid_on)
		units.append(u)
	await wait_frames(60)

func _ready() -> void:
	rng.seed = 42
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="): N = int(a.substr(2))
	print("N=", N, " region_use_async_iterations=", ProjectSettings.get_setting("navigation/world/region_use_async_iterations"))
	map_rid = get_world_3d().navigation_map
	print("cpu=", OS.get_processor_name(), " cores=", OS.get_processor_count(), " godot=", Engine.get_version_info().string)
	region = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.agent_radius = 0.75
	region.navigation_mesh = nm
	add_child(region)
	add_box(region, Vector3(MAP / 2, -0.5, MAP / 2), Vector3(MAP, 1, MAP))
	for i in 40:
		var c := Vector3(rng.randf_range(20, MAP - 20), 2.5, rng.randf_range(20, MAP - 20))
		add_box(region, c, Vector3(8, 5, 8))
		structures.append(Rect2(c.x - 4, c.z - 4, 8, 8))

	# --- Bake costs (sync, main thread) ---
	var t := Time.get_ticks_usec()
	region.bake_navigation_mesh(false)
	print("sync bake full 256x256 cell0.25: %.1f ms, polys=%d" % [(Time.get_ticks_usec() - t) / 1000.0, nm.get_polygon_count()])
	# parse vs bake split, and cell size / chunk variants
	for cfg in [[0.25, AABB()], [0.5, AABB()], [0.25, AABB(Vector3(96, -2, 96), Vector3(64, 10, 64))]]:
		var m2 := NavigationMesh.new()
		m2.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		m2.agent_radius = 0.75
		m2.cell_size = cfg[0]
		m2.filter_baking_aabb = cfg[1]
		var src := NavigationMeshSourceGeometryData3D.new()
		t = Time.get_ticks_usec()
		NavigationServer3D.parse_source_geometry_data(m2, src, region)
		var tp := Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		NavigationServer3D.bake_from_source_geometry_data(m2, src)
		print("  cell=%.2f chunk=%s parse=%.1f ms bake=%.1f ms polys=%d" % [cfg[0], str(cfg[1].size != Vector3.ZERO), tp / 1000.0, (Time.get_ticks_usec() - t) / 1000.0, m2.get_polygon_count()])
	var waited := 0
	var tw := Time.get_ticks_usec()
	while NavigationServer3D.map_get_path(map_rid, Vector3(5, 0, 5), Vector3(250, 0, 250), true).is_empty():
		await get_tree().physics_frame
		waited += 1
		if waited > 2000: print("MAP NEVER SYNCED"); get_tree().quit(); return
	print("map usable after %d frames, %.1f ms wall" % [waited, (Time.get_ticks_usec() - tw) / 1000.0])

	# --- Raw path queries ---
	var qp := []
	for i in N: qp.append([random_point(), random_point()])
	t = Time.get_ticks_usec()
	var tot := 0
	for p in qp:
		tot += NavigationServer3D.map_get_path(map_rid, p[0], p[1], true).size()
	print("150x map_get_path: %.2f ms, avg path pts=%.1f" % [(Time.get_ticks_usec() - t) / 1000.0, tot / float(N)])

	# --- Baseline, no units ---
	print("baseline no units: ", await measure(120))
	# --- A: CharacterBody3D + move_and_slide + avoidance ---
	await spawn("res://unit_body.gd", true)
	repaths = 0
	print("A body+move_and_slide+avoidance: ", await measure(300), " repaths/frame=", repaths / 301.0)
	for u in units: u.collision_mask = 1
	repaths = 0
	print("A2 same, units do not collide with each other: ", await measure(300), " repaths/frame=", repaths / 301.0)
	for u in units: u.collision_mask = 3
	# --- Rebake during A: place a Structure ---
	repaths = 0
	add_box(region, Vector3(128, 2.5, 128), Vector3(10, 5, 10))
	var finished := [false]
	region.bake_finished.connect(func(): finished[0] = true, CONNECT_ONE_SHOT)
	t = Time.get_ticks_usec()
	region.bake_navigation_mesh(true)
	print("  async rebake call (main thread): %.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var frames := 0
	var t0 := Time.get_ticks_usec()
	while not finished[0]:
		await get_tree().physics_frame
		frames += 1
	print("  async rebake done after %d frames, %.1f ms wall" % [frames, (Time.get_ticks_usec() - t0) / 1000.0])
	var tc := Time.get_ticks_usec()
	var carved := false
	var fr := 0
	var frame_t := PackedInt64Array()
	var frame_r := PackedInt32Array()
	var last := Time.get_ticks_usec()
	while Time.get_ticks_usec() - tc < 3000000:
		repaths = 0
		await get_tree().physics_frame
		var now := Time.get_ticks_usec()
		frame_t.append(now - last); frame_r.append(repaths); last = now
		fr += 1
		if not carved and path_len(Vector3(119, 0, 128), Vector3(137, 0, 128)) > 18.5:
			carved = true
			print("  new Structure visible in map %.1f ms (%d frames) after bake_finished" % [(now - tc) / 1000.0, fr])
	if not carved: print("  new Structure NOT visible in map within 3 s (lost update?)")
	var mx := 0; var mxr := 0
	for i in frame_t.size():
		if frame_t[i] > mx: mx = frame_t[i]
		if frame_r[i] > mxr: mxr = frame_r[i]
	print("  max frame in 3 s window: %.2f ms, max repaths in one frame: %d" % [mx / 1000.0, mxr])
	# --- B: no avoidance ---
	await spawn("res://unit_body.gd", false)
	repaths = 0
	print("B body+move_and_slide, no avoidance: ", await measure(300), " repaths/frame=", repaths / 301.0)
	# --- C: direct integration + avoidance ---
	await spawn("res://unit_node.gd", true)
	repaths = 0
	print("C Node3D direct move + avoidance: ", await measure(300), " repaths/frame=", repaths / 301.0)
	for u in units: u.queue_free()
	units.clear()

	# --- AStarGrid2D on 256x256 1m cells ---
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, 256, 256)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	t = Time.get_ticks_usec()
	g.update()
	for r in structures:
		g.fill_solid_region(Rect2i(int(r.position.x), int(r.position.y), 8, 8))
	print("AStarGrid2D update+fill: %.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var pairs := []
	while pairs.size() < N:
		var a := Vector2i(rng.randi_range(0, 255), rng.randi_range(0, 255))
		var b := Vector2i(rng.randi_range(0, 255), rng.randi_range(0, 255))
		if not g.is_point_solid(a) and not g.is_point_solid(b): pairs.append([a, b])
	for jump in [false, true]:
		g.jumping_enabled = jump
		t = Time.get_ticks_usec()
		for p in pairs: g.get_id_path(p[0], p[1])
		print("150x AStarGrid2D.get_id_path jumping=%s: %.2f ms" % [jump, (Time.get_ticks_usec() - t) / 1000.0])
	t = Time.get_ticks_usec()
	g.fill_solid_region(Rect2i(120, 120, 10, 10))
	print("AStarGrid2D fill_solid_region 10x10 (new Structure): %.3f ms" % ((Time.get_ticks_usec() - t) / 1000.0))

	# --- GDScript flow field (BFS integration + direction pass) 256x256 ---
	var W := 256
	var solid := PackedByteArray(); solid.resize(W * W)
	for r in structures:
		for y in range(int(r.position.y), int(r.position.y) + 8):
			for x in range(int(r.position.x), int(r.position.x) + 8):
				solid[y * W + x] = 1
	t = Time.get_ticks_usec()
	var cost := PackedInt32Array(); cost.resize(W * W); cost.fill(0x7fffffff)
	var q := PackedInt32Array(); q.resize(W * W)
	var head := 0; var tail := 0
	var goal := 5 * W + 5
	cost[goal] = 0; q[tail] = goal; tail += 1
	while head < tail:
		var c := q[head]; head += 1
		var cx := c % W; var cy := c / W
		var nc := cost[c] + 1
		if cx > 0 and solid[c - 1] == 0 and cost[c - 1] > nc: cost[c - 1] = nc; q[tail] = c - 1; tail += 1
		if cx < W - 1 and solid[c + 1] == 0 and cost[c + 1] > nc: cost[c + 1] = nc; q[tail] = c + 1; tail += 1
		if cy > 0 and solid[c - W] == 0 and cost[c - W] > nc: cost[c - W] = nc; q[tail] = c - W; tail += 1
		if cy < W - 1 and solid[c + W] == 0 and cost[c + W] > nc: cost[c + W] = nc; q[tail] = c + W; tail += 1
	var t_int := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	var dir := PackedByteArray(); dir.resize(W * W)
	for y in range(1, W - 1):
		for x in range(1, W - 1):
			var i := y * W + x
			var best := cost[i]; var bd := 0
			if cost[i - 1] < best: best = cost[i - 1]; bd = 1
			if cost[i + 1] < best: best = cost[i + 1]; bd = 2
			if cost[i - W] < best: best = cost[i - W]; bd = 3
			if cost[i + W] < best: best = cost[i + W]; bd = 4
			dir[i] = bd
	print("GDScript flow field 256x256: integration(BFS)=%.1f ms, direction pass=%.1f ms" % [t_int / 1000.0, (Time.get_ticks_usec() - t) / 1000.0])
	get_tree().quit()
```

</details>

## Open questions for implementation

- **Unit size classes.** How many does the roster need? Each class needs its own navigation map and bake.
- **Map size and terrain.** Is the map flat or a heightmap? This decides `cell_size` and chunk size, and whether Units can drop `move_and_slide`.
- **Bug #125820.** Re-check it on the next 4.8.x patch before relying on `region_use_async_iterations=true`.
