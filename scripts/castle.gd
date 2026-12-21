extends Node3D
## Chapter 5, "The Giggling Castle": a haunted (and silly) castle over the Frozen Pass, built of co-op rooms.
##   Courtyard (checkpoint) -> Hall of Dancing Armour (dodge the sliding suits) -> Library (one player holds the
##   pressure plate while the other goes through and pulls the lever) -> Hall of Hidden Floors (one carries the
##   ghost lantern, which must stay on the balcony and shows the hidden stepping stones; the other crosses and pulls
##   the bridge lever) -> Bouncy Bedroom (bounce on the beds over the wall) -> Kitchen (two levers pulled together)
##   -> Ghost Tea Party (checkpoint) -> Gallery -> Ballroom (the Giggling Phantom) -> Throne Room (the seal, the way out).
## Boo, a small friendly ghost, does the second player's part when someone is playing alone.

const DUNGEON := "res://assets/dungeon/"
const SURVIVAL := "res://assets/survival/"
const CASTLE := "res://assets/castle/"
const KIT := "res://assets/castle/kit/"
const FANTASY := "res://assets/castle/fantasy/"
const HW := "res://assets/castle/halloween/"
const WALL_H := 10.0

var world: Node3D
var map_texture: ImageTexture
var stone: StandardMaterial3D
var floor_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _gate1: Node3D
var _gate2: Node3D
var _bridge: Node3D
var _stones := []           # [StaticBody3D, MeshInstance3D, Vector3]
var _plate_mesh: MeshInstance3D
var _suits := []            # [Node3D, phase, speed]
var _beds := []             # Area3D
var boo: Node3D
var _boo_target := Vector3.ZERO
var _lantern_stand: Node3D
var _my_lantern: OmniLight3D
var _avatar_lanterns := {}
var _bonk_t := 0.0
var _movers := []          # parkour platforms: [AnimatableBody3D, kind, base position, phase]
var _bats := []            # flying bats: [Node3D, centre, radius x, radius z, height, speed, phase]
var _books := {}           # riddle shelf: colour -> MeshInstance3D
var _gems := {}            # pedestal sockets: flag -> MeshInstance3D
var _stone_sword: Node3D
var _gate3: Node3D         # the Dragon's Roost door, opened by drawing the Talwar
var _clock_label: Label3D
var _scenes := {}
var _dark_cache := {}
var _moon: MeshInstance3D
var _eyes := []            # [Node3D, home position, phase, hidden]
var _chains := []          # [Node3D, phase]
var _drone: AudioStreamPlayer
var _scare_t := 6.0
var _bolt_t := 8.0
var _web_tex: Texture2D
const SLIME := [2073.0, 2112.0]    # the gallery's slime floor, between the two ledges


func _ready() -> void:
    _rng.seed = 77
    # warm sandstone, like the old Rajput forts, under a purple night
    # old sandstone gone black with soot, damp and centuries of dark
    stone = _tex_mat(FANTASY + "Textures/cobblestone.png", Color(0.36, 0.27, 0.26), 0.45)
    floor_mat = _tex_mat(FANTASY + "Textures/cobblestoneAlternative.png", Color(0.5, 0.42, 0.4), 0.35)
    _rooms()
    _courtyard()
    _armour_hall()
    _library()
    _hidden_floors()
    _bedroom()
    _kitchen()
    _tea_party()
    _gallery()
    _parkour()
    _ballroom()
    _throne_room()
    _roost()
    _dress()
    _haunt()
    _make_boo()
    _make_map()


# ------------------------------------------------------------------ helpers
func _solid(at: Vector3, size: Vector3, mat: Material, parent: Node3D = self) -> StaticBody3D:
    var body := StaticBody3D.new(); body.position = at; parent.add_child(body)
    var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; mi.mesh = bm; mi.material_override = mat; body.add_child(mi)
    var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = size; cs.shape = sh; body.add_child(cs)
    return body


func _tex_mat(path: String, tint: Color, scale: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new(); m.albedo_texture = load(path); m.albedo_color = tint; m.roughness = 0.9
    m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * scale; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
    return m


func _scene(path: String) -> PackedScene:
    if not _scenes.has(path): _scenes[path] = load(path)
    return _scenes[path]


## Place a model (or one named part of a model set), sized by height / longest side / plain scale.
func _prop(path: String, at: Vector3, yaw := 0.0, size := 1.0, fit := "height", part := "", parent: Node3D = self) -> Node3D:
    var ps := _scene(path)
    if ps == null: return Node3D.new()
    var inst: Node3D = ps.instantiate()
    if part != "":
        for c in inst.get_children():
            if c.name != part: inst.remove_child(c); c.queue_free()
    var holder := Node3D.new(); holder.add_child(inst); parent.add_child(holder)
    var aabb: AABB = world._scene_aabb(inst)
    var s := size
    if fit == "height": s = size / maxf(aabb.size.y, 0.001)
    elif fit == "max": s = size / maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
    inst.scale = Vector3.ONE * s
    inst.position = -Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z) * s
    holder.position = at; holder.rotation.y = yaw
    if path.begins_with(KIT) or path.begins_with(FANTASY): _darken(inst, 0.42)
    return holder


## Soot: darken every material of a model (shared, so each material is darkened once).
func _darken(n: Node, k: float) -> void:
    for m in n.find_children("*", "MeshInstance3D", true, false):
        var mi: MeshInstance3D = m
        if mi.mesh == null: continue
        for si in mi.mesh.get_surface_count():
            var base: Material = mi.get_surface_override_material(si) if mi.get_surface_override_material(si) else mi.mesh.surface_get_material(si)
            if not (base is StandardMaterial3D): continue
            if not _dark_cache.has(base):
                var d: StandardMaterial3D = base.duplicate()
                d.albedo_color = Color(d.albedo_color.r * k, d.albedo_color.g * k * 0.92, d.albedo_color.b * k * 0.95, d.albedo_color.a)
                _dark_cache[base] = d
            mi.set_surface_override_material(si, _dark_cache[base])


## An animated model (bats, ghosts, skeletons): plays one looping animation from a random point.
func _rig(path: String, at: Vector3, scale: float, anim: String, yaw := 0.0) -> Node3D:
    var inst: Node3D = _scene(path).instantiate()
    inst.scale = Vector3.ONE * scale; inst.position = at; inst.rotation.y = yaw; add_child(inst)
    for ap in inst.find_children("*", "AnimationPlayer", true, false):
        var a: AnimationPlayer = ap
        for n in a.get_animation_list():
            if String(n) == anim or String(n).ends_with("|" + anim):
                a.get_animation(n).loop_mode = Animation.LOOP_LINEAR
                a.play(n); a.seek(_rng.randf() * a.get_animation(n).length, true)
                break
    return inst


## An invisible wall or block, for models that need something solid inside them.
func _block(at: Vector3, size: Vector3) -> void:
    var body := StaticBody3D.new(); body.position = at; add_child(body)
    var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = size; cs.shape = sh; body.add_child(cs)


func _mat(c: Color, metal := 0.0, rough := 0.8) -> StandardMaterial3D:
    var m := StandardMaterial3D.new(); m.albedo_color = c; m.metallic = metal; m.roughness = rough
    return m


func _p(x: float, n: float, y := 0.0) -> Vector3:
    return Vector3(x, Island.CS_Y + y, -n)


func _candle(at: Vector3, energy := 1.0, rng := 6.0) -> void:
    var r: Array = Island.cs_room(at.x)
    var on_wall: bool = at.y > Island.CS_Y + 1.5 and absf(at.z) > float(r[3]) - 2.0
    if on_wall:
        var side := signf(-at.z)
        _prop(CASTLE + "plaque_candles.glb", Vector3(at.x, at.y - 0.35, -side * (float(r[3]) - 0.05)), 0.0 if side < 0 else PI, 0.7)
    else:
        _prop(HW + "spooky-candle-lights.glb", at - Vector3(0, 0.15, 0), _rng.randf() * TAU, 0.45, "height", "Candles_Plate")
    var f: CPUParticles3D = world._fire_particles(); f.amount = 8; f.scale_amount_min = 0.06; f.scale_amount_max = 0.12; f.emission_sphere_radius = 0.02
    f.position = at + Vector3(0, 0.2, 0); add_child(f)
    var l := OmniLight3D.new(); l.light_color = Color("#ffb46a"); l.light_energy = energy * 1.25; l.omni_range = rng * 1.3; l.position = at + Vector3(0, 0.35, 0); add_child(l)
    l.add_to_group("flicker")


func _sign(at: Vector3, text: String, yaw := -PI / 2) -> void:
    var s := Node3D.new(); s.position = at; s.rotation.y = yaw; add_child(s)
    world._box(s, Vector3(0, 0.9, -0.12), Vector3(0.14, 1.8, 0.14), Color("#3a2a3a"))
    world._box(s, Vector3(0, 1.75, 0), Vector3(3.4, 1.1, 0.1), Color("#c9b48a"))
    var l := Label3D.new(); l.text = text; l.font_size = 30; l.outline_size = 4; l.modulate = Color("#2a1630"); l.outline_modulate = Color(1, 1, 1, 0.4)
    l.width = 640.0; l.autowrap_mode = TextServer.AUTOWRAP_WORD; l.position = Vector3(0, 1.75, 0.07); l.pixel_size = 0.0045; s.add_child(l)


func _note(at: Vector3, text: String) -> void:
    var n := Label3D.new(); n.text = text; n.font_size = 26; n.outline_size = 8; n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    n.modulate = Color("#f0e6ff"); n.position = at; add_child(n)


func _interact(at: Vector3, kind: String, i: int, size: Vector3, key := "") -> Node3D:
    var n := Node3D.new(); n.position = at; add_child(n)
    world._interactable(n, kind, i, size, Vector3(0, size.y * 0.5, 0), key)
    return n


func _gate(x: float, half_w: float) -> Node3D:
    var g := Node3D.new(); g.position = _p(x, 0.0); add_child(g)
    var bars := _mat(Color(0.25, 0.24, 0.28), 0.8, 0.4)
    var body := StaticBody3D.new(); body.position.y = 2.6; g.add_child(body)
    var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = Vector3(0.4, 5.2, half_w * 2.0); cs.shape = sh; body.add_child(cs)
    var k := -half_w + 0.3
    while k < half_w:
        var b := MeshInstance3D.new(); var bm := CylinderMesh.new(); bm.top_radius = 0.07; bm.bottom_radius = 0.07; bm.height = 5.2; b.mesh = bm; b.material_override = bars
        b.position = Vector3(0, 0, k); body.add_child(b)
        k += 0.45
    for y in [0.8, 2.6, 4.4]:
        var r := MeshInstance3D.new(); var rm := BoxMesh.new(); rm.size = Vector3(0.12, 0.12, half_w * 2.0); r.mesh = rm; r.material_override = bars; r.position.y = y - 2.6; body.add_child(r)
    return g


func _lever(i: int, label: String) -> void:
    var v: Vector2 = Island.CS_LEVERS[i]
    var base := _p(v.x, v.y)
    world._box(self, base + Vector3(0, 0.5, 0), Vector3(0.6, 1.0, 0.6), Color("#4a3a52"))
    var stick := MeshInstance3D.new(); var sm := CylinderMesh.new(); sm.top_radius = 0.05; sm.bottom_radius = 0.05; sm.height = 1.0; stick.mesh = sm
    stick.material_override = _mat(Color("#8a7a5a"), 0.5, 0.5); stick.position = base + Vector3(0, 1.4, 0); stick.rotation.z = 0.5; add_child(stick)
    var knob := MeshInstance3D.new(); var km := SphereMesh.new(); km.radius = 0.12; km.height = 0.24; knob.mesh = km; knob.material_override = _mat(Color("#d84a4a")); stick.add_child(knob); knob.position.y = 0.5
    stick.set_meta("lever", i); stick.add_to_group("cs_lever_stick")
    _interact(base, "cs_lever", i, Vector3(1.4, 2.0, 1.4))
    _note(base + Vector3(0, 2.6, 0), label)


