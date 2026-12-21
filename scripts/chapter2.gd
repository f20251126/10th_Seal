extends Node3D
## Chapter 2, "The Whispering Jungle": the Jungle Gate north of the first shrines, a long winding
## path past the remains of earlier travellers, the Traveller's Rest, a bandit ambush camp, and the
## mountain foot with the second seal stone, three gates, three canyons and three shrines.

const DUNGEON := "res://assets/dungeon/"
const SURVIVAL := "res://assets/survival/"
const NATURE := "res://assets/nature/"

var world: Node3D
var bone_mat: StandardMaterial3D


func _ready() -> void:
    bone_mat = StandardMaterial3D.new(); bone_mat.albedo_color = Color("#e6dcc4"); bone_mat.roughness = 0.8
    _jungle_gate()
    _broken_ridge()
    _path_markers()
    _remains()
    _rest_camp()
    _ambush_camp()
    _mountain_foot()
    _mountain_gates()
    _evidence()


var ladder: Node3D
var beacon: Node3D
var ladder_ramp: StaticBody3D


func apply_state() -> void:
    var built: bool = Net.state.get("flags", {}).get("ladder", false)
    if beacon: beacon.visible = not built
    if ladder and ladder.visible != built:
        ladder.visible = built
        ladder_ramp.collision_layer = 1 if built else 0
        if built: Synth.play_at("chest", ladder.global_position, 0.0, 0.7)


# ------------------------------------------------------------------ the Broken Ridge (needs a ladder or picks)
func _broken_ridge() -> void:
    var lp := Island.ladder_point()
    var low := Island.height(lp.x, Island.RIDGE_N - 2.5)
    var high := Island.height(lp.x, Island.RIDGE_N + 2.5)
    # a rope anchor and a sign at the foot of the cliff
    var s := _sign(lp.x + 2.6, Island.RIDGE_N - 3.2, "The Broken Ridge", 0.0, Color("#c8a97a"))
    var note := Label3D.new(); note.text = "THE BROKEN RIDGE: too steep to climb\n1. Chop trees with the axe (3) for 6 timber\n2. Craft a Rope ladder in your backpack (B)\n3. Press E here to fix it for the whole crew\n(or craft Climbing picks)"; note.font_size = 28; note.outline_size = 8
    note.billboard = BaseMaterial3D.BILLBOARD_ENABLED; note.modulate = Color("#fff3dc"); note.position = Vector3(lp.x + 2.6, low + 1.55, -(Island.RIDGE_N - 3.6)); note.font_size = 22; add_child(note)
    var anchor := Node3D.new(); anchor.position = Vector3(lp.x, low, -(Island.RIDGE_N - 1.6)); add_child(anchor)
    world._box(anchor, Vector3(-0.8, 0.5, 0), Vector3(0.2, 1.0, 0.2), Color("#594b36"))
    world._box(anchor, Vector3(0.8, 0.5, 0), Vector3(0.2, 1.0, 0.2), Color("#594b36"))
    world._interactable(anchor, "ladder", 0, Vector3(2.4, 2.2, 1.2), Vector3(0, 1.0, 0))
    # a beacon of light over the anchor so you can see where the ladder goes (hidden once it is fixed)
    beacon = Node3D.new(); anchor.add_child(beacon)
    var beam := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = 0.5; cyl.bottom_radius = 0.8; cyl.height = 16.0; beam.mesh = cyl
    var bm := StandardMaterial3D.new(); bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    bm.albedo_color = Color(1.0, 0.85, 0.45, 0.32); bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; bm.cull_mode = BaseMaterial3D.CULL_DISABLED
    beam.material_override = bm; beam.position.y = 8.0; beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; beacon.add_child(beam)
    var bl := OmniLight3D.new(); bl.light_color = Color("#ffd27a"); bl.light_energy = 2.5; bl.omni_range = 9.0; bl.position.y = 1.5; beacon.add_child(bl)
    # the ladder itself: two rope rails and wooden rungs up the cliff, plus a walkable slope behind it
    ladder = Node3D.new(); add_child(ladder); ladder.visible = false
    var rise := high - low
    var run := 3.4
    var start := Vector3(lp.x, low, -(Island.RIDGE_N - 1.7))
    var top := Vector3(lp.x, high + 0.1, -(Island.RIDGE_N + 1.7))
    var rope := StandardMaterial3D.new(); rope.albedo_color = Color("#a88a5a"); rope.roughness = 1.0
    var wood := StandardMaterial3D.new(); wood.albedo_color = Color("#7a5a3c"); wood.roughness = 0.9
    var length := start.distance_to(top)
    for side in [-0.6, 0.6]:
        var rail := MeshInstance3D.new(); var rc := CylinderMesh.new(); rc.top_radius = 0.04; rc.bottom_radius = 0.04; rc.height = length; rail.mesh = rc
        rail.material_override = rope; ladder.add_child(rail)
        rail.global_position = (start + top) * 0.5 + Vector3(side, 0.25, 0)
        rail.look_at_from_position(rail.global_position, top + Vector3(side, 0.25, 0), Vector3.UP); rail.rotate_object_local(Vector3.RIGHT, PI / 2)
    var rungs := int(length / 0.4)
    for k in rungs:
        var t := float(k) / float(rungs)
        var r := MeshInstance3D.new(); var rb := BoxMesh.new(); rb.size = Vector3(1.3, 0.06, 0.12); r.mesh = rb; r.material_override = wood
        ladder.add_child(r); r.global_position = start.lerp(top, t) + Vector3(0, 0.25, 0)
    ladder_ramp = StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(1.6, 0.2, length)
    cs.shape = bx; ladder_ramp.add_child(cs); add_child(ladder_ramp)
    ladder_ramp.global_position = (start + top) * 0.5
    ladder_ramp.rotation.x = atan2(rise, run)
    ladder_ramp.collision_layer = 0


