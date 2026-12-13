# Research: how to make terrain and the map in Godot 4.8

Ticket: #7 (part of the wayfinder map, #1). Researched 2026-12-13 against the Godot 4.8 docs, the Terrain3D repo and docs, and a headless check with the local `godot` 4.8.stable.official.6b1d9928d.

**Question.** What is the most practical way to build one 3D RTS map in Godot 4.8 with placeholder art? The options are a flat or heightmapped MeshInstance3D, a GridMap, or a terrain addon such as Terrain3D. The criteria are authoring effort, navmesh baking, placement-grid alignment for Structures, a fog-of-war overlay and minimap rendering.

## Recommendation

Build a **flat MeshInstance3D ground** (a PlaneMesh) with a **StaticBody3D box collider**. Put impassable features (cliffs, rocks, water edges) on top as separate simple meshes, each with its own collider. Then:

- **Navmesh.** One NavigationRegion3D bakes from **colliders only** (`PARSED_GEOMETRY_STATIC_COLLIDERS`).
- **Structures.** Each Structure carries a `NavigationObstacle3D` with `affect_navigation_mesh` and `carve_navigation_mesh` turned on. Placing a Structure starts an **async rebake**.
- **Placement grid.** Snapping is done in code: `floor(pos / cell) * cell`. No grid node is needed.
- **Fog of war.** A coarse visibility grid is written into a small `ImageTexture`. The ground shader samples it through a `global uniform sampler2D`; a transparent overlay plane is the fallback.
- **Minimap.** An orthographic Camera3D in a SubViewport captures the ground once (`UPDATE_ONCE`). Entity dots are drawn in 2D on top.

Leave out heightmaps and Terrain3D for v1. Terrain3D does support Godot 4.8, but it does not pay off on one small placeholder map, and it adds its own navmesh baker, navigation painting and a custom shader to the work. A heightmap can be added later if flat ground feels too bare, because everything above only depends on "ground has a collider".

## Comparison

| Criterion | Flat (or heightmapped) MeshInstance3D | GridMap | Terrain3D addon |
|---|---|---|---|
| **Authoring effort** | Lowest. A PlaneMesh plus a box collider; features are plain scenes dropped on top. A heightmap adds an image and a `HeightMapShape3D` with `update_map_data_from_image()` [5]. | Medium. You build a MeshLibrary scene, export it, and assign it; "Materials set on the node will be ignored" [3]. Well suited to blocky tiles, not smooth ground. | Highest setup: a GDExtension install plus a sculpting and painting workflow [8][9]. Fastest once you want large, sculpted, textured terrain, which v1 does not need. |
| **Navmesh baking** | A built-in NavigationRegion3D bake works. Parsing colliders avoids the GPU readback stall; the headless check reproduced that warning for a visual PlaneMesh (Appendix). Flat: about 44 ms bake for 128 m. Heightmap: about 372 ms. | Works: GridMap is parsed as a mesh instance [2], and MeshLibrary items can carry their own NavigationMesh with `bake_navigation` [3][4]. The cell size must match the navigation map [3]. | The standard Bake button **does not** work. You must use Terrain3D's own baker, and "By default, all terrain is un-navigable"; navigable areas have to be painted [10]. Runtime baking needs its example script [10]. |
| **Placement grid for Structures** | Trivial on flat ground: snap in code. A heightmap creates a flat-pad problem (a Structure footprint on a slope needs levelling or a slope check). | Built in: `local_to_map` and `map_to_local` [4], confirmed headless (Appendix). Not decisive, because snapping on a flat plane is one line. | Must handle sloped ground the same way as a heightmap; a flat pad is your job. |
| **Fog-of-war overlay** | Easy. You own the ground shader, so a `global uniform sampler2D` fog texture works [6] (the `GLOBAL_VAR_TYPE_SAMPLER2D` global was confirmed headless). Or use a transparent overlay plane. | Same as flat, but every MeshLibrary material must sample the fog texture, or you use an overlay plane. | You must edit Terrain3D's generated or custom shader, or use an overlay that follows the terrain height. Decals are not an answer on the Compatibility renderer [7]. |
| **Minimap rendering** | A SubViewport with an orthographic Camera3D, sharing the World3D and rendering once [11]. | Same. | Same; it works with any ground. |
| **Godot 4.8 compatibility** | Core engine. | Core engine. | Yes: v1.1.0 (2026-10-30) "Supports Godot 4.5-4.8+" [8]. Not installed or tested locally. |

