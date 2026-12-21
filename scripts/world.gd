extends Node3D
## Builds Salt Landing: sky, light, terrain, sea, jungle, camp, stepwell, trails, gates and shrines.
## Also shows other players, shots, flares and loot; creatures.gd runs the animals, bandits and Guardians.

const NATURE := "res://assets/nature/"
const DUNGEON := "res://assets/dungeon/"
const SURVIVAL := "res://assets/survival/"

var env: Environment
var sky_mat: ShaderMaterial
var night := 0.0           # 0 in daylight, 1 in full night (creatures and HUD read this)
var sun: DirectionalLight3D
var player: Node3D
var avatars := {}                 # peer id -> Avatar
var gates := {}                   # i -> {door: Node3D, body: StaticBody3D}
var creatures: Node3D
var chapter2: Node3D
var cave: Node3D
var voice: Node
var chapter4: Node3D
var snow: Node3D
var castle: Node3D
var _in_castle := 0.0
var lightning := 0.0         # a flash over the castle (set by the castle, fades by itself)
var castle_fog := 0.03       # thick in the halls, thinner out on the roost so you can see the dragon
var castle_moon := 0.07      # the blood moon's light: faint indoors, stronger in the open courtyard and on the roost
var _base_ambient := Color(-1, 0, 0)
var _in_cave := 0.0
var _in_snow := 0.0
var _snow_fx: CPUParticles3D
var drops := {}                   # drop id -> Node3D
var chest_nodes := {}             # chest key -> Node3D (tinted by state)
var _rng := RandomNumberGenerator.new()
var _variant_cache := {}
var stone_mat: StandardMaterial3D
var sandstone: ShaderMaterial
var wood_mat: StandardMaterial3D
var panel_scene: PackedScene


func _ready() -> void:
    add_to_group("world")
    _rng.seed = 2026
    stone_mat = _textured(Color("#c99d70"), 0.9, 0.35)
    sandstone = ShaderMaterial.new(); sandstone.shader = load("res://shaders/sandstone.gdshader")
    wood_mat = _textured(Color("#7a5a3c"), 0.8, 0.5, Vector3(0.6, 6.0, 0.6))
    panel_scene = load("res://assets/structures/temple_wall/scene.gltf")
    _build_sky()
    _build_terrain()
    _build_sea()
    _build_camp()
    _build_stepwell()
    _build_trails()
    _scatter_nature()
    _build_bandit_camp()
    chapter2 = preload("res://scripts/chapter2.gd").new(); chapter2.name = "Chapter2"; chapter2.world = self; add_child(chapter2)
    cave = preload("res://scripts/cave.gd").new(); cave.name = "Cave"; cave.world = self; add_child(cave)
    chapter4 = preload("res://scripts/chapter4.gd").new(); chapter4.name = "Chapter4"; chapter4.world = self; add_child(chapter4)
    snow = preload("res://scripts/snow.gd").new(); snow.name = "Snow"; snow.world = self; add_child(snow)
    castle = preload("res://scripts/castle.gd").new(); castle.name = "Castle"; castle.world = self; add_child(castle)
    voice = preload("res://scripts/voice.gd").new(); voice.world = self; add_child(voice)
    creatures = preload("res://scripts/creatures.gd").new(); creatures.name = "Creatures"; creatures.world = self; add_child(creatures)
    Net.pose_received.connect(_on_pose)
    Net.shot_fx.connect(func(id, a, b): tracer(a, b, Island.ROLE_COLORS[Net.players.get(id, {"role": 0}).role]))
    Net.roster_changed.connect(_sync_avatars)
    Net.state_changed.connect(_apply_state)
    Net.flare_lit.connect(_on_flare)
    Net.emote_received.connect(func(id, kind): if avatars.has(id): avatars[id].emote(kind))
    Settings.changed.connect(_apply_quality)
    _apply_quality()
    _apply_state()


## A plain colour given surface detail with generated noise (no texture files needed).
func _textured(color: Color, rough: float, bump: float, stretch := Vector3.ONE) -> StandardMaterial3D:
    var m := StandardMaterial3D.new(); m.albedo_color = color; m.roughness = rough
    var noise := FastNoiseLite.new(); noise.noise_type = FastNoiseLite.TYPE_CELLULAR if stretch == Vector3.ONE else FastNoiseLite.TYPE_SIMPLEX; noise.frequency = 0.035
    var tex := NoiseTexture2D.new(); tex.seamless = true; tex.noise = noise; tex.width = 256; tex.height = 256
    var g := Gradient.new(); g.set_color(0, Color(0.72, 0.72, 0.72)); g.set_color(1, Color(1.08, 1.08, 1.08)); tex.color_ramp = g
    var nrm := NoiseTexture2D.new(); nrm.seamless = true; nrm.noise = noise; nrm.as_normal_map = true; nrm.bump_strength = 6.0; nrm.width = 256; nrm.height = 256
    m.albedo_texture = tex; m.normal_enabled = true; m.normal_texture = nrm; m.normal_scale = bump
    m.uv1_triplanar = true; m.uv1_scale = Vector3(0.7, 0.7, 0.7) * stretch
    return m


# ------------------------------------------------------------------ sky, sun, post
func _build_sky() -> void:
    var we := WorldEnvironment.new()
    env = Environment.new()
    var sky := Sky.new()
    sky_mat = ShaderMaterial.new(); sky_mat.shader = load("res://shaders/sky.gdshader")
    sky.sky_material = sky_mat
    sky.process_mode = Sky.PROCESS_MODE_REALTIME
    sky.radiance_size = Sky.RADIANCE_SIZE_64
    env.sky = sky
    env.background_mode = Environment.BG_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 0.9
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.tonemap_mode = Environment.TONE_MAPPER_AGX
    env.tonemap_exposure = 1.05
    env.glow_enabled = true; env.glow_intensity = 0.55; env.glow_bloom = 0.06
    env.fog_enabled = true; env.fog_light_color = Color("#d7d9c8"); env.fog_density = 0.0045; env.fog_sky_affect = 0.25; env.fog_aerial_perspective = 0.35
    env.adjustment_enabled = true; env.adjustment_saturation = 1.12; env.adjustment_contrast = 1.04
    we.environment = env
    add_child(we)
    sun = DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-42, -38, 0)
    sun.light_color = Color("#fff1d6"); sun.light_energy = 1.25
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 140.0
    sun.shadow_blur = 1.2
    add_child(sun)


# ------------------------------------------------------------------ day and night
## Sky, sun or moon, light and fog for the shared clock (Net.day_time: 0 midnight, 0.25 dawn, 0.5 noon, 0.75 dusk).
const DAY := {"top": Color("#3f7fb0"), "horizon": Color("#f2dcb5"), "ground": Color("#4a6a5a"), "fog": Color("#d7d9c8")}
const DUSK := {"top": Color("#3b4f86"), "horizon": Color("#f0a066"), "ground": Color("#3a3f3a"), "fog": Color("#c99a7c")}
const NIGHT := {"top": Color("#060b1c"), "horizon": Color("#1b2440"), "ground": Color("#0b100f"), "fog": Color("#1c2333")}