# ------------------------------------------------------------------ the Jungle Gate (opens with the first seal)
func _jungle_gate() -> void:
    var n := Island.JUNGLE_GATE_N
    var g := Node3D.new(); g.position = Island.pos(0, n, -0.1); add_child(g)
    for side in [-1, 1]:
        for row in 3:
            world._panel(g, Vector3(side * 3.0, row * 2.0, 0), Vector3(1.6, 2.0, 1.4))
        for k in 4:
            world._panel(g, Vector3(side * (4.9 + k * 2.4), 0, 0), Vector3(2.4, 3.2, 0.8))
    world._panel(g, Vector3(0, 6.0, 0), Vector3(7.6, 1.4, 1.5))
    var title := Label3D.new(); title.text = "THE JUNGLE GATE"; title.font_size = 64; title.outline_size = 12; title.modulate = Color("#ffd99a")
    title.position = Vector3(0, 7.4, 0.8); title.pixel_size = 0.01; g.add_child(title)
    var door := Node3D.new(); g.add_child(door)
    for k in 7:
        var plank: MeshInstance3D = world._box(door, Vector3(-1.95 + k * 0.65, 2.7, 0), Vector3(0.6, 5.4, 0.3), Color("#5c4330"))
        plank.material_override = world.wood_mat
    for y in [0.8, 2.7, 4.6]:
        world._box(door, Vector3(0, y, 0.17), Vector3(4.6, 0.2, 0.06), Color("#2f2e2a"))
    # vines hanging over the closed door
    var vine := StandardMaterial3D.new(); vine.albedo_color = Color("#3f6b2c"); vine.roughness = 0.9
    for k in 9:
        var v := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 0.03; c.bottom_radius = 0.015; c.height = randf_range(1.5, 3.5); v.mesh = c
        v.material_override = vine; v.position = Vector3(-2.1 + k * 0.52, 5.4 - c.height * 0.5, 0.25); door.add_child(v)
    for x in [-4.2, 4.2]:
        var t: Node3D = world.model(SURVIVAL + "wooden_torch.glb", x, n - 1.0, 0.0, 1.6, "height")
        var l := OmniLight3D.new(); l.light_color = Color("#ffb064"); l.light_energy = 1.4; l.omni_range = 6.0; l.position.y = 1.6; t.add_child(l); l.add_to_group("flicker")
        var fl: CPUParticles3D = world._fire_particles(); fl.position.y = 1.55; fl.amount = 16; fl.scale_amount_min = 0.12; fl.scale_amount_max = 0.24; fl.emission_sphere_radius = 0.06; t.add_child(fl)
    var body: StaticBody3D = world._interactable(door, "jgate", 0, Vector3(4.8, 5.6, 0.7), Vector3(0, 2.8, 0))
    world.gates["jungle"] = {"door": door, "body": body, "drop": 5.8}
    world._build_outer_walls(n, 15.0)
    world._invisible_wall(Vector3(-37.0, 10, -n), Vector3(70.0, 40, 1.0))
    world._invisible_wall(Vector3(37.0, 10, -n), Vector3(70.0, 40, 1.0))


