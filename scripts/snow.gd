extends Node3D
## Chapter 4, "The Frozen Pass": the Ember Caves come out onto snowy mountains.
## Frostgate Camp (checkpoint) -> a fork with three routes (north ridge, frozen lake, south gorge) ->
## the Shepherd's Hut (checkpoint) where they meet -> the last climb -> the Ice Giant's plateau ->
## the pass down to the river valley (Chapter 5). Built far east; positions use the island's (x, north).

const DUNGEON := "res://assets/dungeon/"
const SURVIVAL := "res://assets/survival/"
const NATURE := "res://assets/nature/"
const STEP := 2.0
const N_MIN := -96.0
const N_MAX := 96.0

var world: Node3D
var map_texture: ImageTexture
var _rng := RandomNumberGenerator.new()
var ice_mat: StandardMaterial3D


func _ready() -> void:
    _rng.seed = 55
    ice_mat = StandardMaterial3D.new(); ice_mat.albedo_color = Color(0.72, 0.88, 0.96, 0.92); ice_mat.roughness = 0.08; ice_mat.metallic_specular = 0.9
    ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _terrain()
    _cave_mouth()
    _frostgate_camp()
    _fork_signs()
    _frozen_lake()
    _gorge_camp()
    _shepherds_hut()
    _remains()
    _plateau()
    _plants()


func apply_state() -> void:
    pass


func marks() -> Array:
    return [[Island.SN_X0 + 3.0, 0.0, "Cave", Color("#ff7a3a")], [Island.SN_CAMP_X, 0.0, "Frostgate Camp", Color("#ffb04a")],
            [Island.SN_FORK[0], Island.sn_n(Island.SN_FORK[0]), "Fork", Color("#c8a97a")],
            [1395.0, Island.sn_n(1395.0, 0), "North ridge", Color("#dfe8f0")], [1395.0, Island.sn_n(1395.0, 1), "Frozen lake", Color("#7fc8e8")],
            [1395.0, Island.sn_n(1395.0, 2), "South gorge", Color("#e05a4a")], [Island.SN_HUT_X, Island.sn_n(Island.SN_HUT_X), "Shepherd's Hut", Color("#ffb04a")],
            [Island.SN_ARENA_X, 0.0, "Ice Giant", Color("#7fd8ff")], [Island.SN_ALTAR_X + 8.0, 0.0, "The pass", Color("#f0e0b0")]]


# ------------------------------------------------------------------ ground
func _terrain() -> void:
    var x0 := Island.SN_X0 - 14.0
    var x1 := Island.SN_X1 + 16.0
    var w := int((x1 - x0) / STEP) + 1
    var d := int((N_MAX - N_MIN) / STEP) + 1
    var heights := PackedFloat32Array(); heights.resize(w * d)
    for j in d:
        for i in w:
            heights[j * w + i] = Island.sn_height(x0 + i * STEP, N_MAX - j * STEP)
    var verts := PackedVector3Array(); var norms := PackedVector3Array(); var cols := PackedColorArray(); var uvs := PackedVector2Array()
    verts.resize(w * d); norms.resize(w * d); cols.resize(w * d); uvs.resize(w * d)
    var img := Image.create(w, d, false, Image.FORMAT_RGB8)
    for j in d:
        for i in w:
            var k := j * w + i
            var x := x0 + i * STEP; var n := N_MAX - j * STEP
            var h := heights[k]
            var hl := heights[k - 1] if i > 0 else h
            var hr := heights[k + 1] if i < w - 1 else h
            var hu := heights[k - w] if j > 0 else h
            var hd := heights[k + w] if j < d - 1 else h
            var nor := Vector3(hl - hr, 2.0 * STEP, hu - hd).normalized()
            verts[k] = Vector3(x, h, -n); norms[k] = nor; uvs[k] = Vector2(x, -n)
            var c := Island.sn_paint(x, n, h, 1.0 - nor.y)
            cols[k] = c
            var col := Color("#e8eef4").lerp(Color("#b9a98a"), c.g).lerp(Color("#6f6a66"), c.b).lerp(Color("#8fcbe6"), c.a)
            col = col.darkened(clampf((h - 60.0) / 140.0, 0.0, 0.25))
            img.set_pixel(i, j, col)
    var idx := PackedInt32Array()
    for j in d - 1:
        for i in w - 1:
            var a := j * w + i
            idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
    var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = norms; arrays[Mesh.ARRAY_COLOR] = cols
    arrays[Mesh.ARRAY_TEX_UV] = uvs; arrays[Mesh.ARRAY_INDEX] = idx
    var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var mat: ShaderMaterial = (world.get_node("Terrain") as MeshInstance3D).material_override.duplicate()
    mat.set_shader_parameter("snow", 1.0)
    var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.name = "SnowTerrain"; add_child(mi)
    var body := StaticBody3D.new()
    var shape := ConcavePolygonShape3D.new(); shape.set_faces(mesh.get_faces()); shape.backface_collision = true
    var cs := CollisionShape3D.new(); cs.shape = shape; body.add_child(cs); add_child(body)
    map_texture = ImageTexture.create_from_image(img)
    set_meta("map_origin", Vector2(x0, N_MAX)); set_meta("map_step", STEP)
    var mid := (x0 + x1) * 0.5
    for wall in [[Vector3(mid, 60, -(N_MAX - 4.0)), Vector3(x1 - x0, 200, 2)], [Vector3(mid, 60, -(N_MIN + 4.0)), Vector3(x1 - x0, 200, 2)],
                 [Vector3(x0 + 6.0, 60, 0), Vector3(2, 200, N_MAX - N_MIN)], [Vector3(x1 - 4.0, 60, 0), Vector3(2, 200, N_MAX - N_MIN)]]:
        world._invisible_wall(wall[0], wall[1])