## Details per criterion

### Navmesh baking (built-in NavigationServer3D)

- `NavigationMesh.geometry_parsed_geometry_type` can parse "MeshInstance3D, CSGShape3D, and GridMap nodes" (mesh instances), "StaticBody3D colliders", or both. The default is both [2].
- For runtime rebakes, use colliders: "Nodes that hold meshes need to request the data from the RenderingServer stalling the rendering in the process", and "For runtime (re)baking prefer using physics shapes as parsed source geometry" [1]. Godot 4.8 prints this warning when it parses a visual PlaneMesh (Appendix).
- `cell_size` "should match the navigation map size". A too-small cell "has the potential to freeze the game or even crash" [1]. The default `cell_size` is 0.25 [2].
- Baking can run without blocking the main thread: `bake_from_source_geometry_data_async()` "bakes the navigation mesh deferred with threads, not blocking the main thread", and `NavigationRegion3D.bake_navigation_mesh(on_thread)` is the region-level form [1].
- **Structures change the navmesh only through a rebake.** `NavigationObstacle3D.affect_navigation_mesh` works "if enabled and parsed in a navigation mesh baking process". With `carve_navigation_mesh`, "the obstacle vertices will carve into the baked navigation mesh" and are "unaffected by additional offsets (e.g. agent radius)" [12]. The headless check showed the carve working (2 polygons became 24). A synchronous rebake of a 128 m map took about 44 ms, which drops frames at 60 FPS. So placing a Structure should start an **async** rebake.
- How Units actually path and steer (navmesh agents, flow fields and so on) belongs to #6. This note only says that the ground and Structures feed a navmesh cleanly.

### Placement grid for Structures

On flat ground the grid is pure data: snap the cursor position with `floor(pos / cell) * cell` and keep an occupancy array per cell. GridMap's `local_to_map` and `map_to_local` do the same thing [4]. They give no deciding advantage unless the map is also authored in GridMap tiles.

### Fog of war