# ------------------------------------------------------------------ the building
func _rooms() -> void:
    for r in Island.CS_ROOMS:
        var x0: float = r[1]; var x1: float = r[2]; var hw: float = r[3]
        var mid: float = (x0 + x1) * 0.5; var len: float = x1 - x0
        if r[0] == "Hall of Hidden Floors":
            _solid(_p(Island.CS_PIT[0] - (Island.CS_PIT[0] - x0) * 0.5, 0, -0.5), Vector3(Island.CS_PIT[0] - x0, 1.0, hw * 2.0), floor_mat)
            _solid(_p(x1 - (x1 - Island.CS_PIT[1]) * 0.5, 0, -0.5), Vector3(x1 - Island.CS_PIT[1], 1.0, hw * 2.0), floor_mat)
            var pit := _mat(Color(0.05, 0.03, 0.08)); _solid(_p((Island.CS_PIT[0] + Island.CS_PIT[1]) * 0.5, 0, -14.5), Vector3(Island.CS_PIT[1] - Island.CS_PIT[0], 1.0, hw * 2.0), pit)
        else:
            _solid(_p(mid, 0, -0.5), Vector3(len, 1.0, hw * 2.0), floor_mat)
        var h: float = 14.0 if r[0] in ["Bouncy Bedroom", "Ballroom"] else (5.0 if r[0] == "Dragon's Roost" else WALL_H)
        for side in [-1.0, 1.0]:
            _solid(_p(mid, side * (hw + 0.5), h * 0.5 - (6.0 if r[0] == "Hall of Hidden Floors" else 0.0)), Vector3(len, h + (12.0 if r[0] == "Hall of Hidden Floors" else 0.0), 1.0), stone)
        if r[0] != "Courtyard" and r[0] != "Dragon's Roost":
            var ceil := _tex_mat(FANTASY + "Textures/planks.png", Color(0.17, 0.12, 0.11), 0.35)
            _solid(_p(mid, 0, h + 0.5), Vector3(len, 1.0, hw * 2.0 + 2.0), ceil)
    # walls between rooms, each with a 5 m doorway in the middle
    for k in range(1, Island.CS_ROOMS.size()):
        var r: Array = Island.CS_ROOMS[k]; var prev: Array = Island.CS_ROOMS[k - 1]
        var x: float = r[1]; var hw: float = maxf(r[3], prev[3]); var h := 14.0
        for side in [-1.0, 1.0]:
            var w := hw - 2.5
            _solid(_p(x, side * (2.5 + w * 0.5), h * 0.5), Vector3(1.0, h, w), stone)
        _solid(_p(x, 0, 5.0 + (h - 5.0) * 0.5), Vector3(1.0, h - 5.0, 5.0), stone)
    # the ends
    _solid(_p(Island.CS_ROOMS[0][1] - 0.5, 0, 7.0), Vector3(1.0, 14.0, 38.0), stone)
    _solid(_p(Island.CS_ROOMS[-1][2] + 0.5, 0, 3.0), Vector3(1.0, 6.0, Island.CS_ROOMS[-1][3] * 2.0 + 2.0), stone)


func _courtyard() -> void:
    var x := Island.CS_CAMP_X
    var fire: Node3D = world.model(SURVIVAL + "bonfire.glb", x, 0.0, 0.3, 1.3, "max", 0.0, self)
    var fl := OmniLight3D.new(); fl.light_color = Color("#ffae5c"); fl.light_energy = 2.4; fl.omni_range = 12.0; fl.position.y = 1.1; fire.add_child(fl); fl.add_to_group("flicker")
    fire.add_child(world._fire_particles())
    world._interactable(fire, "fire", 0, Vector3(1.6, 1.2, 1.6), Vector3(0, 0.6, 0))
    var tent: Node3D = world.model(SURVIVAL + "tent.glb", x - 5.0, 7.0, 0.9, 2.4, "height", 0.0, self)
    var barrel: Node3D = world.model(DUNGEON + "barrel.glb", x + 3.0, -5.0, 0.0, 1.0, "height", 0.0, self)
    world._interactable(barrel, "spring", 0, Vector3(1.0, 1.2, 1.0), Vector3(0, 0.5, 0))
    var chest: Node3D = world.model(DUNGEON + "chest.glb", x + 5.0, 5.0, PI, 0.95, "height", 0.0, self)
    world._interactable(chest, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), "cscamp")
    _sign(_p(x + 8.0, -4.0), "Lantern Camp. Checkpoint. The castle is full of rooms that need two people. Alone? Boo, the friendly ghost, will help.")
    # the castle front: two tall sandstone towers either side of the great door, with saffron banners
    for side in [-1.0, 1.0]:
        _block(_p(1837.0, side * 5.6, 9.0), Vector3(6.0, 18.0, 6.0))
        _kit_tower(_p(1837.0, side * 5.6), 6.0, 3)
        _candle(_p(1833.6, side * 3.0, 3.0), 1.4, 8.0)
    var back := _interact(_p(1798.5, 0.0), "cs_back", 0, Vector3(1.6, 3.6, 4.0))
    var arch_l := _solid(_p(1797.5, -2.6, 2.4), Vector3(1.0, 4.8, 0.9), stone); var arch_r := _solid(_p(1797.5, 2.6, 2.4), Vector3(1.0, 4.8, 0.9), stone)
    _note(_p(1800.0, 0.0, 3.8), "Back to the Frozen Pass")
    # goofy decorations: a pumpkin-ish gourd pile and a slime fountain
    var slime := MeshInstance3D.new(); var sm := CylinderMesh.new(); sm.top_radius = 2.4; sm.bottom_radius = 2.6; sm.height = 0.8; slime.mesh = sm
    slime.material_override = _mat(Color("#5a4a5e")); slime.position = _p(1826.0, -10.0, 0.4); add_child(slime)
    var goo := MeshInstance3D.new(); var gm := CylinderMesh.new(); gm.top_radius = 2.2; gm.bottom_radius = 2.2; gm.height = 0.05; goo.mesh = gm
    var gmat := _mat(Color("#7dff6a")); gmat.emission_enabled = true; gmat.emission = Color("#3fd83a"); gmat.emission_energy_multiplier = 0.8; goo.material_override = gmat
    goo.position = _p(1826.0, -10.0, 0.82); add_child(goo)
    for k in 5:      # a heap of carved kaddu lanterns by the camp
        var part: String = ["Pumpkin_Classic", "Pumpkin_Squat", "Pumpkin_Stack", "Pumpkin_Classic", "Pumpkin_Squat"][k]
        _prop(HW + "jack-o-lantern-set.glb", _p(1820.5 + (k % 3) * 1.1, 11.0 + (k / 3) * 1.2), _rng.randf_range(-0.5, 0.5) + PI, 0.75 if k != 2 else 1.3, "height", part)
    var pl := OmniLight3D.new(); pl.light_color = Color("#ff9a3a"); pl.light_energy = 1.2; pl.omni_range = 5.0; pl.position = _p(1821.5, 11.5, 0.8); add_child(pl)


func _armour_hall() -> void:
    var r: Array = Island.CS_ROOMS[1]
    _sign(_p(r[1] + 2.5, -5.0), "The Hall of Dancing Skeletons. They have danced here for three hundred years. Don't get bonked!")
    var dances := ["Cheer", "Taunt", "Cheer", "Taunt_Longer", "Cheer"]
    for k in 5:
        var path: String = CASTLE + "skeletons/" + ["Skeleton_Minion.glb", "Skeleton_Rogue.glb", "Skeleton_Warrior.glb", "Skeleton_Minion.glb", "Skeleton_Rogue.glb"][k]
        var suit := _rig(path, _p(r[1] + 7.0 + k * 6.0, 0.0), 0.95, dances[k], -PI / 2)
        _suits.append([suit, k * 1.3, 0.9 + k * 0.17])
    for k in 4:
        _candle(_p(r[1] + 5.0 + k * 10.0, (r[3] - 0.8) * (1 if k % 2 == 0 else -1), 2.2))


func _library() -> void:
    var r: Array = Island.CS_ROOMS[2]
    var colors := [Color("#8a2a2a"), Color("#2a5a8a"), Color("#2a7a3a"), Color("#8a6a2a"), Color("#5a2a7a")]
    for side in [-1.0, 1.0]:
        for k in 6:
            if side > 0 and k < 3: continue      # the riddle shelf stands here
            _block(_p(r[1] + 3.0 + k * 6.0, side * (r[3] - 0.9), 2.5), Vector3(4.6, 5.0, 1.2))
            _prop(HW + "haunted-library-bookshelf.glb", _p(r[1] + 3.0 + k * 6.0, side * (r[3] - 0.9)), 0.0 if side > 0 else PI, 5.2)
    _riddle_shelf()
    _plate_mesh = MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 1.0; pm.bottom_radius = 1.1; pm.height = 0.16; _plate_mesh.mesh = pm
    var pmat := _mat(Color("#8a7a5a"), 0.6, 0.4); pmat.emission_enabled = true; pmat.emission = Color("#ffd27a"); pmat.emission_energy_multiplier = 0.0
    _plate_mesh.material_override = pmat; _plate_mesh.position = _p(Island.CS_PLATE.x, Island.CS_PLATE.y, 0.08); add_child(_plate_mesh)
    _interact(_p(Island.CS_PLATE.x, Island.CS_PLATE.y), "cs_plate", 0, Vector3(2.2, 0.2, 2.2))     # flat, so you stand ON the plate
    _gate1 = _gate(Island.CS_ROOMS[3][1], 2.5)
    _sign(_p(r[1] + 6.0, 5.0), "Two-person door! One stands on the golden plate to lift the gate. The other runs through and pulls the lever beyond.")
    _lever(1, "Lever: keep the gate open")
    for k in 3: _candle(_p(r[1] + 8.0 + k * 12.0, 0.0, 0.1), 0.9, 7.0)


func _hidden_floors() -> void:
    var r: Array = Island.CS_ROOMS[3]
    _sign(_p(r[1] + 2.0, -6.5), "The Hall of Hidden Floors. The ghost lantern shows what is hidden, but it is chained to this balcony. Carry it to the edge so your friend can cross.")
    # the lantern on its stand
    _lantern_stand = Node3D.new(); _lantern_stand.position = _p(Island.CS_LANTERN.x, Island.CS_LANTERN.y); add_child(_lantern_stand)
    world._box(_lantern_stand, Vector3(0, 0.6, 0), Vector3(0.5, 1.2, 0.5), Color("#4a3a52"))
    var lamp := _lantern_mesh(); lamp.position.y = 1.35; _lantern_stand.add_child(lamp); _lantern_stand.set_meta("lamp", lamp)
    _interact(_p(Island.CS_LANTERN.x, Island.CS_LANTERN.y), "cs_lantern", 0, Vector3(1.4, 2.0, 1.4))
    var chain := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(0.12, 0.12, 6.0); chain.mesh = cm; chain.material_override = _mat(Color(0.4, 0.4, 0.45), 0.8, 0.4)
    chain.position = _p(Island.CS_PIT[0] - 0.4, 0.0, 0.1); add_child(chain)
    var ghost_mat := _mat(Color(0.6, 0.85, 1.0, 0.75)); ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    ghost_mat.emission_enabled = true; ghost_mat.emission = Color("#5fd8ff"); ghost_mat.emission_energy_multiplier = 0.8
    for s in Island.cs_stones():
        var body := _solid(_p(s.x, s.y, -0.2), Vector3(2.2, 0.4, 2.2), ghost_mat)
        body.collision_layer = 0
        var mi: MeshInstance3D = body.get_child(0)
        mi.visible = false
        _stones.append([body, mi, _p(s.x, s.y, 0.0)])
    # the permanent bridge, raised by the lever on the far side
    _bridge = Node3D.new(); add_child(_bridge)
    var plank := _solid(_p((Island.CS_PIT[0] + Island.CS_PIT[1]) * 0.5, -6.0, -0.15), Vector3(Island.CS_PIT[1] - Island.CS_PIT[0] + 0.6, 0.3, 2.0), _mat(Color("#6a4a2e")), _bridge)
    _bridge.visible = false
    (plank as StaticBody3D).collision_layer = 0
    _lever(2, "Lever: raise the bridge")
    for k in 3: _candle(_p(r[1] + 3.0, -8.0 + k * 8.0, 1.2), 0.8, 6.0)
    _candle(_p(r[2] - 3.0, 6.0, 1.2), 1.0, 7.0)


