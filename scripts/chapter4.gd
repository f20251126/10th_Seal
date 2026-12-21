extends Node3D
## Chapter 4, "The City of the Seal-Makers": out of the Ember Caves into a long river valley.
## Sunrise Camp (checkpoint) -> badlands and jackal packs -> the dacoit hideout -> along the river ->
## Potter's Rest (checkpoint) -> the ruined lower town with its brick drains and clay sentinels ->
## the city wall and gateway (a riddle) -> the citadel streets -> the Great Bath and the River Guardian.
## The valley is built far east of everything else; positions use the island's (x, north) convention.

const DUNGEON := "res://assets/dungeon/"
const SURVIVAL := "res://assets/survival/"
const NATURE := "res://assets/nature/"
const CITY := "res://assets/city/"
const STEP := 2.0                     # terrain grid spacing in metres
const N_MIN := -72.0
const N_MAX := 72.0

var world: Node3D
var map_texture: ImageTexture
var gate_door: Node3D
var _rng := RandomNumberGenerator.new()
var brick: StandardMaterial3D


func _ready() -> void:
    _rng.seed = 44
    brick = StandardMaterial3D.new(); brick.albedo_color = Color("#b7744a"); brick.roughness = 0.95
    _terrain()
    _river()
    _cave_mouth()
    _sunrise_camp()
    _dacoit_hideout()
    _potters_rest()
    _lower_town()
    _remains()
    _city_wall()
    _citadel()
    _great_bath()
    _plants()


func apply_state() -> void:
    var open: bool = Net.state.get("flags", {}).get("c4gate", false)
    if gate_door and gate_door.visible == open:
        gate_door.visible = not open
        for b in gate_door.find_children("*", "StaticBody3D", true, false):
            (b as StaticBody3D).collision_layer = 0 if open else 1


# ------------------------------------------------------------------ ground
func _terrain() -> void:
    var x0 := Island.C4_X0 - 14.0
    var x1 := Island.C4_X1 + 16.0
    var w := int((x1 - x0) / STEP) + 1
    var d := int((N_MAX - N_MIN) / STEP) + 1
    var heights := PackedFloat32Array(); heights.resize(w * d)
    for j in d:
        for i in w:
            heights[j * w + i] = Island.c4_height(x0 + i * STEP, N_MAX - j * STEP)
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
            var c := Island.c4_paint(x, n, h, 1.0 - nor.y)
            cols[k] = c
            # map colours: sand, road, rock, river
            var col := Color("#c9b07a").lerp(Color("#a88a5c"), c.g).lerp(Color("#8a8277"), c.b)
            col = col.lerp(Color("#7d9a52"), clampf(c.a * 1.2, 0.0, 1.0) * 0.6)
            if absf(n - Island.c4_river_n(x)) < 5.0 and x < Island.C4_X1: col = Color("#3f8fa3")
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
    var terrain: MeshInstance3D = world.get_node("Terrain")
    var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = terrain.material_override; mi.name = "ValleyTerrain"
    add_child(mi)
    var body := StaticBody3D.new()
    var shape := ConcavePolygonShape3D.new(); shape.set_faces(mesh.get_faces()); shape.backface_collision = true
    var cs := CollisionShape3D.new(); cs.shape = shape; body.add_child(cs); add_child(body)
    map_texture = ImageTexture.create_from_image(img)
    set_meta("map_origin", Vector2(x0, N_MAX)); set_meta("map_step", STEP)
    # keep everyone in the valley
    var mid := (x0 + x1) * 0.5
    for wall in [[Vector3(mid, 30, -(N_MAX - 4.0)), Vector3(x1 - x0, 160, 2)], [Vector3(mid, 30, -(N_MIN + 4.0)), Vector3(x1 - x0, 160, 2)],
                 [Vector3(x0 + 6.0, 30, 0), Vector3(2, 160, N_MAX - N_MIN)], [Vector3(x1 - 4.0, 30, 0), Vector3(2, 160, N_MAX - N_MIN)]]:
        world._invisible_wall(wall[0], wall[1])