func _sign(x: float, n: float, text: String, yaw := 0.0, colour := Color("#bc976a")) -> Node3D:
    var s := Node3D.new(); s.position = Island.pos(x, n); s.rotation.y = yaw; add_child(s)
    world._box(s, Vector3(0, 0.9, -0.12), Vector3(0.16, 1.8, 0.16), Color("#594b36"))
    world._box(s, Vector3(0, 1.6, 0), Vector3(2.4, 0.6, 0.12), colour)
    var t := Label3D.new(); t.text = text; t.font_size = 44; t.modulate = Color("#2a1d10"); t.position = Vector3(0, 1.6, 0.07); t.pixel_size = 0.005; s.add_child(t)
    return s


func _path_markers() -> void:
    _sign(Island.path_x(60.0) + 3.0, 60.0, "To the mountain ↑")
    for n in [74.0, 100.0, 150.0, 176.0]:
        # stone lanterns along the old road
        var x := Island.path_x(n) + (2.8 if int(n) % 2 == 0 else -2.8)
        var base := Island.pos(x, n)
        var post := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(0.35, 1.3, 0.35); post.mesh = pb
        post.material_override = world.sandstone; post.position = base + Vector3(0, 0.65, 0); add_child(post)
        var cap := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(0.6, 0.18, 0.6); cap.mesh = cb
        cap.material_override = world.sandstone; cap.position = base + Vector3(0, 1.5, 0); add_child(cap)
        var glow := OmniLight3D.new(); glow.light_color = Color("#ffbd6a"); glow.light_energy = 0.9; glow.omni_range = 5.0; glow.position = base + Vector3(0, 1.35, 0); add_child(glow)
        glow.add_to_group("flicker")


# ------------------------------------------------------------------ remains of earlier travellers
func skeleton(at: Vector3, yaw: float, parent: Node3D = self) -> Node3D:
    var sk := Node3D.new(); sk.position = at; sk.rotation.y = yaw; parent.add_child(sk)
    var skull: Node3D = world.model(DUNGEON + "skull.glb", 0, 0, 0.3, 0.24, "max", 0.0, sk)
    skull.position = Vector3(0.82, 0.02, 0.05); skull.rotation = Vector3(0.0, 1.9, 0.5)
    var bones := [
        [Vector3(0.38, 0.06, 0), Vector3(0, 0, PI / 2), 0.55, 0.03],          # spine
        [Vector3(0.02, 0.07, 0), Vector3(0, 0, PI / 2), 0.08, 0.09],          # pelvis
        [Vector3(-0.32, 0.04, 0.1), Vector3(0, 0.15, PI / 2), 0.62, 0.025],   # legs
        [Vector3(-0.3, 0.04, -0.12), Vector3(0, -0.25, PI / 2), 0.6, 0.025],
        [Vector3(0.45, 0.05, 0.28), Vector3(0, 0.9, PI / 2), 0.5, 0.02],      # arms
        [Vector3(0.36, 0.05, -0.26), Vector3(0, -0.5, PI / 2), 0.5, 0.02],
    ]
    for b in bones:
        var m := MeshInstance3D.new(); var c := CapsuleMesh.new(); c.radius = b[3]; c.height = b[2]; m.mesh = c
        m.material_override = bone_mat; m.position = b[0]; m.rotation = b[1]; sk.add_child(m)
    for r in 5:   # ribs
        var rib := MeshInstance3D.new(); var t := TorusMesh.new(); t.inner_radius = 0.1; t.outer_radius = 0.12; rib.mesh = t
        rib.material_override = bone_mat; rib.position = Vector3(0.24 + r * 0.075, 0.07, 0); rib.rotation = Vector3(PI / 2, 0, PI / 2); rib.scale = Vector3(1, 0.5, 1)
        sk.add_child(rib)
    return sk


