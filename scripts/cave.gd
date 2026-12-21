extends Node3D
## Chapter 3, "The Ember Caves": a long tunnel behind the waterfall, built far east and deep below
## the island. Entrance hall, cave raiders' camp, Ember Camp (checkpoint), the lava hall with its
## stepping stones, a high ledge (needs a rope ladder or climbing picks) and the Fire Guardian's hall.

const DUNGEON := "res://assets/dungeon/"
const SURVIVAL := "res://assets/survival/"

var world: Node3D
var ladder: Node3D
var ladder_ramp: StaticBody3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    _rng.seed = 33
    _build_tunnel()
    _torches_and_crystals()
    _entrance()
    _raider_camp()
    _ember_camp()
    _lava_hall()
    _ledge()
    _remains()
    _boss_hall()


func apply_state() -> void:
    var built: bool = Net.state.get("flags", {}).get("ladder2", false)
    if ladder and ladder.visible != built:
        ladder.visible = built
        ladder_ramp.collision_layer = 1 if built else 0


# ------------------------------------------------------------------ the tunnel itself
func _build_tunnel() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var ring := 26
    var rings := []
    var x := Island.CAVE_X0 - 4.0
    var lava_mid: float = (Island.LAVA_X[0] + Island.LAVA_X[1]) * 0.5
    while x <= Island.CAVE_X1 + 16.0:
        var zc := Island.cave_z(x)
        var w := Island.cave_half(x)
        var fy := Island.cave_floor(x)
        var ch := Island.cave_ceiling(x)
        var heat := 1.0 - smoothstep(20.0, 34.0, absf(x - lava_mid))
        heat = maxf(heat, 0.6 * (1.0 - smoothstep(12.0, 20.0, absf(x - Island.BOSS_X))))
        var pts := []
        for k in ring + 1:
            var a := float(k) / float(ring)
            var p: Vector3
            if a < 0.3:       # floor, left to right, nearly flat so it stays walkable
                var u := a / 0.3
                p = Vector3(x, fy + 0.08 * sin(u * 9.0 + x), zc + lerpf(-w - 0.4, w + 0.4, u))
            else:             # walls and ceiling: an arch from the right edge, over the top, to the left edge
                var th := (a - 0.3) / 0.7 * PI
                var r := 1.0 + 0.18 * (sin(th * 5.0 + x * 0.3) * 0.5 + _rng.randf_range(-0.4, 0.4))
                p = Vector3(x, fy - 0.3 + ch * sin(th) * r, zc + (w + 0.6) * cos(th) * r)
            pts.append([p, heat])
        rings.append(pts)
        x += 1.2
    for i in rings.size() - 1:
        for k in ring:
            var a: Array = rings[i][k]; var b: Array = rings[i][k + 1]; var c: Array = rings[i + 1][k]; var d: Array = rings[i + 1][k + 1]
            for v in [a, c, b, b, c, d]:
                st.set_color(Color(v[1], 0, 0))
                st.add_vertex(v[0])
    # end walls
    for end in [0, rings.size() - 1]:
        var centre: Vector3 = Vector3.ZERO
        for v in rings[end]: centre += v[0]
        centre /= rings[end].size()
        for k in ring:
            st.set_color(Color(rings[end][k][1], 0, 0))
            st.add_vertex(centre); st.add_vertex(rings[end][k][0]); st.add_vertex(rings[end][k + 1][0])
    st.generate_normals()
    var mesh := st.commit()
    var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.name = "CaveRock"
    var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/caverock.gdshader"); mi.material_override = mat
    add_child(mi)
    mi.create_trimesh_collision()
    for cs in mi.find_children("*", "CollisionShape3D", true, false):
        ((cs as CollisionShape3D).shape as ConcavePolygonShape3D).backface_collision = true