## The river running beside the road, fed from the hills (swimmable).
func _river() -> void:
    var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var x := Island.C4_X0 + 4.0
    var prev := []
    while x <= Island.C4_X1 - 6.0:
        var rn := Island.c4_river_n(x); var y := Island.c4_ph(x) - 1.1
        var row := [Vector3(x, y, -(rn - 6.5)), Vector3(x, y, -(rn + 6.5))]
        if prev.size():
            for v in [prev[0], prev[1], row[0], row[0], prev[1], row[1]]:
                st.set_uv(Vector2(v.x * 0.2, v.z * 0.2)); st.add_vertex(v)
        prev = row
        if int(x) % 8 == 0:
            world.add_water(x, rn, 8.2, 12.0, y)
        x += 2.0
    st.generate_normals()
    var river := MeshInstance3D.new(); river.mesh = st.commit()
    var wm := ShaderMaterial.new(); wm.shader = load("res://shaders/water.gdshader"); river.material_override = wm
    river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(river)
    var amb := Node3D.new(); amb.position = Island.pos(620.0, Island.c4_river_n(620.0)); add_child(amb)
    Synth.ambient("surf", amb, -18.0, 30.0)


# ------------------------------------------------------------------ small helpers
func _put(path: String, x: float, side: float, yaw: float, size: float, fit := "height", lift := 0.0) -> Node3D:
    return world.model(path, x, Island.c4_n(x) + side, yaw, size, fit, lift, self)


func _sign(x: float, side: float, text: String, colour := Color("#bc976a")) -> Node3D:
    var s := Node3D.new(); s.position = Island.c4_point(x, side); add_child(s)
    s.rotation.y = -PI / 2      # faces back down the road (west)
    world._box(s, Vector3(0, 0.9, -0.12), Vector3(0.16, 1.8, 0.16), Color("#594b36"))
    world._box(s, Vector3(0, 1.6, 0), Vector3(2.6, 0.6, 0.12), colour)
    var l := Label3D.new(); l.text = text; l.font_size = 40; l.outline_size = 6; l.modulate = Color("#2a1d10"); l.outline_modulate = Color(1, 0.95, 0.85, 0.5)
    l.position = Vector3(0, 1.6, 0.08); l.pixel_size = 0.006; s.add_child(l)
    return s


func _note(at: Vector3, text: String) -> void:
    var n := Label3D.new(); n.text = text; n.font_size = 24; n.outline_size = 8; n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    n.modulate = Color("#fff3dc"); n.position = at; add_child(n)


func _campfire(x: float, side: float) -> Node3D:
    var fire := _put(SURVIVAL + "bonfire.glb", x, side, 0.3, 1.3, "max")
    var light := OmniLight3D.new(); light.light_color = Color("#ffae5c"); light.light_energy = 2.0; light.omni_range = 10.0; light.shadow_enabled = true
    light.position.y = 1.1; fire.add_child(light); light.add_to_group("flicker")
    fire.add_child(world._fire_particles())
    world._interactable(fire, "fire", 0, Vector3(1.6, 1.2, 1.6), Vector3(0, 0.6, 0))
    Synth.ambient("fire", fire, -12.0, 5.0)
    return fire


func _barrel(x: float, side: float) -> void:
    var b := _put(DUNGEON + "barrel.glb", x, side, 0.0, 1.0)
    world._interactable(b, "spring", 0, Vector3(1.0, 1.2, 1.0), Vector3(0, 0.5, 0))


func _chest(x: float, side: float, yaw: float, key: String, gold := false) -> void:
    var c := _put(DUNGEON + ("chest_with_gold.glb" if gold else "chest.glb"), x, side, yaw, 0.95)
    world._interactable(c, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), key)


## A model at its natural scale times `s`, standing with its own origin on the ground.
func _place(path: String, at: Vector3, yaw: float, s: float, collide := true) -> Node3D:
    var inst: Node3D = (load(path) as PackedScene).instantiate()
    var holder := Node3D.new(); holder.position = at; holder.rotation.y = yaw; add_child(holder)
    holder.add_child(inst); inst.scale = Vector3.ONE * s
    if collide:
        for m in inst.find_children("*", "MeshInstance3D", true, false):
            (m as MeshInstance3D).create_trimesh_collision()
        for cs in inst.find_children("*", "CollisionShape3D", true, false):
            var sh := (cs as CollisionShape3D).shape
            if sh is ConcavePolygonShape3D: (sh as ConcavePolygonShape3D).backface_collision = true
    return holder