func _remains() -> void:
    for i in Island.REMAINS.size():
        var r: Array = Island.REMAINS[i]
        var n: float = r[0]
        var x: float = Island.path_x(n) + r[1]
        var at := Island.pos(x, n, 0.02)
        var sk := skeleton(at, randf() * TAU)
        world.model(SURVIVAL + "backpack.glb", x + 0.9, n + 0.5, 1.2, 0.55, "max")
        var book: MeshInstance3D = world._box(sk, Vector3(0.1, 0.03, 0.45), Vector3(0.22, 0.04, 0.3), Color("#6b3d22"))
        world._interactable(sk, "remains", i, Vector3(1.8, 0.8, 1.2), Vector3(0.3, 0.3, 0))
        var satchel: Node3D = world.model(DUNGEON + "coin_bag.glb", x - 0.8, n - 0.6, 0.0, 0.4, "max")
        world._interactable(satchel, "chest", i, Vector3(0.8, 0.8, 0.8), Vector3(0, 0.25, 0), "satchel%d" % i)
        if i == 2 or i == 4:
            skeleton(Island.pos(x + 1.6, n - 1.2, 0.02), randf() * TAU)   # they did not travel alone
        if i == 1:
            world.model(SURVIVAL + "gas_can.glb", x + 1.4, n - 1.0, 0.7, 0.45, "height")


# ------------------------------------------------------------------ camps
func _campfire(x: float, n: float, kind := "fire") -> Node3D:
    var fire: Node3D = world.model(SURVIVAL + "bonfire.glb", x, n, 0.3, 1.3, "max")
    var light := OmniLight3D.new(); light.light_color = Color("#ffae5c"); light.light_energy = 2.0; light.omni_range = 9.0; light.shadow_enabled = true
    light.position.y = 1.1; fire.add_child(light); light.add_to_group("flicker")
    fire.add_child(world._fire_particles())
    Synth.ambient("fire", fire, -12.0, 5.0)
    world._interactable(fire, kind, 0, Vector3(1.6, 1.2, 1.6), Vector3(0, 0.6, 0))
    for k in 3:
        var a := 1.8 + k * 1.4
        world.model(SURVIVAL + "wood_log.glb", x + cos(a) * 2.1, n + sin(a) * 1.8, a + PI / 2, 1.3, "max")
    return fire


func _rest_camp() -> void:
    var c := Island.rest_point()
    _campfire(c.x, c.y)
    world.model(SURVIVAL + "tent.glb", c.x - 5.0, c.y + 2.5, 0.8, 2.3, "height")
    world.model(SURVIVAL + "tent.glb", c.x + 4.5, c.y + 3.5, -0.7, 2.1, "height")
    world.model(DUNGEON + "barrel.glb", c.x + 3.0, c.y - 2.5, 0.0, 0.95, "height")
    world.model(DUNGEON + "crate.glb", c.x + 3.9, c.y - 2.0, 0.4, 0.8, "height")
    world.model(SURVIVAL + "pot.glb", c.x + 1.3, c.y - 0.5, 0.0, 0.55, "max")
    _water_barrel(c.x - 2.8, c.y - 3.0)
    _sign(c.x - 2.0, c.y - 5.5, "Traveller's Rest", 0.2, Color("#c8a97a"))
    var note := Label3D.new(); note.text = "Safe camp · checkpoint\nbeasts keep away from the fire"; note.font_size = 30; note.outline_size = 8
    note.billboard = BaseMaterial3D.BILLBOARD_ENABLED; note.modulate = Color("#fff3dc"); note.position = Island.pos(c.x, c.y, 3.2); add_child(note)


func _ambush_camp() -> void:
    var n := Island.AMBUSH_N
    var x := Island.path_x(n) + 13.0
    _campfire(x, n, "warm")
    world.model(SURVIVAL + "tent.glb", x + 4.0, n + 3.0, -0.8, 2.3, "height")
    world.model(SURVIVAL + "tent.glb", x - 3.5, n + 4.5, 0.6, 2.1, "height")
    for k in 5:
        world.model(DUNGEON + ("barrel.glb" if k % 2 == 0 else "crate.glb"), x - 5.0 + k * 1.0, n - 3.0 + (k % 2) * 0.6, k * 0.6, 0.9, "height")
    world.model(DUNGEON + "banner.glb", x + 6.0, n - 1.0, -1.2, 2.6, "height")
    skeleton(Island.pos(x - 2.0, n + 1.5, 0.02), 1.0)
    var stash: Node3D = world.model(DUNGEON + "chest_with_gold.glb", x + 1.5, n + 6.0, PI + 0.3, 0.95, "height")
    world._interactable(stash, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), "stash2")
    var sign := Label3D.new(); sign.text = "Bandit camp"; sign.font_size = 40; sign.outline_size = 8; sign.modulate = Color("#ffb4a0")
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED; sign.position = Island.pos(x, n - 4.0, 3.2); add_child(sign)