# ------------------------------------------------------------------ helpers
func _put(path: String, x: float, side: float, yaw: float, size: float, fit := "height", lift := 0.0, route := 1) -> Node3D:
    return world.model(path, x, Island.sn_n(x, route) + side, yaw, size, fit, lift, self)


func _sign(x: float, side: float, text: String, route := 1, colour := Color("#bc976a")) -> Node3D:
    var s := Node3D.new(); s.position = Island.sn_point(x, route, side); s.rotation.y = -PI / 2; add_child(s)
    world._box(s, Vector3(0, 0.9, -0.12), Vector3(0.16, 1.8, 0.16), Color("#594b36"))
    world._box(s, Vector3(0, 1.6, 0), Vector3(2.6, 0.6, 0.12), colour)
    var l := Label3D.new(); l.text = text; l.font_size = 40; l.outline_size = 6; l.modulate = Color("#2a1d10"); l.outline_modulate = Color(1, 0.95, 0.85, 0.5)
    l.position = Vector3(0, 1.6, 0.08); l.pixel_size = 0.006; s.add_child(l)
    return s


func _note(at: Vector3, text: String) -> void:
    var n := Label3D.new(); n.text = text; n.font_size = 24; n.outline_size = 8; n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    n.modulate = Color("#fff3dc"); n.position = at; add_child(n)


func _campfire(x: float, side: float, route := 1) -> Node3D:
    var fire := _put(SURVIVAL + "bonfire.glb", x, side, 0.3, 1.3, "max", 0.0, route)
    var light := OmniLight3D.new(); light.light_color = Color("#ffae5c"); light.light_energy = 2.4; light.omni_range = 11.0; light.shadow_enabled = true
    light.position.y = 1.1; fire.add_child(light); light.add_to_group("flicker")
    fire.add_child(world._fire_particles())
    world._interactable(fire, "fire", 0, Vector3(1.6, 1.2, 1.6), Vector3(0, 0.6, 0))
    Synth.ambient("fire", fire, -12.0, 5.0)
    return fire


func _barrel(x: float, side: float, route := 1) -> void:
    var b := _put(DUNGEON + "barrel.glb", x, side, 0.0, 1.0, "height", 0.0, route)
    world._interactable(b, "spring", 0, Vector3(1.0, 1.2, 1.0), Vector3(0, 0.5, 0))


func _chest(x: float, side: float, yaw: float, key: String, gold := false, route := 1) -> void:
    var c := _put(DUNGEON + ("chest_with_gold.glb" if gold else "chest.glb"), x, side, yaw, 0.95, "height", 0.0, route)
    world._interactable(c, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), key)