func _update_daylight() -> void:
    var t: float = Net.day_time
    var elev := sin((t - 0.25) * TAU)            # -1 midnight .. 1 noon
    var day := smoothstep(-0.12, 0.25, elev)       # how much daylight
    var dusk := (1.0 - absf(elev) / 0.3) if absf(elev) < 0.3 else 0.0   # warm light near sunrise/sunset
    night = 1.0 - smoothstep(-0.2, 0.05, elev)
    var pal := {}
    for k in DAY:
        var c: Color = NIGHT[k].lerp(DAY[k], day)
        pal[k] = c.lerp(DUSK[k], dusk * 0.75)
    sky_mat.set_shader_parameter("top_color", pal.top)
    sky_mat.set_shader_parameter("horizon_color", pal.horizon)
    sky_mat.set_shader_parameter("ground_color", pal.ground)
    sky_mat.set_shader_parameter("night", night)
    env.fog_light_color = pal.fog
    env.ambient_light_energy = lerpf(0.32, 0.9, day)
    env.tonemap_exposure = lerpf(1.35, 1.05, day)
    # the sun crosses the sky east to west; at night the same light becomes the moon on the other side
    var az := -38.0 + (t - 0.5) * 140.0
    if elev > -0.06:
        sun.rotation_degrees = Vector3(-rad_to_deg(asin(clampf(maxf(elev, 0.02), -1, 1))) , az, 0)
        sun.light_color = Color("#fff1d6").lerp(Color("#ffb070"), dusk)
        sun.light_energy = lerpf(0.0, 1.25, smoothstep(-0.06, 0.15, elev))
    else:
        sun.rotation_degrees = Vector3(-rad_to_deg(asin(clampf(maxf(-elev, 0.05) * 0.8, 0, 1))), az + 180.0, 0)
        sun.light_color = Color("#9fb4e6")
        sun.light_energy = 0.28 * smoothstep(-0.06, -0.3, elev)
    # inside the cave: no sun or sky light, only fire, lava and crystals (and your torch)
    var inside := 1.0 if player and Island.cave_zone(player.global_position.x) else 0.0
    _in_cave = move_toward(_in_cave, inside, 0.05)
    if _in_cave > 0.0:
        sun.light_energy *= 1.0 - _in_cave
        env.ambient_light_energy = lerpf(env.ambient_light_energy, 0.06, _in_cave)
        env.fog_light_color = env.fog_light_color.lerp(Color("#140c08"), _in_cave)
        env.tonemap_exposure = lerpf(env.tonemap_exposure, 1.15, _in_cave)
    env.fog_density = lerpf(0.0045, 0.011, _in_cave)
    # up in the snow: pale cold light, soft white haze, and snow falling around you
    var cold := 1.0 if player and Island.snow_zone(player.global_position.x) else 0.0
    _in_snow = move_toward(_in_snow, cold, 0.04)
    if _in_snow > 0.0:
        sun.light_color = sun.light_color.lerp(Color("#e6f0ff"), _in_snow * 0.7)
        env.ambient_light_energy = lerpf(env.ambient_light_energy, maxf(env.ambient_light_energy, 0.55), _in_snow)
        env.fog_light_color = env.fog_light_color.lerp(Color("#d8e4ee") * clampf(sun.light_energy + 0.25, 0.25, 1.0), _in_snow)
        env.fog_density = lerpf(env.fog_density, 0.011, _in_snow)
    _snowfall(cold > 0.0)
    # the haunted castle: always a dead black night under a blood moon, thick fog, candlelight, lightning
    var spooky := 1.0 if player and Island.castle_zone(player.global_position.x) else 0.0
    _in_castle = move_toward(_in_castle, spooky, 0.05)
    if _base_ambient.r < 0.0: _base_ambient = env.ambient_light_color
    lightning = move_toward(lightning, 0.0, 0.06)
    if _in_castle > 0.0:
        var k := _in_castle
        sky_mat.set_shader_parameter("top_color", (pal.top as Color).lerp(Color(0.02, 0.01, 0.03), k).lerp(Color(0.5, 0.5, 0.7), lightning * 0.6))
        sky_mat.set_shader_parameter("horizon_color", (pal.horizon as Color).lerp(Color(0.2, 0.04, 0.05), k).lerp(Color(0.7, 0.7, 0.85), lightning * 0.6))
        sky_mat.set_shader_parameter("ground_color", (pal.ground as Color).lerp(Color(0.02, 0.01, 0.02), k))
        sky_mat.set_shader_parameter("night", lerpf(night, 1.0, k))
        sun.light_energy = lerpf(sun.light_energy, castle_moon, k) + lightning * 2.5
        sun.light_color = sun.light_color.lerp(Color("#ff7a6a"), k).lerp(Color("#dfe6ff"), lightning)
        env.ambient_light_energy = lerpf(env.ambient_light_energy, 0.25, k) + lightning * 0.8
        env.ambient_light_color = env.ambient_light_color.lerp(Color("#5a4a68"), k)
        env.fog_light_color = env.fog_light_color.lerp(Color("#0e0810"), k)
        env.fog_density = lerpf(env.fog_density, castle_fog, k)
        env.tonemap_exposure = lerpf(env.tonemap_exposure, 1.0, k)
    else:
        env.ambient_light_color = env.ambient_light_color.lerp(_base_ambient, 0.05)


func _apply_quality() -> void:
    var high := Settings.quality == "high"
    env.ssao_enabled = high; env.ssao_radius = 1.6; env.ssao_intensity = 1.6
    env.ssil_enabled = high
    env.volumetric_fog_enabled = high; env.volumetric_fog_density = 0.006; env.volumetric_fog_albedo = Color("#f3ead7")
    env.sdfgi_enabled = false
    sun.directional_shadow_max_distance = 140.0 if high else 70.0
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
    get_tree().call_group("detail", "set_visible", high)


# ------------------------------------------------------------------ terrain
func _build_terrain() -> void:
    var w := int(Island.MAX_X - Island.MIN_X) + 1
    var d := int(Island.MAX_N - Island.MIN_N) + 1
    var heights := PackedFloat32Array(); heights.resize(w * d)
    for j in d:
        var n := Island.MAX_N - j
        for i in w:
            heights[j * w + i] = Island.height(Island.MIN_X + i, n)
    var verts := PackedVector3Array(); var norms := PackedVector3Array(); var cols := PackedColorArray(); var uvs := PackedVector2Array()
    verts.resize(w * d); norms.resize(w * d); cols.resize(w * d); uvs.resize(w * d)
    for j in d:
        for i in w:
            var k := j * w + i
            var x := Island.MIN_X + i
            var n := Island.MAX_N - j
            var h := heights[k]
            var hl := heights[k - 1] if i > 0 else h
            var hr := heights[k + 1] if i < w - 1 else h
            var hu := heights[k - w] if j > 0 else h
            var hd := heights[k + w] if j < d - 1 else h
            var nor := Vector3(hl - hr, 2.0, hu - hd).normalized()
            verts[k] = Vector3(x, h, -n)
            norms[k] = nor
            uvs[k] = Vector2(x, -n)
            cols[k] = Island.paint(x, n, h, 1.0 - nor.y)
    var idx := PackedInt32Array()
    for j in d - 1:
        for i in w - 1:
            var a := j * w + i
            idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = norms; arrays[Mesh.ARRAY_COLOR] = cols
    arrays[Mesh.ARRAY_TEX_UV] = uvs; arrays[Mesh.ARRAY_INDEX] = idx
    _make_map_image(w, d, heights, cols)
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var mat := ShaderMaterial.new()
    mat.shader = load("res://shaders/terrain.gdshader")
    mat.set_shader_parameter("floor_albedo", load("res://assets/textures/ground023/Color.jpg"))
    mat.set_shader_parameter("floor_normal", load("res://assets/textures/ground023/NormalGL.jpg"))
    mat.set_shader_parameter("floor_rough", load("res://assets/textures/ground023/Roughness.jpg"))
    mat.set_shader_parameter("floor_ao", load("res://assets/textures/ground023/AmbientOcclusion.jpg"))
    var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.name = "Terrain"
    add_child(mi)
    var body := StaticBody3D.new(); body.name = "Ground"
    var shape := HeightMapShape3D.new(); shape.map_width = w; shape.map_depth = d; shape.map_data = heights
    var cs := CollisionShape3D.new(); cs.shape = shape
    cs.position = Vector3((Island.MIN_X + Island.MAX_X) * 0.5, 0, -(Island.MIN_N + Island.MAX_N) * 0.5)
    body.add_child(cs)
    add_child(body)
    # Keep everyone on the island
    var mid_z := -(Island.MIN_N + Island.MAX_N) * 0.5
    var depth := Island.MAX_N - Island.MIN_N
    for wall in [[Vector3(0, 10, 32), Vector3(170, 120, 2)], [Vector3(0, 30, -(Island.MAX_N - 5.0)), Vector3(170, 140, 2)],
                 [Vector3(-72, 30, mid_z), Vector3(2, 140, depth)], [Vector3(72, 30, mid_z), Vector3(2, 140, depth)]]:
        _invisible_wall(wall[0], wall[1])


## A painted map of the island (1 pixel per metre, north at the top) for the minimap and the big map.
var map_texture: ImageTexture


func _make_map_image(w: int, d: int, heights: PackedFloat32Array, cols: PackedColorArray) -> void:
    var img := Image.create(w, d, false, Image.FORMAT_RGB8)
    var sea_deep := Color("#1d4e6b"); var sea_shallow := Color("#3f8fa3"); var sand := Color("#e3cf9e")
    var grass_lo := Color("#5f8a3a"); var grass_hi := Color("#3f6a2c"); var rock := Color("#8a8277"); var path := Color("#a88a5c")
    for j in d:
        for i in w:
            var k := j * w + i
            var h := heights[k]
            var c: Color = cols[k]
            var col: Color
            if h < Island.SEA:
                col = sea_shallow.lerp(sea_deep, clampf((Island.SEA - h) / 3.0, 0.0, 1.0))
            else:
                col = grass_lo.lerp(grass_hi, clampf(h / 30.0, 0.0, 1.0))
                col = col.lerp(path, c.g)
                col = col.lerp(rock, c.b)
                col = col.lerp(sand, c.r)
                var mx := Island.MIN_X + i; var mn := Island.MAX_N - j
                if Island.near_river(mx, mn, -0.4) and mn > Island.FALL_N + 0.5:
                    col = sea_shallow
                # gentle hill shading so slopes read on the map
                var hl := heights[k - 1] if i > 0 else h
                var hu := heights[k - w] if j > 0 else h
                col = col.darkened(clampf((h - hl + h - hu) * -0.06, -0.15, 0.25))
            img.set_pixel(i, j, col)
    map_texture = ImageTexture.create_from_image(img)