func _torches_and_crystals() -> void:
    var x := Island.CAVE_X0 + 8.0
    var k := 0
    while x < Island.CAVE_X1:
        if x > Island.LAVA_X[0] - 4.0 and x < Island.LAVA_X[1] + 4.0:
            x += 16.0; continue     # the lava lights the hall itself
        var side := 1.0 if k % 2 == 0 else -1.0
        var at := Island.cave_point(x, side * (Island.cave_half(x) - 0.3), 2.2)
        var sconce := MeshInstance3D.new(); var sb := CylinderMesh.new(); sb.top_radius = 0.08; sb.bottom_radius = 0.05; sb.height = 0.6; sconce.mesh = sb
        var iron := StandardMaterial3D.new(); iron.albedo_color = Color("#2e2a26"); sconce.material_override = iron
        sconce.position = at; add_child(sconce)
        var fl: CPUParticles3D = world._fire_particles(); fl.position = at + Vector3(0, 0.4, 0); fl.amount = 16; fl.scale_amount_min = 0.15; fl.scale_amount_max = 0.3
        fl.emission_sphere_radius = 0.07; add_child(fl)
        var l := OmniLight3D.new(); l.light_color = Color("#ffa456"); l.light_energy = 1.8; l.omni_range = 11.0; l.position = at + Vector3(0, 0.5, 0)
        add_child(l); l.add_to_group("flicker")
        # glowing crystals between the torches
        var cx := x + 8.0
        var cat := Island.cave_point(cx, -side * (Island.cave_half(cx) - 0.6), 0.0)
        var tint := Color("#5fd4e8") if k % 3 != 2 else Color("#b47cff")
        var cm := StandardMaterial3D.new(); cm.albedo_color = tint; cm.emission_enabled = true; cm.emission = tint; cm.emission_energy_multiplier = 2.2
        cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; cm.albedo_color.a = 0.85
        for c in 5:
            var cr := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.0; cy.bottom_radius = 0.12 + _rng.randf() * 0.1; cy.height = 0.6 + _rng.randf() * 0.9
            cy.radial_segments = 6; cr.mesh = cy; cr.material_override = cm
            cr.position = cat + Vector3(_rng.randf_range(-0.5, 0.5), cy.height * 0.4, _rng.randf_range(-0.4, 0.4))
            cr.rotation = Vector3(_rng.randf_range(-0.5, 0.5), 0, _rng.randf_range(-0.5, 0.5)); add_child(cr)
        var cl := OmniLight3D.new(); cl.light_color = tint; cl.light_energy = 0.9; cl.omni_range = 6.0; cl.position = cat + Vector3(0, 0.8, 0); add_child(cl)
        x += 16.0
        k += 1


func _sign(at: Vector3, text: String, yaw := -PI / 2) -> Node3D:
    var s := Node3D.new(); s.position = at; s.rotation.y = yaw; add_child(s)
    world._box(s, Vector3(0, 0.9, -0.12), Vector3(0.16, 1.8, 0.16), Color("#594b36"))
    world._box(s, Vector3(0, 1.6, 0), Vector3(2.4, 0.6, 0.12), Color("#c8a97a"))
    var t := Label3D.new(); t.text = text; t.font_size = 44; t.modulate = Color("#2a1d10"); t.position = Vector3(0, 1.6, 0.07); t.pixel_size = 0.005; s.add_child(t)
    return s


func _note(at: Vector3, text: String) -> void:
    var n := Label3D.new(); n.text = text; n.font_size = 28; n.outline_size = 8; n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    n.modulate = Color("#fff3dc"); n.position = at; add_child(n)


func _campfire(x: float, side: float, kind := "fire") -> Node3D:
    var p := Island.cave_point(x, side)
    var fire: Node3D = world.model(SURVIVAL + "bonfire.glb", 0, 0, 0.3, 1.3, "max", 0.0, self)
    fire.position = p
    var light := OmniLight3D.new(); light.light_color = Color("#ffae5c"); light.light_energy = 2.6; light.omni_range = 12.0
    light.position.y = 1.1; fire.add_child(light); light.add_to_group("flicker")
    fire.add_child(world._fire_particles())
    Synth.ambient("fire", fire, -12.0, 5.0)
    world._interactable(fire, kind, 0, Vector3(1.6, 1.2, 1.6), Vector3(0, 0.6, 0))
    return fire


func _put(path: String, x: float, side: float, yaw: float, size: float, fit := "height") -> Node3D:
    var m: Node3D = world.model(path, 0, 0, yaw, size, fit, 0.0, self)
    m.position = Island.cave_point(x, side)
    return m


# ------------------------------------------------------------------ places along the cave
func _entrance() -> void:
    var x := Island.CAVE_X0 + 2.0
    # a bright opening back to the waterfall
    var glow := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(5.0, 5.0); glow.mesh = q
    var gm := StandardMaterial3D.new(); gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; gm.albedo_color = Color("#bfeaff")
    glow.material_override = gm; glow.position = Island.cave_point(Island.CAVE_X0 - 3.2, 0, 2.5); glow.rotation.y = PI / 2; add_child(glow)
    var exit := Node3D.new(); exit.position = Island.cave_point(Island.CAVE_X0 - 2.0, 0, 0); add_child(exit)
    world._interactable(exit, "cave_exit", 0, Vector3(2.0, 3.0, 4.0), Vector3(0, 1.5, 0))
    var l := OmniLight3D.new(); l.light_color = Color("#bfeaff"); l.light_energy = 1.5; l.omni_range = 9.0; l.position = Island.cave_point(Island.CAVE_X0, 0, 2.5); add_child(l)
    _sign(Island.cave_point(x + 4.0, 3.0), "The Ember Caves")
    _note(Island.cave_point(x + 4.0, 3.0, 3.0), "Chapter 3 · checkpoint\nPress T to light your torch")