## A barrel of fresh water: refill canteens (same as the stepwell bucket).
func _water_barrel(x: float, n: float) -> void:
    var b: Node3D = world.model(DUNGEON + "barrel.glb", x, n, 0.0, 1.0, "height")
    var top := MeshInstance3D.new(); var tc := CylinderMesh.new(); tc.top_radius = 0.33; tc.bottom_radius = 0.33; tc.height = 0.02; top.mesh = tc
    var wm := StandardMaterial3D.new(); wm.albedo_color = Color("#3d7f8f"); wm.roughness = 0.05; wm.metallic_specular = 0.9; top.material_override = wm
    top.position.y = 0.93; b.add_child(top)
    world._interactable(b, "spring", 0, Vector3(1.0, 1.2, 1.0), Vector3(0, 0.5, 0))
    var l := Label3D.new(); l.text = "Water"; l.font_size = 30; l.outline_size = 8; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.position.y = 1.5; b.add_child(l)


# ------------------------------------------------------------------ the mountain
func _mountain_foot() -> void:
    var n := Island.PLAZA_N
    # the second seal stone
    var seal := Node3D.new(); seal.position = Island.pos(3.5, n); add_child(seal)
    var plinth := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(2.1, 0.35, 1.0); plinth.mesh = pm
    plinth.material_override = world.sandstone; plinth.position.y = 0.17; seal.add_child(plinth)
    world._panel(seal, Vector3(0, 0.35, 0), Vector3(1.8, 2.5, 0.45))
    var disc := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = 0.5; cyl.bottom_radius = 0.5; cyl.height = 0.08; disc.mesh = cyl
    var gold := StandardMaterial3D.new(); gold.albedo_color = Color("#9fc3c9"); gold.metallic = 0.6; gold.roughness = 0.35; gold.emission_enabled = true; gold.emission = Color("#5fb3c4"); gold.emission_energy_multiplier = 0.4
    disc.material_override = gold; disc.rotation_degrees.x = 90; disc.position = Vector3(0, 1.75, 0.27); seal.add_child(disc)
    var lbl := Label3D.new(); lbl.text = "≋"; lbl.font_size = 110; lbl.modulate = Color("#24464c"); lbl.position = Vector3(0, 1.75, 0.32); lbl.pixel_size = 0.004; seal.add_child(lbl)
    var sb: StaticBody3D = world._interactable(seal, "seal", 0, Vector3(2.0, 2.9, 1.1), Vector3(0, 1.4, 0))
    var meta: Dictionary = sb.get_meta("interact"); meta["chapter"] = 2; sb.set_meta("interact", meta)
    _campfire(-6.0, n + 1.0)
    _water_barrel(-9.0, n - 2.0)
    _sign(-3.0, n - 7.0, "Mountain Foot", 0.0, Color("#c8a97a"))
    world.model(SURVIVAL + "tent.glb", -11.0, n + 3.0, 0.9, 2.3, "height")


func _mountain_gates() -> void:
    for i in 3:
        world._build_gate(i, Island.C2_GATE_X[i], Island.C2_GATE_N, 2)
        world._build_shrine(i, 2)
        var s := _sign(Island.C2_GATE_X[i] + 3.0, Island.C2_GATE_N - 4.0, Island.OPTIONS2[i], 0.0)
        world._interactable(s, "sign", i, Vector3(2.4, 2.2, 0.6), Vector3(0, 1.0, 0))
        var m: Dictionary = s.get_child(s.get_child_count() - 1).get_meta("interact"); m["chapter"] = 2; s.get_child(s.get_child_count() - 1).set_meta("interact", m)
    world._build_outer_walls(Island.C2_GATE_N, absf(Island.C2_GATE_X[0]) + 12.8)
    var edges := [-72.0]
    for gx in Island.C2_GATE_X: edges.append_array([gx - 2.0, gx + 2.0])
    edges.append(72.0)
    for k in range(0, edges.size(), 2):
        var a: float = edges[k]; var b: float = edges[k + 1]
        world._invisible_wall(Vector3((a + b) * 0.5, Island.plaza_height() + 8, -Island.C2_GATE_N), Vector3(b - a, 40, 1.0))