func _invisible_wall(at: Vector3, size: Vector3) -> StaticBody3D:
    var b := StaticBody3D.new()
    var cs := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = size; cs.shape = box
    b.add_child(cs); b.position = at; add_child(b)
    return b


func _build_sea() -> void:
    var plane := PlaneMesh.new(); plane.size = Vector2(420, 260); plane.subdivide_width = 140; plane.subdivide_depth = 90
    var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/water.gdshader")
    var sea := MeshInstance3D.new(); sea.mesh = plane; sea.material_override = mat; sea.name = "Sea"
    sea.position = Vector3(0, Island.SEA, 120)
    sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(sea)
    var surf := Node3D.new(); surf.position = Island.pos(0, -6, 0.5); add_child(surf)
    Synth.ambient("surf", surf, -14.0, 12.0)
    for x in [-40, 40]:
        var s2 := Node3D.new(); s2.position = Island.pos(x, -6, 0.5); add_child(s2); Synth.ambient("surf", s2, -18.0, 10.0)


## Water surface height at a spot (x, north), or -INF if there is no water there.
## Used for swimming, wading and splashes.
var water_rects := []      # [Rect2(x, n, w, h), surface_y]


func add_water(cx: float, cn: float, w: float, d: float, y: float) -> void:
    water_rects.append([Rect2(cx - w * 0.5, cn - d * 0.5, w, d), y])


func water_surface(x: float, n: float) -> float:
    if Island.cave_zone(x):
        return -INF        # the caves are dry (the lava is handled separately)
    if Island.snow_zone(x) or Island.castle_zone(x):
        return -INF        # frozen up here, and dry in the castle
    if Island.valley_zone(x):
        for r in water_rects:
            if (r[0] as Rect2).has_point(Vector2(x, n)): return r[1]
        return -INF
    if n < 0.0:
        return Island.SEA
    for r in water_rects:
        if (r[0] as Rect2).has_point(Vector2(x, n)):
            return r[1]
    return -INF


# ------------------------------------------------------------------ model helpers
## Places a model with its base on the ground. fit: "height", "max" or a plain scale.
func model(path: String, x: float, n: float, yaw := 0.0, size := 1.0, fit := "height", lift := 0.0, parent: Node = self) -> Node3D:
    var scene: PackedScene = load(path)
    var inst: Node3D = scene.instantiate()
    var holder := Node3D.new(); holder.add_child(inst); parent.add_child(holder)
    var aabb := _scene_aabb(inst)
    var s := 1.0
    if fit == "height": s = size / maxf(aabb.size.y, 0.001)
    elif fit == "max": s = size / maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
    else: s = size
    inst.scale = Vector3.ONE * s
    inst.position = -Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z) * s
    holder.position = Island.pos(x, n, lift)
    holder.rotation.y = yaw
    return holder


func _scene_aabb(root: Node3D) -> AABB:
    var out := AABB(); var first := true
    for m in root.find_children("*", "MeshInstance3D", true, false):
        var t := _relative(m, root)
        var b: AABB = t * m.get_aabb()
        out = b if first else out.merge(b); first = false
    return out


func _relative(node: Node3D, root: Node3D) -> Transform3D:
    var t := Transform3D.IDENTITY
    var cur: Node = node
    while cur and cur != root:
        if cur is Node3D: t = (cur as Node3D).transform * t
        cur = cur.get_parent()
    return t


## Separate variants (for scattering) from a pack file that lays them out side by side.
func variants(path: String) -> Array:
    if _variant_cache.has(path): return _variant_cache[path]
    var inst: Node3D = (load(path) as PackedScene).instantiate()
    var out := []
    for m in inst.find_children("*", "MeshInstance3D", true, false):
        var t := _relative(m, inst)
        var basis := t.basis
        var aabb: AABB = Transform3D(basis, Vector3.ZERO) * m.get_aabb()
        out.append({"mesh": m.mesh, "basis": basis, "offset": -Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z), "height": aabb.size.y})
    inst.free()
    _variant_cache[path] = out
    return out


## One variant from a pack file, as its own mesh, standing on the ground.
func single(path: String, index: int, x: float, n: float, yaw: float, height: float, lift := 0.0) -> MeshInstance3D:
    var vs := variants(path)
    var v: Dictionary = vs[index % vs.size()]
    var sc: float = height / maxf(v.height, 0.01)
    var spin := Basis(Vector3.UP, yaw)
    var mi := MeshInstance3D.new(); mi.mesh = v.mesh
    mi.transform = Transform3D(spin * Basis(v.basis).scaled(Vector3.ONE * sc), Island.pos(x, n, lift) + spin * (v.offset * sc))
    add_child(mi)
    return mi


var _tree_count := 0
const TREE_PACKS := ["trees.glb", "palm_trees.glb", "maple_trees.glb", "pine_trees.glb", "dead_trees.glb"]


## Like scatter, but in 64 m patches, so far-away patches are hidden while near ones stay (big areas).
func scatter_tiled(path: String, spots: Array, height_range: Vector2, far := 180.0, shadows := true) -> void:
    var tiles := {}
    for s in spots:
        var key := Vector2i(int(floor(s.x / 64.0)), int(floor(s.y / 64.0)))
        if not tiles.has(key): tiles[key] = []
        tiles[key].append(s)
    for key in tiles:
        scatter(path, tiles[key], height_range, far, shadows)


func scatter(path: String, spots: Array, height_range: Vector2, far := 160.0, shadows := true, group := "") -> void:
    var trunks := TREE_PACKS.has(path.get_file())
    var vs := variants(path)
    if vs.is_empty() or spots.is_empty(): return
    var buckets := []
    for v in vs: buckets.append([])
    for s in spots: buckets[_rng.randi() % vs.size()].append(s)
    for vi in vs.size():
        var v: Dictionary = vs[vi]
        var list: Array = buckets[vi]
        if list.is_empty(): continue
        var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = v.mesh; mm.instance_count = list.size()
        for k in list.size():
            var p: Vector2 = list[k]
            var target := _rng.randf_range(height_range.x, height_range.y)
            var sc := target / maxf(v.height, 0.01)
            var spin := Basis(Vector3.UP, _rng.randf() * TAU)
            var b := spin * Basis(v.basis).scaled(Vector3.ONE * sc)
            var origin := Island.pos(p.x, p.y, -0.05)
            var off: Vector3 = spin * (v.offset * sc)
            mm.set_instance_transform(k, Transform3D(b, origin + Vector3(off.x, off.y, off.z)))
            if trunks:
                # a solid trunk you bump into and can chop with the axe
                var body := StaticBody3D.new(); var cs := CollisionShape3D.new(); var cyl := CylinderShape3D.new()
                cyl.radius = clampf(target * 0.03, 0.18, 0.42); cyl.height = minf(target * 0.55, 5.0); cs.shape = cyl
                cs.position.y = cyl.height * 0.5; body.add_child(cs); body.position = origin
                body.set_meta("tree", "t%d" % _tree_count); _tree_count += 1
                add_child(body)
        var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
        mmi.visibility_range_end = far
        mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if group != "": mmi.add_to_group(group)
        add_child(mmi)