func _raider_camp() -> void:
    var x := Island.RAIDER_X
    _campfire(x, 0.0, "warm")
    _put(SURVIVAL + "tent.glb", x - 4.0, 5.5, 0.6, 2.3)
    _put(SURVIVAL + "tent.glb", x + 4.0, -6.0, -0.6, 2.2)
    for k in 6:
        _put(DUNGEON + ("barrel.glb" if k % 2 == 0 else "crate.glb"), x - 6.0 + k * 1.1, -7.0 + (k % 2) * 0.6, k * 0.5, 0.9)
    _put(DUNGEON + "banner.glb", x + 6.5, 6.0, -1.2, 2.6)
    var stash: Node3D = _put(DUNGEON + "chest_with_gold.glb", x + 2.5, 7.5, PI + 0.3, 0.95)
    world._interactable(stash, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), "stash3")
    world.cave_skeleton(Island.cave_point(x - 2.0, -3.5, 0.02), 1.0)
    _note(Island.cave_point(x, 0, 3.5), "Cave raiders' camp")


func _ember_camp() -> void:
    var x := Island.EMBER_X
    _campfire(x, -1.0)
    _put(SURVIVAL + "tent.glb", x - 4.5, 4.0, 0.8, 2.3)
    _put(SURVIVAL + "wood_log.glb", x + 2.0, 1.5, 1.2, 1.3, "max")
    var b: Node3D = _put(DUNGEON + "barrel.glb", x + 3.0, -4.0, 0.0, 1.0)
    world._interactable(b, "spring", 0, Vector3(1.0, 1.2, 1.0), Vector3(0, 0.5, 0))
    _sign(Island.cave_point(x - 3.0, -5.0), "Ember Camp")
    _note(Island.cave_point(x, 0, 3.5), "Safe camp · checkpoint\nbeasts keep away from the fire")


func _lava_hall() -> void:
    var a: float = Island.LAVA_X[0]; var b: float = Island.LAVA_X[1]
    var mid := (a + b) * 0.5
    var y := Island.cave_floor(mid) + 0.05
    # one molten floor across the whole hall (only the stepping stones are safe)
    var lava := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(b - a, 40.0); pm.subdivide_width = 40; pm.subdivide_depth = 30; lava.mesh = pm
    var lm := ShaderMaterial.new(); lm.shader = load("res://shaders/lava.gdshader"); lava.material_override = lm
    lava.position = Vector3(mid, y, Island.cave_z(mid)); lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(lava)
    for k in 5:
        var lx := lerpf(a + 4.0, b - 4.0, k / 4.0)
        var l := OmniLight3D.new(); l.light_color = Color("#ff6a1a"); l.light_energy = 2.4; l.omni_range = 16.0
        l.position = Island.cave_point(lx, 0, 1.5); add_child(l); l.add_to_group("flicker")
        var embers := CPUParticles3D.new(); embers.amount = 30; embers.lifetime = 3.0; embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
        embers.emission_box_extents = Vector3(5.0, 0.1, 6.0); embers.direction = Vector3.UP; embers.spread = 20.0; embers.gravity = Vector3(0, 0.6, 0)
        embers.initial_velocity_min = 0.3; embers.initial_velocity_max = 1.0; embers.scale_amount_min = 0.03; embers.scale_amount_max = 0.08
        var eq := SphereMesh.new(); eq.radius = 0.5; eq.height = 1.0
        var em := StandardMaterial3D.new(); em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; em.albedo_color = Color("#ffb04a"); eq.material = em; embers.mesh = eq
        embers.position = Island.cave_point(lx, 0, 0.2); add_child(embers)
    # stepping stones
    var stone := StandardMaterial3D.new(); stone.albedo_color = Color("#3a3029"); stone.roughness = 0.95
    for s in Island.lava_stones():
        var p := Island.cave_point(s[0], s[1])
        var body := StaticBody3D.new(); body.position = p + Vector3(0, 0.2, 0); add_child(body)
        var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(1.55, 0.4, 1.55); cs.shape = bx; body.add_child(cs)
        var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = bx.size; m.mesh = bm; m.material_override = stone; body.add_child(m)
        m.rotation.y = _rng.randf_range(-0.3, 0.3)
    _sign(Island.cave_point(a - 6.0, 4.0), "Molten hall: stay on the stones")