- The game-side part is a coarse visibility grid (for example 1 cell per 2 m), updated from Unit and Structure sight ranges. Hiding enemy Entities is visibility logic, not terrain; it belongs with the simulation (#9), not here.
- Rendering: write the grid into a small `ImageTexture` and expose it as a global shader uniform. Global uniforms "are especially useful for environmental effects that affect many objects in a scene" and are set with `RenderingServer.global_shader_parameter_set` [6]. Godot 4.8 accepts a `GLOBAL_VAR_TYPE_SAMPLER2D` global (Appendix), so the ground shader and any feature shader can darken by `texture(fog_tex, world_xz / map_size)`.
- Renderer-independent fallback: a transparent plane just above the ground, textured with the same fog texture.
- Avoid Decals for fog: "Decals are only supported in the Forward+ and Mobile rendering methods, not Compatibility", and on Mobile "only 8 decals can be displayed on each mesh resource" [7].

### Minimap

- Put a SubViewport with its own top-down orthographic Camera3D in the scene. New Viewports "use the same [World3D] as their parent Viewport" by default, so the SubViewport sees the map without duplicating it [11].
- Set `update_mode` to Once: "Once will re-render the next frame and change to Never afterwards" [11]. The static ground is captured once, at no ongoing cost. Draw Unit and Structure dots, the fog and the camera frustum in 2D over that texture each frame.
- Minimap layout and placement on the HUD is listed as "not yet specified" on #1 and is out of scope here.

### Terrain3D (why not for v1)

- It is current and compatible. Terrain3D v1.1.0 (released 2026-10-30) "brings support for Godot 4.8" and "Supports Godot 4.5-4.8+" on Windows, Linux and macOS [8]. It is "Written in C++ as a GDExtension addon" [9], so a binary dependency enters the repo.
- Navmesh: "Only use the Terrain3D baker". Terrain is non-navigable until painted, and baking "can take a long time to complete" [10]. That is a second baking pipeline to keep beside the Structure-carving rebake.
- Its value (sculpting, texture painting, large worlds, LOD) goes unused on one small placeholder map.

## Sources

1. Godot 4.8 docs, "Using navigation meshes": https://docs.godotengine.org/en/stable/tutorials/navigation/navigation_using_navigationmeshes.html
2. Godot 4.8 class reference, `NavigationMesh`: https://docs.godotengine.org/en/stable/classes/class_navigationmesh.html
3. Godot 4.8 docs, "Using GridMaps": https://docs.godotengine.org/en/stable/tutorials/3d/using_gridmaps.html
4. Godot 4.8 class reference, `GridMap`: https://docs.godotengine.org/en/stable/classes/class_gridmap.html
5. Godot 4.8 class reference, `HeightMapShape3D`: https://docs.godotengine.org/en/stable/classes/class_heightmapshape3d.html
6. Godot 4.8 docs, "Shading language" (global and per-instance uniforms): https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/shading_language.html
7. Godot 4.8 class reference, `Decal`: https://docs.godotengine.org/en/stable/classes/class_decal.html
8. Terrain3D v1.1.0 release notes: https://github.com/TokisanGames/Terrain3D/releases/tag/v1.1.0-stable
9. Terrain3D repository README: https://github.com/TokisanGames/Terrain3D
10. Terrain3D 1.1 docs, "Navigation": https://terrain3d.readthedocs.io/en/1.1/docs/navigation.html
11. Godot 4.8 docs, "Using Viewports": https://docs.godotengine.org/en/stable/tutorials/rendering/viewports.html
12. Godot 4.8 class reference, `NavigationObstacle3D`: https://docs.godotengine.org/en/stable/classes/class_navigationobstacle3d.html

## Appendix: headless check (Godot 4.8.stable)

These are single runs on one dev machine with `--headless` (dummy renderer). The timings show orders of magnitude, not benchmarks. Settings: `cell_size` 0.25, `cell_height` 0.25, `agent_radius` 0.5, synchronous `parse_source_geometry_data` plus `bake_from_source_geometry_data`, each on its own root node.

| Case | Parse | Bake | Result |
|---|---|---|---|
| Flat 128x128 m, StaticBody3D + BoxShape3D (colliders) | 0.0 ms | 53.3 ms | 2 polygons |
| Same + one 8x8 m carving `NavigationObstacle3D` | 0.0 ms | 43.8 ms | 24 polygons (carved) |
| `HeightMapShape3D` 129x129, sine hills of ±2 m (colliders) | 2.0 ms | 372.3 ms | 219 polygons |
| Visual PlaneMesh 128x128 m (mesh instances) | 0.2 ms | 44.1 ms | 2 polygons, **plus the RenderingServer stall warning** |
| GridMap, 64x64 cells of 2 m (mesh instances) | 7.2 ms | 62.2 ms | 2 polygons |

Other output:

```
WARNING: Source geometry parsing for navigation mesh baking had to parse RenderingServer meshes at runtime.
    This poses a significant performance issues as visual meshes store geometry data on the GPU and transferring this data back to the CPU blocks the rendering.
    For runtime (re)baking navigation meshes use and parse collision shapes as source geometry or create geometry data procedurally in scripts.
GridMap cells used: 4096 local_to_map(3.1,0,-0.9)=(1, 0, -1) map_to_local(1,0,0)=(3.0, 0.1, 1.0)
GLOBAL_VAR_TYPE_SAMPLER2D=24   (global_shader_parameter_add("fog_tex", SAMPLER2D, ImageTexture) succeeded)
ClassDB has Terrain3D: false   (not installed; compatibility taken from release notes only)
Engine: 4.8-stable (official)
```

Script used (a `SceneTree` script run with `godot --headless --path <tmp project> -s test.gd`; the work runs in the first `_process` so the nodes are inside the tree):

```gdscript
extends SceneTree

func bake(root: Node3D, label: String, geom_type: int) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.geometry_parsed_geometry_type = geom_type
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print(label, " polys=", nm.get_polygon_count())
	return nm

# run() on the first _process frame:
#  A) StaticBody3D + BoxShape3D(128,1,128): bake with PARSED_GEOMETRY_STATIC_COLLIDERS
#  A') add NavigationObstacle3D (affect_navigation_mesh = true, carve_navigation_mesh = true,
#      8x8 square vertices, height 3): rebake
#  B) StaticBody3D + HeightMapShape3D from a 129x129 FORMAT_RF Image
#     via update_map_data_from_image(img, 0, 1): STATIC_COLLIDERS
#  C) MeshInstance3D + PlaneMesh(128x128, 63 subdivisions): PARSED_GEOMETRY_MESH_INSTANCES
#  D) GridMap, MeshLibrary item = BoxMesh(2,0.2,2), cell_size (2,0.2,2), 64x64 cells: MESH_INSTANCES
```