func _clear_of_paths(x: float, n: float, margin := 5.5) -> bool:
    if Vector2(x, n).length() < 13.0: return false
    if Island.near_well(x, n, 5.0): return false
    if Island.near_river(x, n, 2.0): return false
    if n > 2.0 and n < 46.0 and Island.nearest_trail(x, n).x < margin: return false
    for g in 3:
        if Vector2(x - Island.TRAIL_X[g] * 0.7, n - 28.0).length() < 7.0: return false
        if Vector2(x - Island.TRAIL_X[g], n - 41.0).length() < 9.0: return false
        if Vector2(x - Island.C2_GATE_X[g], n - Island.C2_GATE_N).length() < 8.0: return false
        if Vector2(x - Island.C2_SHRINE_X[g], n - Island.C2_SHRINE_N).length() < 10.0: return false
    if Island.on_path(x, n, margin - 0.5): return false
    if n > 44.0 and n < 57.0:
        for g in 3:
            var pa := Vector2(Island.TRAIL_X[g], 45.5)
            var ab := Vector2(0.0, Island.JUNGLE_GATE_N + 2.0) - pa
            var t := clampf((Vector2(x, n) - pa).dot(ab) / ab.length_squared(), 0.0, 1.0)
            if (Vector2(x, n) - (pa + ab * t)).length() < margin - 1.0: return false
    if absf(n - Island.JUNGLE_GATE_N) < 3.0 or absf(n - Island.C2_GATE_N) < 3.0: return false
    if (Vector2(x, n) - Island.rest_point()).length() < 13.0: return false
    if Vector2(x - Island.path_x(Island.AMBUSH_N) - 13.0, n - Island.AMBUSH_N).length() < 11.0: return false
    if n > 184.0 and n < 205.0 and absf(x) < 18.0: return false
    if n > 205.0:
        for g in 3:
            var t := clampf((n - 205.0) / (Island.C2_SHRINE_N - 207.0), 0.0, 1.0)
            if absf(x - lerpf(Island.C2_GATE_X[g], Island.C2_SHRINE_X[g], t)) < 5.5 and n < Island.C2_SHRINE_N: return false
    return true


func _spots(count: int, nmin: float, nmax: float, xmin: float, xmax: float, margin := 5.5) -> Array:
    var out := []
    var tries := 0
    while out.size() < count and tries < count * 30:
        tries += 1
        var x := _rng.randf_range(xmin, xmax); var n := _rng.randf_range(nmin, nmax)
        if _clear_of_paths(x, n, margin) and Island.height(x, n) > Island.SEA + 0.35:
            out.append(Vector2(x, n))
    return out


func _scatter_nature() -> void:
    scatter(NATURE + "palm_trees.glb", _spots(46, -3.5, 4.0, -70, 70, 4.0), Vector2(5.5, 8.5))
    scatter(NATURE + "palm_trees.glb", _spots(30, 4.0, 30.0, -70, 70), Vector2(6.0, 9.0))
    scatter(NATURE + "trees.glb", _spots(150, 8.0, 70.0, -72, 72), Vector2(6.0, 11.0))
    scatter(NATURE + "maple_trees.glb", _spots(40, 20.0, 75.0, -72, 72), Vector2(7.0, 11.0))
    scatter(NATURE + "pine_trees.glb", _spots(30, 55.0, 92.0, -72, 72, 3.0), Vector2(8.0, 13.0))
    # Chapter 2: thick jungle either side of the long path, pines and boulders on the mountain
    scatter(NATURE + "trees.glb", _spots(260, 56.0, 200.0, -70, 70, 5.0), Vector2(7.0, 13.0))
    scatter(NATURE + "palm_trees.glb", _spots(60, 56.0, 190.0, -70, 70, 5.0), Vector2(7.0, 10.0))
    scatter(NATURE + "maple_trees.glb", _spots(70, 80.0, 200.0, -70, 70, 5.0), Vector2(8.0, 12.0))
    scatter(NATURE + "dead_trees.glb", _spots(18, 60.0, 200.0, -70, 70, 5.0), Vector2(4.0, 7.5))
    scatter(NATURE + "bushes.glb", _spots(320, 56.0, 202.0, -70, 70, 3.2), Vector2(0.9, 2.0), 90.0)
    scatter(NATURE + "flower_bushes.glb", _spots(90, 56.0, 200.0, -60, 60, 3.0), Vector2(0.6, 1.2), 70.0, false)
    scatter(NATURE + "pine_trees.glb", _spots(70, 214.0, 286.0, -70, 70, 4.0), Vector2(8.0, 14.0))
    scatter(NATURE + "rocks.glb", _spots(90, 56.0, 288.0, -70, 70, 4.0), Vector2(0.6, 3.0), 140.0)
    scatter(NATURE + "dead_trees.glb", _spots(10, 10.0, 60.0, -70, 70), Vector2(4.0, 7.0))
    scatter(NATURE + "bushes.glb", _spots(240, 3.0, 70.0, -72, 72, 3.2), Vector2(0.8, 1.8), 90.0)
    scatter(NATURE + "flower_bushes.glb", _spots(110, 3.0, 50.0, -60, 60, 3.0), Vector2(0.6, 1.2), 70.0, false)
    scatter(NATURE + "rocks.glb", _spots(60, -3.0, 80.0, -72, 72, 4.0), Vector2(0.5, 2.2), 120.0)
    # Dense grass and flowers close to the paths, in chunks so far chunks are skipped.
    for cx in range(-64, 65, 16):
        for cn in range(-2, 204, 16):
            if cn > 66 and absf(cx + 8 - Island.path_x(cn + 8)) > 28.0:
                continue   # far from the jungle path: skip the fine grass to keep frame rates up
            var grass := []
            var flowers := []
            for k in 160:
                var x := cx + _rng.randf_range(0, 16); var n := cn + _rng.randf_range(0, 16)
                var near_trail: float = Island.nearest_trail(x, n).x if n > 2.0 and n < 46.0 else 99.0
                if near_trail < 2.2 or Vector2(x, n).length() < 7.0 or Island.height(x, n) < 0.25 or n < 1.0: continue
                if Island.near_well(x, n, 3.0): continue
                if Island.on_path(x, n, 2.2) or (n > 50.0 and not _clear_of_paths(x, n, 2.4)): continue
                if k % 9 == 0: flowers.append(Vector2(x, n))
                else: grass.append(Vector2(x, n))
            scatter(NATURE + "grass.glb", grass, Vector2(0.35, 0.75), 55.0, false, "detail")
            scatter(NATURE + "flowers.glb", flowers, Vector2(0.3, 0.55), 45.0, false, "detail")


# ------------------------------------------------------------------ camp
func _build_camp() -> void:
    var fire := model(SURVIVAL + "bonfire.glb", Island.BONFIRE.x, Island.BONFIRE.y, 0.4, 1.4, "max")
    for k in 9:
        var a := k * TAU / 9.0
        var stone := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0; stone.mesh = sm
        var smat := StandardMaterial3D.new(); smat.albedo_color = Color("#7d7468").lerp(Color("#5d564d"), randf()); smat.roughness = 0.95; stone.material_override = smat
        stone.scale = Vector3(0.34, 0.2, 0.28) * randf_range(0.85, 1.15)
        stone.position = Island.pos(Island.BONFIRE.x + cos(a) * 1.05, Island.BONFIRE.y + sin(a) * 0.95, 0.05); stone.rotation.y = a
        add_child(stone)
    var light := OmniLight3D.new(); light.light_color = Color("#ffae5c"); light.light_energy = 2.2; light.omni_range = 9.0; light.shadow_enabled = true
    light.position = Vector3(0, 1.2, 0); fire.add_child(light); light.add_to_group("flicker")
    fire.add_child(_fire_particles())
    Synth.ambient("fire", fire, -10.0, 5.0)
    _interactable(fire, "fire", 0, Vector3(1.6, 1.2, 1.6), Vector3(0, 0.6, 0))
    for k in 3:
        var a := 2.2 + k * 1.3
        model(SURVIVAL + "wood_log.glb", Island.BONFIRE.x + cos(a) * 2.2, Island.BONFIRE.y + sin(a) * 1.9, a + PI / 2, 1.3, "max")
    model(SURVIVAL + "pot.glb", Island.BONFIRE.x + 1.4, Island.BONFIRE.y - 0.6, 0.4, 0.6, "max")
    model(SURVIVAL + "tent.glb", -12.5, 0.8, -1.1, 2.4, "height")
    model(SURVIVAL + "tent.glb", 12.8, 3.4, 1.2, 2.2, "height")
    model(SURVIVAL + "backpack.glb", -10.3, 2.2, 2.1, 0.6, "max")
    model(DUNGEON + "crate.glb", -9.6, -1.4, 0.3, 0.75, "height")
    model(SURVIVAL + "radio.glb", -9.6, -1.4, 0.3, 0.42, "max", 0.75)
    model(DUNGEON + "barrel.glb", -8.6, -1.9, 0.0, 1.0, "height")
    model(DUNGEON + "barrel.glb", 9.4, 0.4, 0.0, 1.0, "height")
    model(DUNGEON + "crate.glb", 10.2, 1.1, 0.6, 0.8, "height")
    model(SURVIVAL + "first_aid_kit.glb", 6.2, 1.4, -0.5, 0.45, "max")
    # The seal stone: a carved temple panel set on a plinth
    var seal := Node3D.new(); seal.position = Island.pos(Island.SEAL.x, Island.SEAL.y); add_child(seal)
    var plinth := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(1.9, 0.3, 0.9); plinth.mesh = pm; plinth.material_override = stone_mat; plinth.position.y = 0.15; seal.add_child(plinth)
    var face := _panel(seal, Vector3(0, 0.3, 0), Vector3(1.6, 2.2, 0.4))
    var disc := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = 0.45; cyl.bottom_radius = 0.45; cyl.height = 0.08
    var gold := StandardMaterial3D.new(); gold.albedo_color = Color("#d8b56a"); gold.metallic = 0.6; gold.roughness = 0.35
    disc.mesh = cyl; disc.material_override = gold; disc.rotation_degrees.x = 90; disc.position = Vector3(0, 1.5, 0.26); seal.add_child(disc)
    var lbl := Label3D.new(); lbl.text = "ᛃ"; lbl.font_size = 96; lbl.modulate = Color("#6b4a26"); lbl.position = Vector3(0, 1.5, 0.31); lbl.pixel_size = 0.004; seal.add_child(lbl)
    _interactable(seal, "seal", 0, Vector3(1.9, 2.6, 1.0), Vector3(0, 1.3, 0))
    # The castaway's journal beside a skull
    var j := model(DUNGEON + "skull.glb", 3.0, 6.0, 0.6, 0.3, "max")
    model(SURVIVAL + "compass.glb", 3.5, 6.3, 0.0, 0.25, "max")
    _interactable(j, "journal", 0, Vector3(1.2, 0.8, 1.2), Vector3(0, 0.3, 0))
    # Raft and paddle on the beach
    model(SURVIVAL + "raft.glb", -7.0, -7.6, 1.15, 3.3, "max", -0.15)
    model(SURVIVAL + "raft_paddle.glb", -8.8, -4.8, 0.4, 1.7, "max", 0.03)
    model(SURVIVAL + "gas_can.glb", -14.0, -4.0, 0.8, 0.5, "height")