func _ledge() -> void:
    var x := Island.LEDGE_X
    var low := Island.cave_floor(x - 2.0)
    var high := Island.cave_floor(x + 2.0)
    _note(Vector3(x - 2.5, low + 3.0, Island.cave_z(x - 2.5)), "Too high to climb.\nFix a rope ladder here (B to craft)\nor use climbing picks.")
    var anchor := Node3D.new(); anchor.position = Vector3(x - 1.4, low, Island.cave_z(x - 1.4)); add_child(anchor)
    world._box(anchor, Vector3(0, 0.5, -0.8), Vector3(0.2, 1.0, 0.2), Color("#594b36"))
    world._box(anchor, Vector3(0, 0.5, 0.8), Vector3(0.2, 1.0, 0.2), Color("#594b36"))
    world._interactable(anchor, "ladder", 1, Vector3(1.2, 2.2, 2.4), Vector3(0, 1.0, 0))
    ladder = Node3D.new(); add_child(ladder); ladder.visible = false
    var start := Vector3(x - 1.6, low, Island.cave_z(x - 1.6))
    var top := Vector3(x + 1.6, high + 0.1, Island.cave_z(x + 1.6))
    var rope := StandardMaterial3D.new(); rope.albedo_color = Color("#a88a5a")
    var wood := StandardMaterial3D.new(); wood.albedo_color = Color("#7a5a3c")
    var length := start.distance_to(top)
    var rungs := int(length / 0.4)
    for k in rungs:
        var r := MeshInstance3D.new(); var rb := BoxMesh.new(); rb.size = Vector3(0.12, 0.06, 1.3); r.mesh = rb; r.material_override = wood
        ladder.add_child(r); r.position = start.lerp(top, float(k) / rungs) + Vector3(0, 0.25, 0)
    for side in [-0.6, 0.6]:
        var rail := MeshInstance3D.new(); var rc := CylinderMesh.new(); rc.top_radius = 0.04; rc.bottom_radius = 0.04; rc.height = length; rail.mesh = rc
        rail.material_override = rope; ladder.add_child(rail)
        rail.position = (start + top) * 0.5 + Vector3(0, 0.25, side)
        rail.look_at_from_position(rail.position, top + Vector3(0, 0.25, side), Vector3.UP); rail.rotate_object_local(Vector3.RIGHT, PI / 2)
    ladder_ramp = StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(length, 0.2, 1.6)
    cs.shape = bx; ladder_ramp.add_child(cs); add_child(ladder_ramp)
    ladder_ramp.position = (start + top) * 0.5
    ladder_ramp.rotation.z = atan2(high - low, top.x - start.x)
    ladder_ramp.collision_layer = 0


func _remains() -> void:
    for i in Island.REMAINS3.size():
        var r: Array = Island.REMAINS3[i]
        var x: float = r[0]
        var side := (Island.cave_half(x) - 1.6) * (1.0 if i % 2 == 0 else -1.0)
        var sk: Node3D = world.cave_skeleton(Island.cave_point(x, side, 0.02), _rng.randf() * TAU)
        world._interactable(sk, "remains3", i, Vector3(1.8, 0.8, 1.2), Vector3(0.3, 0.3, 0))
        var satchel: Node3D = _put(DUNGEON + "coin_bag.glb", x + 0.9, side * 0.8, 0.0, 0.4, "max")
        world._interactable(satchel, "chest", i, Vector3(0.8, 0.8, 0.8), Vector3(0, 0.25, 0), "c3satchel%d" % i)