func _warm(node: Node3D, tint: Color) -> void:
    for m in node.find_children("*", "MeshInstance3D", true, false):
        var mi := m as MeshInstance3D
        for sidx in mi.mesh.get_surface_count():
            var base := mi.mesh.surface_get_material(sidx)
            if base is StandardMaterial3D:
                var mat: StandardMaterial3D = base.duplicate(); mat.albedo_color = mat.albedo_color * tint
                mi.set_surface_override_material(sidx, mat)


func _brick_wall(a: Vector3, b: Vector3, h: float, thick := 1.4) -> void:
    var mid := (a + b) * 0.5; var length := Vector2(b.x - a.x, b.z - a.z).length()
    var body := StaticBody3D.new(); add_child(body)
    body.position = Vector3(mid.x, minf(a.y, b.y) - 1.0 + (h + 1.0) * 0.5, mid.z)
    body.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
    var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(length, h + 1.0, thick); mi.mesh = bm
    mi.material_override = world.sandstone if world.get("sandstone") else brick; body.add_child(mi)
    var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = bm.size; cs.shape = sh; body.add_child(cs)


# ------------------------------------------------------------------ places
func _cave_mouth() -> void:
    # the tunnel from the Fire Guardian's hall comes out in the cliff at the west end
    var at := Island.c4_point(Island.C4_X0 + 3.0, 0.0)
    var arch := Node3D.new(); arch.position = at; arch.rotation.y = -PI / 2; add_child(arch)
    var dark := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(4.0, 4.6); dark.mesh = q
    var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.02, 0.015, 0.01); dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dark.material_override = dm
    dark.position = Vector3(0, 2.3, -0.6); arch.add_child(dark)
    for side in [-1.0, 1.0]:
        world._box(arch, Vector3(side * 2.4, 2.4, 0), Vector3(0.9, 4.8, 1.2), Color("#7a6a58"))
    world._box(arch, Vector3(0, 5.0, 0), Vector3(5.8, 0.8, 1.3), Color("#7a6a58"))
    var back := Node3D.new(); back.position = at + Vector3(0.8, 0, 0); add_child(back)
    world._interactable(back, "c4_back", 0, Vector3(1.6, 3.6, 4.0), Vector3(0, 1.8, 0))
    _note(at + Vector3(2.0, 3.6, 0), "Back up to the Frozen Pass")


func _sunrise_camp() -> void:
    var x := Island.C4_CAMP_X
    _campfire(x, 0.0)
    _put(SURVIVAL + "tent.glb", x - 4.0, 6.0, 0.9, 2.4)
    _put(SURVIVAL + "tent.glb", x + 4.5, -6.5, -0.7, 2.2)
    _put(SURVIVAL + "wood_log.glb", x + 2.2, 1.6, 1.0, 1.3, "max")
    _barrel(x - 3.0, -4.5)
    _chest(x + 5.0, 5.0, PI, "c4camp")
    _sign(x + 7.0, -3.5, "Sunrise Camp")
    _note(Island.c4_point(x + 7.0, -3.5, 2.6), "Chapter 4 · checkpoint\nThe city of the seal-makers lies east, along the river")


func _dacoit_hideout() -> void:
    var x := Island.C4_DACOIT_X; var s := -12.0
    _campfire(x, s)
    _put(SURVIVAL + "tent.glb", x - 5.0, s - 4.0, 0.4, 2.4)
    _put(SURVIVAL + "tent.glb", x + 5.0, s - 5.0, -0.5, 2.3)
    for k in 6:
        _put(DUNGEON + ("barrel.glb" if k % 2 == 0 else "crate.glb"), x - 4.0 + k * 1.2, s + 5.0 + (k % 2) * 0.6, k * 0.5, 0.9)
    _put(DUNGEON + "banner.glb", x + 7.0, s + 2.0, -1.2, 2.6)
    _chest(x + 2.0, s - 6.0, 0.3, "stash4", true)
    _put(CITY + "toy_cart.glb", x - 7.0, s + 1.0, 0.8, 3.6, "max")
    _note(Island.c4_point(x, s, 3.4), "Dacoit hideout")