# ------------------------------------------------------------------ places
func _cave_mouth() -> void:
    var at := Island.sn_point(Island.SN_X0 + 3.0, 1, 0.0)
    var arch := Node3D.new(); arch.position = at; arch.rotation.y = -PI / 2; add_child(arch)
    var dark := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(4.0, 4.6); dark.mesh = q
    var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.03, 0.02, 0.015); dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dark.material_override = dm
    dark.position = Vector3(0, 2.3, -0.6); arch.add_child(dark)
    for side in [-1.0, 1.0]:
        world._box(arch, Vector3(side * 2.4, 2.4, 0), Vector3(0.9, 4.8, 1.2), Color("#6c6460"))
    world._box(arch, Vector3(0, 5.0, 0), Vector3(5.8, 0.8, 1.3), Color("#6c6460"))
    var back := Node3D.new(); back.position = at + Vector3(0.8, 0, 0); add_child(back)
    world._interactable(back, "sn_back", 0, Vector3(1.6, 3.6, 4.0), Vector3(0, 1.8, 0))
    _note(at + Vector3(2.0, 3.6, 0), "Back to the Ember Caves")


func _frostgate_camp() -> void:
    var x := Island.SN_CAMP_X
    _campfire(x, 0.0)
    _put(SURVIVAL + "tent.glb", x - 4.0, 6.0, 0.9, 2.4)
    _put(SURVIVAL + "tent.glb", x + 4.0, -6.5, -0.7, 2.2)
    _put(SURVIVAL + "wood_log.glb", x + 2.2, 1.6, 1.0, 1.3, "max")
    _barrel(x - 3.0, -4.5)
    _chest(x + 5.0, 5.0, PI, "sncamp")
    _sign(x + 7.0, -3.5, "Frostgate Camp")
    _note(Island.sn_point(x + 7.0, 1, -3.5, 2.6), "Chapter 4 · checkpoint\nThree ways lead east. They meet again at the Shepherd's Hut.")


func _fork_signs() -> void:
    var x := Island.SN_FORK[0] - 4.0
    var post := Node3D.new(); post.position = Island.sn_point(x, 1, 3.0); add_child(post)
    world._box(post, Vector3(0, 1.3, 0), Vector3(0.18, 2.6, 0.18), Color("#594b36"))
    for r in 3:
        var arm := Node3D.new(); arm.position = Vector3(0.2, 2.2 - r * 0.45, 0); arm.rotation.y = [-0.6, 0.0, 0.6][r] - PI / 2; post.add_child(arm)
        world._box(arm, Vector3(0, 0, 0.9), Vector3(0.1, 0.32, 1.8), [Color("#d8dde2"), Color("#9fd0e6"), Color("#c9785a")][r])
        for face in [-1.0, 1.0]:
            var l := Label3D.new(); l.text = Island.SN_ROUTES[r]; l.font_size = 30; l.outline_size = 6
            l.position = Vector3(face * 0.07, 0.0, 0.95); l.rotation.y = face * PI / 2
            l.modulate = Color("#2a1d10"); l.outline_modulate = Color(1, 1, 1, 0.6); l.pixel_size = 0.005; arm.add_child(l)


func _frozen_lake() -> void:
    var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var x := Island.SN_LAKE[0] + 2.0
    var prev := []
    while x <= Island.SN_LAKE[1] - 2.0:
        var c := Island.sn_n(x, 1); var y := Island.sn_ph(x, 1) + 0.05
        var half := 10.5 * smoothstep(Island.SN_LAKE[0], Island.SN_LAKE[0] + 10.0, x) * (1.0 - smoothstep(Island.SN_LAKE[1] - 10.0, Island.SN_LAKE[1], x)) + 0.5
        var row := [Vector3(x, y, -(c - half)), Vector3(x, y, -(c + half))]
        if prev.size():
            for v in [prev[0], prev[1], row[0], row[0], prev[1], row[1]]:
                st.set_uv(Vector2(v.x * 0.1, v.z * 0.1)); st.add_vertex(v)
        prev = row
        x += 2.0
    st.generate_normals()
    var lake := MeshInstance3D.new(); lake.mesh = st.commit(); lake.material_override = ice_mat
    lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(lake)
    for k in 14:      # a few cracks in the ice
        var cx := _rng.randf_range(Island.SN_LAKE[0] + 12.0, Island.SN_LAKE[1] - 12.0)
        var crack := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(_rng.randf_range(1.5, 4.0), 0.01, 0.05); crack.mesh = cb
        var cm := StandardMaterial3D.new(); cm.albedo_color = Color(0.92, 0.97, 1.0); cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; crack.material_override = cm
        crack.position = Island.sn_point(cx, 1, _rng.randf_range(-7.0, 7.0), 0.07); crack.rotation.y = _rng.randf() * TAU; add_child(crack)
    _sign(Island.SN_LAKE[0] - 2.0, 8.0, "Frozen lake", 1, Color("#9fd0e6"))