## What each mountain path really holds: a lonely rock with bones, an empty bell cave, and a waterfall.
func _evidence() -> void:
    var ledge := Island.plaza_height() + Island.C2_LEDGE
    # Eagle Rock: a tall stack of boulders with a nest on top and a climber's bones at its foot
    var ex: float = Island.C2_SHRINE_X[0] - 8.0
    var en := Island.C2_SHRINE_N + 3.0
    for k in 4:
        var rock: MeshInstance3D = world.single(NATURE + "rocks.glb", k, ex + (k % 2) * 0.6, en, k * 1.3, 3.2 - k * 0.4, 0.0)
        rock.position.y = ledge - 0.5 + k * 2.4
    var nest := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.4; tm.outer_radius = 0.75; nest.mesh = tm
    var straw := StandardMaterial3D.new(); straw.albedo_color = Color("#7a5a33"); straw.roughness = 1.0; nest.material_override = straw
    nest.position = Vector3(ex, ledge + 9.6, -en); add_child(nest)
    skeleton(Vector3(ex + 2.0, ledge + 0.02, -(en - 2.0)), 0.6)
    # Cave of Bells: a dark arch in the cliff with bronze bells that ring in the wind
    var cave: Node3D = world.model(DUNGEON + "arch.glb", Island.C2_SHRINE_X[1], Island.C2_SHRINE_N + 6.5, 0.0, 5.5, "height")
    cave.position.y = ledge
    var dark := MeshInstance3D.new(); var dq := QuadMesh.new(); dq.size = Vector2(4.0, 4.5); dark.mesh = dq
    var black := StandardMaterial3D.new(); black.albedo_color = Color(0.02, 0.02, 0.02); black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    dark.material_override = black; dark.position = Vector3(Island.C2_SHRINE_X[1], ledge + 2.2, -(Island.C2_SHRINE_N + 6.9)); add_child(dark)
    var bronze := StandardMaterial3D.new(); bronze.albedo_color = Color("#a8773a"); bronze.metallic = 0.8; bronze.roughness = 0.35
    for k in 4:
        var bell := MeshInstance3D.new(); var bc := CylinderMesh.new(); bc.top_radius = 0.08; bc.bottom_radius = 0.24; bc.height = 0.4; bell.mesh = bc
        bell.material_override = bronze
        bell.position = Vector3(Island.C2_SHRINE_X[1] - 1.2 + k * 0.8, ledge + 3.6 - (k % 2) * 0.3, -(Island.C2_SHRINE_N + 6.4)); add_child(bell)
        bell.add_to_group("sway")
    var chime := Node3D.new(); chime.position = Vector3(Island.C2_SHRINE_X[1], ledge + 3.0, -(Island.C2_SHRINE_N + 6.0)); add_child(chime)
    var bell_timer := Timer.new(); bell_timer.wait_time = 6.0; bell_timer.autostart = true; add_child(bell_timer)
    bell_timer.timeout.connect(func(): Synth.play_at("chime", chime.global_position, -10.0, randf_range(0.8, 1.2)))
    # Waterfall: the stream falls from the cliff behind the right-hand shrine into a pool
    var wx: float = Island.C2_SHRINE_X[2]
    var wn := Island.C2_SHRINE_N + 6.0
    # three layered sheets of falling water, each a little different, curving out over the lip
    for layer in 3:
        var fall := MeshInstance3D.new(); var fq := PlaneMesh.new(); fq.size = Vector2(5.2 - layer * 0.9, 18.0); fq.orientation = PlaneMesh.FACE_Z
        fq.subdivide_depth = 0; fq.subdivide_width = 24; fall.mesh = fq
        var wmat := ShaderMaterial.new(); wmat.shader = load("res://shaders/waterfall.gdshader")
        wmat.set_shader_parameter("speed", 1.4 + layer * 0.35); wmat.set_shader_parameter("seed", float(layer) * 3.7)
        wmat.set_shader_parameter("bulge", 0.6 + layer * 0.25)
        fall.material_override = wmat
        fall.position = Vector3(wx + (layer - 1) * 0.4, ledge + 9.0, -wn + layer * 0.22); fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(fall)
    # white water churning where it lands, and spray drifting off it
    var splash := CPUParticles3D.new(); splash.amount = 90; splash.lifetime = 1.1; splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    splash.emission_box_extents = Vector3(2.2, 0.1, 0.4); splash.direction = Vector3(0, 1, 0.5); splash.spread = 35.0
    splash.initial_velocity_min = 2.0; splash.initial_velocity_max = 4.5; splash.gravity = Vector3(0, -9.0, 0)
    splash.scale_amount_min = 0.3; splash.scale_amount_max = 0.8
    var sq := QuadMesh.new(); sq.size = Vector2(0.35, 0.35)
    var smat := StandardMaterial3D.new(); smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; smat.albedo_color = Color(0.95, 0.98, 1.0, 0.65); sq.material = smat; splash.mesh = sq
    splash.position = Vector3(wx, ledge + 0.15, -(wn - 0.4)); add_child(splash)
    var drops := CPUParticles3D.new(); drops.amount = 50; drops.lifetime = 1.6; drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    drops.emission_box_extents = Vector3(2.4, 0.2, 0.1); drops.direction = Vector3(0, -1, 0.15); drops.spread = 8.0
    drops.initial_velocity_min = 1.0; drops.initial_velocity_max = 2.5; drops.gravity = Vector3(0, -9.8, 0)
    var drop_q := QuadMesh.new(); drop_q.size = Vector2(0.05, 0.22)
    var dmat := StandardMaterial3D.new(); dmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y; dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; dmat.albedo_color = Color(0.85, 0.95, 1.0, 0.6); drop_q.material = dmat; drops.mesh = drop_q
    drops.position = Vector3(wx, ledge + 17.5, -(wn - 0.6)); add_child(drops)
    var pool := MeshInstance3D.new(); var pp := PlaneMesh.new(); pp.size = Vector2(7.0, 3.2); pool.mesh = pp
    var pmat := ShaderMaterial.new(); pmat.shader = load("res://shaders/water.gdshader"); pool.material_override = pmat
    pool.position = Vector3(wx, ledge + 0.08, -(wn - 1.2)); add_child(pool)
    world.add_water(wx, wn - 1.2, 7.0, 3.2, pool.position.y)
    var mist := CPUParticles3D.new(); mist.amount = 40; mist.lifetime = 2.5; mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; mist.emission_box_extents = Vector3(2.5, 0.2, 0.6)
    mist.direction = Vector3(0, 1, 0.4); mist.spread = 40.0; mist.initial_velocity_min = 0.6; mist.initial_velocity_max = 1.4; mist.gravity = Vector3(0, 0.1, 0)
    mist.scale_amount_min = 0.6; mist.scale_amount_max = 1.4
    var mq := QuadMesh.new(); mq.size = Vector2(0.8, 0.8)
    var mm := StandardMaterial3D.new(); mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mm.albedo_color = Color(1, 1, 1, 0.18); mq.material = mm; mist.mesh = mq
    mist.position = Vector3(wx, ledge + 0.3, -(wn - 0.5)); add_child(mist)
    Synth.ambient("surf", mist, -12.0, 9.0)
    # a dark opening behind the falling water: the way into the Ember Caves (opens with the second seal)
    var mouth := MeshInstance3D.new(); var mq2 := QuadMesh.new(); mq2.size = Vector2(3.4, 4.2); mouth.mesh = mq2
    var void_mat := StandardMaterial3D.new(); void_mat.albedo_color = Color(0.02, 0.015, 0.01); void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mouth.material_override = void_mat; mouth.position = Vector3(wx, ledge + 2.2, -(wn + 0.06)); add_child(mouth)
    # torches either side of the opening and a sign, so the way in is easy to spot
    for side in [-1.0, 1.0]:
        var post := Node3D.new(); post.position = Vector3(wx + side * 2.6, ledge, -(wn - 0.6)); add_child(post)
        world._box(post, Vector3(0, 0.8, 0), Vector3(0.14, 1.6, 0.14), Color("#4a3522"))
        var fl: CPUParticles3D = world._fire_particles(); fl.amount = 16; fl.scale_amount_min = 0.15; fl.scale_amount_max = 0.3; fl.position.y = 1.7; post.add_child(fl)
        var tl := OmniLight3D.new(); tl.light_color = Color("#ffa04a"); tl.light_energy = 1.6; tl.omni_range = 7.0; tl.position.y = 1.9; post.add_child(tl)
    _sign(wx + 4.4, wn - 1.6, "Ember Caves", 0.0, Color("#e08a4a"))
    _river()
    var cave_in := Node3D.new(); cave_in.position = Vector3(wx, ledge, -(wn + 0.2)); add_child(cave_in)
    world._interactable(cave_in, "cave", 0, Vector3(3.6, 4.0, 1.6), Vector3(0, 2.0, 0))
    var glint := OmniLight3D.new(); glint.light_color = Color("#bfeaff"); glint.light_energy = 1.2; glint.omni_range = 5.0
    glint.position = Vector3(wx, ledge + 1.5, -(wn + 0.6)); add_child(glint)