## The ghost lantern: an old brass diya lantern burning with a cold blue spirit-flame.
func _lantern_mesh() -> Node3D:
    var n := Node3D.new()
    var lamp := _prop(CASTLE + "diya_lantern.glb", Vector3(0, -0.25, 0), 0.0, 0.62, "height", "", n)
    for m in lamp.find_children("*", "MeshInstance3D", true, false):
        var mi: MeshInstance3D = m
        for si in mi.mesh.get_surface_count():
            var base: Material = mi.mesh.surface_get_material(si)
            if base is StandardMaterial3D and (String(base.resource_name).contains("glass") or String(base.resource_name).contains("flame")):
                var g: StandardMaterial3D = base.duplicate(); g.emission_enabled = true; g.emission = Color("#6ff0ff"); g.emission_energy_multiplier = 2.5
                mi.set_surface_override_material(si, g)
    var light := OmniLight3D.new(); light.light_color = Color("#7ff0ff"); light.light_energy = 1.8; light.omni_range = 9.0; n.add_child(light)
    var wisp: CPUParticles3D = world._fire_particles(); wisp.amount = 10; wisp.scale_amount_min = 0.05; wisp.scale_amount_max = 0.1; wisp.emission_sphere_radius = 0.03
    var wg := Gradient.new(); wg.set_color(0, Color(0.7, 1.0, 1.0, 0.9)); wg.set_color(1, Color(0.2, 0.6, 1.0, 0.0)); wisp.color_ramp = wg; n.add_child(wisp)
    return n


func _bedroom() -> void:
    var r: Array = Island.CS_ROOMS[4]
    _sign(_p(r[1] + 2.0, -6.0), "The Bouncy Bedroom. The beds are VERY springy. Bounce over the wall!")
    var wall_x: float = r[2] - 6.0
    _solid(_p(wall_x, 0, 3.3), Vector3(1.0, 6.6, r[3] * 2.0), stone)
    for k in 3:
        var bx: float = wall_x - 4.5 - k * 7.0
        var bn: float = [-5.0, 4.0, -2.0][k]
        var bed := Node3D.new(); bed.position = _p(bx, bn); add_child(bed)
        world._box(bed, Vector3(0, 0.3, 0), Vector3(3.2, 0.6, 2.4), Color("#5a3a2a"))
        var mattress := MeshInstance3D.new(); var mm := BoxMesh.new(); mm.size = Vector3(3.0, 0.35, 2.2); mattress.mesh = mm
        mattress.material_override = _mat([Color("#d84a8a"), Color("#4a8ad8"), Color("#8ad84a")][k]); mattress.position.y = 0.78; bed.add_child(mattress)
        var pillow := MeshInstance3D.new(); var pl := BoxMesh.new(); pl.size = Vector3(0.6, 0.25, 1.6); pillow.mesh = pl; pillow.material_override = _mat(Color("#f4f0e6")); pillow.position = Vector3(1.1, 1.05, 0); bed.add_child(pillow)
        var pad := Area3D.new(); var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = Vector3(3.0, 0.8, 2.2); cs.shape = sh; pad.add_child(cs)
        pad.position.y = 1.1; bed.add_child(pad); pad.set_meta("mattress", mattress)
        pad.body_entered.connect(func(b): _bounce(b, mattress))
        _beds.append(pad)
    for k in 3: _candle(_p(r[1] + 5.0 + k * 10.0, r[3] - 0.8, 2.5), 0.9, 7.0)
    # the grandfather clock that has lost its hour (an emerald hides inside)
    var clock := _prop(HW + "haunted-grandfather-clock.glb", _p(Island.CS_CLOCK.x, Island.CS_CLOCK.y + 0.3), PI, 3.4)
    _block(_p(Island.CS_CLOCK.x, Island.CS_CLOCK.y + 0.3, 1.7), Vector3(1.2, 3.4, 0.8))
    _interact(_p(Island.CS_CLOCK.x, Island.CS_CLOCK.y - 0.7), "cs_clock", 0, Vector3(1.6, 2.4, 1.0))
    _clock_label = Label3D.new(); _clock_label.font_size = 40; _clock_label.outline_size = 8; _clock_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    _clock_label.modulate = Color("#ffe6a0"); _clock_label.position = _p(Island.CS_CLOCK.x, Island.CS_CLOCK.y - 0.4, 4.0); add_child(_clock_label)
    _sign(_p(Island.CS_CLOCK.x - 4.0, Island.CS_CLOCK.y - 1.5), "\"I have forgotten my hour. Set me to the number of the seal you are seeking, and I will give you what I keep.\"", PI)
    _prop(HW + "vampire-coffin-crypt.glb", _p(r[1] + 6.0, r[3] - 2.6), PI, 3.4, "max")
    _block(_p(r[1] + 6.0, r[3] - 2.6, 0.5), Vector3(3.4, 1.0, 1.4))
    _note(_p(r[1] + 6.0, r[3] - 2.6, 1.8), "The Count's bed. NOT bouncy.")


func _bounce(body: Node, mattress: Node3D) -> void:
    if body != world.player: return
    var p: CharacterBody3D = world.player
    p.velocity.y = 14.5
    Synth.play("stroke", -4.0, 1.6)
    var tw := create_tween(); tw.tween_property(mattress, "scale", Vector3(1.05, 0.5, 1.05), 0.08); tw.tween_property(mattress, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC)


func _kitchen() -> void:
    var r: Array = Island.CS_ROOMS[5]
    _sign(_p(r[1] + 2.0, -6.0), "The Kitchen. One door, two levers, far apart. Pull them at the same time!")
    _lever(3, "Lever 1")
    _lever(4, "Lever 2")
    _gate2 = _gate(Island.CS_ROOMS[6][1], 2.5)
    for k in 2:
        _solid(_p(r[1] + 12.0 + k * 14.0, 0.0, 0.5), Vector3(6.0, 1.0, 2.0), _mat(Color("#6a4a30")))
    _prop(HW + "witchs-cauldron-station.glb", _p(r[1] + 20.0, 6.0), PI, 2.6)
    _block(_p(r[1] + 20.0, 6.0, 0.7), Vector3(2.4, 1.4, 2.4))
    for k in 4:
        _prop(FANTASY + ["barrels.glb", "detail-crate.glb", "detail-crate-ropes.glb", "detail-barrel.glb"][k], _p(r[1] + 3.0 + k * 1.6, r[3] - 1.4), _rng.randf() * TAU, [1.6, 1.1, 1.1, 1.2][k])
    for k in 2:
        _prop(HW + "halloween-treat-pickups.glb", _p(r[1] + 12.0 + k * 14.0, 0.0, 1.0), _rng.randf() * TAU, 0.45, "height", ["Candy_Pile", "Caramel_Apple"][k])
    var gl := OmniLight3D.new(); gl.light_color = Color("#8aff5a"); gl.light_energy = 1.2; gl.omni_range = 6.0; gl.position = _p(r[1] + 20.0, 6.0, 2.0); add_child(gl)
    for k in 3: _candle(_p(r[1] + 6.0 + k * 13.0, -(r[3] - 0.8), 2.2), 0.9, 7.0)


func _tea_party() -> void:
    var x := Island.CS_TEA_X
    _solid(_p(x, 0.0, 0.45), Vector3(8.0, 0.9, 2.2), _mat(Color("#7a4a5a")))
    for k in 6:
        var cup := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.12; cm.bottom_radius = 0.08; cm.height = 0.16; cup.mesh = cm
        cup.material_override = _mat(Color("#f4ece0")); cup.position = _p(x - 3.0 + k * 1.2, 0.5 if k % 2 == 0 else -0.5, 0.98); add_child(cup)
    for k in 4:      # polite little ghost guests
        var g := _small_ghost(0.6)
        g.position = _p(x - 3.0 + k * 2.0, 1.8 if k % 2 == 0 else -1.8, 1.0); add_child(g); g.add_to_group("bob")
    var fire: Node3D = world.model(SURVIVAL + "bonfire.glb", x + 6.0, 6.5, 0.0, 1.2, "max", 0.0, self)
    fire.add_child(world._fire_particles())
    var fl := OmniLight3D.new(); fl.light_color = Color("#ffae5c"); fl.light_energy = 2.0; fl.omni_range = 10.0; fl.position.y = 1.0; fire.add_child(fl)
    world._interactable(fire, "fire", 0, Vector3(1.6, 1.2, 1.6), Vector3(0, 0.6, 0))
    var barrel: Node3D = world.model(DUNGEON + "barrel.glb", x - 6.0, -6.5, 0.0, 1.0, "height", 0.0, self)
    world._interactable(barrel, "spring", 0, Vector3(1.0, 1.2, 1.0), Vector3(0, 0.5, 0))
    var chest: Node3D = world.model(DUNGEON + "chest.glb", x + 6.0, -6.5, PI, 0.95, "height", 0.0, self)
    world._interactable(chest, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), "cstea")
    _sign(_p(x - 9.0, -5.0), "The Ghost Tea Party. Checkpoint. Rest here: the Phantom waits in the ballroom ahead.")


func _small_ghost(s: float) -> Node3D:
    var g := Node3D.new()
    var boo_model := _prop(HW + "cute-boo-ghost.glb", Vector3(0, -0.05 * s, 0), PI, 1.05 * s, "height", "", g)
    boo_model.name = "Model"
    var glow := OmniLight3D.new(); glow.light_color = Color("#cfe4ff"); glow.light_energy = 0.4; glow.omni_range = 2.0 * s; glow.position.y = 0.5 * s; g.add_child(glow)
    return g


func _old_small_ghost(s: float) -> Node3D:
    var g := Node3D.new()
    var m := _mat(Color(0.95, 0.97, 1.0, 0.8)); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.emission_enabled = true; m.emission = Color("#bfd8ff"); m.emission_energy_multiplier = 0.5
    var head := MeshInstance3D.new(); var hs := SphereMesh.new(); hs.radius = 0.35 * s; hs.height = 0.7 * s; head.mesh = hs; head.material_override = m; head.position.y = 0.55 * s; g.add_child(head)
    var body := MeshInstance3D.new(); var bc := CylinderMesh.new(); bc.top_radius = 0.34 * s; bc.bottom_radius = 0.46 * s; bc.height = 0.7 * s; bc.cap_bottom = false; body.mesh = bc; body.material_override = m; body.position.y = 0.2 * s; g.add_child(body)
    var eye := _mat(Color(0.05, 0.03, 0.1))
    for side in [-1.0, 1.0]:
        var e := MeshInstance3D.new(); var es := SphereMesh.new(); es.radius = 0.06 * s; es.height = 0.14 * s; e.mesh = es; e.material_override = eye; e.position = Vector3(side * 0.12 * s, 0.62 * s, -0.31 * s); g.add_child(e)
    return g