func _gorge_camp() -> void:
    var x := 1382.0; var r := 2
    _campfire(x, 0.0, r)
    _put(SURVIVAL + "tent.glb", x - 4.0, 4.0, 0.4, 2.3, "height", 0.0, r)
    _put(SURVIVAL + "tent.glb", x + 4.0, -4.5, -0.6, 2.2, "height", 0.0, r)
    for k in 4:
        _put(DUNGEON + ("barrel.glb" if k % 2 == 0 else "crate.glb"), x - 2.0 + k * 1.1, 5.2, k * 0.5, 0.9, "height", 0.0, r)
    _chest(x + 2.5, -5.5, 0.3, "snstash", true, r)
    _note(Island.sn_point(x, r, 0.0, 3.4), "Bandits' winter camp")


func _shepherds_hut() -> void:
    var x := Island.SN_HUT_X
    var hut := Node3D.new(); hut.position = Island.sn_point(x - 6.0, 1, 7.0); add_child(hut)
    var wood := Color("#6a4a2e")
    world._box(hut, Vector3(0, 1.3, -2.2), Vector3(6.0, 2.6, 0.3), wood)
    world._box(hut, Vector3(-2.9, 1.3, 0), Vector3(0.3, 2.6, 4.4), wood)
    world._box(hut, Vector3(2.9, 1.3, 0), Vector3(0.3, 2.6, 4.4), wood)
    world._box(hut, Vector3(-2.0, 1.3, 2.2), Vector3(2.0, 2.6, 0.3), wood)
    world._box(hut, Vector3(2.0, 1.3, 2.2), Vector3(2.0, 2.6, 0.3), wood)
    var roof := MeshInstance3D.new(); var pm := PrismMesh.new(); pm.size = Vector3(6.8, 1.6, 5.2); roof.mesh = pm
    var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.92, 0.95, 0.98); roof.material_override = rm; roof.position.y = 3.4; hut.add_child(roof)
    for b in hut.get_children():
        if b is MeshInstance3D and b != roof:
            var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = ((b as MeshInstance3D).mesh as BoxMesh).size
            cs.shape = sh; sb.add_child(cs); sb.position = (b as Node3D).position; hut.add_child(sb)
    _campfire(x, -2.0)
    _barrel(x + 3.5, -5.0)
    _chest(x - 6.0, 6.5, PI, "snhut")
    _sign(x + 7.0, -4.0, "Shepherd's Hut")
    _note(Island.sn_point(x + 7.0, 1, -4.0, 2.6), "Checkpoint · the three ways meet here")


func _remains() -> void:
    for i in Island.REMAINS_SN.size():
        var r: Array = Island.REMAINS_SN[i]
        var at := Island.sn_point(r[0], r[1], r[2], 0.02)
        var sk: Node3D = world.chapter2.skeleton(at, _rng.randf() * TAU, self)
        world._interactable(sk, "remains_sn", i, Vector3(1.8, 0.8, 1.2), Vector3(0.3, 0.3, 0))
        var satchel: Node3D = world.model(SURVIVAL + "backpack.glb", 0, 0, 0.0, 0.5, "max", 0.0, self)
        satchel.position = at + Vector3(1.2, 0, 0.6)
        world._interactable(satchel, "chest", i, Vector3(0.8, 0.8, 0.8), Vector3(0, 0.25, 0), "snsatchel%d" % i)