func _boss_hall() -> void:
    var x := Island.BOSS_X
    # pillars to hide behind from the fire breath
    var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/sandstone.gdshader")
    mat.set_shader_parameter("stone", Color("#5a4636")); mat.set_shader_parameter("stone_dark", Color("#2e231b"))
    for k in 6:
        var px := x - 9.0 + (k % 3) * 9.0
        var pz := (-6.5 if k < 3 else 6.5)
        var body := StaticBody3D.new(); body.position = Island.cave_point(px, pz, 0.0); add_child(body)
        var cs := CollisionShape3D.new(); var cyl := CylinderShape3D.new(); cyl.radius = 1.0; cyl.height = 12.0; cs.shape = cyl; cs.position.y = 6.0; body.add_child(cs)
        var m := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.9; cm.bottom_radius = 1.1; cm.height = 12.0; cm.radial_segments = 10
        m.mesh = cm; m.material_override = mat; m.position.y = 6.0; body.add_child(m)
        var brazier: CPUParticles3D = world._fire_particles(); brazier.position = Vector3(0, 2.6, 0); brazier.scale_amount_min = 0.3; brazier.scale_amount_max = 0.6
        body.add_child(brazier)
        var bl := OmniLight3D.new(); bl.light_color = Color("#ff8a3a"); bl.light_energy = 1.6; bl.omni_range = 10.0; bl.position.y = 3.0; body.add_child(bl); bl.add_to_group("flicker")
    # the third seal's altar at the far end
    var altar := Node3D.new(); altar.position = Island.cave_point(x + 13.0, 0, 0.0); add_child(altar)
    var plinth := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(2.0, 1.2, 2.0); plinth.mesh = pb; plinth.material_override = mat; plinth.position.y = 0.6; altar.add_child(plinth)
    var seal := MeshInstance3D.new(); var sc := CylinderMesh.new(); sc.top_radius = 0.4; sc.bottom_radius = 0.4; sc.height = 0.09; seal.mesh = sc
    var sm := StandardMaterial3D.new(); sm.albedo_color = Color("#ff9a4a"); sm.metallic = 0.6; sm.emission_enabled = true; sm.emission = Color("#ff7a2a"); sm.emission_energy_multiplier = 1.4
    seal.material_override = sm; seal.rotation_degrees.z = 90; seal.position = Vector3(0, 1.75, 0); altar.add_child(seal); seal.add_to_group("spin")
    var glow := OmniLight3D.new(); glow.light_color = Color("#ff9a4a"); glow.light_energy = 2.0; glow.omni_range = 7.0; glow.position.y = 2.2; altar.add_child(glow)
    var cb: StaticBody3D = world._interactable(altar, "claim", 0, Vector3(2.2, 2.6, 2.2), Vector3(0, 1.2, 0))
    var meta: Dictionary = cb.get_meta("interact"); meta["chapter"] = 3; cb.set_meta("interact", meta)
    # a passage at the back of the hall, up to the valley of Chapter 4 (opens when the Guardian falls)
    var way := Node3D.new(); way.position = Island.cave_point(x + 16.5, 0, 0.0); add_child(way)
    way.rotation.y = -PI / 2      # faces back into the hall
    var rock := StandardMaterial3D.new(); rock.albedo_color = Color("#4a3a32"); rock.roughness = 0.95
    var dressed := StandardMaterial3D.new(); dressed.albedo_color = Color("#6e5a4a"); dressed.roughness = 0.9
    # a carved stone archway: two pillars, a lintel and a keystone
    for side in [-1.0, 1.0]:
        var pillar := MeshInstance3D.new(); var a_pb := BoxMesh.new(); a_pb.size = Vector3(0.9, 4.4, 0.9); pillar.mesh = a_pb; pillar.material_override = dressed
        pillar.position = Vector3(side * 1.9, 2.2, 0.2); way.add_child(pillar)
        var cap := MeshInstance3D.new(); var a_cb := BoxMesh.new(); a_cb.size = Vector3(1.15, 0.3, 1.15); cap.mesh = a_cb; cap.material_override = dressed
        cap.position = Vector3(side * 1.9, 4.5, 0.2); way.add_child(cap)
    var lintel := MeshInstance3D.new(); var a_lb := BoxMesh.new(); a_lb.size = Vector3(5.0, 0.7, 1.1); lintel.mesh = a_lb; lintel.material_override = dressed
    lintel.position = Vector3(0, 4.95, 0.2); way.add_child(lintel)
    var key := MeshInstance3D.new(); var a_kb := PrismMesh.new(); a_kb.size = Vector3(0.9, 0.7, 1.15); key.mesh = a_kb; key.material_override = dressed
    key.position = Vector3(0, 5.6, 0.2); way.add_child(key)
    # behind it, a tunnel climbing away into cold daylight, with steps
    for k in 7:
        var step := MeshInstance3D.new(); var a_sb := BoxMesh.new(); a_sb.size = Vector3(3.0, 0.3, 0.8); step.mesh = a_sb; step.material_override = rock
        step.position = Vector3(0, 0.15 + k * 0.3, -0.6 - k * 0.8); way.add_child(step)
    for side in [-1.0, 1.0]:
        var wall := MeshInstance3D.new(); var a_wb := BoxMesh.new(); a_wb.size = Vector3(0.4, 4.6, 6.0); wall.mesh = a_wb; wall.material_override = rock
        wall.position = Vector3(side * 1.7, 2.3, -3.2); way.add_child(wall)
    var roof := MeshInstance3D.new(); var a_rb := BoxMesh.new(); a_rb.size = Vector3(3.8, 0.4, 6.0); roof.mesh = a_rb; roof.material_override = rock
    roof.position = Vector3(0, 4.6, -3.2); way.add_child(roof)
    # the far end glows with soft, cold daylight (a gradient, not a flat white sheet)
    var glow_tex := GradientTexture2D.new(); glow_tex.fill = GradientTexture2D.FILL_RADIAL; glow_tex.fill_from = Vector2(0.5, 0.75); glow_tex.fill_to = Vector2(0.5, 0.0)
    var a_gg := Gradient.new(); a_gg.set_color(0, Color(0.92, 0.96, 1.0, 0.95)); a_gg.add_point(0.5, Color(0.7, 0.82, 0.95, 0.45)); a_gg.set_color(2, Color(0.4, 0.5, 0.65, 0.0)); glow_tex.gradient = a_gg
    var far := MeshInstance3D.new(); var a_fq := QuadMesh.new(); a_fq.size = Vector2(3.0, 4.2); far.mesh = a_fq
    var a_fm := StandardMaterial3D.new(); a_fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; a_fm.albedo_texture = glow_tex; a_fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    far.material_override = a_fm; far.position = Vector3(0, 2.6, -6.1); way.add_child(far)
    # a shaft of light falling down the steps, and snowflakes drifting in
    var shaft := MeshInstance3D.new(); var a_sq := QuadMesh.new(); a_sq.size = Vector2(2.4, 6.0); shaft.mesh = a_sq
    var a_st2 := GradientTexture2D.new(); a_st2.fill_from = Vector2(0.5, 0.0); a_st2.fill_to = Vector2(0.5, 1.0)
    var a_sg := Gradient.new(); a_sg.set_color(0, Color(0.85, 0.92, 1.0, 0.0)); a_sg.add_point(0.4, Color(0.85, 0.92, 1.0, 0.16)); a_sg.set_color(2, Color(0.85, 0.92, 1.0, 0.0)); a_st2.gradient = a_sg
    var a_sm := StandardMaterial3D.new(); a_sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; a_sm.albedo_texture = a_st2; a_sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    a_sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; a_sm.cull_mode = BaseMaterial3D.CULL_DISABLED; shaft.material_override = a_sm
    shaft.position = Vector3(0, 2.2, -2.8); shaft.rotation = Vector3(-0.85, 0, 0); way.add_child(shaft)
    var flakes := CPUParticles3D.new(); flakes.amount = 40; flakes.lifetime = 4.0; flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    flakes.emission_box_extents = Vector3(1.3, 0.2, 1.5); flakes.direction = Vector3(0, -0.4, 1.0); flakes.spread = 25.0; flakes.gravity = Vector3(0, -0.3, 0.25)
    flakes.initial_velocity_min = 0.3; flakes.initial_velocity_max = 0.7
    var a_fl2 := QuadMesh.new(); a_fl2.size = Vector2(0.05, 0.05)
    var a_flm := StandardMaterial3D.new(); a_flm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; a_flm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; a_flm.albedo_color = Color(1, 1, 1, 0.9)
    a_flm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; a_fl2.material = a_flm; flakes.mesh = a_fl2
    flakes.position = Vector3(0, 3.2, -4.5); way.add_child(flakes)
    var day := OmniLight3D.new(); day.light_color = Color("#dce8ff"); day.light_energy = 1.6; day.omni_range = 9.0; day.position = Vector3(0, 2.6, -2.0); way.add_child(day)
    world._interactable(way, "c4_exit", 0, Vector3(2.0, 3.6, 3.4), Vector3(0, 1.8, 0))
    _note(Island.cave_point(x + 15.0, 0, 4.4), "Up to the Frozen Pass (Chapter 4)")
    var chest: Node3D = _put(DUNGEON + "chest_with_gold.glb", x + 12.0, 4.0, -PI / 2, 1.0)
    world._interactable(chest, "chest", 0, Vector3(1.3, 1.1, 1.0), Vector3(0, 0.5, 0), "c3arena")