func _gallery() -> void:
    var r: Array = Island.CS_ROOMS[7]
    var faces := [Color("#d8a05a"), Color("#5ad8a0"), Color("#a05ad8"), Color("#d85a7a")]
    for side in [-1.0, 1.0]:
        for k in 4:
            var px: float = r[1] + 6.0 + k * 11.0
            var frame := MeshInstance3D.new(); var fb := BoxMesh.new(); fb.size = Vector3(3.0, 3.6, 0.15); frame.mesh = fb; frame.material_override = _mat(Color("#c8a040"), 0.7, 0.4)
            frame.position = _p(px, side * (r[3] - 0.15), 3.6); add_child(frame)
            var canvas := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(2.6, 3.2, 0.05); canvas.mesh = cb; canvas.material_override = _mat(faces[k].darkened(0.5))
            canvas.position = _p(px, side * (r[3] - 0.25), 3.6); add_child(canvas)
            var face := MeshInstance3D.new(); var fs := SphereMesh.new(); fs.radius = 0.8; fs.height = 1.4; face.mesh = fs; face.material_override = _mat(faces[k])
            face.scale = Vector3(1, 1, 0.15); face.position = _p(px, side * (r[3] - 0.32), 3.8); add_child(face)
            for e in [-1.0, 1.0]:      # googly eyes that follow you
                var eye := MeshInstance3D.new(); var es := SphereMesh.new(); es.radius = 0.16; es.height = 0.32; eye.mesh = es; eye.material_override = _mat(Color.WHITE)
                eye.position = _p(px + e * 0.3, side * (r[3] - 0.42), 4.0); add_child(eye)
                var pupil := MeshInstance3D.new(); var ps := SphereMesh.new(); ps.radius = 0.07; ps.height = 0.14; pupil.mesh = ps; pupil.material_override = _mat(Color.BLACK)
                eye.add_child(pupil); pupil.position = Vector3(0, 0, side * 0.12); pupil.add_to_group("pupil")
        for k in 3: _candle(_p(r[1] + 11.0 + k * 11.0, side * (r[3] - 0.8), 2.2), 0.8, 6.0)


func _ballroom() -> void:
    var r: Array = Island.CS_ROOMS[8]
    var mid: float = (r[1] + r[2]) * 0.5
    for i in 6:      # a checkered dance floor
        for j in 6:
            if (i + j) % 2 == 0: continue
            var tile := MeshInstance3D.new(); var tb := BoxMesh.new(); tb.size = Vector3(6.0, 0.02, 4.0); tile.mesh = tb; tile.material_override = _mat(Color("#ece4f4"))
            tile.position = _p(mid - 15.0 + i * 6.0 + 3.0, -12.0 + j * 4.0 + 2.0, 0.01); add_child(tile)
    for k in 3:      # chandeliers
        var ch := Node3D.new(); ch.position = _p(mid - 18.0 + k * 18.0, 0.0, 11.0); add_child(ch)
        var ring := MeshInstance3D.new(); var rm := TorusMesh.new(); rm.inner_radius = 1.4; rm.outer_radius = 1.6; ring.mesh = rm; ring.material_override = _mat(Color("#c8a040"), 0.8, 0.3); ch.add_child(ring)
        var l := OmniLight3D.new(); l.light_color = Color("#ffcf8a"); l.light_energy = 2.2; l.omni_range = 16.0; l.position.y = -0.5; ch.add_child(l); l.add_to_group("flicker")
        for c in 6:
            var a := float(c) / 6.0 * TAU
            var f: CPUParticles3D = world._fire_particles(); f.amount = 6; f.scale_amount_min = 0.08; f.scale_amount_max = 0.14; f.position = Vector3(cos(a) * 1.5, 0.25, sin(a) * 1.5); ch.add_child(f)
    for side in [-1.0, 1.0]:      # pillars to hide behind
        for k in 3:
            _solid(_p(mid - 16.0 + k * 16.0, side * 9.0, 7.0), Vector3(1.6, 14.0, 1.6), stone)
    _sign(_p(r[1] + 3.0, -6.0), "The Ballroom. Something giggles in the chandeliers. When it vanishes, light it up!")


func _throne_room() -> void:
    var r: Array = Island.CS_ROOMS[9]
    var velvet := _mat(Color("#6a2a5a"))
    _solid(_p(Island.CS_THRONE_X - 4.0, 7.6, 1.0), Vector3(2.4, 2.0, 1.8), velvet)
    _solid(_p(Island.CS_THRONE_X - 4.0, 8.7, 3.0), Vector3(2.6, 6.0, 0.4), velvet)
    _prop(KIT + "flag-banner-long.glb", _p(Island.CS_THRONE_X - 4.0, 9.2, 3.5), PI, 4.0)
    _sword_pedestal()
    _gate3 = _gate(Island.CS_ROOST_X, 2.5)
    _note(_p(Island.CS_ROOST_X - 1.5, 0.0, 6.0), "The Dragon's Roost. Draw the Talwar to open.")
    for side in [-1.0, 1.0]:
        _prop(KIT + "flag-banner-long.glb", _p(r[1] + 10.0, side * (r[3] - 0.3), 3.0), PI / 2 * side, 4.5)
        _prop(HW + "spooky-candle-lights.glb", _p(r[2] - 4.0, side * 5.5), 0.0, 2.6, "height", "Candelabra_Floor")
    _candle(_p(r[2] - 4.0, -5.5, 2.5), 1.0, 7.0); _candle(_p(r[2] - 4.0, 5.5, 2.5), 1.0, 7.0)


func _roost_altar() -> void:
    var altar := Node3D.new(); altar.position = _p(Island.CS_ALTAR_X, 0.0); add_child(altar)
    world._box(altar, Vector3(0, 0.6, 0), Vector3(2.0, 1.2, 2.0), Color("#5a4a62"))
    var seal := MeshInstance3D.new(); var sc := CylinderMesh.new(); sc.top_radius = 0.4; sc.bottom_radius = 0.4; sc.height = 0.09; seal.mesh = sc
    var smat := _mat(Color("#e0d0ff"), 0.6, 0.3); smat.emission_enabled = true; smat.emission = Color("#b48aff"); smat.emission_energy_multiplier = 1.5
    seal.material_override = smat; seal.rotation_degrees.z = 90; seal.position = Vector3(0, 1.75, 0); altar.add_child(seal); seal.add_to_group("spin")
    var gl := OmniLight3D.new(); gl.light_color = Color("#c8a8ff"); gl.light_energy = 2.0; gl.omni_range = 8.0; gl.position.y = 2.2; altar.add_child(gl)
    var cb: StaticBody3D = world._interactable(altar, "claim", 0, Vector3(2.2, 2.6, 2.2), Vector3(0, 1.2, 0))
    var meta: Dictionary = cb.get_meta("interact"); meta["chapter"] = 7; cb.set_meta("interact", meta)
    var chest: Node3D = world.model(DUNGEON + "chest_with_gold.glb", Island.CS_ALTAR_X - 2.0, 5.0, PI, 0.95, "height", 0.0, self)
    world._interactable(chest, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), "csarena")
    var rr: Array = Island.CS_ROOMS[Island.CS_ROOMS.size() - 1]
    var door := _interact(_p(rr[2] - 1.2, -9.0), "cs_exit", 0, Vector3(1.4, 3.6, 3.0))
    var dq := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(2.6, 3.4); dq.mesh = qm
    var dm := _mat(Color(1.0, 0.95, 0.8)); dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dq.material_override = dm
    dq.position = _p(rr[2] - 0.05, -9.0, 1.7); dq.rotation.y = -PI / 2; add_child(dq)
    _note(_p(rr[2] - 2.0, -9.0, 4.0), "Down to the river valley (Chapter 6)")
    _candle(_p(Island.CS_ALTAR_X - 2.5, -3.0, 1.2), 1.0, 7.0); _candle(_p(Island.CS_ALTAR_X - 2.5, 3.0, 1.2), 1.0, 7.0)


# ------------------------------------------------------------------ the Talwar puzzle
## The sword in the stone: three empty sockets around the hilt light up as the crew finds the gems.
func _sword_pedestal() -> void:
    var at := _p(Island.CS_PEDESTAL.x, Island.CS_PEDESTAL.y)
    var rock := _mat(Color(0.55, 0.5, 0.48), 0.0, 0.95)
    _solid(at + Vector3(0, 0.45, 0), Vector3(2.6, 0.9, 2.6), rock)
    _solid(at + Vector3(0, 1.1, 0), Vector3(1.7, 0.5, 1.7), rock)
    _stone_sword = _prop(CASTLE + "talwar/talwar.glb", at + Vector3(0, 0.55, 0), 0.0, 2.4, "max")      # blade sunk into the rock, hilt up
    var sg := OmniLight3D.new(); sg.light_color = Color("#ffd27a"); sg.light_energy = 2.2; sg.omni_range = 5.0; sg.position = Vector3(0, 2.0, 0.4); _stone_sword.add_child(sg)
    var motes: CPUParticles3D = world._fire_particles(); motes.amount = 16; motes.scale_amount_min = 0.03; motes.scale_amount_max = 0.07; motes.emission_sphere_radius = 0.6
    var mg := Gradient.new(); mg.set_color(0, Color(1.0, 0.9, 0.5, 0.9)); mg.set_color(1, Color(1.0, 0.8, 0.3, 0.0)); motes.color_ramp = mg
    motes.position = Vector3(0, 1.6, 0); _stone_sword.add_child(motes)
    var shaft := SpotLight3D.new(); shaft.light_color = Color("#ffe2a0"); shaft.light_energy = 6.0; shaft.spot_range = 9.0; shaft.spot_angle = 18.0
    shaft.position = at + Vector3(0, 8.5, 0); shaft.rotation.x = -PI / 2; add_child(shaft)
    var cols := {"cs_gem_ruby": Color("#ff2a4a"), "cs_gem_emerald": Color("#2aff7a"), "cs_gem_sapphire": Color("#2a7aff")}
    var k := 0
    for flag in cols:
        var a := float(k) / 3.0 * TAU + PI / 6
        var gem := MeshInstance3D.new(); var gm := SphereMesh.new(); gm.radius = 0.16; gm.height = 0.26; gm.radial_segments = 6; gm.rings = 3; gem.mesh = gm
        var m := _mat(Color(0.12, 0.1, 0.1)); m.emission_enabled = true; m.emission = cols[flag]; m.emission_energy_multiplier = 0.0
        gem.material_override = m; gem.position = at + Vector3(cos(a) * 0.62, 1.4, sin(a) * 0.62); add_child(gem)
        _gems[flag] = gem; k += 1
    _interact(at, "cs_sword", 0, Vector3(2.8, 2.6, 2.8))
    _sign(_p(Island.CS_PEDESTAL.x - 5.0, -6.0), "The Talwar of the Tenth Seal. Only its edge can cut the dragon of the roost. Three gems unlock the stone: the RUBY behind the riddle in the library, the EMERALD in the clock that forgot its hour, the SAPPHIRE the Phantom stole.")


## The library's riddle shelf: four books glow in four colours. Push them in the order of the riddle.
func _riddle_shelf() -> void:
    var r: Array = Island.CS_ROOMS[2]
    _block(_p(1892.0, Island.CS_BOOK_N + 0.6, 2.5), Vector3(16.0, 5.0, 1.0))
    for k in 3:
        _prop(HW + "haunted-library-bookshelf.glb", _p(1886.0 + k * 6.0, Island.CS_BOOK_N + 0.5), 0.0, 5.2)
    var cols := {"red": Color("#ff3a3a"), "gold": Color("#ffd23a"), "green": Color("#3aff6a"), "blue": Color("#3a9aff")}
    for b in Island.CS_BOOKS:
        var col: String = b[0]
        var book := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.28, 0.95, 0.62); book.mesh = bm
        var m := _mat(cols[col].darkened(0.3)); m.emission_enabled = true; m.emission = cols[col]; m.emission_energy_multiplier = 1.2
        book.material_override = m; book.position = _p(b[1], Island.CS_BOOK_N - 0.35, 1.6); add_child(book)
        var l := OmniLight3D.new(); l.light_color = cols[col]; l.light_energy = 0.6; l.omni_range = 2.2; l.position = Vector3(0, 0, -0.6); book.add_child(l)
        _books[col] = book
        _interact(_p(b[1], Island.CS_BOOK_N - 0.9), "cs_book", 0, Vector3(1.2, 2.4, 0.8), col)
    _sign(_p(1892.0, Island.CS_BOOK_N - 4.0), "THE RIDDLE SHELF\nRetrace the road that brought you here:\nwhere the vines grew thick, where the embers glowed,\nwhere the snow fell, and last where the seal shines.", 0.0)