func _potters_rest() -> void:
    var x := Island.C4_POTTER_X; var s := -9.0
    _campfire(x, s)
    _put(SURVIVAL + "tent.glb", x - 5.0, s - 4.5, 0.8, 2.4)
    _barrel(x + 3.5, s - 3.5)
    _chest(x + 4.0, s + 4.0, PI, "c4potter")
    # a domed brick kiln with a glow inside, and a cart of pots
    var kiln := Node3D.new(); kiln.position = Island.c4_point(x - 6.0, s + 5.0); add_child(kiln)
    var dome := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 1.6; sm.height = 2.4; dome.mesh = sm; dome.material_override = brick; dome.position.y = 0.6; kiln.add_child(dome)
    var glow := OmniLight3D.new(); glow.light_color = Color("#ff8a3a"); glow.light_energy = 1.2; glow.omni_range = 4.0; glow.position = Vector3(0, 0.6, 1.8); kiln.add_child(glow)
    for k in 7:
        var pot := MeshInstance3D.new(); var pm := SphereMesh.new(); pm.radius = 0.28; pm.height = 0.5; pot.mesh = pm
        var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color("#a5532e").lerp(Color("#6b2a18"), float(k % 3) * 0.3); pot.material_override = pmat
        pot.position = Island.c4_point(x - 2.0 + (k % 4) * 0.6, s + 6.0 + (k / 4) * 0.6, 0.25); add_child(pot)
    _put(CITY + "toy_cart.glb", x + 6.0, s + 6.0, -0.6, 3.6, "max")
    _sign(x + 8.0, s, "Potter's Rest")
    _note(Island.c4_point(x + 8.0, s, 2.6), "Checkpoint · rest by the kiln")


## The ruined lower town: blocks of brick houses along a straight street, with covered drains.
func _lower_town() -> void:
    # the block model's origin is near one edge, so it is turned to grow away from the road
    # (north side: +90 degrees, south side: -90), and lined up with the road's bend
    var spots := [[748.0, 1.0], [776.0, -1.0], [812.0, 1.0], [848.0, -1.0], [872.0, 1.0]]
    for sp in spots:
        var north: bool = sp[1] > 0.0
        # keep the whole 28 m length of the block at least 5 m clear of the road, however it bends
        var lo := 1e9; var hi := -1e9
        for k in 15:
            var rn := Island.c4_n(sp[0] - 14.0 + k * 2.0)
            lo = minf(lo, rn); hi = maxf(hi, rn)
        var bn: float = hi + 8.6 if north else lo - 8.6
        var at := Island.pos(sp[0], bn, 0.0)
        var block := _place(CITY + "drainage.glb", at + Vector3(0, -0.15, 0), PI / 2 if north else -PI / 2, 3.2)
        for m in block.find_children("*", "MeshInstance3D", true, false):
            var mi := m as MeshInstance3D
            for sidx in mi.mesh.get_surface_count():
                var base := mi.mesh.surface_get_material(sidx)
                if base is StandardMaterial3D:
                    var mat: StandardMaterial3D = base.duplicate(); mat.albedo_color = mat.albedo_color * Color(1.35, 0.95, 0.72)   # baked-brick red
                    mi.set_surface_override_material(sidx, mat)
    # a brick drain running beside the road through the town
    var x := Island.C4_TOWN[0]
    while x < Island.C4_TOWN[1]:
        var p := Island.c4_point(x, 4.2, -0.05)
        var slab := MeshInstance3D.new(); var sb := BoxMesh.new(); sb.size = Vector3(4.0, 0.12, 0.9); slab.mesh = sb; slab.material_override = brick
        slab.position = p; slab.rotation.y = -atan2(Island.c4_n(x + 2.0) - Island.c4_n(x - 2.0), 4.0); add_child(slab)
        x += 4.0
    _sign(Island.C4_TOWN[0] - 4.0, -4.0, "The Lower Town")