func _fire_particles() -> CPUParticles3D:
    var p := CPUParticles3D.new()
    p.amount = 40; p.lifetime = 0.9; p.position = Vector3(0, 0.4, 0)
    p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = 0.3
    p.direction = Vector3.UP; p.spread = 12.0; p.gravity = Vector3(0, 1.8, 0); p.initial_velocity_min = 0.6; p.initial_velocity_max = 1.4
    p.scale_amount_min = 0.25; p.scale_amount_max = 0.5
    var quad := QuadMesh.new(); quad.size = Vector2(0.5, 0.5)
    var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
    m.albedo_texture = _flame_tex()
    quad.material = m; p.mesh = quad
    var g := Gradient.new(); g.set_color(0, Color(1.0, 0.75, 0.3, 0.9)); g.set_color(1, Color(0.8, 0.2, 0.05, 0.0)); p.color_ramp = g
    return p


## A soft round glow for flame particles (so fires are tongues of light, not squares).
var _flame_texture: Texture2D
func _flame_tex() -> Texture2D:
    if _flame_texture: return _flame_texture
    var gt := GradientTexture2D.new(); gt.width = 64; gt.height = 64; gt.fill = GradientTexture2D.FILL_RADIAL
    gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(0.5, 0.0)
    var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.add_point(0.4, Color(1, 1, 1, 0.5)); g.set_color(2, Color(1, 1, 1, 0)); gt.gradient = g
    _flame_texture = gt
    return gt


## A carved temple panel scaled to size (width, height, depth), its base at `at`.
func _panel(parent: Node3D, at: Vector3, size: Vector3, yaw := 0.0) -> Node3D:
    var inst: Node3D = panel_scene.instantiate()
    var holder := Node3D.new(); holder.add_child(inst); parent.add_child(holder)
    var aabb := _scene_aabb(inst)
    # The panel's carved face spans x/y; thickness is z.
    var s := Vector3(size.x / aabb.size.x, size.y / aabb.size.y, size.z / maxf(aabb.size.z, 0.001))
    inst.scale = s
    inst.position = -Vector3(aabb.get_center().x * s.x, aabb.position.y * s.y, aabb.get_center().z * s.z)
    holder.position = at; holder.rotation.y = yaw
    return holder


## Makes a node something the player can aim at and press E on.
func _interactable(node: Node3D, kind: String, index: int, size: Vector3, offset: Vector3, key := "") -> StaticBody3D:
    var body := StaticBody3D.new()
    var cs := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = size; cs.shape = box; cs.position = offset
    body.add_child(cs)
    body.set_meta("interact", {"kind": kind, "i": index, "key": key})
    if kind == "chest":
        chest_nodes[key] = node
    node.add_child(body)
    return body


# ------------------------------------------------------------------ stepwell
func _build_stepwell() -> void:
    var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/sandstone.gdshader")
    for i in Island.STEPWELLS.size():
        var w: Array = Island.STEPWELLS[i]
        var k: float = w[2] / Island.STEPWELL_SIZE      # scale relative to the big one
        var rim := Island.well_rim(i)
        var sw := model("res://assets/structures/stepwell.glb", w[0], w[1], 0.0, w[2], "max")
        # The model's rim is at its own y = 0; sink it so the rim sits on the ground.
        var inst: Node3D = sw.get_child(0)
        var depth := -_scene_aabb(inst).position.y * inst.scale.y
        sw.position.y = rim - depth
        for m in sw.find_children("*", "MeshInstance3D", true, false):
            (m as MeshInstance3D).material_override = mat
            (m as MeshInstance3D).visibility_range_end = 260.0
            (m as MeshInstance3D).create_trimesh_collision()
        # The water fills only the deepest pool (measured from the model: about 8 m below the rim at full size)
        var water := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(6.6, 4.3) * k; water.mesh = pm
        var wm := ShaderMaterial.new(); wm.shader = load("res://shaders/water.gdshader"); water.material_override = wm
        water.position = Vector3(w[0] - 1.75 * k, rim - 7.75 * k, -(w[1] - 3.5 * k))
        add_water(w[0] - 1.75 * k, w[1] - 3.5 * k, 6.6 * k, 4.3 * k, water.position.y)
        add_child(water)
        var lbl := Label3D.new(); lbl.text = "%s · stepwell" % w[3]; lbl.font_size = 42
        lbl.position = Vector3(w[0] - 15.0 * k, rim + 3.0, -(w[1] - 12.0 * k))
        lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lbl.modulate = Color("#fff3dc"); lbl.outline_size = 10; add_child(lbl)
        # A bucket on a rope at the rim: fill canteens here
        var hf := Island.well_half(i)
        var bucket := model(DUNGEON + "bucket.glb", w[0] - hf.x - 0.5, w[1] - 6.0 * k, 0.0, 0.5, "height", 0.0)
        bucket.position.y = rim
        _interactable(bucket, "spring", 0, Vector3(1.2, 1.2, 1.2), Vector3(0, 0.5, 0))


# ------------------------------------------------------------------ trails, gates, shrines
func _build_trails() -> void:
    for i in 3:
        var side := -1.0 if i == 0 else 1.0
        # Trail sign
        var sx := Island.trail_center(i, 7.2) + side * 1.4
        var sign := Node3D.new(); sign.position = Island.pos(sx, 7.2); add_child(sign)
        var post := _box(sign, Vector3(0, 0.82, -0.14), Vector3(0.16, 1.65, 0.16), Color("#594b36"))
        var board := _box(sign, Vector3(0, 1.45, 0), Vector3(1.8, 0.55, 0.12), Color("#bc976a"))
        var t := Label3D.new(); t.text = Island.OPTIONS[i]; t.font_size = 46; t.modulate = Color("#2a1d10"); t.position = Vector3(0, 1.45, 0.07); t.pixel_size = 0.005; sign.add_child(t)
        _interactable(sign, "sign", i, Vector3(1.9, 2.0, 0.6), Vector3(0, 1.0, 0))
        _evidence(i)
        # Trail chest
        var c := model(DUNGEON + "chest.glb", Island.trail_center(i, 14.0) + side * 2.2, 14.0, -side * 0.6, 0.85, "height")
        _interactable(c, "chest", i, Vector3(1.2, 1.0, 1.0), Vector3(0, 0.45, 0), "chest%d" % i)
        _build_gate(i)
        _build_shrine(i)
    # Gate line: the valley is closed except through the three gates
    _build_outer_walls()
    var gaps := []
    for i in 3: gaps.append(Island.TRAIL_X[i] * 0.7)
    var edges := [-72.0]
    for gx in gaps: edges.append_array([gx - 2.0, gx + 2.0])
    edges.append(72.0)
    for k in range(0, edges.size(), 2):
        var a: float = edges[k]; var b: float = edges[k + 1]
        _invisible_wall(Vector3((a + b) * 0.5, 8, -28.0), Vector3(b - a, 30, 1.0))