# ------------------------------------------------------------------ the Dragon's Roost
## An open battlement on top of the keep under the night sky: broken pillars to hide behind from the
## dragon's fire, corner towers, saffron flags snapping in the wind, the seal's altar at the far end.
func _roost() -> void:
    var r: Array = Island.CS_ROOMS[Island.CS_ROOMS.size() - 1]
    var x0: float = r[1]; var x1: float = r[2]; var hw: float = r[3]
    # battlements along the parapet
    var x := x0 + 1.5
    while x < x1 - 1.0:
        for side in [-1.0, 1.0]:
            _prop(FANTASY + "battlement.glb", _p(x, side * (hw + 0.3), 5.0), 0.0 if side < 0 else PI, 3.0, "scale")
        x += 3.0
    # corner towers
    for cx in [x0 + 3.0, x1 - 3.0]:
        for side in [-1.0, 1.0]:
            _block(_p(cx, side * (hw - 2.0), 6.0), Vector3(5.0, 12.0, 5.0))
            _kit_tower(_p(cx, side * (hw - 2.0)), 5.0, 2, true)
    # broken pillars: cover from the fire
    for spec in [[2212.0, -8.0, 6.0], [2212.0, 8.0, 4.2], [2224.0, 0.0, 5.0], [2234.0, -11.0, 3.6], [2234.0, 11.0, 6.0], [2244.0, -4.0, 4.4], [2244.0, 6.0, 3.2]]:
        _block(_p(spec[0], spec[1], spec[2] * 0.5), Vector3(2.2, spec[2], 2.2))
        _prop(FANTASY + "column-damaged.glb", _p(spec[0], spec[1]), _rng.randf() * TAU, spec[2], "height")
    # scorch marks and old bones: something big lives here
    for k in 9:
        var scorch := MeshInstance3D.new(); var sm := CylinderMesh.new(); sm.top_radius = _rng.randf_range(1.5, 3.5); sm.bottom_radius = sm.top_radius; sm.height = 0.02; scorch.mesh = sm
        scorch.material_override = _mat(Color(0.1, 0.08, 0.07)); scorch.position = _p(_rng.randf_range(x0 + 6, x1 - 8), _rng.randf_range(-15, 15), 0.02); add_child(scorch)
    for k in 4:
        _prop(HW + "low-poly-graveyard-tombstones.glb", _p(_rng.randf_range(x0 + 8, x1 - 10), _rng.randf_range(-16, 16)), _rng.randf() * TAU, 1.2, "height", "Headstone_Rounded")
    _roost_altar()
    # fire braziers around the arena: pools of light to fight in, and something to duck behind
    for spec in [[2206.0, -16.0], [2206.0, 16.0], [2222.0, -18.0], [2222.0, 18.0], [2240.0, -18.0], [2240.0, 18.0], [2251.0, -6.0], [2251.0, 6.0]]:
        _brazier(_p(spec[0], spec[1]))
    _sign(_p(x0 + 3.0, -5.5), "THE DRAGON'S ROOST. Vritra's scales turn every bullet. Hide behind the pillars from its fire. When it crashes down from the sky, it is stunned: that is when the Talwar bites.")


## A Kenney sandstone tower: base, middles (with windows), and a tall roof, stacked to height.
func _kit_tower(at: Vector3, width: float, mids: int, hexagon := false) -> void:
    var y := 0.0
    var parts: Array = ["tower-square-base.glb"]
    for k in mids: parts.append("tower-square-mid-windows.glb" if k % 2 == 1 else "tower-square-mid.glb")
    parts.append("tower-square-top-roof-high-windows.glb")
    if hexagon: parts = ["tower-hexagon-base.glb"] + ["tower-hexagon-mid.glb"].duplicate() + ["tower-hexagon-roof.glb"]
    for part in parts:
        var n := _prop(KIT + part, at + Vector3(0, y, 0), 0.0, width, "scale")
        var aabb: AABB = world._scene_aabb(n.get_child(0))
        y += aabb.size.y * width
    var flag := _prop(KIT + "flag-banner-long.glb", at + Vector3(0, y - 0.3, width * 0.52), 0.0, width * 0.9, "height")
    flag.rotation.y = PI / 2


# ------------------------------------------------------------------ dressing: models, lights and Indian touches
func _dress() -> void:
    # carved columns along the halls
    for r in Island.CS_ROOMS:
        if r[0] in ["Courtyard", "Ballroom", "Dragon's Roost", "Library"]: continue
        var h: float = 14.0 if r[0] == "Bouncy Bedroom" else WALL_H
        var x: float = r[1] + 4.0
        while x < r[2] - 2.0:
            var skip: bool = r[0] == "Hall of Hidden Floors" and x > Island.CS_PIT[0] - 1.0 and x < Island.CS_PIT[1] + 1.0
            if not skip:
                for side in [-1.0, 1.0]:
                    var col := _prop(FANTASY + "column-paint.glb", _p(x, side * (float(r[3]) - 0.35)), 0.0, h, "height")
                    col.scale = Vector3(0.55, 1.0, 0.55)
            x += 8.0
    # marigold garlands (torans) over every doorway
    for k in range(1, Island.CS_ROOMS.size()):
        _toran(Island.CS_ROOMS[k][1])
    _courtyard_dress()
    # hanging bats asleep on the ceilings, and bats circling where the rooms are tall
    for spec in [[1855.0, 4.0], [1862.0, -3.0], [1937.0, 2.0], [1950.0, -4.0], [2010.0, 6.0], [2090.0, -5.0], [2100.0, 4.0]]:
        var hb := _rig(CASTLE + "bat.glb", _p(spec[0], spec[1], WALL_H - 0.15), 4.5, "hang", _rng.randf() * TAU)
        _dark_bat(hb)
    _bat_flock(Vector3(1818.0, Island.CS_Y + 13.0, 0.0), 12.0, 9.0, 6)
    _bat_flock(Vector3(2145.0, Island.CS_Y + 10.5, 0.0), 14.0, 8.0, 7)
    _bat_flock(Vector3(1985.0, Island.CS_Y + 11.5, 0.0), 8.0, 5.0, 3)
    # the ballroom: an old piano, a grandfather clock, candelabras, fog curling over the dance floor
    var br: Array = Island.CS_ROOMS[8]
    _prop(HW + "haunted-upright-piano.glb", _p(br[1] + 5.0, br[3] - 2.2), PI, 2.6)
    _block(_p(br[1] + 5.0, br[3] - 2.2, 1.2), Vector3(2.4, 2.4, 1.4))
    _prop(HW + "haunted-grandfather-clock.glb", _p(br[2] - 3.0, -(br[3] - 1.2)), 0.0, 3.6)
    for k in 4:
        _prop(HW + "spooky-candle-lights.glb", _p(br[1] + 8.0 + k * 14.0, (br[3] - 2.0) * (1 if k % 2 == 0 else -1)), 0.0, 2.6, "height", "Candelabra_Floor")
    var fog := _prop(HW + "spooky-effect-meshes.glb", _p((br[1] + br[2]) * 0.5, 0.0, 0.1), 0.0, 22.0, "max", "Fog_Ring")
    # the gallery: wall trophies between the googly paintings
    var gr: Array = Island.CS_ROOMS[7]
    for k in 3:
        for side in [-1.0, 1.0]:
            _prop(HW + "haunted-wall-decor.glb", _p(gr[1] + 11.5 + k * 11.0, side * (float(gr[3]) - 0.4), 3.4), 0.0 if side > 0 else PI, 1.8, "height", ["Antlers_Plaque", "Clock_NoHands", "Curtain_BrokenRod"][k])
    # the tea party: treats on the table, a candle plate in the middle
    _prop(HW + "halloween-treat-pickups.glb", _p(Island.CS_TEA_X - 1.0, 0.0, 0.92), 0.0, 0.4, "height", "Candy_Pile")
    _prop(HW + "spooky-candle-lights.glb", _p(Island.CS_TEA_X + 1.5, 0.0, 0.92), 0.0, 0.5, "height", "Candles_Plate")
    # brass diya lanterns hanging in the halls
    for spec in [[1860.0, 0.0], [1900.0, 0.0], [2025.0, 0.0], [2057.0, 0.0], [2188.0, 4.0], [2188.0, -4.0]]:
        _hanging_diya(_p(spec[0], spec[1], WALL_H - 0.1))


func _brazier(at: Vector3) -> void:
    var iron := _mat(Color(0.12, 0.1, 0.09), 0.7, 0.5)
    var stand := MeshInstance3D.new(); var sc := CylinderMesh.new(); sc.top_radius = 0.18; sc.bottom_radius = 0.4; sc.height = 1.2; stand.mesh = sc; stand.material_override = iron
    stand.position = at + Vector3(0, 0.6, 0); add_child(stand)
    var bowl := MeshInstance3D.new(); var bc := CylinderMesh.new(); bc.top_radius = 0.75; bc.bottom_radius = 0.35; bc.height = 0.45; bowl.mesh = bc; bowl.material_override = iron
    bowl.position = at + Vector3(0, 1.4, 0); add_child(bowl)
    _block(at + Vector3(0, 0.8, 0), Vector3(1.0, 1.6, 1.0))
    var f: CPUParticles3D = world._fire_particles(); f.amount = 40; f.scale_amount_min = 0.4; f.scale_amount_max = 0.9; f.emission_sphere_radius = 0.4
    f.position = at + Vector3(0, 1.75, 0); add_child(f)
    var l := OmniLight3D.new(); l.light_color = Color("#ff8a3a"); l.light_energy = 2.4; l.omni_range = 13.0; l.position = at + Vector3(0, 2.4, 0); add_child(l)
    l.add_to_group("flicker")


func _hanging_diya(top: Vector3) -> void:
    var lamp := _prop(CASTLE + "diya_lantern.glb", top - Vector3(0, 1.6, 0), _rng.randf() * TAU, 1.6)
    var l := OmniLight3D.new(); l.light_color = Color("#ffb45a"); l.light_energy = 1.4; l.omni_range = 9.0; l.position = top - Vector3(0, 1.3, 0); add_child(l)
    l.add_to_group("flicker")


## A garland of marigolds, orange and yellow, sagging across a doorway, with strings hanging down.
func _toran(x: float) -> void:
    var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
    var flower := SphereMesh.new(); flower.radius = 0.11; flower.height = 0.2; flower.radial_segments = 8; flower.rings = 4
    var fm := StandardMaterial3D.new(); fm.vertex_color_use_as_albedo = true; fm.roughness = 0.8; flower.material = fm
    mm.mesh = flower
    var pts := []
    for face in [-0.6, 0.6]:
        for i in 31:
            var u := float(i) / 30.0
            var n := lerpf(-2.7, 2.7, u)
            pts.append(Vector3(x + face, Island.CS_Y + 5.2 - sin(u * PI) * 0.45, -n))
            if i % 5 == 2:
                for k in 5: pts.append(Vector3(x + face, Island.CS_Y + 5.0 - sin(u * PI) * 0.45 - k * 0.2, -n))
    mm.instance_count = pts.size()
    for i in pts.size():
        mm.set_instance_transform(i, Transform3D(Basis(), pts[i]))
        mm.set_instance_color(i, Color("#ff8a12") if i % 2 == 0 else Color("#ffc21a"))
    var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; add_child(mmi)