func _remains() -> void:
    for i in Island.REMAINS4.size():
        var r: Array = Island.REMAINS4[i]
        var at := Island.c4_point(r[0], r[1], 0.02)
        var sk: Node3D = world.chapter2.skeleton(at, _rng.randf() * TAU, self)
        world._interactable(sk, "remains4", i, Vector3(1.8, 0.8, 1.2), Vector3(0.3, 0.3, 0))
        var satchel: Node3D = world.model(SURVIVAL + "backpack.glb", 0, 0, 0.0, 0.5, "max", 0.0, self)
        satchel.position = at + Vector3(1.2, 0, 0.6)
        world._interactable(satchel, "chest", i, Vector3(0.8, 0.8, 0.8), Vector3(0, 0.25, 0), "c4satchel%d" % i)


## The city wall across the valley, with the gateway, the fourth seal stone and the gate that asks a question.
func _city_wall() -> void:
    var x := Island.C4_WALL_X; var y := Island.c4_ph(x)
    _brick_wall(Vector3(x, y, -4.0), Vector3(x, y, -45.0), 7.5)
    _brick_wall(Vector3(x, y, 4.0), Vector3(x, y, 45.0), 7.5)
    for side in [-1.0, 1.0]:
        var tower := MeshInstance3D.new(); var tb := BoxMesh.new(); tb.size = Vector3(4.0, 10.0, 3.0); tower.mesh = tb
        tower.material_override = world.sandstone; tower.position = Vector3(x, y + 4.0, side * 5.5); add_child(tower)
        var tbody := StaticBody3D.new(); var tcs := CollisionShape3D.new(); var tsh := BoxShape3D.new(); tsh.size = tb.size; tcs.shape = tsh
        tbody.add_child(tcs); tbody.position = tower.position; add_child(tbody)
        var fl: CPUParticles3D = world._fire_particles(); fl.position = Vector3(x - 2.2, y + 3.2, side * 4.0); add_child(fl)
        var l := OmniLight3D.new(); l.light_color = Color("#ffa04a"); l.light_energy = 1.4; l.omni_range = 8.0; l.position = fl.position + Vector3(0, 0.4, 0); add_child(l)
    var lintel := MeshInstance3D.new(); var lb := BoxMesh.new(); lb.size = Vector3(3.2, 1.2, 15.0); lintel.mesh = lb; lintel.material_override = world.sandstone
    lintel.position = Vector3(x, y + 8.4, 0); add_child(lintel)
    # the gate itself: heavy timber doors, opened by answering the seal's riddle
    gate_door = Node3D.new(); gate_door.position = Vector3(x, y, 0); add_child(gate_door)
    for side in [-1.0, 1.0]:
        var leaf := StaticBody3D.new(); leaf.position = Vector3(0, 3.0, side * 2.0); gate_door.add_child(leaf)
        var lm := MeshInstance3D.new(); var lbx := BoxMesh.new(); lbx.size = Vector3(0.5, 6.0, 4.0); lm.mesh = lbx
        var wood := StandardMaterial3D.new(); wood.albedo_color = Color("#5a3b22"); wood.roughness = 0.9; lm.material_override = wood; leaf.add_child(lm)
        var lcs := CollisionShape3D.new(); var lsh := BoxShape3D.new(); lsh.size = lbx.size; lcs.shape = lsh; leaf.add_child(lcs)
    var gi := Node3D.new(); gi.position = Vector3(x - 1.0, y, 0); add_child(gi)
    var gb: StaticBody3D = world._interactable(gi, "gate", 0, Vector3(1.2, 4.0, 7.6), Vector3(0, 2.0, 0))
    var gm: Dictionary = gb.get_meta("interact"); gm["chapter"] = 4; gb.set_meta("interact", gm)
    # the old gatehouse, standing in ruins just outside the wall
    _place(CITY + "entrance.glb", Island.pos(x + 18.0, -22.0) + Vector3(0, 1.3, 0), PI * 0.5, 3.4)
    # the fourth seal stone
    var seal := Node3D.new(); seal.position = Island.c4_point(x - 9.0, 5.5); seal.rotation.y = -PI / 2; add_child(seal)
    var plinth := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(2.4, 0.35, 1.2); plinth.mesh = pb
    plinth.material_override = world.sandstone; plinth.position.y = 0.17; seal.add_child(plinth)
    world._panel(seal, Vector3(0, 0.35, 0), Vector3(1.8, 2.5, 0.45))
    var gold := StandardMaterial3D.new(); gold.albedo_color = Color("#d9a441"); gold.metallic = 0.7; gold.roughness = 0.35
    var disc := MeshInstance3D.new(); var dc := CylinderMesh.new(); dc.top_radius = 0.42; dc.bottom_radius = 0.42; dc.height = 0.06; disc.mesh = dc
    disc.material_override = gold; disc.rotation_degrees.x = 90; disc.position = Vector3(0, 1.75, 0.27); seal.add_child(disc)
    var sb: StaticBody3D = world._interactable(seal, "seal", 0, Vector3(2.0, 2.9, 1.1), Vector3(0, 1.4, 0))
    var sm: Dictionary = sb.get_meta("interact"); sm["chapter"] = 4; sb.set_meta("interact", sm)
    _sign(x - 12.0, -6.0, "The City of the Seal-Makers", Color("#d9b06a"))