## The Ice Giant's plateau: ice pillars to hide behind, the altar of the fourth seal, and the pass beyond.
func _plateau() -> void:
    var x := Island.SN_ARENA_X
    for k in 7:
        var a := float(k) / 7.0 * TAU + 0.3
        var p := Island.pos(x + cos(a) * 17.0, sin(a) * 17.0)
        var pillar := StaticBody3D.new(); pillar.position = p; add_child(pillar)
        var m := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.7; cm.bottom_radius = 1.3; cm.height = 9.0; cm.radial_segments = 6
        m.mesh = cm; m.material_override = ice_mat; m.position.y = 4.5; pillar.add_child(m)
        var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new(); sh.radius = 1.1; sh.height = 9.0; cs.shape = sh; cs.position.y = 4.5; pillar.add_child(cs)
    var altar := Node3D.new(); altar.position = Island.pos(Island.SN_ALTAR_X, 0.0); add_child(altar)
    var plinth := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(2.0, 1.2, 2.0); plinth.mesh = pb; plinth.material_override = world.sandstone; plinth.position.y = 0.6; altar.add_child(plinth)
    var seal := MeshInstance3D.new(); var sc := CylinderMesh.new(); sc.top_radius = 0.4; sc.bottom_radius = 0.4; sc.height = 0.09; seal.mesh = sc
    var smat := StandardMaterial3D.new(); smat.albedo_color = Color("#dff6ff"); smat.metallic = 0.6; smat.emission_enabled = true; smat.emission = Color("#9fe8ff"); smat.emission_energy_multiplier = 1.4
    seal.material_override = smat; seal.rotation_degrees.z = 90; seal.position = Vector3(0, 1.75, 0); altar.add_child(seal); seal.add_to_group("spin")
    var glow := OmniLight3D.new(); glow.light_color = Color("#bfeeff"); glow.light_energy = 2.0; glow.omni_range = 7.0; glow.position.y = 2.2; altar.add_child(glow)
    var cb: StaticBody3D = world._interactable(altar, "claim", 0, Vector3(2.2, 2.6, 2.2), Vector3(0, 1.2, 0))
    var meta: Dictionary = cb.get_meta("interact"); meta["chapter"] = 6; cb.set_meta("interact", meta)
    _chest(Island.SN_ALTAR_X - 1.0, 5.0, PI, "snarena", true)
    # the way down to the river valley
    var way := Node3D.new(); way.position = Island.pos(Island.SN_ALTAR_X + 8.0, 0.0); add_child(way)
    for side in [-1.0, 1.0]:
        world._box(way, Vector3(0, 1.6, side * 2.2), Vector3(0.6, 3.2, 0.6), Color("#6c6460"))
        var fl: CPUParticles3D = world._fire_particles(); fl.position = Vector3(0, 3.4, side * 2.2); way.add_child(fl)
    world._interactable(way, "sn_pass", 0, Vector3(2.0, 3.4, 4.0), Vector3(0, 1.7, 0))
    _note(Island.pos(Island.SN_ALTAR_X + 8.0, 0.0, 4.2), "The pass down to the river valley (Chapter 5)")


func _plants() -> void:
    var pines := []; var rocks := []; var dead := []
    for k in 1100:
        var x := _rng.randf_range(Island.SN_X0 + 14.0, Island.SN_X1 - 10.0)
        var n := _rng.randf_range(N_MIN + 6.0, N_MAX - 6.0)
        var near := false
        for r in 3:
            if absf(n - Island.sn_n(x, r)) < 7.0: near = true
        if near: continue
        if x > Island.SN_LAKE[0] and x < Island.SN_LAKE[1] and absf(n - Island.sn_n(x, 1)) < 14.0: continue
        var flat_spot := false
        for fl in Island.sn_flats():
            if Vector2(x - fl[0], n - fl[1]).length() < fl[2] + 2.0: flat_spot = true
        if flat_spot: continue
        var r2 := _rng.randf()
        if r2 < 0.55: pines.append(Vector2(x, n))
        elif r2 < 0.85: rocks.append(Vector2(x, n))
        elif r2 < 0.92: dead.append(Vector2(x, n))
    world.scatter_tiled(NATURE + "pine_trees.glb", pines, Vector2(7.0, 13.0))
    world.scatter_tiled(NATURE + "rocks.glb", rocks, Vector2(0.8, 3.4), 160.0)
    world.scatter_tiled(NATURE + "dead_trees.glb", dead, Vector2(4.0, 7.0))