## A visible carved wall along the rest of the gate line, from the outer gates to the island's
## edges, stepping down the hills in sections with a stone footing so there are no gaps.
func _build_outer_walls(line_n := 28.0, start := -1.0) -> void:
    var foot := ShaderMaterial.new(); foot.shader = load("res://shaders/sandstone.gdshader")
    foot.set_shader_parameter("stone", Color("#a8673f")); foot.set_shader_parameter("stone_dark", Color("#6e3f26"))
    if start < 0.0:
        start = absf(Island.TRAIL_X[0] * 0.7) + 12.8
    for side in [-1.0, 1.0]:
        var x := start + 1.2
        var k := 0
        while x < 71.0:
            var wx: float = side * x
            var g := minf(minf(Island.height(wx - 1.2, line_n), Island.height(wx + 1.2, line_n)), Island.height(wx, line_n))
            var seg := Node3D.new(); seg.position = Vector3(wx, g - 0.25, -line_n); add_child(seg)
            _panel(seg, Vector3.ZERO, Vector3(2.42, 2.9, 0.8))
            var f := MeshInstance3D.new(); var fb := BoxMesh.new(); fb.size = Vector3(2.44, 3.0, 1.0); f.mesh = fb
            f.material_override = foot; f.position.y = -1.5; seg.add_child(f)
            # on steep ground, stack a second course so the wall stays tall enough on the high side
            var hi := maxf(Island.height(wx - 1.2, line_n), Island.height(wx + 1.2, line_n))
            if hi - g > 1.6:
                _panel(seg, Vector3(0, 2.9, 0), Vector3(2.42, minf(hi - g + 0.6, 6.0), 0.8))
            if k % 5 == 2:   # a pillar every few sections, with a torch-red cap
                var pil := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(0.9, 4.0, 1.25); pil.mesh = pb; pil.material_override = foot
                pil.position = Vector3(0, 1.0, 0); seg.add_child(pil)
                var cap := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(1.15, 0.3, 1.45); cap.mesh = cb; cap.material_override = foot
                cap.position = Vector3(0, 3.15, 0); seg.add_child(cap)
            x += 2.4
            k += 1


## Snow drifting down around the player while they are in the mountains.
func _snowfall(on: bool) -> void:
    if _snow_fx == null:
        if not on: return
        _snow_fx = CPUParticles3D.new(); _snow_fx.amount = 900; _snow_fx.lifetime = 7.0; _snow_fx.local_coords = false
        _snow_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; _snow_fx.emission_box_extents = Vector3(26.0, 0.5, 26.0)
        _snow_fx.direction = Vector3(0.3, -1.0, 0.1); _snow_fx.spread = 15.0; _snow_fx.gravity = Vector3(0.4, -1.2, 0.2)
        _snow_fx.initial_velocity_min = 0.8; _snow_fx.initial_velocity_max = 1.6; _snow_fx.scale_amount_min = 0.5; _snow_fx.scale_amount_max = 1.2
        var q := QuadMesh.new(); q.size = Vector2(0.07, 0.07)
        var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        m.albedo_color = Color(1, 1, 1, 0.9); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; q.material = m; _snow_fx.mesh = q
        _snow_fx.preprocess = 4.0
        add_child(_snow_fx)
    _snow_fx.emitting = on
    if on and player:
        _snow_fx.global_position = player.global_position + Vector3(0, 9.0, 0)


func cave_skeleton(at: Vector3, yaw: float) -> Node3D:
    return chapter2.skeleton(at, yaw, cave)


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
    var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; m.mesh = b
    var mat := StandardMaterial3D.new(); mat.albedo_color = color; mat.roughness = 0.85; m.material_override = mat
    m.position = at; parent.add_child(m)
    return m


## The physical clue on each path: real mangroves by a tidal pool, a broken pier, a fig grove.
func _evidence(i: int) -> void:
    for slot in 2:
        var nn := 11.0 if slot == 0 else 24.5
        var side := -1.0 if i == 0 else 1.0
        var x := Island.trail_center(i, nn) + side * 4.2
        match i:
            0:
                var pool := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(4.5, 3.2); pool.mesh = pm
                var wm := ShaderMaterial.new(); wm.shader = load("res://shaders/water.gdshader"); pool.material_override = wm
                pool.position = Vector3(x, Island.pool_height(slot) - 0.12, -nn); add_child(pool)
                add_water(x, nn, 4.5, 3.2, pool.position.y)
                for k in 2:
                    var tx := x + (k - 0.5) * 1.8
                    single(NATURE + "trees.glb", k + 1, tx, nn + k * 0.8, k * 1.7, 5.0, 0.9)
                    _stilt_roots(tx, nn + k * 0.8)
            1:
                for k in 6:
                    _box(self, Island.pos(x + (k % 2) * 1.3, nn - 1.2 + (k / 2) * 1.0, 0.5 + k * 0.08), Vector3(0.22, 1.0 + k * 0.16, 0.22), Color("#6e5638"))
                for k in 3:
                    var plank := _box(self, Island.pos(x + 0.65, nn - 1.0 + k * 0.75, 1.15), Vector3(1.7, 0.08, 0.32), Color("#8a6a48"))
                    plank.rotation.z = (k - 1) * 0.18
                model(DUNGEON + "barrel.glb", x + 2.0, nn + 0.6, 0.0, 0.9, "height")
            2:
                for k in 2:
                    single(NATURE + "maple_trees.glb", k * 2, x + k * 1.9, nn + k * 1.3, k * 2.1, 6.5)


func _stilt_roots(x: float, n: float) -> void:
    var base := Island.pos(x, n)
    var mat := StandardMaterial3D.new(); mat.albedo_color = Color("#5d4632"); mat.roughness = 0.95
    for k in 8:
        var a := k * TAU / 8.0
        var root := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 0.05; c.bottom_radius = 0.08; c.height = 1.6
        root.mesh = c; root.material_override = mat
        root.position = base + Vector3(cos(a) * 0.55, 0.65, sin(a) * 0.55)
        root.rotation = Vector3(sin(a) * 0.55, 0, -cos(a) * 0.55)
        add_child(root)


func _build_gate(i: int, gx := INF, gn := 28.0, chapter := 1) -> void:
    if gx == INF:
        gx = Island.TRAIL_X[i] * 0.7
    var g := Node3D.new(); g.position = Island.pos(gx, gn, -0.1); add_child(g)
    # Carved temple panels make the pillars, a lintel and flanking walls
    for side in [-1, 1]:
        for row in 2:
            _panel(g, Vector3(side * 2.6, row * 2.0, 0), Vector3(1.2, 2.0, 1.0))
        for k in 4:
            _panel(g, Vector3(side * (4.4 + k * 2.4), 0, 0), Vector3(2.4, 2.6, 0.7))
    _panel(g, Vector3(0, 4.0, 0), Vector3(6.4, 1.1, 1.1))
    var door := Node3D.new(); g.add_child(door)
    var wood := Color("#7a5a3c")
    for k in 6:
        var plank := _box(door, Vector3(-1.5 + k * 0.6, 1.95, 0), Vector3(0.56, 3.9, 0.22), wood)
        plank.material_override = wood_mat
    for y in [0.7, 3.2]:
        _box(door, Vector3(0, y, 0.13), Vector3(3.6, 0.16, 0.05), Color("#3b3a36")).material_override.metallic = 0.6
    var torch_l := model(SURVIVAL + "wooden_torch.glb", gx - 3.6, gn - 0.8, 0.0, 1.5, "height")
    var torch_r := model(SURVIVAL + "wooden_torch.glb", gx + 3.6, gn - 0.8, 0.0, 1.5, "height")
    for t in [torch_l, torch_r]:
        var l := OmniLight3D.new(); l.light_color = Color("#ffb064"); l.light_energy = 1.4; l.omni_range = 5.0; l.position = Vector3(0, 1.55, 0); t.add_child(l); l.add_to_group("flicker")
        var flame := _fire_particles(); flame.position = Vector3(0, 1.5, 0); flame.amount = 16; flame.scale_amount_min = 0.12; flame.scale_amount_max = 0.24; flame.emission_sphere_radius = 0.06; t.add_child(flame)
    var body := _interactable(door, "gate", i, Vector3(3.8, 4.0, 0.6), Vector3(0, 2.0, 0))
    var meta: Dictionary = body.get_meta("interact"); meta["chapter"] = chapter; body.set_meta("interact", meta)
    gates[("gate%d" if chapter == 1 else "c2gate%d") % i] = {"door": door, "body": body}