## Inside the walls: straight streets of brick houses leading to the Great Bath.
func _citadel() -> void:
    var y := Island.c4_ph(Island.C4_WALL_X)
    var x := Island.C4_WALL_X + 14.0
    while x < Island.C4_BATH_X - 34.0:
        for side in [-1.0, 1.0]:
            if _rng.randf() < 0.2: continue
            if side < 0.0 and x < Island.C4_WALL_X + 32.0: continue     # the old gatehouse stands here
            var hw := _rng.randf_range(5.0, 9.0); var hh := _rng.randf_range(3.0, 5.5)
            var house := StaticBody3D.new(); house.position = Vector3(x, y + hh * 0.5 - 0.3, side * _rng.randf_range(11.0, 14.0)); add_child(house)
            var hm := MeshInstance3D.new(); var hb := BoxMesh.new(); hb.size = Vector3(hw, hh, 6.0); hm.mesh = hb; hm.material_override = brick; house.add_child(hm)
            var hcs := CollisionShape3D.new(); var hs := BoxShape3D.new(); hs.size = hb.size; hcs.shape = hs; house.add_child(hcs)
            var door := MeshInstance3D.new(); var db := BoxMesh.new(); db.size = Vector3(1.1, 2.0, 0.05); door.mesh = db
            var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.08, 0.06, 0.05); door.material_override = dm
            door.position = Vector3(0, -hh * 0.5 + 1.3, -side * 3.03); house.add_child(door)
        x += _rng.randf_range(10.0, 13.0)
    _put(CITY + "toy_cart.glb", Island.C4_WALL_X + 30.0, 7.0, 1.3, 3.6, "max")
    var oil := OmniLight3D.new(); oil.light_color = Color("#ffb062"); oil.light_energy = 1.0; oil.omni_range = 12.0
    oil.position = Vector3(Island.C4_WALL_X + 40.0, y + 3.0, 0); add_child(oil)