func _courtyard_dress() -> void:
    # sandstone walls with battlements along the top
    var r: Array = Island.CS_ROOMS[0]
    var x: float = r[1] + 1.5
    while x < r[2] - 1.0:
        for side in [-1.0, 1.0]:
            _prop(FANTASY + "battlement.glb", _p(x, side * (r[3] + 0.3), WALL_H), 0.0 if side < 0 else PI, 3.0, "scale")
        x += 3.0
    for cx in [r[1] + 3.0]:
        for side in [-1.0, 1.0]:
            _block(_p(cx, side * (r[3] - 2.5), 8.0), Vector3(5.0, 16.0, 5.0))
            _kit_tower(_p(cx, side * (r[3] - 2.5)), 5.0, 2)
    # the castle keep rising behind the front wall
    for spec in [[1852.0, 0.0, 7.0, 3], [1866.0, -6.0, 5.0, 2], [1866.0, 6.0, 5.0, 2], [1880.0, 0.0, 6.0, 4]]:
        _kit_tower(_p(spec[0], spec[1], 14.0 if spec[0] < 1879 else 10.0), spec[2], spec[3])
    # THE WARNING: the dragon statue by the gate
    var statue := _prop(CASTLE + "dragon_statue.glb", _p(1806.0, -9.0), PI / 2 + 0.4, 4.2)
    _block(_p(1806.0, -9.0, 2.0), Vector3(3.6, 4.0, 3.2))
    var sl := SpotLight3D.new(); sl.light_color = Color("#9fd8ff"); sl.light_energy = 4.0; sl.spot_range = 10.0; sl.spot_angle = 30.0
    sl.position = _p(1809.0, -6.0, 7.0); add_child(sl); sl.look_at(_p(1806.0, -9.0, 2.0))
    _sign(_p(1809.5, -6.5), "BEWARE. A dragon nests on the roof of this castle. No blade or bullet of yours can cut its scales... only the lost Talwar of the Tenth Seal.", PI / 2 + 0.6)
    # a dead tree, the haunted well, a little graveyard behind an iron fence
    _prop(HW + "spooky-dead-trees.glb", _p(1830.0, -14.5), 0.5, 7.0, "height", "DeadTree_Bent")
    _prop(HW + "spooky-dead-trees.glb", _p(1801.0, 14.0), 2.0, 8.0, "height", "DeadTree_Tall")
    _prop(HW + "haunted-stone-well.glb", _p(1826.0, 11.0), 0.3, 3.0)
    _block(_p(1826.0, 11.0, 0.8), Vector3(2.6, 1.6, 2.6))
    for k in 4:
        _prop(HW + "low-poly-graveyard-tombstones.glb", _p(1802.0 + k * 2.4, -15.0 + (k % 2) * 1.2), _rng.randf_range(-0.3, 0.3), 1.6, "height", ["Headstone_Rounded", "Cross_Tall", "Angel_Statue", "Headstone_Rounded"][k])
    for k in 4:
        _prop(HW + "graveyard-fence-kit.glb", _p(1801.0 + k * 3.0, -12.6), 0.0, 3.0, "max", "FenceSection")
    for k in 3:
        _prop(HW + "creepy-critters-set.glb", _p(1812.0 + k * 9.0, (r[3] + 0.2) * (1 if k % 2 == 0 else -1), WALL_H + 0.4), PI if k % 2 == 0 else 0.0, 0.7, "height", "Crow_Perched")
    # rangoli by the fire, and little clay diyas lining the path to the door
    _rangoli(_p(Island.CS_CAMP_X + 6.5, 0.0, 0.03))
    var diyas := []
    var xx := 1803.0
    while xx < 1834.0:
        for side in [-1.0, 1.0]: diyas.append(_p(xx, side * 2.8, 0.0))
        xx += 2.6
    _diya_row(diyas)


## A rangoli: rings of coloured powder with petals around them, on the floor by the camp.
func _rangoli(at: Vector3) -> void:
    var rings := [[2.3, Color("#d81b60")], [1.9, Color("#ff9800")], [1.5, Color("#ffeb3b")], [1.1, Color("#43a047")], [0.7, Color("#ffffff")], [0.35, Color("#d81b60")]]
    for i in rings.size():
        var d := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = rings[i][0]; cm.bottom_radius = rings[i][0]; cm.height = 0.01; cm.radial_segments = 32; d.mesh = cm
        var m := _mat(rings[i][1]); m.emission_enabled = true; m.emission = rings[i][1]; m.emission_energy_multiplier = 0.15; d.material_override = m
        d.position = at + Vector3(0, i * 0.004, 0); add_child(d)
    for k in 12:
        var a := float(k) / 12.0 * TAU
        var petal := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.35; sm.height = 0.05; petal.mesh = sm
        petal.scale = Vector3(0.55, 1.0, 1.4); petal.rotation.y = -a
        var col: Color = [Color("#1e88e5"), Color("#ff9800"), Color("#8e24aa")][k % 3]
        var m2 := _mat(col); m2.emission_enabled = true; m2.emission = col; m2.emission_energy_multiplier = 0.15; petal.material_override = m2
        petal.position = at + Vector3(cos(a) * 2.75, 0.03, sin(a) * 2.75); add_child(petal)


## Little clay oil lamps with flickering flames (one MultiMesh for the clay, one for the flames).
func _diya_row(points: Array) -> void:
    var clay := MultiMesh.new(); clay.transform_format = MultiMesh.TRANSFORM_3D
    var cm := SphereMesh.new(); cm.radius = 0.14; cm.height = 0.14; cm.is_hemisphere = true
    var cmat := _mat(Color("#b4602e")); cm.material = cmat; clay.mesh = cm
    var flame := MultiMesh.new(); flame.transform_format = MultiMesh.TRANSFORM_3D
    var fm := SphereMesh.new(); fm.radius = 0.035; fm.height = 0.12
    var fmat := StandardMaterial3D.new(); fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fmat.albedo_color = Color("#ffd27a"); fm.material = fmat; flame.mesh = fm
    clay.instance_count = points.size(); flame.instance_count = points.size()
    for i in points.size():
        var p: Vector3 = points[i]
        clay.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1, -0.6, 1)), p + Vector3(0, 0.08, 0)))
        flame.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0.06, 0.16, 0)))
    var a := MultiMeshInstance3D.new(); a.multimesh = clay; add_child(a)
    var b := MultiMeshInstance3D.new(); b.multimesh = flame; add_child(b)
    for i in range(0, points.size(), 6):
        var l := OmniLight3D.new(); l.light_color = Color("#ffb45a"); l.light_energy = 0.9; l.omni_range = 5.0; l.position = points[i] + Vector3(0, 0.6, 0); add_child(l)


func _dark_bat(b: Node3D) -> void:
    var m := _mat(Color(0.09, 0.07, 0.07), 0.0, 0.8)
    for mi in b.find_children("*", "MeshInstance3D", true, false): (mi as MeshInstance3D).material_override = m


func _bat_flock(centre: Vector3, rx: float, rz: float, count: int) -> void:
    for k in count:
        var b := _rig(CASTLE + "bat.glb", centre, 4.5, "fly")
        _dark_bat(b)
        _bats.append([b, centre, rx * _rng.randf_range(0.6, 1.0), rz * _rng.randf_range(0.6, 1.0), _rng.randf_range(-1.5, 1.5), _rng.randf_range(0.5, 0.9) * (1 if k % 2 == 0 else -1), _rng.randf() * TAU])


func _fly_bats(t: float) -> void:
    for b in _bats:
        var node: Node3D = b[0]
        var a: float = t * b[5] + b[6]
        var c: Vector3 = b[1]
        var p := c + Vector3(cos(a) * b[2], b[4] + sin(t * 1.7 + b[6]) * 0.6, sin(a) * b[3])
        var dir := Vector3(-sin(a) * b[2], 0, cos(a) * b[3]) * signf(b[5])
        node.position = p
        if dir.length() > 0.01: node.rotation.y = atan2(-dir.x, -dir.z)


# ------------------------------------------------------------------ the haunting: moon, webs, chains, eyes, sounds
func _haunt() -> void:
    # a huge blood moon over the courtyard and the roost
    _moon = MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 38.0; sm.height = 76.0; _moon.mesh = sm
    var mm := StandardMaterial3D.new(); mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mm.albedo_color = Color("#c8301c"); mm.disable_fog = true
    _moon.material_override = mm; _moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _moon.visible = false; add_child(_moon)
    var halo := MeshInstance3D.new(); var hq := QuadMesh.new(); hq.size = Vector2(240, 240); halo.mesh = hq
    var hm := StandardMaterial3D.new(); hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; hm.disable_fog = true
    hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; hm.albedo_color = Color(0.7, 0.12, 0.06, 0.55)
    var gt := GradientTexture2D.new(); gt.width = 64; gt.height = 64; gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(0.5, 0.0)
    var gg := Gradient.new(); gg.set_color(0, Color(1, 1, 1, 1)); gg.add_point(0.35, Color(1, 1, 1, 0.4)); gg.set_color(2, Color(1, 1, 1, 0)); gt.gradient = gg
    hm.albedo_texture = gt; halo.material_override = hm; halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _moon.add_child(halo)
    # cobwebs in the top corners of every room
    for r in Island.CS_ROOMS:
        if r[0] in ["Courtyard", "Dragon's Roost"]: continue
        var h: float = 14.0 if r[0] in ["Bouncy Bedroom", "Ballroom"] else WALL_H
        for cx in [r[1] + 0.6, r[2] - 0.6]:
            for side in [-1.0, 1.0]:
                _web(_p(cx, side * (float(r[3]) - 0.6), h - 1.0), Vector3(1.0 if cx < (r[1] + r[2]) * 0.5 else -1.0, 0, side), _rng.randf_range(2.2, 3.4))
        for k in 2:      # and a couple strung between the columns
            _web(_p(_rng.randf_range(r[1] + 4, r[2] - 4), (float(r[3]) - 0.5) * (1 if k == 0 else -1), h - 2.0), Vector3(0, 0, 1 if k == 0 else -1), _rng.randf_range(1.6, 2.6))
    # rusty chains hanging from the ceilings, swaying a little
    for spec in [[1850.0, -6.0, 4.0], [1871.0, 5.0, 3.0], [1912.0, -8.0, 3.5], [1944.0, 7.0, 6.0], [1958.0, -7.0, 5.0], [2012.0, 9.0, 3.0], [2030.0, -9.0, 4.0], [2080.0, 7.0, 3.5], [2160.0, 12.0, 5.0], [2160.0, -12.0, 5.0]]:
        var top := _p(spec[0], spec[1], (14.0 if spec[0] > 2114.0 and spec[0] < 2176.0 else WALL_H))
        _chain(top, spec[2])
    # eyes in the dark: they blink, and they are gone when you come close
    for spec in [[1846.0, 9.0, 1.2], [1878.0, -9.0, 7.5], [1883.0, -11.0, 0.6], [1921.0, 8.0, 0.4], [1945.0, -9.0, -6.0], [1963.0, 8.0, 0.8],
                 [1968.0, -11.0, 9.0], [2007.0, 11.0, 0.5], [2043.0, -10.0, 1.4], [2069.0, 9.0, 6.0], [2113.0, -10.0, 1.0], [2118.0, 17.0, 10.0],
                 [2172.0, -17.0, 0.7], [2198.0, 9.0, 0.6], [1797.0, 17.0, 9.0], [1838.0, -17.0, 12.0]]:
        _add_eyes(_p(spec[0], spec[1], spec[2]))
    # the castle breathes: a low drone everywhere inside
    _drone = AudioStreamPlayer.new(); _drone.bus = "Ambience"; _drone.volume_db = -80.0
    if Synth.sounds.has("castle_drone"): _drone.stream = Synth.sounds["castle_drone"]
    add_child(_drone)