func _build_shrine(i: int, chapter := 1) -> void:
    var two := chapter == 2
    var x: float = Island.C2_SHRINE_X[i] if two else Island.TRAIL_X[i]
    var base_h: float = Island.c2_shrine_height(i) if two else Island.shrine_height(i)
    var s := Node3D.new(); s.position = Vector3(x, base_h - 0.1, -(Island.C2_SHRINE_N if two else Island.SHRINE_N)); add_child(s)
    var prefix := "c2arena" if two else "arena"
    var answer: int = Island.ANSWER2 if two else Island.ANSWER
    var plat := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(9, 3.0, 7); plat.mesh = pm; plat.material_override = sandstone; plat.position.y = 0.6 - 1.5; s.add_child(plat)
    plat.create_trimesh_collision()
    # Steps up from the south, with a smooth ramp underneath so walking up never snags
    for k in 3:
        var st := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(3.2, 0.2 * (k + 1), 0.7); st.mesh = sm; st.material_override = sandstone
        st.position = Vector3(0, 0.1 * (k + 1), 3.5 + (2 - k) * 0.7 + 0.35); s.add_child(st)
    var ramp := StaticBody3D.new(); var rcs := CollisionShape3D.new(); var rb := BoxShape3D.new(); rb.size = Vector3(3.2, 0.1, 2.45); rcs.shape = rb
    ramp.add_child(rcs); ramp.position = Vector3(0, 0.3, 4.55); ramp.rotation.x = atan2(0.6, 2.1); s.add_child(ramp)
    for cx in [-3.6, 3.6]:
        for cz in [-2.6, 2.6]:
            var col := model(DUNGEON + "column.glb", 0, 0, 0, 3.4, "height", 0.0, s)
            col.position = Vector3(cx, 0.6, cz)
    _panel(s, Vector3(0, 0.6, -3.0), Vector3(6.0, 3.0, 0.6))
    var ped := model(DUNGEON + "pedestal.glb", 0, 0, 0, 1.1, "height", 0.0, s)
    ped.position = Vector3(0, 0.6, 0.6)
    if i == answer:
        var seal := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = 0.32; cyl.bottom_radius = 0.32; cyl.height = 0.08; seal.mesh = cyl
        var m := StandardMaterial3D.new(); m.albedo_color = Color("#e7c27a"); m.metallic = 0.7; m.roughness = 0.3; m.emission_enabled = true; m.emission = Color("#ffcf6a"); m.emission_energy_multiplier = 0.8
        seal.material_override = m; seal.rotation_degrees.x = 90; seal.position = Vector3(0, 1.95, 0.6); s.add_child(seal); seal.add_to_group("spin")
        var glow := OmniLight3D.new(); glow.light_color = Color("#ffd27a"); glow.light_energy = 1.5; glow.omni_range = 6.0; glow.position = Vector3(0, 2.2, 0.6); s.add_child(glow)
        var gold := model(DUNGEON + "chest_with_gold.glb", 0, 0, PI, 1.0, "height", 0.0, s)
        gold.position = Vector3(2.0, 0.6, 1.4)
        _interactable(gold, "chest", i, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), prefix + str(i))
        model(DUNGEON + "coin_piles.glb", 0, 0, 0, 0.45, "height", 0.0, s).position = Vector3(-2.0, 0.6, 1.4)
    else:
        var c := model(DUNGEON + "chest.glb", 0, 0, PI, 0.85, "height", 0.0, s)
        c.position = Vector3(2.2, 0.6, 1.2)
        _interactable(c, "chest", i, Vector3(1.2, 1.0, 1.0), Vector3(0, 0.45, 0), prefix + str(i))
        model(DUNGEON + "cobweb.glb", 0, 0, 0, 1.2, "height", 0.0, s).position = Vector3(-3.4, 2.6, -2.4)
    for side in [-1, 1]:
        model(DUNGEON + "banner.glb", 0, 0, 0, 2.6, "height", 0.0, s).position = Vector3(side * 2.4, 0.6, -2.6)
    var cb := _interactable(ped, "claim", i, Vector3(1.4, 2.4, 1.4), Vector3(0, 1.0, 0))
    var cm: Dictionary = cb.get_meta("interact"); cm["chapter"] = chapter; cb.set_meta("interact", cm)


func _chest_locked(key: String) -> bool:
    var foes: Dictionary = Net.state.get("foes", {})
    if key.begins_with("arena"):
        return foes.get("guardian" + key.right(1), {}).get("alive", false)
    if key.begins_with("c2arena"):
        return foes.get("c2guardian" + key.right(1), {}).get("alive", false)
    if key == "c3arena": return foes.get("c3fireboss", {}).get("alive", false)
    if key == "c4arena": return foes.get("c4riverboss", {}).get("alive", false)
    if key == "snarena": return foes.get("snmicegiant", {}).get("alive", false)
    if key == "snstash":
        for c in Island.CREATURES:
            if String(c[0]).begins_with("sns") and Island.SPECIES[c[1]].kind in ["bandit", "gunner"] and foes.get(c[0], {}).get("alive", false): return true
        return false
    if key == "stash3" or key == "stash4":
        for c in Island.CREATURES:
            if String(c[0]).left(2) == ("c3" if key == "stash3" else "c4") and Island.SPECIES[c[1]].kind in ["bandit", "gunner"] and foes.get(c[0], {}).get("alive", false):
                if key == "stash3" or float(c[2]) < 600.0: return true
        return false
    if key == "stash" or key == "stash2":
        for c in Island.CREATURES:
            var pre := String(c[0]).left(2)
            if (pre == "c2") != (key == "stash2") or pre == "c3" or pre == "c4" or pre == "sn": continue
            if Island.SPECIES[c[1]].kind in ["bandit", "gunner"] and foes.get(c[0], {}).get("alive", false):
                return true
    return false


func _tint_chest(node: Node3D, look: String) -> void:
    if node.get_meta("look", "") == look:
        return
    node.set_meta("look", look)
    var tint: Color = {"full": Color(1.05, 0.98, 0.9), "locked": Color(0.85, 0.55, 0.5), "empty": Color(0.6, 0.6, 0.55)}[look]
    for m in node.find_children("*", "MeshInstance3D", true, false):
        var mi := m as MeshInstance3D
        for sidx in mi.mesh.get_surface_count():
            var base := mi.mesh.surface_get_material(sidx)
            if not base is StandardMaterial3D:
                continue
            var mat: StandardMaterial3D = base.duplicate()
            var c: Color = mat.albedo_color
            if look == "empty":
                var grey := c.get_luminance()
                c = Color(grey, grey, grey).lerp(Color("#756f5b"), 0.5)
            mat.albedo_color = Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a)
            mat.emission_enabled = look == "full"
            mat.emission = Color("#ffbf5a"); mat.emission_energy_multiplier = 0.18
            mi.set_surface_override_material(sidx, mat)
    if look == "empty":
        Synth.play_at("chest", node.global_position, -10.0, 0.8)


# ------------------------------------------------------------------ bandit camp
func _build_bandit_camp() -> void:
    var c := Island.BANDIT_CAMP
    model(SURVIVAL + "tent.glb", c.x - 4.0, c.y + 3.5, 0.6, 2.3, "height")
    model(SURVIVAL + "tent.glb", c.x + 3.5, c.y + 4.5, -0.5, 2.1, "height")
    var fire := model(SURVIVAL + "bonfire.glb", c.x, c.y + 1.0, 0.0, 1.2, "max")
    var l := OmniLight3D.new(); l.light_color = Color("#ff9d4f"); l.light_energy = 1.8; l.omni_range = 7.0; l.position.y = 1.0; fire.add_child(l); l.add_to_group("flicker")
    fire.add_child(_fire_particles())
    Synth.ambient("fire", fire, -10.0, 5.0)
    for k in 4:
        model(DUNGEON + ("barrel.glb" if k % 2 == 0 else "crate.glb"), c.x - 5.5 + k * 0.9, c.y - 1.5 + (k % 2) * 0.6, k * 0.7, 0.9, "height")
    model(DUNGEON + "skull.glb", c.x + 1.6, c.y + 0.2, 0.4, 0.3, "max")
    model(DUNGEON + "banner.glb", c.x + 6.0, c.y + 1.0, -1.2, 2.4, "height")
    var stash := model(DUNGEON + "chest_with_gold.glb", c.x + 2.5, c.y + 6.0, PI + 0.4, 0.95, "height")
    _interactable(stash, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), "stash")
    var sign := Label3D.new(); sign.text = "Bandit camp"; sign.font_size = 40; sign.outline_size = 8; sign.modulate = Color("#ffb4a0")
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED; sign.position = Island.pos(c.x, c.y - 3.0, 3.2); add_child(sign)