func _great_bath() -> void:
    var x := Island.C4_BATH_X; var y := Island.c4_ph(x)
    # the model's deck is 1.66 units above its origin; stretch it 2.2x across but only 1.2x in height
    var bath := _place(CITY + "great_bath.glb", Vector3(x, y - 1.66 * 1.2 - 0.02, 0), 0.0, 2.2)
    (bath.get_child(0) as Node3D).scale = Vector3(2.2, 1.2, 2.2)
    bath.name = "GreatBath"
    _warm(bath, Color(1.0, 0.86, 0.72))
    # water in the tank, deep enough to swim
    var water := MeshInstance3D.new(); var wp := PlaneMesh.new(); wp.size = Vector2(30.0, 14.0); water.mesh = wp
    var wm := ShaderMaterial.new(); wm.shader = load("res://shaders/water.gdshader"); water.material_override = wm
    water.position = Vector3(x, Island.c4_pool_y(), 0); add_child(water)
    world.add_water(x, 0.0, 30.0, 14.0, Island.c4_pool_y())
    # the fourth seal's altar beyond the bath, and the Guardian's chest
    var altar := Node3D.new(); altar.position = Island.c4_point(Island.C4_ALTAR_X, 0.0); add_child(altar)
    var plinth := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(2.0, 1.2, 2.0); plinth.mesh = pb; plinth.material_override = world.sandstone; plinth.position.y = 0.6; altar.add_child(plinth)
    var seal := MeshInstance3D.new(); var sc := CylinderMesh.new(); sc.top_radius = 0.4; sc.bottom_radius = 0.4; sc.height = 0.09; seal.mesh = sc
    var smat := StandardMaterial3D.new(); smat.albedo_color = Color("#7fd8ff"); smat.metallic = 0.6; smat.emission_enabled = true; smat.emission = Color("#5fc8ff"); smat.emission_energy_multiplier = 1.3
    seal.material_override = smat; seal.rotation_degrees.z = 90; seal.position = Vector3(0, 1.75, 0); altar.add_child(seal); seal.add_to_group("spin")
    var glow := OmniLight3D.new(); glow.light_color = Color("#7fd8ff"); glow.light_energy = 2.0; glow.omni_range = 7.0; glow.position.y = 2.2; altar.add_child(glow)
    var cb: StaticBody3D = world._interactable(altar, "claim", 0, Vector3(2.2, 2.6, 2.2), Vector3(0, 1.2, 0))
    var meta: Dictionary = cb.get_meta("interact"); meta["chapter"] = 4; cb.set_meta("interact", meta)
    _chest(Island.C4_ALTAR_X - 1.0, 5.0, PI, "c4arena", true)
    for side in [-1.0, 1.0]:
        var fl: CPUParticles3D = world._fire_particles(); fl.position = Island.c4_point(Island.C4_ALTAR_X - 3.0, side * 3.5, 1.4); add_child(fl)
        world._box(self, Island.c4_point(Island.C4_ALTAR_X - 3.0, side * 3.5, 0.7), Vector3(0.4, 1.4, 0.4), Color("#7a6a58"))


func _plants() -> void:
    var palms := []; var dead := []; var bushes := []; var rocks := []
    for k in 900:
        var x := _rng.randf_range(Island.C4_X0 + 12.0, Island.C4_X1 - 10.0)
        var n := _rng.randf_range(N_MIN + 6.0, N_MAX - 6.0)
        var d := absf(n - Island.c4_n(x))
        if d < 6.5 or absf(n - Island.c4_river_n(x)) < 7.0: continue
        if x > 885.0 and absf(n) < 34.0: continue          # no trees inside the city
        if x > Island.C4_TOWN[0] - 6.0 and x < Island.C4_TOWN[1] + 4.0 and d < 24.0: continue
        var flat_spot := false
        for fl in Island.c4_flats():
            if Vector2(x - fl[0], n - fl[1]).length() < fl[2] + 2.0: flat_spot = true
        if flat_spot: continue
        var near_river := absf(n - Island.c4_river_n(x)) < 16.0
        var r := _rng.randf()
        if near_river and r < 0.6: palms.append(Vector2(x, n))
        elif r < 0.12: dead.append(Vector2(x, n))
        elif r < 0.55: bushes.append(Vector2(x, n))
        elif r < 0.75: rocks.append(Vector2(x, n))
    world.scatter_tiled(NATURE + "palm_trees.glb", palms, Vector2(6.0, 9.5))
    world.scatter_tiled(NATURE + "dead_trees.glb", dead, Vector2(4.0, 7.0))
    world.scatter_tiled(NATURE + "bushes.glb", bushes, Vector2(0.8, 1.6), 90.0)
    world.scatter_tiled(NATURE + "rocks.glb", rocks, Vector2(0.6, 2.6), 140.0)