## The river that feeds the waterfall: it starts at a mountain lake and winds down to the lip of the falls.
func _river() -> void:
    var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var n := Island.FALL_N + 0.9
    var prev := []
    while n <= Island.LAKE_N:
        var cx := Island.river_x(n); var y := Island.river_surface(n)
        var half := 2.3
        var row := [Vector3(cx - half, y, -n), Vector3(cx + half, y, -n)]
        if prev.size():
            for v in [prev[0], row[0], prev[1], prev[1], row[0], row[1]]:
                st.set_uv(Vector2(v.x * 0.25, v.z * 0.25)); st.add_vertex(v)
        prev = row
        n += 1.0
    st.generate_normals()
    var river := MeshInstance3D.new(); river.mesh = st.commit()
    var wm := ShaderMaterial.new(); wm.shader = load("res://shaders/water.gdshader"); river.material_override = wm
    river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(river)
    # the mountain lake at the top
    var lc := Island.lake_center()
    var lake := MeshInstance3D.new(); var lm := CylinderMesh.new(); lm.top_radius = Island.LAKE_R + 0.6; lm.bottom_radius = Island.LAKE_R + 0.6; lm.height = 0.02; lm.radial_segments = 32
    lake.mesh = lm; lake.material_override = wm; lake.position = Vector3(lc.x, Island.river_surface(Island.LAKE_N), -lc.y); add_child(lake)
    world.add_water(lc.x, lc.y, Island.LAKE_R * 1.6, Island.LAKE_R * 1.6, lake.position.y)
    var k := Island.FALL_N + 1.0
    while k < Island.LAKE_N:
        world.add_water(Island.river_x(k + 2.0), k + 2.0, 4.4, 4.0, Island.river_surface(k + 2.0))
        k += 4.0
    # white water spilling over the lip into the falls
    var lip := CPUParticles3D.new(); lip.amount = 40; lip.lifetime = 0.7; lip.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    lip.emission_box_extents = Vector3(2.0, 0.05, 0.3); lip.direction = Vector3(0, 0.2, 1.0); lip.spread = 15.0
    lip.initial_velocity_min = 1.0; lip.initial_velocity_max = 2.0; lip.gravity = Vector3(0, -6.0, 0); lip.scale_amount_min = 0.3; lip.scale_amount_max = 0.6
    var q := QuadMesh.new(); q.size = Vector2(0.4, 0.4)
    var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(0.95, 0.98, 1.0, 0.7); q.material = m; lip.mesh = q
    lip.position = Vector3(Island.river_x(243.0), Island.river_surface(243.0) + 0.05, -243.2); add_child(lip)
    # a little stream of rapids along the river
    var rapids := CPUParticles3D.new(); rapids.amount = 30; rapids.lifetime = 1.0; rapids.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    rapids.emission_box_extents = Vector3(1.6, 0.05, 2.0); rapids.direction = Vector3(0, 0.3, 1.0); rapids.initial_velocity_min = 0.8; rapids.initial_velocity_max = 1.4
    rapids.gravity = Vector3(0, -3.0, 0); rapids.mesh = q; rapids.scale_amount_min = 0.2; rapids.scale_amount_max = 0.4
    rapids.position = Vector3(Island.river_x(248.0), Island.river_surface(248.0) + 0.05, -248.0); add_child(rapids)
    Synth.ambient("surf", lip, -16.0, 8.0)


func _physics_process(_delta: float) -> void:
    var t := Time.get_ticks_msec() * 0.001
    for b in get_tree().get_nodes_in_group("sway"):
        (b as Node3D).rotation.z = sin(t * 1.3 + b.get_instance_id()) * 0.15