## A sack of loot (or a haunch of meat) where a creature fell.
func _make_drop(id: String, d: Dictionary) -> Node3D:
    var at: Vector3 = d.at
    var raw_only: bool = d.items.size() == 1 and d.items.has("raw")
    var node := model(DUNGEON + "coin_bag.glb" if not raw_only else SURVIVAL + "pot.glb", at.x, -at.z, 0.0, 0.55, "max")
    node.position.y = at.y + 0.02       # where the creature fell (in the caves too, not on the island above)
    node.set_meta("drop_id", id)
    if raw_only:
        var meat := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.24; meat.mesh = sm
        var mm := StandardMaterial3D.new(); mm.albedo_color = Color("#a8463b"); mm.roughness = 0.6; meat.material_override = mm
        meat.position = Vector3(0, 0.38, 0); node.add_child(meat)
    var glow := OmniLight3D.new(); glow.light_color = Color("#ffd27a"); glow.light_energy = 1.3; glow.omni_range = 3.5; glow.position.y = 0.7; node.add_child(glow)
    var tag := Label3D.new(); tag.text = "LOOT"; tag.font_size = 30; tag.outline_size = 8; tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag.modulate = Color("#ffe08a"); tag.position.y = 1.2; tag.no_depth_test = true; tag.fixed_size = false; node.add_child(tag)
    var sparkle := CPUParticles3D.new(); sparkle.amount = 10; sparkle.lifetime = 1.2; sparkle.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; sparkle.emission_sphere_radius = 0.35
    sparkle.direction = Vector3.UP; sparkle.gravity = Vector3(0, 0.5, 0); sparkle.initial_velocity_min = 0.2; sparkle.initial_velocity_max = 0.5
    var sq := QuadMesh.new(); sq.size = Vector2(0.06, 0.06)
    var sm := StandardMaterial3D.new(); sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color("#ffe9a0"); sq.material = sm
    sparkle.mesh = sq; sparkle.position.y = 0.4; node.add_child(sparkle)
    node.add_to_group("spin_slow")
    _interactable(node, "drop", 0, Vector3(1.0, 1.0, 1.0), Vector3(0, 0.4, 0), id)
    return node


# ------------------------------------------------------------------ state from the host
func _apply_state() -> void:
    if Net.state.is_empty(): return
    var flags: Dictionary = Net.state.flags
    if chapter2: chapter2.apply_state()
    if cave: cave.apply_state()
    if chapter4: chapter4.apply_state()
    if snow: snow.apply_state()
    for key in gates:
        var open: bool = flags.get(key, false) or (key == "jungle" and Net.state.get("won", false))
        var g: Dictionary = gates[key]
        var door: Node3D = g.door
        if open and door.get_meta("open", false) == false:
            door.set_meta("open", true)
            Synth.play_at("gate", door.global_position)
            var tw := create_tween(); tw.tween_property(door, "position:y", -float(g.get("drop", 4.2)), 2.4).set_trans(Tween.TRANS_SINE)
            (g.body as StaticBody3D).collision_layer = 0
    # Chests: warm wood with a faint glow while full, red-brown while locked, dull grey once emptied
    for key in chest_nodes:
        var items: Dictionary = Net.state.get("chests", {}).get(key, {})
        var look := "full"
        if items.is_empty(): look = "empty"
        elif _chest_locked(key): look = "locked"
        _tint_chest(chest_nodes[key], look)
    # Loot left by fallen creatures
    var live: Dictionary = Net.state.get("drops", {})
    for id in drops.keys():
        if not live.has(id):
            drops[id].queue_free(); drops.erase(id)
    for id in live:
        if not drops.has(id):
            drops[id] = _make_drop(id, live[id])


# ------------------------------------------------------------------ people
func _sync_avatars() -> void:
    for id in avatars.keys():
        if not Net.players.has(id) or id == Net.me():
            avatars[id].queue_free(); avatars.erase(id)
    for id in Net.players:
        if id == Net.me(): continue
        var info: Dictionary = Net.players[id]
        if not avatars.has(id):
            var a := Avatar.new(); a.setup(info.name, Island.ROLE_COLORS[info.role]); add_child(a); a.position = Island.pos(0, 1)
            avatars[id] = a
        avatars[id].set_hp(info.hp)


func _on_pose(id: int, p: Vector3, yaw: float, _pitch: float, held: String) -> void:
    if avatars.has(id):
        avatars[id].target = p; avatars[id].target_yaw = yaw; avatars[id].held = held.trim_suffix("+torch")
        avatars[id].set_torch(held.ends_with("+torch"))


func _process(_delta: float) -> void:
    _update_daylight()


func _physics_process(delta: float) -> void:
    var t := Time.get_ticks_msec() * 0.001
    for l in get_tree().get_nodes_in_group("flicker"):
        (l as OmniLight3D).light_energy = 1.6 + sin(t * 13.0 + l.get_instance_id()) * 0.25 + sin(t * 23.0) * 0.15
    for s in get_tree().get_nodes_in_group("spin"):
        (s as Node3D).rotate_y(delta * 0.8)
    for s in get_tree().get_nodes_in_group("spin_slow"):
        (s as Node3D).rotate_y(delta * 0.6)


# ------------------------------------------------------------------ effects
## A visible bullet: a glowing round flies from the muzzle to the hit point, leaving a fading
## streak, with a spark where it lands.
func tracer(a: Vector3, b: Vector3, color: Color) -> void:
    # a shot aimed at you stops short of your eyes, so it doesn't sweep across the whole screen
    if player and b.distance_to(player.camera.global_position) < 2.5 and a.distance_to(b) > 3.0:
        b = b + (a - b).normalized() * 2.5
    var dist := a.distance_to(b)
    if dist < 0.1:
        return
    var dir := (b - a) / dist
    var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
    var glow := StandardMaterial3D.new(); glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    glow.albedo_color = Color("#fff1b8"); glow.emission_enabled = true; glow.emission = color.lightened(0.3); glow.emission_energy_multiplier = 3.0
    var slug := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.035; cap.height = 0.9; slug.mesh = cap
    slug.material_override = glow; slug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(slug)
    slug.look_at_from_position(a, b, up); slug.rotate_object_local(Vector3.RIGHT, PI / 2)
    var light := OmniLight3D.new(); light.light_color = color; light.light_energy = 1.2; light.omni_range = 2.5; slug.add_child(light)
    var fly := dist / 110.0
    var tw := create_tween(); tw.tween_property(slug, "global_position", b, fly)
    tw.tween_callback(func():
        _spark(b, color)
        slug.queue_free())
    # streak along the path
    var streak := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = 0.016; cyl.bottom_radius = 0.03; cyl.height = dist; cyl.radial_segments = 6
    streak.mesh = cyl
    var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    sm.albedo_color = Color(color.lightened(0.45), 0.8); sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
    streak.material_override = sm; streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(streak)
    streak.look_at_from_position((a + b) * 0.5, b, up); streak.rotate_object_local(Vector3.RIGHT, PI / 2)
    var tw2 := create_tween(); tw2.tween_property(sm, "albedo_color:a", 0.0, 0.5); tw2.tween_callback(streak.queue_free)


func _spark(at: Vector3, color: Color) -> void:
    var p := CPUParticles3D.new(); p.one_shot = true; p.amount = 14; p.lifetime = 0.35; p.explosiveness = 1.0
    p.spread = 180.0; p.initial_velocity_min = 2.0; p.initial_velocity_max = 5.0; p.gravity = Vector3(0, -9, 0)
    p.scale_amount_min = 0.5; p.scale_amount_max = 1.0
    var q := BoxMesh.new(); q.size = Vector3(0.025, 0.025, 0.06)
    var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = color.lightened(0.5)
    q.material = m; p.mesh = q
    add_child(p); p.global_position = at; p.emitting = true
    get_tree().create_timer(0.8).timeout.connect(p.queue_free)


func _on_flare(at: Vector3, role: int) -> void:
    var f := Node3D.new(); add_child(f); f.global_position = at
    var col: Color = Island.ROLE_COLORS[role]
    var l := OmniLight3D.new(); l.light_color = col.lightened(0.3); l.light_energy = 4.0; l.omni_range = 14.0; l.position.y = 0.6; f.add_child(l); l.add_to_group("flicker")
    var beam := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 0.05; c.bottom_radius = 0.25; c.height = 40; beam.mesh = c; beam.position.y = 20
    var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(col, 0.35); m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
    beam.material_override = m; f.add_child(beam)
    f.add_child(_fire_particles())
    var tw := create_tween(); tw.tween_interval(45.0); tw.tween_callback(f.queue_free)