func _web_texture() -> Texture2D:
    if _web_tex: return _web_tex
    var S := 128
    var img := Image.create(S, S, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
    var c := Vector2(0, 0)       # the web spreads from one corner
    for k in 9:      # spokes
        var a := float(k) / 8.0 * PI * 0.5
        for i in S * 1.4:
            var p := c + Vector2(cos(a), sin(a)) * i
            if p.x < S and p.y < S: img.set_pixelv(Vector2i(p), Color(0.9, 0.9, 0.95, 0.75))
    for ring in range(10, S + 40, 13):      # sagging threads between the spokes
        for k in 8:
            var a0 := float(k) / 8.0 * PI * 0.5; var a1 := float(k + 1) / 8.0 * PI * 0.5
            for s in 24:
                var u := float(s) / 23.0
                var a := lerpf(a0, a1, u)
                var rr := ring * (1.0 - 0.12 * sin(u * PI))
                var p := c + Vector2(cos(a), sin(a)) * rr
                if p.x >= 0 and p.y >= 0 and p.x < S and p.y < S: img.set_pixelv(Vector2i(p), Color(0.85, 0.85, 0.9, 0.55))
    _web_tex = ImageTexture.create_from_image(img)
    return _web_tex


## A cobweb across a corner. out: which way the room lies from the corner (x and z signs).
func _web(at: Vector3, out: Vector3, size: float) -> void:
    var q := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(size, size); q.mesh = qm
    var m := StandardMaterial3D.new(); m.albedo_texture = _web_texture(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(0.75, 0.75, 0.8, 0.7)
    q.material_override = m; add_child(q)
    q.position = at + Vector3(out.x * size * 0.25, -size * 0.25, -out.z * size * 0.25)
    var face := Vector3(out.x, 0, -out.z).normalized()
    q.rotation.y = atan2(face.x, face.z)
    q.rotation.z = PI / 2 if out.x * out.z > 0 else 0.0


func _chain(top: Vector3, length: float) -> void:
    var node := Node3D.new(); node.position = top; add_child(node)
    var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
    var link := TorusMesh.new(); link.inner_radius = 0.05; link.outer_radius = 0.11; link.rings = 8; link.ring_segments = 6
    link.material = _mat(Color(0.2, 0.15, 0.13), 0.8, 0.5)
    mm.mesh = link
    var n := int(length / 0.17)
    mm.instance_count = n
    for i in n:
        var b := Basis(Vector3.RIGHT, PI / 2) if i % 2 == 0 else Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, PI / 2)
        mm.set_instance_transform(i, Transform3D(b, Vector3(0, -0.1 - i * 0.17, 0)))
    var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; node.add_child(mmi)
    if _rng.randf() < 0.5:      # an old iron hook at the end
        var hook := MeshInstance3D.new(); var hm := TorusMesh.new(); hm.inner_radius = 0.12; hm.outer_radius = 0.18; hook.mesh = hm
        hook.material_override = link.material; hook.position = Vector3(0, -length - 0.2, 0); hook.rotation.x = PI / 2; node.add_child(hook)
    _chains.append([node, _rng.randf() * TAU])


func _add_eyes(at: Vector3) -> void:
    var n := Node3D.new(); n.position = at; add_child(n)
    var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color("#ff2a1a"); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    for side in [-1.0, 1.0]:
        var e := MeshInstance3D.new(); var es := SphereMesh.new(); es.radius = 0.05; es.height = 0.07; e.mesh = es; e.material_override = m
        e.position = Vector3(side * 0.09, 0, 0); n.add_child(e)
    var gl := OmniLight3D.new(); gl.light_color = Color("#ff2a1a"); gl.light_energy = 0.15; gl.omni_range = 0.8; n.add_child(gl)
    n.set_meta("mat", m)
    _eyes.append([n, at, _rng.randf() * 10.0, false])


func _haunt_step(me: Vector3, t: float, delta: float, here: bool) -> void:
    var r: Array = Island.cs_room(me.x)
    var open: bool = r[0] in ["Courtyard", "Dragon's Roost"]
    world.castle_fog = 0.014 if open else 0.022
    world.castle_moon = 0.34 if open else 0.07
    if here and not get_meta("torch_hint", false):
        set_meta("torch_hint", true)
        get_tree().call_group("hud", "show_message", "It is very dark in here... press T to light your torch.")
    # the moon hangs low in the east-south sky, always far away
    _moon.visible = here and open
    if _moon.visible: _moon.global_position = me + Vector3(420.0, 170.0, 260.0)
    # lightning over the open rooms, thunder a moment later
    if here and open:
        _bolt_t -= delta
        if _bolt_t <= 0.0:
            _bolt_t = _rng.randf_range(9.0, 22.0)
            world.lightning = 1.0
            get_tree().create_timer(0.12).timeout.connect(func(): world.lightning = 0.7)
            get_tree().create_timer(_rng.randf_range(0.4, 1.6)).timeout.connect(func(): Synth.play("thunder", -4.0, _rng.randf_range(0.85, 1.1)))
    # the drone fades in when you are inside
    if _drone.stream:
        if here and not _drone.playing: _drone.play()
        _drone.volume_db = lerpf(_drone.volume_db, -8.0 if here else -60.0, clampf(delta * 0.8, 0, 1))
        if not here and _drone.volume_db < -55.0: _drone.stop()
    if not here: return
    # something whispers, creaks, rattles or giggles somewhere nearby
    _scare_t -= delta
    if _scare_t <= 0.0:
        _scare_t = _rng.randf_range(7.0, 18.0)
        var a := _rng.randf() * TAU
        var at := me + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(6.0, 13.0) + Vector3(0, 2.0, 0)
        var pick := _rng.randi() % 5
        match pick:
            0: Synth.play_at("whisper", at, -2.0, _rng.randf_range(0.85, 1.1), 8.0)
            1: Synth.play_at("chest", at, -4.0, _rng.randf_range(0.35, 0.55), 10.0)      # a long slow creak of a door
            2: Synth.play_at("chains", at, -6.0, _rng.randf_range(0.8, 1.1), 9.0)
            3: Synth.play_at("g_ghost_roar", at, -14.0, _rng.randf_range(0.7, 0.85), 10.0)     # a far-off giggle
            4: Synth.play_at("step", at, -6.0, 0.6, 7.0); get_tree().create_timer(0.55).timeout.connect(func(): Synth.play_at("step", at + Vector3(0.6, 0, 0), -6.0, 0.62, 7.0))
    for c in _chains:
        (c[0] as Node3D).rotation.z = sin(t * 0.6 + c[1]) * 0.05
    # eyes blink, and shut and vanish when you come within 7 m (back again once you are 12 m away)
    for e in _eyes:
        var n: Node3D = e[0]
        var dist: float = (e[1] as Vector3).distance_to(me)
        if dist > 45.0: n.visible = false; continue
        if dist < 7.0: e[3] = true
        elif dist > 12.0: e[3] = false
        var m: StandardMaterial3D = n.get_meta("mat")
        m.albedo_color.a = lerpf(m.albedo_color.a, 0.0 if e[3] else 1.0, clampf(delta * 6.0, 0, 1))
        n.visible = m.albedo_color.a > 0.02
        var blink := fmod(t + e[2], 4.5) < 0.13
        n.scale = Vector3(1, 0.1 if blink else 1.0, 1)
        if n.visible and dist > 0.5: n.look_at(me + Vector3(0, 1.5, 0), Vector3.UP)


## The Slime Gallery: the floor is bubbling slime, and you cross on floating platforms.
## Some stand still, one slides side to side, one bobs up and down, a beam spins, one slides back and forth.
func _parkour() -> void:
    var r: Array = Island.CS_ROOMS[7]
    var slime := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(SLIME[1] - SLIME[0], 0.1, r[3] * 2.0); slime.mesh = sm
    var smat := _mat(Color("#6aff4a")); smat.emission_enabled = true; smat.emission = Color("#2ad81a"); smat.emission_energy_multiplier = 0.7; smat.roughness = 0.2
    slime.material_override = smat; slime.position = _p((SLIME[0] + SLIME[1]) * 0.5, 0.0, 0.06); add_child(slime)
    var glow := OmniLight3D.new(); glow.light_color = Color("#6aff4a"); glow.light_energy = 1.2; glow.omni_range = 18.0; glow.position = _p((SLIME[0] + SLIME[1]) * 0.5, 0.0, 1.0); add_child(glow)
    var bubbles: CPUParticles3D = CPUParticles3D.new(); bubbles.amount = 60; bubbles.lifetime = 1.4; bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    bubbles.emission_box_extents = Vector3((SLIME[1] - SLIME[0]) * 0.5, 0.05, r[3]); bubbles.direction = Vector3.UP; bubbles.spread = 10.0
    bubbles.initial_velocity_min = 0.3; bubbles.initial_velocity_max = 0.8; bubbles.gravity = Vector3(0, -0.5, 0)
    var bq := SphereMesh.new(); bq.radius = 0.12; bq.height = 0.24; bq.material = smat; bubbles.mesh = bq
    bubbles.position = _p((SLIME[0] + SLIME[1]) * 0.5, 0.0, 0.1); add_child(bubbles)
    var plat := _mat(Color("#8a6aa8"), 0.2, 0.6); var edge := _mat(Color("#e8c860"), 0.7, 0.3)
    # [x, north, top height, size x, size z, kind]
    var course := [
        [2075.5, 0.0, 0.6, 2.4, 2.4, "still"], [2079.0, 2.0, 1.4, 2.2, 2.2, "still"], [2082.8, 0.0, 1.5, 2.4, 2.4, "side"],
        [2086.5, -2.5, 2.0, 2.2, 2.2, "still"], [2090.2, 0.0, 2.0, 2.4, 2.4, "bob"], [2094.6, 0.0, 2.5, 7.0, 1.3, "spin"],
        [2099.0, 3.0, 2.7, 1.9, 1.9, "still"], [2102.6, 0.0, 2.7, 2.4, 2.4, "slide"], [2106.8, -2.5, 1.9, 2.2, 2.2, "still"], [2110.2, 0.0, 1.0, 2.4, 2.4, "still"]]
    for i in course.size():
        var c: Array = course[i]
        var body := AnimatableBody3D.new(); body.sync_to_physics = c[5] != "still"
        body.position = _p(c[0], c[1], c[2] - 0.2); add_child(body)
        var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(c[3], 0.4, c[4]); mi.mesh = bm; mi.material_override = plat; body.add_child(mi)
        var rim := MeshInstance3D.new(); var rm := BoxMesh.new(); rm.size = Vector3(c[3] + 0.1, 0.08, c[4] + 0.1); rim.mesh = rm; rim.material_override = edge; rim.position.y = 0.22; body.add_child(rim)
        var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = bm.size; cs.shape = sh; body.add_child(cs)
        _movers.append([body, c[5], body.position, float(i) * 0.9])
    _sign(_p(r[1] + 1.5, -6.0), "The Slime Gallery. Don't touch the slime! Hop across the floating platforms.")
    var goal := Label3D.new(); goal.text = "Made it!"; goal.font_size = 40; goal.outline_size = 8; goal.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    goal.modulate = Color("#ffe08a"); goal.position = _p(SLIME[1] + 1.5, 0.0, 3.0); add_child(goal)


func _move_platforms(t: float) -> void:
    for m in _movers:
        var body: AnimatableBody3D = m[0]
        var base: Vector3 = m[2]
        match m[1]:
            "side": body.position = base + Vector3(0, 0, sin(t * 0.9 + m[3]) * 4.5)
            "bob": body.position = base + Vector3(0, sin(t * 1.1 + m[3]) * 1.2, 0)
            "slide": body.position = base + Vector3(sin(t * 0.8 + m[3]) * 1.6, 0, 0)
            "spin": body.rotation.y = t * 0.6


# ------------------------------------------------------------------ Boo, the friendly ghost (solo helper)
func _make_boo() -> void:
    boo = _small_ghost(1.0); boo.name = "Boo"; add_child(boo); boo.visible = false
    var tag := Label3D.new(); tag.text = "Boo"; tag.font_size = 28; tag.outline_size = 6; tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.position.y = 1.3; boo.add_child(tag)
    var gl := OmniLight3D.new(); gl.light_color = Color("#bfd8ff"); gl.light_energy = 0.6; gl.omni_range = 3.0; gl.position.y = 0.6; boo.add_child(gl)


func boo_active() -> bool:
    return Net.players.size() <= 1 and world.player != null and Island.castle_zone(world.player.global_position.x)


func lantern_holder() -> int:
    return int(Net.state.get("cs_lantern", 0))


## Where the ghost lantern is right now (a player carrying it, Boo carrying it, or null when on its stand).
func lantern_pos():
    var h := lantern_holder()
    if h == 0: return null
    if h == -2: return boo.global_position if boo.visible else null
    if world.player and h == Net.me(): return world.player.global_position
    if Net.positions.has(h): return Net.positions[h]
    if world.avatars.has(h): return world.avatars[h].position
    return null


# ------------------------------------------------------------------ every frame
func _physics_process(delta: float) -> void:
    if Net.state.is_empty() or world.player == null: return
    var me: Vector3 = world.player.global_position
    var here := Island.castle_zone(me.x)
    var t := Time.get_ticks_msec() * 0.001
    var flags: Dictionary = Net.state.get("flags", {})
    # gates and bridge
    _set_open(_gate1, flags.get("cs_plate", false) or flags.get("cs_lever1", false))
    _set_open(_gate2, flags.get("cs_twin", false))
    if _bridge.visible != flags.get("cs_bridge", false):
        _bridge.visible = flags.get("cs_bridge", false)
        for b in _bridge.find_children("*", "StaticBody3D", true, false): (b as StaticBody3D).collision_layer = 1 if _bridge.visible else 0
    (_plate_mesh.material_override as StandardMaterial3D).emission_energy_multiplier = 1.5 if flags.get("cs_plate", false) else 0.0
    for s in get_tree().get_nodes_in_group("cs_lever_stick"):
        var on: bool = flags.get({1: "cs_lever1", 2: "cs_bridge", 3: "cs_twin", 4: "cs_twin"}[s.get_meta("lever")], false)
        s.rotation.z = lerpf(s.rotation.z, -0.5 if on else 0.5, 0.2)
    _move_platforms(t)
    _set_open(_gate3, flags.get("cs_sword", false))
    var pushed: Array = Net.state.get("cs_books", [])
    for col in _books:
        var bk: MeshInstance3D = _books[col]
        var done: bool = flags.get("cs_gem_ruby", false) or col in pushed
        var bx: float = Island.CS_BOOK_N - (0.05 if done else 0.35)
        bk.position.z = lerpf(bk.position.z, -bx, 0.2)
        (bk.material_override as StandardMaterial3D).emission_energy_multiplier = 0.25 if done else 1.2 + sin(t * 3.0) * 0.3
    for flag in _gems:
        var on: bool = flags.get(flag, false)
        ((_gems[flag] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = 3.0 if on else 0.0
    if _stone_sword: _stone_sword.visible = not flags.get("cs_sword", false)
    if _clock_label:
        _clock_label.text = "" if flags.get("cs_gem_emerald", false) else "%d o'clock" % int(Net.state.get("cs_clock", 12))
    if here: _fly_bats(t)
    _haunt_step(me, t, delta, here)
    if Net.is_host(): _host_rules(me)       # the host keeps the puzzles working wherever the host is
    if not here:
        boo.visible = false
        return
    # touched the slime: back to the start of the gallery
    if me.x > SLIME[0] + 0.3 and me.x < SLIME[1] - 0.3 and me.y < Island.CS_Y + 0.35 and world.player.is_on_floor():
        world.player.global_position = _p(Island.CS_ROOMS[7][1] + 1.5, 0.0, 0.4); world.player.velocity = Vector3.ZERO
        get_tree().call_group("hud", "show_message", "SPLOOSH! Slimed. Back to the start of the gallery.")
        Synth.play("splash", -4.0, 1.4)
    # the hidden stepping stones show where the lantern is
    var lp = lantern_pos()
    for st in _stones:
        var show: bool = lp != null and (lp as Vector3).distance_to(st[2]) < 13.0
        if st[1].visible != show:
            st[1].visible = show
            (st[0] as StaticBody3D).collision_layer = 1 if show else 0
    _lantern_stand.get_meta("lamp").visible = lantern_holder() == 0
    _update_lanterns()
    # the dancing armour slides back and forth across the hall
    for s in _suits:
        var node: Node3D = s[0]
        var hw: float = Island.CS_ROOMS[1][3] - 1.5
        node.position.z = -sin(t * s[2] + s[1]) * hw
        node.rotation.y = sin(t * 3.0 + s[1]) * 0.5
        _bonk_t -= delta
        if _bonk_t <= 0.0 and Vector2(node.position.x - me.x, node.position.z - me.z).length() < 1.2 and me.y < 2.5:
            _bonk_t = 1.0
            var away := Vector3(me.x - node.position.x, 0, me.z - node.position.z).normalized()
            world.player._knock = away * 9.0; world.player.velocity.y = 4.0
            Net.act("bonk")
            get_tree().call_group("hud", "show_message", "BONK! The armour dances on.")
    # the gallery's googly eyes follow you
    for p in get_tree().get_nodes_in_group("pupil"):
        var eye: Node3D = p.get_parent()
        var dir: Vector3 = (me - eye.global_position).normalized()
        p.global_position = eye.global_position + dir * 0.12
    for g in get_tree().get_nodes_in_group("bob"):
        g.position.y = Island.CS_Y + 1.0 + sin(t * 2.0 + g.position.x) * 0.15
    # fell into the chasm: back up to the balcony
    if me.y < Island.CS_Y - 4.0 and me.x > Island.CS_PIT[0] - 2.0 and me.x < Island.CS_PIT[1] + 2.0:
        world.player.global_position = _p(Island.CS_PIT[0] - 4.0, 0.0, 0.5); world.player.velocity = Vector3.ZERO
        get_tree().call_group("hud", "show_message", "Whoops! A friendly ghost carries you back up to the balcony.")
    _boo_step(me, t, delta)


func _set_open(gate: Node3D, open: bool) -> void:
    var body: StaticBody3D = gate.get_child(0)
    var target := 7.6 if open else 2.6
    body.position.y = lerpf(body.position.y, target, 0.08)
    body.collision_layer = 0 if open and body.position.y > 6.0 else (1 if not open else body.collision_layer)


func _update_lanterns() -> void:
    var h := lantern_holder()
    var mine := h == Net.me()
    if mine and _my_lantern == null:
        _my_lantern = OmniLight3D.new(); _my_lantern.light_color = Color("#7ff0ff"); _my_lantern.light_energy = 2.0; _my_lantern.omni_range = 10.0
        _my_lantern.position = Vector3(0.3, -0.3, -0.5); world.player.camera.add_child(_my_lantern)
        var lamp := _lantern_mesh(); lamp.scale = Vector3.ONE * 0.6; lamp.position = Vector3(0.35, -0.4, -0.7); _my_lantern.add_child(lamp); lamp.position = Vector3(0.05, -0.1, -0.2)
    if _my_lantern: _my_lantern.visible = mine
    for id in world.avatars:
        var holding: bool = h == id
        if holding and not _avatar_lanterns.has(id):
            var lamp := _lantern_mesh(); lamp.position = Vector3(0.4, 1.0, -0.3); world.avatars[id].add_child(lamp); _avatar_lanterns[id] = lamp
        if _avatar_lanterns.has(id) and is_instance_valid(_avatar_lanterns[id]): _avatar_lanterns[id].visible = holding


## Boo floats along beside you, sits on the plate, carries the lantern or pulls the other lever.
func _boo_step(me: Vector3, t: float, delta: float) -> void:
    boo.visible = boo_active()
    if not boo.visible: return
    var flags: Dictionary = Net.state.get("flags", {})
    var target: Vector3 = me + world.player.global_transform.basis.x * 1.6 + Vector3(0, 1.4, 0)
    if flags.get("cs_boo_plate", false) and not flags.get("cs_lever1", false):
        target = _p(Island.CS_PLATE.x, Island.CS_PLATE.y, 0.4)
    elif lantern_holder() == -2:
        target = me + (-world.player.global_transform.basis.z) * 2.5 + Vector3(0, 1.2, 0)      # leads the way with the lantern
    elif _boo_target != Vector3.ZERO:
        target = _boo_target
    boo.global_position = boo.global_position.lerp(target + Vector3(0, sin(t * 3.0) * 0.15, 0), clampf(delta * 3.0, 0.0, 1.0))
    boo.look_at(me + Vector3(0, 1.0, 0), Vector3.UP)
    boo.rotate_object_local(Vector3.UP, PI)
    var lamp: Node3D = boo.get_node_or_null("Lamp")
    if lantern_holder() == -2 and lamp == null:
        lamp = _lantern_mesh(); lamp.name = "Lamp"; lamp.position = Vector3(0.4, 0.3, 0); boo.add_child(lamp)
    if lamp: lamp.visible = lantern_holder() == -2


func boo_pull(i: int) -> void:
    var v: Vector2 = Island.CS_LEVERS[i]
    _boo_target = _p(v.x, v.y, 1.6)
    get_tree().create_timer(2.5).timeout.connect(func(): _boo_target = Vector3.ZERO)


## Host: the pressure plate (anyone standing on it, or Boo sitting on it) and the lantern's chain.
func _host_rules(_me: Vector3) -> void:
    var flags: Dictionary = Net.state.flags
    var plate := _p(Island.CS_PLATE.x, Island.CS_PLATE.y)
    var pressed: bool = flags.get("cs_boo_plate", false) and boo_active()
    for pos in _crew_positions():
        if Vector2(pos.x - plate.x, pos.z - plate.z).length() < 1.4 and absf(pos.y - plate.y) < 1.5: pressed = true
    if flags.get("cs_plate", false) != pressed:
        flags["cs_plate"] = pressed
        Net.set_state.rpc(Net.state)
    var h := lantern_holder()
    if h > 0:
        var hp = lantern_pos()
        if hp != null and ((hp as Vector3).x > Island.CS_PIT[0] + 0.6 or (hp as Vector3).x < Island.CS_ROOMS[3][1] - 0.5):
            Net.state["cs_lantern"] = 0
            Net.say("The ghost lantern is chained to the balcony! It floats back to its stand.")
            Net.set_state.rpc(Net.state)


func _crew_positions() -> Array:
    var out := [world.player.global_position]
    for id in world.avatars: out.append(Net.positions.get(id, world.avatars[id].position))     # where they really are, not where their figure is drawn
    return out


# ------------------------------------------------------------------ the map
func marks() -> Array:
    var out := [[1799.0, 0.0, "Way back", Color("#bfeeff")], [Island.CS_CAMP_X, 0.0, "Lantern Camp", Color("#ffb04a")]]
    for r in Island.CS_ROOMS.slice(1):
        out.append([(r[1] + r[2]) * 0.5, -float(r[3]) + 3.0, r[0], Color("#d8c8ff")])
    out.append([Island.CS_TEA_X, 0.0, "Checkpoint", Color("#ffb04a")])
    out.append([2148.0, 0.0, "The Phantom", Color("#ff7aff")])
    out.append([Island.CS_PEDESTAL.x, 0.0, "Talwar", Color("#ffd27a")])
    out.append([2232.0, 0.0, "Dragon", Color("#ff6a3a")])
    out.append([Island.CS_ALTAR_X, 0.0, "Seal", Color("#f0e0b0")])
    out.append([1892.0, Island.CS_BOOK_N - 2.0, "Riddle", Color("#ff9a9a")])
    out.append([Island.CS_CLOCK.x, Island.CS_CLOCK.y - 2.0, "Clock", Color("#9affb0")])
    return out


func _make_map() -> void:
    var x0 := 1790.0; var x1 := 2268.0; var n0 := 24.0; var n1 := -24.0
    var w := int(x1 - x0); var h := int(n0 - n1)
    var img := Image.create(w, h, false, Image.FORMAT_RGB8); img.fill(Color(0.06, 0.05, 0.08))
    for r in Island.CS_ROOMS:
        var col := Color("#3a3248") if r[0] != "Courtyard" else Color("#2e3a2e")
        for x in range(int(r[1] - x0), int(r[2] - x0)):
            for y in range(int(n0 - r[3]), int(n0 + r[3])):
                if x >= 0 and x < w and y >= 0 and y < h: img.set_pixel(x, y, col)
        for y in range(int(n0 - r[3]), int(n0 + r[3])):
            var bx := int(r[1] - x0)
            if bx >= 0 and bx < w and absf(float(y) - n0) > 2.5: img.set_pixel(bx, y, Color("#8a7aa0"))
    for x in range(int(Island.CS_PIT[0] - x0), int(Island.CS_PIT[1] - x0)):
        for y in range(int(n0 - 10), int(n0 + 10)): img.set_pixel(x, y, Color(0.02, 0.01, 0.03))
    map_texture = ImageTexture.create_from_image(img)
    set_meta("map_origin", Vector2(x0, n0)); set_meta("map_step", 1.0)
