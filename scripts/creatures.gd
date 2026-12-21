extends Node3D
## Animals, the bandit gang and the stone Guardians.
## The host runs every creature's behaviour and sends their positions ten times a second;
## everyone else just shows them. Health, deaths and loot live in Net.state (host-authoritative).

const DragonModel := preload("res://scripts/dragon.gd")
const ANIM_CODES := ["idle", "walk", "run", "attack", "warn", "eat", "dead"]
const CAMP_SAFE := 11.0

var world: Node3D
var foes := {}          # id -> runtime dictionary (node, species, pos, yaw, mode, ...)
var _send := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    _rng.seed = 99
    if not Net.peaceful():       # Peaceful: no animals, bandits or Guardians at all
        for c in Island.CREATURES:
            _spawn(c[0], c[1], c[2], c[3])
    _make_packs()
    Net.foes_moved.connect(_on_poses)
    Net.boss_fx_played.connect(play_fx)
    Net.skill_used.connect(_on_skill)
    Net.state_changed.connect(_apply_state)
    Net.foe_shot.connect(func(a, b): world.tracer(a, b, Color("#ff8a5a")); Synth.play_at("pistol", a, -4.0, 0.85))
    Net.foe_position = func(fid: String) -> Vector3: return foes[fid].pos if foes.has(fid) else Vector3.ZERO
    _apply_state()


# ------------------------------------------------------------------ building creatures
func _spawn(id: String, species: String, x: float, n: float) -> void:
    var sp: Dictionary = Island.SPECIES[species]
    if id.begins_with("c2") and sp.kind != "boss":
        x += Island.path_x(n)      # chapter 2 creatures are placed relative to the winding path
    var cave := id.begins_with("c3")
    var valley := id.begins_with("c4")
    var snowy := id.begins_with("sn")
    var castle := id.begins_with("cs")
    var origin := Island.cave_point(x, n) if cave else (Island.c4_point(x, n) if valley else Vector3(x, ground(x, n), -n))
    if snowy: origin = Island.sn_point(x, Island.sn_route_of(id), n)
    if species == "riverboss": origin.y = Island.c4_boss_y(origin.x, -origin.z)
    var holder := Node3D.new(); holder.name = id; add_child(holder)
    var f := {"id": id, "species": species, "sp": sp, "node": holder, "origin": origin, "cave": cave, "valley": valley, "snow": snowy, "castle": castle,
              "mode": "idle", "timer": _rng.randf_range(1.0, 5.0), "goal": Vector3.ZERO, "next_hit": 0.0, "anim": "idle",
              "awake": false, "windup": -1.0, "warn_until": 0.0, "strike_target": -1, "flee": 0.0, "target_pos": Vector3.ZERO, "target_yaw": 0.0, "dead_since": -1.0}
    f.pos = f.origin
    f.target_pos = f.pos
    f.yaw = _rng.randf() * TAU
    holder.position = f.pos
    if sp.model == "":
        var av := Avatar.new()
        av.setup("Bandit marksman" if species == "gunner" else "Bandit", Color("#7a2f22") if species == "bandit" else Color("#4b3a52"), true)
        av.held = "pistol" if species == "gunner" else "knife"
        av.follow = holder      # leg swing follows the creature's movement
        holder.add_child(av)
        f.avatar = av
    elif sp.model == "proc:dragon":
        var dragon: Node3D = DragonModel.build()
        holder.add_child(dragon)
        f.model = dragon
    elif String(sp.model).begins_with("proc:"):
        var ghost := _make_phantom()
        holder.add_child(ghost)
        f.model = ghost
    else:
        var inst: Node3D = (load(sp.model) as PackedScene).instantiate()
        holder.add_child(inst)
        var head_y := _head_height(inst)
        var s: float = sp.head / maxf(head_y, 0.01)
        inst.scale = Vector3.ONE * s
        inst.rotation.y = PI     # the models face +Z; our "forward" is -Z
        _fix_materials(inst, sp.model.ends_with(".gltf") or species.begins_with("guardian") or species == "fireboss")
        if sp.has("tint"):
            _tint(inst, sp.tint)
        var aps := inst.find_children("*", "AnimationPlayer", true, false)
        if aps.size():
            f.player = aps[0]
            _prepare_loops(f.player)
        if sp.has("hover"): inst.position.y = float(sp.hover)      # poltergeists float above the floor
        if sp.get("blade", false): _arm_skeleton(inst)
        f.model = inst
    # Hit box for weapons, sized to the animal
    var body := StaticBody3D.new(); body.set_meta("foe", id)
    var cs := CollisionShape3D.new()
    var box := BoxShape3D.new()
    var h: float = sp.head
    if sp.kind in ["bandit", "gunner"]:
        box.size = Vector3(0.8, 1.9, 0.8); cs.position.y = 0.95
    elif species == "phantom":
        box.size = Vector3(3.4, 6.6, 3.0); cs.position.y = 3.8
    elif species == "dragon":
        box.size = Vector3(7.5, 8.0, 21.0); cs.position = Vector3(0, 4.5, 1.5)
    elif species == "icegiant":
        box.size = Vector3(4.2, 7.6, 2.8); cs.position.y = 3.8
    elif species == "fireboss" or species == "riverboss":
        box.size = Vector3(3.2, 6.4, 2.1); cs.position.y = 3.2
    elif species == "sentinel":
        box.size = Vector3(1.5, 2.6, 1.1); cs.position.y = 1.3
    elif species.begins_with("guardian"):
        box.size = Vector3(2.4, 4.2, 1.6); cs.position.y = 2.1
    else:
        box.size = Vector3(maxf(0.6, h * 0.7), h * 1.3, maxf(1.0, h * 1.7)); cs.position.y = h * 0.62
    cs.shape = box; body.add_child(cs); holder.add_child(body)
    f.body = body
    # Name and health above the head, shown once hurt
    var tag := Label3D.new(); tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.font_size = 34; tag.outline_size = 8
    tag.position.y = (2.2 if sp.model == "" else h + 0.55) + (0.6 if species.begins_with("guardian") else 0.0)
    tag.modulate = Color("#ffb4a0") if sp.kind != "prey" else Color("#f4ead8"); tag.visible = false
    holder.add_child(tag)
    f.tag = tag
    tag.visibility_range_end = 40.0
    # Health bar under the name: a dark back and a coloured fill
    var bar_root := Node3D.new(); bar_root.position.y = tag.position.y - 0.22; holder.add_child(bar_root)
    for k in 2:
        var q := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(1.0 if species != "fox" else 0.6, 0.09); q.mesh = qm
        var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
        m.billboard_keep_scale = true; m.albedo_color = Color(0, 0, 0, 0.55) if k == 0 else Color("#6fcf6a"); m.render_priority = k
        m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        m.no_depth_test = k == 1   # the fill always draws over its dark backing
        q.material_override = m; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.visibility_range_end = 40.0
        q.position.z = 0.01 * k
        bar_root.add_child(q)
    f.bar_root = bar_root
    f.bar = bar_root.get_child(1)
    foes[id] = f
    _play(f, "idle")


## Skeleton guards carry a rusty blade and a small shield (KayKit props on the hand bones).
func _arm_skeleton(inst: Node3D) -> void:
    var sks := inst.find_children("*", "Skeleton3D", true, false)
    if sks.is_empty(): return
    var sk: Skeleton3D = sks[0]
    for pair in [["handslot.r", "res://assets/castle/skeletons/Skeleton_Blade.gltf"], ["handslot.l", "res://assets/castle/skeletons/Skeleton_Shield_Small_A.gltf"]]:
        var b := sk.find_bone(pair[0])
        if b == -1: continue
        var att := BoneAttachment3D.new(); att.bone_idx = b; sk.add_child(att)
        var ps: PackedScene = load(pair[1])
        if ps: att.add_child(ps.instantiate())


func _head_height(inst: Node3D) -> float:
    var sks := inst.find_children("*", "Skeleton3D", true, false)
    if sks.is_empty():
        return 1.0
    var sk: Skeleton3D = sks[0]
    var best := 0.0
    for b in sk.get_bone_count():
        var p: Vector3 = (sk.transform * sk.get_bone_global_rest(b)).origin
        var t: Node = sk.get_parent()
        while t and t != inst:
            if t is Node3D: p = (t as Node3D).transform * p
            t = t.get_parent()
        if sk.get_bone_name(b).to_lower().contains("head"):
            return p.y
        best = maxf(best, p.y)
    return best


## The lion, tiger, bear and Guardian store their coat colours as vertex colours.
## The Giggling Phantom: a huge bedsheet ghost with a lopsided crown, wobbly arms and a big silly grin.
## Built in code; its material fades out when it turns invisible (see _phantom_look).
func _make_phantom() -> Node3D:
    var root := Node3D.new(); root.name = "Phantom"
    var sheet := StandardMaterial3D.new(); sheet.albedo_color = Color(0.92, 0.95, 1.0, 0.82); sheet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    sheet.emission_enabled = true; sheet.emission = Color("#9fc8ff"); sheet.emission_energy_multiplier = 0.45; sheet.roughness = 0.6; sheet.cull_mode = BaseMaterial3D.CULL_DISABLED
    root.set_meta("sheet", sheet)
    var head := MeshInstance3D.new(); var hs := SphereMesh.new(); hs.radius = 1.7; hs.height = 3.2; head.mesh = hs; head.material_override = sheet; head.position.y = 5.2; root.add_child(head)
    var body := MeshInstance3D.new(); var bc := CylinderMesh.new(); bc.top_radius = 1.65; bc.bottom_radius = 2.5; bc.height = 4.2; bc.radial_segments = 20; bc.cap_bottom = false
    body.mesh = bc; body.material_override = sheet; body.position.y = 3.0; root.add_child(body)
    for k in 7:      # wavy hem
        var a := float(k) / 7.0 * TAU
        var lobe := MeshInstance3D.new(); var ls := SphereMesh.new(); ls.radius = 0.7; ls.height = 1.1; lobe.mesh = ls; lobe.material_override = sheet
        lobe.position = Vector3(cos(a) * 2.2, 0.9, sin(a) * 2.2); root.add_child(lobe)
    var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.05, 0.03, 0.1); dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    root.set_meta("face", dark)
    for side in [-1.0, 1.0]:
        var eye := MeshInstance3D.new(); var es := SphereMesh.new(); es.radius = 0.32; es.height = 0.8; eye.mesh = es; eye.material_override = dark
        eye.position = Vector3(side * 0.62, 5.6, -1.45); root.add_child(eye)
        var arm := MeshInstance3D.new(); var am := CapsuleMesh.new(); am.radius = 0.45; am.height = 2.6; arm.mesh = am; arm.material_override = sheet
        arm.position = Vector3(side * 2.1, 3.9, -0.3); arm.rotation = Vector3(-0.5, 0, side * 0.9); root.add_child(arm); arm.add_to_group("phantom_arm")
    var grin := MeshInstance3D.new(); var gm := CylinderMesh.new(); gm.top_radius = 0.75; gm.bottom_radius = 0.75; gm.height = 0.12; gm.radial_segments = 20
    grin.mesh = gm; grin.material_override = dark; grin.rotation.x = PI / 2; grin.scale = Vector3(1.0, 1.0, 0.45); grin.position = Vector3(0, 4.7, -1.5); root.add_child(grin)
    var gold := StandardMaterial3D.new(); gold.albedo_color = Color("#e8b440"); gold.metallic = 0.8; gold.roughness = 0.3; gold.emission_enabled = true; gold.emission = Color("#6a4a10"); gold.emission_energy_multiplier = 0.3
    root.set_meta("gold", gold)
    var crown := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.75; cm.bottom_radius = 0.6; cm.height = 0.6; cm.radial_segments = 8
    crown.mesh = cm; crown.material_override = gold; crown.position = Vector3(0.25, 6.95, 0); crown.rotation.z = -0.25; root.add_child(crown)
    for k in 5:
        var spike := MeshInstance3D.new(); var sm := CylinderMesh.new(); sm.top_radius = 0.0; sm.bottom_radius = 0.16; sm.height = 0.45; sm.radial_segments = 4
        spike.mesh = sm; spike.material_override = gold; var a2 := float(k) / 5.0 * TAU
        spike.position = Vector3(cos(a2) * 0.62, 0.45, sin(a2) * 0.62); crown.add_child(spike)
    var glow := OmniLight3D.new(); glow.light_color = Color("#a8c8ff"); glow.light_energy = 1.6; glow.omni_range = 10.0; glow.position.y = 4.0; root.add_child(glow)
    root.set_meta("glow", glow)
    return root


## Cave creatures: a magma hound glows like embers, a cave bear is near black, and the Fire
## Guardian is charred stone with molten cracks.
func _tint(inst: Node3D, kind: String) -> void:
    for m in inst.find_children("*", "MeshInstance3D", true, false):
        var mi := m as MeshInstance3D
        for sidx in mi.mesh.get_surface_count():
            var base: Material = mi.get_surface_override_material(sidx)
            if base == null: base = mi.mesh.surface_get_material(sidx)
            if not base is StandardMaterial3D: continue
            var mat: StandardMaterial3D = base.duplicate()
            match kind:
                "magma":
                    mat.albedo_color = Color(0.35, 0.12, 0.06); mat.emission_enabled = true; mat.emission = Color("#ff5a1a"); mat.emission_energy_multiplier = 0.9
                "cave":
                    mat.albedo_color = mat.albedo_color * Color(0.45, 0.42, 0.4)
                "sand":
                    mat.albedo_color = mat.albedo_color * Color(1.25, 1.0, 0.7)
                "frost":
                    mat.albedo_color = mat.albedo_color.lerp(Color(0.92, 0.95, 1.0), 0.75)
                "ghost":
                    mat.albedo_color = Color(0.75, 0.85, 1.0, 0.55); mat.vertex_color_use_as_albedo = false
                    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.emission_enabled = true; mat.emission = Color("#7fb0ff"); mat.emission_energy_multiplier = 0.6
                "armour":
                    if not mat.emission_enabled:
                        mat.albedo_color = Color(0.62, 0.64, 0.7); mat.vertex_color_use_as_albedo = false; mat.metallic = 0.85; mat.roughness = 0.3
                    else:
                        mat.emission = Color("#9fff9a"); mat.emission_energy_multiplier = 3.0
                "ice":
                    if mat.emission_enabled:
                        mat.emission = Color("#8fe8ff"); mat.emission_energy_multiplier = 6.0
                    else:
                        mat.albedo_color = Color(0.62, 0.8, 0.92); mat.vertex_color_use_as_albedo = false; mat.metallic = 0.25; mat.roughness = 0.2
                        mat.emission_enabled = true; mat.emission = Color("#3fa8d8"); mat.emission_energy_multiplier = 0.12
                "clay":
                    if mat.emission_enabled:
                        mat.emission = Color("#ffcf6a"); mat.emission_energy_multiplier = 3.0
                    else:
                        mat.albedo_color = Color("#a5532e"); mat.vertex_color_use_as_albedo = false; mat.roughness = 0.95
                "river":
                    if mat.emission_enabled:
                        mat.emission = Color("#6fe0ff"); mat.emission_energy_multiplier = 5.0
                    else:
                        mat.albedo_color = mat.albedo_color * Color(0.45, 0.7, 0.8); mat.metallic = 0.3; mat.roughness = 0.35
                        mat.emission_enabled = true; mat.emission = Color("#1f6f8a"); mat.emission_energy_multiplier = 0.1
                "wind":
                    if mat.emission_enabled:
                        mat.emission = Color("#8fe8ff"); mat.emission_energy_multiplier = 5.0
                    else:
                        mat.albedo_color = mat.albedo_color * Color(0.62, 0.78, 0.95)
                        mat.emission_enabled = true; mat.emission = Color("#5fb8d8"); mat.emission_energy_multiplier = 0.12
                "fire":
                    if mat.emission_enabled:
                        mat.emission = Color("#ffcf3a"); mat.emission_energy_multiplier = 6.0
                    else:
                        mat.albedo_color = Color(0.16, 0.12, 0.1); mat.vertex_color_use_as_albedo = false
                        mat.emission_enabled = true; mat.emission = Color("#ff4a0a"); mat.emission_energy_multiplier = 0.08
            mi.set_surface_override_material(sidx, mat)
    if kind == "fire" or kind == "magma":
        var glow := OmniLight3D.new(); glow.light_color = Color("#ff6a1a"); glow.light_energy = 1.8 if kind == "fire" else 0.8
        glow.omni_range = 12.0 if kind == "fire" else 3.0; glow.position.y = 1.0; inst.get_parent().add_child(glow)
    if kind == "ice":
        _second_head(inst)
        var frost := _wind_particles(70, 1.8); (frost.color_ramp as Gradient).set_color(1, Color(0.85, 0.95, 1.0, 0.8))
        frost.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; frost.emission_sphere_radius = 2.4; frost.position.y = 4.0
        frost.gravity = Vector3(0, -0.8, 0); inst.get_parent().add_child(frost)
        var gl := OmniLight3D.new(); gl.light_color = Color("#bfeeff"); gl.light_energy = 1.8; gl.omni_range = 12.0; gl.position.y = 6.0
        inst.get_parent().add_child(gl)
    if kind == "river":
        var spray := _wind_particles(80, 1.4)
        (spray.color_ramp as Gradient).set_color(1, Color(0.6, 0.85, 1.0, 0.8))
        spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; spray.emission_ring_axis = Vector3.UP
        spray.emission_ring_radius = 2.4; spray.emission_ring_inner_radius = 1.4; spray.emission_ring_height = 0.3
        spray.orbit_velocity_min = 0.4; spray.orbit_velocity_max = 0.6; spray.initial_velocity_min = 1.5; spray.initial_velocity_max = 3.0; spray.gravity = Vector3(0, -3.0, 0)
        inst.get_parent().add_child(spray)
        var gl := OmniLight3D.new(); gl.light_color = Color("#7fd8ff"); gl.light_energy = 1.6; gl.omni_range = 9.0; gl.position.y = 4.0
        inst.get_parent().add_child(gl)
    if kind == "wind":
        # a ring of dust and leaves whirling around it all the time
        var swirl := _wind_particles(90, 1.6); swirl.scale_amount_min = 0.7; swirl.scale_amount_max = 1.6
        swirl.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; swirl.emission_ring_axis = Vector3.UP
        swirl.emission_ring_radius = 2.6; swirl.emission_ring_inner_radius = 2.0; swirl.emission_ring_height = 3.0
        swirl.orbit_velocity_min = 0.35; swirl.orbit_velocity_max = 0.55; swirl.position.y = 1.8
        inst.get_parent().add_child(swirl)
        var glow := OmniLight3D.new(); glow.light_color = Color("#9fe0ff"); glow.light_energy = 1.4; glow.omni_range = 7.0; glow.position.y = 3.5
        inst.get_parent().add_child(glow)
    if kind == "fire":
        for k in 3:   # flames licking off its shoulders and head
            var fl := CPUParticles3D.new(); fl.amount = 30; fl.lifetime = 0.8; fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; fl.emission_sphere_radius = 0.5
            fl.direction = Vector3.UP; fl.spread = 20.0; fl.gravity = Vector3(0, 3.0, 0); fl.initial_velocity_min = 0.5; fl.initial_velocity_max = 1.5
            fl.scale_amount_min = 0.4; fl.scale_amount_max = 0.9
            var q := QuadMesh.new(); q.size = Vector2(0.6, 0.6)
            var m2 := StandardMaterial3D.new(); m2.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m2.vertex_color_use_as_albedo = true; m2.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; q.material = m2; fl.mesh = q
            var g := Gradient.new(); g.set_color(0, Color(1.0, 0.7, 0.2, 0.9)); g.set_color(1, Color(0.8, 0.1, 0.0, 0.0)); fl.color_ramp = g
            fl.position = Vector3([-1.3, 0.0, 1.3][k], [4.0, 5.0, 4.0][k], 0.0)
            inst.get_parent().add_child(fl)


func _fix_materials(inst: Node3D, use_vertex_color: bool) -> void:
    for m in inst.find_children("*", "MeshInstance3D", true, false):
        var mi := m as MeshInstance3D
        for sidx in mi.mesh.get_surface_count():
            var mat := mi.mesh.surface_get_material(sidx)
            if mat is StandardMaterial3D and use_vertex_color:
                var copy: StandardMaterial3D = mat.duplicate()
                copy.vertex_color_use_as_albedo = true
                if copy.emission_enabled:
                    copy.emission_energy_multiplier = 2.5
                elif inst.name.to_lower().contains("guardian") or copy.resource_name.contains("Stone"):
                    copy.albedo_color = copy.albedo_color.darkened(0.3)
                mi.set_surface_override_material(sidx, copy)


func _prepare_loops(ap: AnimationPlayer) -> void:
    for name in ap.get_animation_list():
        var low := String(name).to_lower()
        var anim := ap.get_animation(name)
        if low.contains("death") or low.contains("attack") or low.contains("jump") or low.contains("hitreact") or low.contains("warn"):
            anim.loop_mode = Animation.LOOP_NONE
        else:
            anim.loop_mode = Animation.LOOP_LINEAR


## Picks the closest animation the model has for an action.
func _anim_name(ap: AnimationPlayer, action: String) -> String:
    var wants := {
        "idle": ["Idle", "Flying_Idle"], "walk": ["Walk", "WalkSlow", "Walking_A", "Flying_Idle", "Jump"], "run": ["Run", "Gallop", "Running_A", "Fast_Flying", "Walk", "Jump"],
        "attack": ["Attack", "Attack_Headbutt", "Attack_Kick", "1H_Melee_Attack_Chop", "Punch", "Headbutt", "Jump"], "warn": ["Warn", "Idle_2", "Idle_HitReact_Left", "Taunt", "HitReact", "Idle"],
        "eat": ["Eating", "Idle_Headlow", "Idle_2_HeadLow", "Idle"], "dead": ["Death", "Death_A"],
    }
    var names := ap.get_animation_list()
    for w in wants.get(action, ["Idle"]):
        for n in names:
            var short := String(n).get_slice("|", String(n).get_slice_count("|") - 1)
            if short == w:
                return n
    return ""


func _play(f: Dictionary, action: String) -> void:
    if f.has("avatar"):
        var av: Avatar = f.avatar
        av.attacking = action == "attack"
        if action == "dead" and f.anim != "dead":
            av._label.visible = false; av._bar.visible = false
            var tw := create_tween(); tw.tween_property(av, "rotation:x", PI / 2, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
        elif action != "dead" and f.anim == "dead":
            av.rotation.x = 0.0; av._label.visible = true; av._bar.visible = true
        f.anim = action
        return
    if not f.has("player"):
        f.anim = action
        return
    var ap: AnimationPlayer = f.player
    var name := _anim_name(ap, action)
    if name == "":
        if action == "dead":
            var tw := create_tween(); tw.tween_property(f.model, "rotation:z", PI / 2, 0.6).set_trans(Tween.TRANS_BOUNCE)
        f.anim = action
        return
    if f.anim != action or not ap.is_playing():
        var speed := 1.0
        if action == "run" and not name.ends_with("Run") and not name.ends_with("Gallop"):
            speed = 1.8
        ap.play(name, 0.2, speed)
    f.anim = action


# ------------------------------------------------------------------ world rules
func ground(x: float, n: float) -> float:
    if Island.castle_zone(x):
        return Island.CS_Y
    if Island.cave_zone(x):
        return Island.cave_floor(x)
    for i in 3:
        if absf(x - Island.TRAIL_X[i]) < 4.5 and absf(n - Island.SHRINE_N) < 3.5:
            return Island.shrine_height(i) + 0.5
        if absf(x - Island.C2_SHRINE_X[i]) < 4.5 and absf(n - Island.C2_SHRINE_N) < 3.5:
            return Island.c2_shrine_height(i) + 0.5
    return Island.height(x, n)


func _allowed(f: Dictionary, p: Vector3) -> bool:
    if f.get("cave", false):
        if not Island.in_cave(p, 1.0): return false
        if f.sp.kind != "prey" and absf(p.x - Island.EMBER_X) < 9.0: return false      # Ember Camp is safe
        if (f.origin.x < Island.LEDGE_X) != (p.x < Island.LEDGE_X): return false        # beasts can't climb the ledge
        var cleash: float = 26.0 if f.sp.kind != "fireboss" else 22.0
        return absf(p.x - f.origin.x) < cleash
    var x := p.x; var n := -p.z
    if f.get("castle", false):
        # castle creatures stay in their own room
        var room: Array = Island.cs_room(f.origin.x)
        if x < room[1] + 1.5 or x > room[2] - 1.5 or absf(n) > room[3] - 1.2: return false
        if absf(x - Island.CS_TEA_X) < 10.0: return false
        return true
    if f.get("snow", false):
        if x < Island.SN_X0 + 10.0 or x > Island.SN_X1 - 6.0 or absf(n) > 88.0: return false
        if _in_safe_camp(x, n, 0.0): return false
        if f.sp.kind == "iceboss": return true          # the Ice Giant follows you anywhere in the mountains
        return Vector2(x - f.origin.x, p.z - f.origin.z).length() <= 26.0
    if f.get("valley", false):
        if x < Island.C4_X0 + 10.0 or x > Island.C4_X1 - 8.0 or absf(n) > 60.0: return false
        if _in_safe_camp(x, n, 0.0): return false
        if (f.origin.x < Island.C4_WALL_X) != (x < Island.C4_WALL_X): return false     # the city wall
        if absf(x - Island.C4_WALL_X) < 2.5: return false
        var vleash: float = 18.0 if f.sp.kind == "riverboss" else 26.0
        return Vector2(x - f.origin.x, p.z - f.origin.z).length() <= vleash
    if absf(x) > 70.0 or n < -3.0 or n > Island.MAX_N - 6.0: return false
    if Island.height(x, n) < Island.SEA + 0.15: return false
    if _in_safe_camp(x, n, 0.0) and f.sp.kind != "prey": return false
    if Island.near_well(x, n, 1.0): return false
    # Creatures stay between the same gate walls they started in
    if _zone(-f.origin.z) != _zone(n): return false
    var leash: float = {"prey": 16.0, "neutral": 16.0, "predator": 22.0, "bandit": 22.0, "gunner": 22.0, "boss": 9.0, "fireboss": 22.0}[f.sp.kind]
    if f.species == "guardian2": leash = 18.0      # the Storm Guardian roams its whole shrine terrace
    return Vector2(x - f.origin.x, p.z - f.origin.z).length() <= leash


func _zone(n: float) -> int:
    var z := 0
    for w in Island.GATE_LINES:
        if n >= w: z += 1
    return z


## Camps where beasts never go: the landing camp and the Traveller's Rest.
func _in_safe_camp(x: float, n: float, shrink: float) -> bool:
    if Island.snow_zone(x):
        for fl in [[Island.SN_CAMP_X, 0.0], [Island.SN_HUT_X, Island.sn_n(Island.SN_HUT_X)]]:
            if Vector2(x - fl[0], n - fl[1]).length() < 13.0 - shrink: return true
        return false
    if Island.valley_zone(x):
        for c in [Island.C4_CAMP_X, Island.C4_POTTER_X]:
            var cn: float = Island.c4_n(c) + (0.0 if c == Island.C4_CAMP_X else -9.0)
            if Vector2(x - c, n - cn).length() < 12.0 - shrink: return true
        return false
    if Island.cave_zone(x):
        return absf(x - Island.EMBER_X) < 8.0 - shrink
    if Vector2(x, n).length() < CAMP_SAFE - shrink: return true
    return (Vector2(x, n) - Island.rest_point()).length() < CAMP_SAFE - shrink


func _players() -> Dictionary:
    var out := {}
    var now := Time.get_ticks_msec() * 0.001
    if world.player and now > Net.hidden_until.get(Net.me(), 0.0): out[Net.me()] = world.player.global_position
    for id in world.avatars:
        if now > Net.hidden_until.get(id, 0.0):      # camouflaged travellers can't be found
            out[id] = world.avatars[id].position
    return out


# ------------------------------------------------------------------ class skills (host)
var _turrets := []


func _on_skill(kind: String, by: int, at: Vector3) -> void:
    var now := Time.get_ticks_msec() * 0.001
    match kind:
        "turret":
            _turrets.append({"at": at + Vector3(0, 0.9, 0), "until": now + 20.0, "next": now + 0.8, "by": by})
        "still":
            for id in foes:
                var f: Dictionary = foes[id]
                if not Net.state.foes[id].alive or f.sp.kind in ["prey", "neutral"]: continue
                if (f.pos - at).length() < 14.0:
                    var big: bool = f.sp.kind in ["boss", "fireboss", "riverboss", "iceboss", "ghostboss"]
                    f.stun_until = now + (2.0 if big else 5.0)
                    f.windup = -1.0


func _run_turrets(now: float) -> void:
    for t in _turrets:
        if now < t.next: continue
        t.next = now + 0.7
        var best := ""; var bd := 18.0
        for id in foes:
            var f: Dictionary = foes[id]
            if not Net.state.foes[id].alive or f.sp.kind in ["prey", "neutral"]: continue
            var d: float = (f.pos - t.at).length()
            if d < bd: bd = d; best = id
        if best != "":
            var aim: Vector3 = foes[best].pos + Vector3(0, 0.8, 0)
            Net.boss_fx.rpc("turret_shot", t.at + Vector3(0, 0.35, 0), aim, 0.0)
            Net._handle(t.by if Net.players.has(t.by) else 1, "hit_foe", {"id": best, "dmg": 8})
    _turrets = _turrets.filter(func(t): return t.until > now)


func _move(f: Dictionary, toward: Vector3, speed: float, delta: float, away := false) -> bool:
    var dir: Vector3 = toward - f.pos; dir.y = 0
    if dir.length() < 0.05: return false
    dir = dir.normalized() * (-1.0 if away else 1.0)
    var np: Vector3 = f.pos + dir * speed * delta
    np.y = ground(np.x, -np.z)
    if f.species == "riverboss": np.y = Island.c4_boss_y(np.x, -np.z)      # wades in the tank, or strides on the deck
    if not _allowed(f, np):
        # try sliding sideways before giving up
        for turn in [0.8, -0.8, 1.6, -1.6]:
            var d2: Vector3 = dir.rotated(Vector3.UP, turn)
            var p2: Vector3 = f.pos + d2 * speed * delta
            p2.y = ground(p2.x, -p2.z) if f.species != "riverboss" else Island.c4_boss_y(p2.x, -p2.z)
            if _allowed(f, p2):
                np = p2; dir = d2; break
        if not _allowed(f, np):
            return false
    f.pos = np
    f.yaw = lerp_angle(f.yaw, atan2(-dir.x, -dir.z), clampf(delta * 8.0, 0, 1))
    return true


# ------------------------------------------------------------------ host behaviour
func _physics_process(delta: float) -> void:
    if Net.state.is_empty():
        return
    var now := Time.get_ticks_msec() * 0.001
    if foes.has("csphantom"):
        _phantom_look(foes.csphantom, Net.state.get("foes", {}).get("csphantom", {}))
    if Net.is_host():
        var ps := _players()
        _run_turrets(now)
        if foes.has("csphantom") and foes.csphantom.get("awake", false):
            _update_ice(ps, delta, now)      # the Phantom's plates land the same way as the Ice Giant's boulders
        for id in foes:
            var f: Dictionary = foes[id]
            var st: Dictionary = Net.state.foes[id]
            if not st.alive:
                if f.dead_since < 0: f.dead_since = now
                # animals come back after a while; bandits and Guardians stay down
                if f.sp.kind in ["prey", "neutral", "predator"] and now - f.dead_since > 150.0:
                    f.pos = f.origin; f.dead_since = -1.0; f.mode = "idle"; f.awake = false
                    Net.revive(id)
                continue
            f.dead_since = -1.0
            _think(f, st, ps, delta, now)
        _send -= delta
        if _send <= 0.0 and multiplayer.multiplayer_peer:
            _send = 0.1
            var poses := {}
            for id in foes:
                var f: Dictionary = foes[id]
                poses[id] = [f.pos.x, f.pos.y, f.pos.z, f.yaw, ANIM_CODES.find(f.anim)]
            Net.foe_poses.rpc(poses)
    # Everyone: move the visible node toward its latest position
    for id in foes:
        var f: Dictionary = foes[id]
        var node: Node3D = f.node
        if Net.is_host():
            f.target_pos = f.pos; f.target_yaw = f.yaw
        var before := node.position
        node.position = node.position.lerp(f.target_pos, clampf(delta * (10.0 if f.species != "dragon" else 5.0), 0, 1))
        node.rotation.y = lerp_angle(node.rotation.y, f.target_yaw, clampf(delta * (10.0 if f.species != "dragon" else 4.0), 0, 1))
        if f.species == "dragon":
            _dragon_look(f, delta)
            if Net.state.get("foes", {}).get(id, {}).get("flying", false): continue
        if GIANT_VOICE.has(f.species) and node.visible:
            _giant_steps(f, before, node.position)


func _nearest(f: Dictionary, ps: Dictionary) -> Array:
    var best := -1; var bd := 1e9
    for pid in ps:
        var d: float = (ps[pid] - f.pos).length()
        if d < bd: bd = d; best = pid
    return [best, bd]


func _think(f: Dictionary, st: Dictionary, ps: Dictionary, delta: float, now: float) -> void:
    var sp: Dictionary = f.sp
    if now < f.get("stun_until", 0.0):
        _play(f, "idle")      # frozen by the Seal of Stillness
        return
    var near := _nearest(f, ps)
    var pid: int = near[0]
    var d: float = near[1]
    var target_pos: Vector3 = ps.get(pid, f.pos)
    if now < f.warn_until:
        if pid != -1:
            f.yaw = lerp_angle(f.yaw, atan2(-(target_pos.x - f.pos.x), -(target_pos.z - f.pos.z)), clampf(delta * 5.0, 0, 1))
        return
    # finish an attack wind-up: the blow lands a moment after the animation starts
    if f.windup > 0.0:
        f.windup -= delta
        if f.windup <= 0.0:
            _land_blow(f, ps)
        return
    match sp.kind:
        "prey":
            if (d < 9.0 or st.angry) and pid != -1:
                f.flee = 4.0; st.angry = false
            if f.flee > 0.0:
                f.flee -= delta
                if not _move(f, target_pos, sp.run, delta, true):
                    _move(f, f.origin, sp.run, delta)
                _play(f, "run")
                return
            _wander(f, delta)
        "neutral":
            if st.angry and pid != -1 and d < 25.0:
                _hunt(f, sp, ps.get(st.get("target", pid), target_pos), st.get("target", pid), delta, now)
            else:
                st.angry = false
                _wander(f, delta)
        "predator", "bandit":
            # a wolf pack hunts together: follow the pack's chosen prey, not just the nearest player
            if f.has("pack") and st.angry and ps.has(st.get("target", -1)):
                pid = st.target; target_pos = ps[pid]; d = (target_pos - f.pos).length()
            var in_camp := _in_safe_camp(target_pos.x, -target_pos.z, 1.0)
            var aggro: float = sp.aggro * (1.0 + 0.4 * world.night) * float(Net.diff().aggro)   # beasts hunt wider at night (and on harder levels)
            if pid != -1 and (d < aggro or (st.angry and d < aggro * 2.0)) and not in_camp:
                if f.has("pack"):
                    _rally_pack(f, pid, now)
                if f.mode != "hunt" and sp.kind == "predator":
                    f.mode = "hunt"; _play(f, "warn"); f.warn_until = now + 1.0; f.next_hit = now + 1.0
                    _sound(_warn_sound(f.species), f.pos)
                    return
                f.mode = "hunt"
                _hunt(f, sp, target_pos, pid, delta, now)
            else:
                f.mode = "idle"
                _wander(f, delta)
        "gunner":
            if pid != -1 and d < sp.aggro:
                f.yaw = lerp_angle(f.yaw, atan2(-(target_pos.x - f.pos.x), -(target_pos.z - f.pos.z)), clampf(delta * 6.0, 0, 1))
                if d > 12.0:
                    _move(f, target_pos, sp.run, delta); _play(f, "run")
                elif d < 7.0:
                    _move(f, target_pos, sp.walk * 1.5, delta, true); _play(f, "walk")
                else:
                    _play(f, "attack")
                if now > f.next_hit and d < sp.reach:
                    f.next_hit = now + sp.rate
                    var from: Vector3 = f.pos + Vector3(0, 1.45, 0)
                    var hit := _rng.randf() < 0.4
                    var to: Vector3 = target_pos + Vector3(0, 1.2, 0) + (Vector3.ZERO if hit else Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0.3, 1.0), _rng.randf_range(-1.2, 1.2)))
                    world.tracer(from, to, Color("#ff8a5a")); Synth.play_at("pistol", from, -4.0, 0.85)
                    if multiplayer.multiplayer_peer: Net.gunner_shot.rpc(from, to)
                    if not hit: pass
                    if hit: Net.strike(pid, sp.dmg)
            else:
                _wander(f, delta)
        "fireboss":
            _fire_guardian(f, st, ps, pid, d, target_pos, delta, now)
        "riverboss":
            _river_guardian(f, st, ps, pid, d, target_pos, delta, now)
        "iceboss":
            _ice_giant(f, st, ps, pid, d, target_pos, delta, now)
        "ghostboss":
            _phantom_ai(f, st, ps, pid, d, target_pos, delta, now)
        "dragonboss":
            _dragon_ai(f, st, ps, pid, d, target_pos, delta, now)
        "boss":
            if f.species == "guardian2" and f.awake:
                _storm_guardian(f, st, ps, pid, d, target_pos, delta, now)
                return
            if not f.awake:
                if pid != -1 and (target_pos - f.origin).length() < sp.aggro:
                    f.awake = true
                    st["awake"] = true
                    var scaled: int = Net.scaled_hp(int(sp.hp) + 18 * maxi(0, Net.players.size() - 1))
                    st.max = scaled; st.hp = scaled
                    _play(f, "warn"); f.warn_until = now + 1.9; f.next_hit = now + 2.2
                    if f.species == "guardian2":
                        st.max = Net.scaled_hp(int(sp.hp) + 30 * maxi(0, Net.players.size() - 1)); st.hp = st.max
                        f.next_gust = now + 4.0; f.next_twister = now + 6.0
                        Net.say("The STORM GUARDIAN awakens! Its gusts will throw you back. Sidestep the whirlwinds.")
                        Net.boss_fx.rpc("gust", f.pos, Vector3(-sin(f.yaw), 0, -cos(f.yaw)), 0.6)
                    else:
                        Net.say("The stone Guardian awakens!")
                    _sound(_gs(f, "roar"), f.pos)
                    Net.set_state.rpc(Net.state)
                else:
                    _play(f, "idle")
                return
            # Guardians only fight near their shrine; if everyone leaves they go back to their post
            var near_origin: Array = []
            for p2 in ps:
                if (ps[p2] - f.origin).length() < 14.0: near_origin.append(p2)
            if near_origin.is_empty():
                if (f.pos - f.origin).length() > 0.5:
                    _move(f, f.origin, sp.walk, delta); _play(f, "walk")
                else:
                    _play(f, "idle")
                return
            _hunt(f, sp, target_pos, pid, delta, now)


# ------------------------------------------------------------------ the Giggling Phantom (host)
## Turns invisible and heals while hidden; light (a lit torch within 9 m, or the ghost lantern within 14 m)
## reveals it and stops the healing. Screams "BOO!" to blind everyone nearby, and throws haunted plates.
func lit_by_players(at: Vector3) -> bool:
    if world.player and world.player.torch_light and world.player.torch_light.visible and world.player.global_position.distance_to(at) < 9.0: return true
    for id in world.avatars:
        var av: Node = world.avatars[id]
        if av.get("_torch") and av._torch.visible and av.position.distance_to(at) < 9.0: return true
    var lp = world.castle.lantern_pos() if world.castle else null
    return lp != null and (lp as Vector3).distance_to(at) < 14.0


func _phantom_ai(f: Dictionary, st: Dictionary, ps: Dictionary, pid: int, d: float, target_pos: Vector3, delta: float, now: float) -> void:
    var sp: Dictionary = f.sp
    if not f.awake:
        for p2 in ps:
            if (ps[p2] - f.origin).length() < 24.0:
                f.awake = true; st["awake"] = true
                st.max = Net.scaled_hp(int(sp.hp) + 80 * maxi(0, Net.players.size() - 1)); st.hp = st.max
                f.next_vanish = now + 7.0; f.next_boo = now + 5.0; f.next_plate = now + 3.0
                Net.say("The GIGGLING PHANTOM swoops down from the chandelier! When it vanishes, light it up with a torch or the ghost lantern.")
                Net.boss_fx.rpc("boo", f.pos, Vector3.ZERO, 0.0)
                Net.set_state.rpc(Net.state)
                return
        return
    var enraged: bool = st.hp < st.max * 0.5
    var hidden: bool = f.get("hidden_until", 0.0) > now
    var lit := hidden and lit_by_players(f.pos + Vector3(0, 3, 0))
    if st.get("hidden", false) != hidden or st.get("lit", false) != lit:
        st["hidden"] = hidden; st["lit"] = lit
        Net.set_state.rpc(Net.state)
    if hidden and not lit:
        f.regen = f.get("regen", 0.0) + delta * st.max * 0.035
        if f.regen >= 1.0:
            st.hp = mini(st.max, st.hp + int(f.regen)); f.regen = fmod(f.regen, 1.0)
    if not hidden and now > f.get("next_vanish", 0.0):
        f.hidden_until = now + (7.0 if enraged else 5.5)
        f.next_vanish = f.hidden_until + (5.0 if enraged else 8.0)
        Net.say("The Phantom giggles and fades away... it heals while it hides!")
        Net.boss_fx.rpc("vanish", f.pos, Vector3.ZERO, f.hidden_until - now)
    if now > f.get("next_boo", 0.0) and pid != -1 and d < 18.0:
        f.next_boo = now + (6.0 if enraged else 9.0)
        Net.boss_fx.rpc("boo", f.pos, Vector3.ZERO, 0.0)
        for p2 in ps:
            if (ps[p2] - f.pos).length() < 16.0 and not (world.castle and world.castle.lantern_holder() == p2):
                Net.blind(p2, 2.6)
        return
    if now > f.get("next_plate", 0.0) and pid != -1 and d > 4.0 and d < 34.0:
        f.next_plate = now + (1.8 if enraged else 2.8)
        var flight := 0.7 + d / 30.0
        var aim: Vector3 = target_pos + Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))
        _boulders.append({"at": aim, "land": now + flight, "boom": false, "plate": true})
        Net.boss_fx.rpc("plate", f.pos + Vector3(0, 4.0, 0), aim, flight)
        return
    if pid == -1: return
    var fast: Dictionary = sp.duplicate(); fast.run = float(sp.run) * (1.3 if enraged else 1.0)
    _hunt(f, fast, target_pos, pid, delta, now)


## Client side: fade the Phantom in and out (and show it outlined when light finds it).
func _phantom_look(f: Dictionary, st: Dictionary) -> void:
    var ghost: Node3D = f.get("model")
    if ghost == null or not ghost.has_meta("sheet"): return
    var target := 0.82
    if st.get("hidden", false): target = 0.38 if st.get("lit", false) else 0.04
    var sheet: StandardMaterial3D = ghost.get_meta("sheet")
    sheet.albedo_color.a = lerpf(sheet.albedo_color.a, target, 0.15)
    (ghost.get_meta("face") as StandardMaterial3D).albedo_color.a = 1.0 if target > 0.2 else 0.05
    (ghost.get_meta("face") as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    (ghost.get_meta("gold") as StandardMaterial3D).albedo_color.a = 1.0 if target > 0.2 else 0.05
    (ghost.get_meta("gold") as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    (ghost.get_meta("glow") as OmniLight3D).light_energy = 1.6 if target > 0.2 else 0.15
    ghost.position.y = 1.0 + sin(Time.get_ticks_msec() * 0.002) * 0.35     # it floats


# ------------------------------------------------------------------ the Ice Giant (host)
## Two heads of ice on one huge body. It throws ice boulders, sends lines of ice spikes through the ground,
## freezes everyone near it when angry, and once awake it never goes home while anyone is in the mountains.
var _spike_lines := []      # {from, dir, start, hit}
var _boulders := []         # {at, land, boom}
const SPIKE_SPEED := 14.0
const SPIKE_LEN := 26.0


func _second_head(inst: Node3D) -> void:
    var skel: Skeleton3D = null
    for s in inst.find_children("*", "Skeleton3D", true, false): skel = s
    var head2 := Node3D.new()
    var scale_k: float = inst.scale.x
    var bone := -1
    if skel:
        for b in skel.get_bone_count():
            var nm := skel.get_bone_name(b).to_lower()
            if nm.contains("head"): bone = b; break
        if bone == -1:
            for b in skel.get_bone_count():
                if skel.get_bone_name(b).to_lower().contains("neck") or skel.get_bone_name(b).to_lower().contains("spine"): bone = b
    var holder: Node3D = inst
    if skel and bone != -1:
        var att := BoneAttachment3D.new(); att.bone_idx = bone; skel.add_child(att); holder = att
    holder.add_child(head2)
    # sizes in metres; the holder is scaled with the model, so undo that
    head2.scale = Vector3.ONE / maxf(scale_k, 0.001)
    head2.position = Vector3(1.25, 0.15, 0.0) / maxf(scale_k, 0.001)
    head2.rotation = Vector3(0.0, 0.3, -0.35)
    var ice := StandardMaterial3D.new(); ice.albedo_color = Color(0.62, 0.8, 0.92); ice.metallic = 0.25; ice.roughness = 0.2
    var skull := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(1.1, 1.0, 1.0); skull.mesh = bm; skull.material_override = ice; head2.add_child(skull)
    var jaw := MeshInstance3D.new(); var jm := BoxMesh.new(); jm.size = Vector3(0.9, 0.3, 0.8); jaw.mesh = jm; jaw.material_override = ice; jaw.position = Vector3(0, -0.6, 0.12); head2.add_child(jaw)
    for side in [-1.0, 1.0]:
        var eye := MeshInstance3D.new(); var em := SphereMesh.new(); em.radius = 0.11; em.height = 0.22; eye.mesh = em
        var glow := StandardMaterial3D.new(); glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; glow.albedo_color = Color("#9ff0ff"); eye.material_override = glow
        eye.position = Vector3(side * 0.26, 0.1, 0.52); head2.add_child(eye)
        var horn := MeshInstance3D.new(); var hm := CylinderMesh.new(); hm.top_radius = 0.0; hm.bottom_radius = 0.16; hm.height = 0.8; horn.mesh = hm; horn.material_override = ice
        horn.position = Vector3(side * 0.42, 0.75, 0.0); horn.rotation.z = -side * 0.4; head2.add_child(horn)


func _ice_giant(f: Dictionary, st: Dictionary, ps: Dictionary, pid: int, d: float, target_pos: Vector3, delta: float, now: float) -> void:
    var sp: Dictionary = f.sp
    _update_ice(ps, delta, now)
    # only players up in the mountains count
    var up := {}
    for p2 in ps:
        if Island.snow_zone(ps[p2].x): up[p2] = ps[p2]
    if not f.awake:
        for p2 in up:
            if (up[p2] - f.origin).length() < 28.0:
                f.awake = true; st["awake"] = true
                st.max = Net.scaled_hp(int(sp.hp) + 90 * maxi(0, Net.players.size() - 1)); st.hp = st.max
                _play(f, "warn"); f.warn_until = now + 2.6; f.next_hit = now + 3.0
                f.next_throw = now + 4.0; f.next_spikes = now + 7.0; f.next_nova = now + 999.0
                Net.say("The ICE GIANT wakes, both heads roaring! It will hunt you anywhere in these mountains.")
                Net.boss_fx.rpc("nova", f.pos, Vector3.ZERO, 0.6)
                _sound(_gs(f, "roar"), f.pos)
                Net.set_state.rpc(Net.state)
                return
        _play(f, "idle")
        return
    if up.is_empty():
        # nobody left in the mountains: walk back and wait, healed
        if (f.pos - f.origin).length() > 1.0:
            _move(f, f.origin, sp.walk, delta); _play(f, "walk")
        else:
            f.awake = false; st["awake"] = false; st.hp = st.max; f.raged = false
            _play(f, "idle")
        return
    var near := _nearest(f, up)
    pid = near[0]; d = near[1]; target_pos = up[pid]
    var enraged: bool = st.hp < st.max * 0.5
    if enraged and not f.get("raged", false):
        f.raged = true; f.next_nova = now + 1.0
        Net.say("The Ice Giant's second head screams! The air freezes around it.")
    if enraged and now > f.get("next_nova", 0.0):
        f.next_nova = now + 11.0
        Net.boss_fx.rpc("nova", f.pos, Vector3.ZERO, 1.0)
        for p2 in up:
            var away: Vector3 = up[p2] - f.pos; away.y = 0
            if away.length() < 11.0:
                Net.strike(p2, 10); Net.chill(p2, 4.0)
                Net.push(p2, away.normalized() * 8.0 + Vector3(0, 3.0, 0))
        f.warn_until = now + 1.0
        return
    var head: Vector3 = f.pos + Vector3(0, 6.6, 0)
    # hurl a boulder of ice
    if now > f.get("next_throw", 0.0) and d > 6.0 and d < 60.0:
        f.next_throw = now + (2.4 if enraged else 3.6)
        var flight := 0.9 + d / 34.0
        var aim: Vector3 = target_pos + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
        _boulders.append({"at": aim, "land": now + flight, "boom": false})
        Net.boss_fx.rpc("iceball", head, aim, flight)
        _play(f, "attack"); f.warn_until = now + 0.6
        return
    # a line of ice spikes bursting out of the ground toward the target
    if now > f.get("next_spikes", 0.0) and d < 30.0:
        f.next_spikes = now + (6.0 if enraged else 8.5)
        var dir: Vector3 = target_pos - f.pos; dir.y = 0; dir = dir.normalized()
        var lines: Array = [0.0, -0.35, 0.35] if enraged else [0.0]
        for a in lines:
            var dd: Vector3 = dir.rotated(Vector3.UP, a)
            _spike_lines.append({"from": f.pos, "dir": dd, "start": now, "hit": {}})
            Net.boss_fx.rpc("spikes", f.pos, dd, SPIKE_LEN / SPIKE_SPEED)
        _play(f, "warn"); f.warn_until = now + 0.8
        return
    var fast: Dictionary = sp.duplicate(); fast.run = float(sp.run) * (1.3 if enraged else 1.0)
    _hunt(f, fast, target_pos, pid, delta, now)


func _update_ice(ps: Dictionary, _delta: float, now: float) -> void:
    for b in _boulders:
        if not b.boom and now >= b.land:
            b.boom = true
            for p2 in ps:
                var off: Vector3 = ps[p2] - b.at; off.y = 0
                if off.length() < (2.4 if b.get("plate", false) else 3.2):
                    if b.get("plate", false): Net.strike(p2, 9)
                    else: Net.strike(p2, 16); Net.chill(p2, 2.5)
    _boulders = _boulders.filter(func(b): return not b.boom)
    for l in _spike_lines:
        var reach: float = minf((now - l.start) * SPIKE_SPEED, SPIKE_LEN)
        for p2 in ps:
            if l.hit.has(p2): continue
            var off: Vector3 = ps[p2] - l.from; off.y = 0
            var along: float = off.dot(l.dir)
            var lateral: float = absf(off.dot(l.dir.rotated(Vector3.UP, PI / 2)))
            if along > 1.5 and along < reach and along > reach - 3.0 and lateral < 1.6:
                l.hit[p2] = true
                Net.strike(p2, 18)
                Net.push(p2, Vector3(0, 9.0, 0) + l.dir * 3.0)
    _spike_lines = _spike_lines.filter(func(l): return now - l.start < SPIKE_LEN / SPIKE_SPEED + 0.3)


# ------------------------------------------------------------------ the River Guardian (host)
var _waves := []          # tidal waves: {from, dir, start, hit: {}}
var _geysers := []        # {at, erupt, done}
const WAVE_SPEED := 10.0
const WAVE_LIFE := 2.6


func _river_guardian(f: Dictionary, st: Dictionary, ps: Dictionary, pid: int, d: float, target_pos: Vector3, delta: float, now: float) -> void:
    var sp: Dictionary = f.sp
    _update_water(ps, delta, now)
    if not f.awake:
        for p2 in ps:
            if (ps[p2] - f.origin).length() < 24.0:
                f.awake = true; st["awake"] = true
                st.max = Net.scaled_hp(int(sp.hp) + 70 * maxi(0, Net.players.size() - 1)); st.hp = st.max
                _play(f, "warn"); f.warn_until = now + 2.4; f.next_hit = now + 3.0
                f.next_wave = now + 4.0; f.next_geyser = now + 6.5; f.next_pool = now + 999.0
                Net.say("The RIVER GUARDIAN rises from the Great Bath! Jump its waves, and move when the ground bubbles.")
                Net.boss_fx.rpc("splash_big", f.pos, Vector3.ZERO, 1.0)
                _sound(_gs(f, "roar"), f.pos)
                Net.set_state.rpc(Net.state)
                return
        _play(f, "idle")
        return
    var enraged: bool = st.hp < st.max * 0.5
    if enraged and not f.get("raged", false):
        f.raged = true; f.next_pool = now
        Net.say("The River Guardian calls up a whirlpool! Swim against it, or be dragged under.")
    # the whirlpool drags everyone close toward it
    if f.get("pool_until", 0.0) > now:
        f.pool_tick = f.get("pool_tick", 0.0) - delta
        if f.pool_tick <= 0.0:
            f.pool_tick = 0.4
            for p2 in ps:
                var to_c: Vector3 = f.pos - ps[p2]; to_c.y = 0
                if to_c.length() < 17.0:
                    Net.push(p2, to_c.normalized().rotated(Vector3.UP, 0.6) * 4.5 + Vector3(0, 0.5, 0))
                    if to_c.length() < 4.5: Net.strike(p2, 3)
        _play(f, "idle")
        return
    if enraged and now > f.get("next_pool", 0.0):
        f.next_pool = now + 16.0; f.pool_until = now + 5.0
        Net.boss_fx.rpc("whirlpool", f.pos, Vector3.ZERO, 5.0)
        return
    if pid == -1:
        _move(f, f.origin, sp.walk, delta); _play(f, "walk")
        return
    # a tidal wave rolling out toward the target
    if now > f.get("next_wave", 0.0) and d < 30.0:
        f.next_wave = now + (5.0 if enraged else 7.0)
        var dir: Vector3 = target_pos - f.pos; dir.y = 0; dir = dir.normalized()
        _waves.append({"from": f.pos, "dir": dir, "start": now, "hit": {}})
        Net.boss_fx.rpc("wave", f.pos, dir, WAVE_LIFE)
        _play(f, "attack"); f.warn_until = now + 0.8
        return
    # geysers under everyone nearby
    if now > f.get("next_geyser", 0.0):
        f.next_geyser = now + (4.0 if enraged else 6.0)
        for p2 in ps:
            if (ps[p2] - f.pos).length() < 32.0:
                var at: Vector3 = ps[p2]
                _geysers.append({"at": at, "erupt": now + 1.3, "done": false})
                Net.boss_fx.rpc("geyser_warn", at, Vector3.ZERO, 1.3)
        return
    var fast: Dictionary = sp.duplicate(); fast.run = float(sp.run) * (1.3 if enraged else 1.0)
    _hunt(f, fast, target_pos, pid, delta, now)


func _update_water(ps: Dictionary, _delta: float, now: float) -> void:
    for w in _waves:
        var travelled: float = (now - w.start) * WAVE_SPEED
        for p2 in ps:
            if w.hit.has(p2): continue
            var off: Vector3 = ps[p2] - w.from; off.y = 0
            var along: float = off.dot(w.dir)
            var lateral: float = absf(off.dot(w.dir.rotated(Vector3.UP, PI / 2)))
            if absf(along - travelled) < 1.8 and lateral < 7.0 + travelled * 0.25 and ps[p2].y < Island.c4_ph(ps[p2].x) + 1.6:
                w.hit[p2] = true
                Net.strike(p2, 12)
                Net.push(p2, w.dir * 12.0 + Vector3(0, 4.0, 0))
    _waves = _waves.filter(func(w): return now - w.start < WAVE_LIFE)
    for g in _geysers:
        if not g.done and now >= g.erupt:
            g.done = true
            Net.boss_fx.rpc("geyser", g.at, Vector3.ZERO, 1.2)
            for p2 in ps:
                var off: Vector3 = ps[p2] - g.at; off.y = 0
                if off.length() < 2.3:
                    Net.strike(p2, 15)
                    Net.push(p2, Vector3(0, 11.0, 0))
    _geysers = _geysers.filter(func(g): return not g.done)


# ------------------------------------------------------------------ the Storm Guardian (host)
var _twisters := []       # whirlwinds: [{from, dir, start, life}] (moving in a straight line, so every screen agrees)


func _storm_guardian(f: Dictionary, st: Dictionary, ps: Dictionary, pid: int, d: float, target_pos: Vector3, delta: float, now: float) -> void:
    var sp: Dictionary = f.sp
    _update_twisters(ps, delta, now)
    var enraged: bool = st.hp < st.max * 0.5
    if enraged and not f.get("raged", false):
        # the storm breaks: a blast of wind throws everyone away from it
        f.raged = true
        Net.say("The Storm Guardian summons a storm! The wind is stronger now.")
        Net.boss_fx.rpc("storm", f.pos, Vector3.ZERO, 1.2)
        for p2 in ps:
            var away: Vector3 = ps[p2] - f.pos; away.y = 0
            if away.length() < 11.0:
                Net.strike(p2, 10)
                Net.push(p2, away.normalized() * 12.0 + Vector3(0, 5.5, 0))
        f.warn_until = now + 1.2
        return
    var near_origin := false
    for p2 in ps:
        if (ps[p2] - f.origin).length() < 30.0: near_origin = true
    if not near_origin:
        if (f.pos - f.origin).length() > 0.5:
            _move(f, f.origin, sp.walk, delta); _play(f, "walk")
        else:
            _play(f, "idle")
        return
    var fwd := Vector3(-sin(f.yaw), 0, -cos(f.yaw))
    # a gust it has been winding up lands now
    if f.get("gust_at", 0.0) > 0.0 and now >= f.gust_at:
        f.gust_at = 0.0
        Net.boss_fx.rpc("gust", f.pos, fwd, 0.9)
        _sound("g_storm_attack", f.pos)
        for p2 in ps:
            var to: Vector3 = ps[p2] - f.pos; to.y = 0
            if to.length() < 22.0 and fwd.angle_to(to.normalized()) < deg_to_rad(40.0):
                Net.strike(p2, 7)
                Net.push(p2, to.normalized() * (11.0 if enraged else 9.0) + Vector3(0, 4.5, 0))
        return
    if pid == -1: return
    var face := atan2(-(target_pos.x - f.pos.x), -(target_pos.z - f.pos.z))
    # winding up a gust: turn toward the target and roar
    if f.get("gust_at", 0.0) > 0.0:
        f.yaw = lerp_angle(f.yaw, face, clampf(delta * 4.0, 0, 1))
        return
    if d < 20.0 and now > f.get("next_gust", 0.0):
        f.next_gust = now + (4.0 if enraged else 6.0)
        f.gust_at = now + 0.8
        _play(f, "warn")
        Net.boss_fx.rpc("windup", f.pos, Vector3.ZERO, 0.8)
        return
    # whirlwinds that travel along the ground toward you
    if d > 5.0 and d < 42.0 and now > f.get("next_twister", 0.0):
        f.next_twister = now + (5.0 if enraged else 7.5)
        var dir: Vector3 = target_pos - f.pos; dir.y = 0; dir = dir.normalized()
        var spread: Array = [-0.45, 0.0, 0.45] if enraged else [0.0]
        for a in spread:
            var tw := {"from": f.pos + dir.rotated(Vector3.UP, a) * 2.0, "dir": dir.rotated(Vector3.UP, a), "start": now, "life": 9.0, "tick": 0.0}
            _twisters.append(tw)
            Net.boss_fx.rpc("twister", tw.from, tw.dir, tw.life)
        _play(f, "attack")
        f.warn_until = now + 0.7
        return
    var fast: Dictionary = sp.duplicate(); fast.run = float(sp.run) * (1.3 if enraged else 1.0)
    _hunt(f, fast, target_pos, pid, delta, now)


const TWISTER_SPEED := 4.2


func _update_twisters(ps: Dictionary, delta: float, now: float) -> void:
    for tw in _twisters:
        var at: Vector3 = tw.from + tw.dir * TWISTER_SPEED * (now - tw.start)
        tw.tick -= delta
        if tw.tick > 0.0: continue
        for p2 in ps:
            var off: Vector3 = ps[p2] - at; off.y = 0
            if off.length() < 2.4:
                tw.tick = 0.45
                Net.strike(p2, 5)
                # caught: spun around and flung up and sideways
                Net.push(p2, off.normalized().rotated(Vector3.UP, PI / 2) * 6.0 + Vector3(0, 6.5, 0))
    _twisters = _twisters.filter(func(t): return now - t.start < t.life)


# ------------------------------------------------------------------ the Fire Guardian (host)
var _burns := []          # burning ground: [{at, until}]
var _turret_nodes := []
var _burn_tick := 0.0


func _fire_guardian(f: Dictionary, st: Dictionary, ps: Dictionary, pid: int, d: float, target_pos: Vector3, delta: float, now: float) -> void:
    var sp: Dictionary = f.sp
    _update_burns(ps, delta, now)
    if not f.awake:
        for p2 in ps:
            if (ps[p2] - f.origin).length() < 22.0:
                f.awake = true
                st["awake"] = true
                st.max = Net.scaled_hp(int(sp.hp) + 60 * maxi(0, Net.players.size() - 1)); st.hp = st.max
                _play(f, "warn"); f.warn_until = now + 2.4; f.next_hit = now + 3.0
                f.next_breath = now + 4.5; f.next_ball = now + 3.5
                Net.say("The FIRE GUARDIAN awakens! Hide behind the pillars when it breathes fire.")
                _sound(_gs(f, "roar"), f.pos)
                Net.set_state.rpc(Net.state)
                return
        _play(f, "idle")
        return
    var enraged: bool = st.hp < st.max * 0.5
    if enraged and not f.get("raged", false):
        f.raged = true
        Net.say("The Fire Guardian erupts in flame! It is faster now.")
        Net.boss_fx.rpc("ring", f.pos, Vector3.ZERO, 1.0)
        for p2 in ps:
            if (ps[p2] - f.pos).length() < 7.5: Net.strike(p2, 12)
    var head: Vector3 = f.pos + Vector3(0, 4.6, 0)
    # breathing fire: a cone in front of it; pillars block it
    if f.get("breath_until", 0.0) > now:
        if pid != -1:
            f.yaw = lerp_angle(f.yaw, atan2(-(target_pos.x - f.pos.x), -(target_pos.z - f.pos.z)), clampf(delta * 1.4, 0, 1))
        f.breath_tick = f.get("breath_tick", 0.0) - delta
        if f.breath_tick <= 0.0:
            f.breath_tick = 0.25
            var fwd := Vector3(-sin(f.yaw), 0, -cos(f.yaw))
            for p2 in ps:
                var to: Vector3 = ps[p2] - f.pos; to.y = 0
                if to.length() < 18.0 and fwd.angle_to(to.normalized()) < deg_to_rad(32.0) and _clear(f, head, ps[p2] + Vector3(0, 1.2, 0)):
                    Net.strike(p2, 3)
        return
    # hurling fire at someone further away
    if pid != -1 and now > f.get("next_ball", 0.0) and d < 48.0:
        f.next_ball = now + (2.8 if enraged else 4.5)
        var aim: Vector3 = target_pos
        var flight := 1.0 + d / 40.0
        Net.boss_fx.rpc("fireball", head, aim, flight)
        _burns.append({"at": aim, "land": now + flight, "until": now + flight + 5.0, "boom": false})
        _play(f, "attack")
        return
    # starting a breath when you are at mid range
    if pid != -1 and d > 4.5 and d < 17.0 and now > f.get("next_breath", 0.0):
        f.breath_until = now + 2.3
        f.next_breath = now + (5.5 if enraged else 7.5)
        _play(f, "warn")
        Net.boss_fx.rpc("breath", f.pos, Vector3.ZERO, 2.3)
        return
    var fast: Dictionary = sp.duplicate(); fast.run = float(sp.run) * (1.35 if enraged else 1.0)
    var keep_home: bool = (f.pos - f.origin).length() > 21.0
    if keep_home or pid == -1:
        _move(f, f.origin, sp.walk, delta); _play(f, "walk")
    else:
        _hunt(f, fast, target_pos, pid, delta, now)


func _clear(f: Dictionary, from: Vector3, to: Vector3) -> bool:
    var q := PhysicsRayQueryParameters3D.create(from, to)
    q.exclude = [(f.body as StaticBody3D).get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    return hit.is_empty() or (hit.position as Vector3).distance_to(to) < 1.2


func _update_burns(ps: Dictionary, delta: float, now: float) -> void:
    _burn_tick -= delta
    var tick := _burn_tick <= 0.0
    if tick: _burn_tick = 0.5
    for b in _burns:
        if not b.boom and now >= b.land:
            b.boom = true
            for p2 in ps:
                if (ps[p2] - b.at).length() < 3.0: Net.strike(p2, 14)
        elif b.boom and tick:
            for p2 in ps:
                if (ps[p2] - b.at).length() < 2.2: Net.strike(p2, 4)
    _burns = _burns.filter(func(b): return b.until > now)


# ------------------------------------------------------------------ fire effects (everyone)
func play_fx(kind: String, a: Vector3, b: Vector3, t: float) -> void:
    match kind:
        "dragon_roar":
            Synth.play_at("g_dragon_roar", a, 9.0, 1.0, 30.0)
            _dust_ring(a, 8.0)
        "dragon_breath":
            # b.x: wind-up while it draws breath, b.y: how long the fire pours out
            var df: Dictionary = foes.get("csdragon", {})
            if df.is_empty() or not df.model.has_meta("mouth"): return
            var mouth: Node3D = df.model.get_meta("mouth")
            Synth.play_at("g_dragon_attack", a, 6.0, 0.8, 24.0)
            get_tree().create_timer(b.x).timeout.connect(func():
                if not is_instance_valid(mouth): return
                var jet := _flames(200, 0.95, Vector3(0, -0.15, -1), 13.0, 28.0, 2.2); jet.local_coords = false; mouth.add_child(jet)
                var core := _flames(80, 0.5, Vector3(0, -0.1, -1), 6.0, 32.0, 1.2); core.local_coords = false; core.color_ramp.set_color(0, Color("#fff4c0")); mouth.add_child(core)
                var l := OmniLight3D.new(); l.light_color = Color("#ff7a1a"); l.light_energy = 6.0; l.omni_range = 26.0; l.position = Vector3(0, -2, -10); mouth.add_child(l)
                Synth.play_at("fire_breath", mouth.global_position, 8.0, 1.0, 26.0)
                get_tree().create_timer(b.y).timeout.connect(func():
                    if is_instance_valid(jet): jet.emitting = false; core.emitting = false; l.queue_free()
                    get_tree().create_timer(1.2).timeout.connect(func(): if is_instance_valid(jet): jet.queue_free(); core.queue_free())))
        "dragon_land":
            Synth.play_at("g_dragon_step", a, 10.0, 0.7, 30.0); Synth.play_at("slam", a, 8.0, 0.6, 24.0)
            _dust_ring(a, 10.0)
            var ring := _wind_particles(160, 0.9); ring.one_shot = true; ring.explosiveness = 0.95
            ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; ring.emission_ring_axis = Vector3.UP; ring.emission_ring_radius = 3.0; ring.emission_ring_inner_radius = 2.0; ring.emission_ring_height = 0.3
            ring.radial_accel_min = 24.0; ring.radial_accel_max = 30.0; ring.gravity = Vector3.ZERO; (ring.color_ramp as Gradient).set_color(1, Color(0.75, 0.6, 0.45, 0.8))
            add_child(ring); ring.global_position = a + Vector3(0, 0.3, 0)
            get_tree().create_timer(1.6).timeout.connect(ring.queue_free)
        "dragon_tail":
            Synth.play_at("g_dragon_attack", a, 5.0, 1.25, 20.0); Synth.play_at("axe", a, 6.0, 0.4, 16.0)
        "dragon_takeoff":
            Synth.play_at("wing", a, 9.0, 0.8, 26.0); Synth.play_at("g_dragon_roar", a, 6.0, 1.1, 30.0)
            _dust_ring(a, 12.0)
        "breath":
            var boss: Dictionary = foes.get("c3fireboss", {})
            if boss.is_empty(): return
            var cone := _flames(110, 0.85, Vector3(0, 0, -1), 14.0, 21.0, 1.5)
            cone.position = Vector3(0, 4.5, -1.2); boss.node.add_child(cone)
            var l := OmniLight3D.new(); l.light_color = Color("#ff7a1a"); l.light_energy = 2.0; l.omni_range = 16.0; l.position = Vector3(0, 3.0, -8.0); boss.node.add_child(l)
            Synth.play_at("g_fire_attack", boss.node.position, 5.0, 0.8)
            get_tree().create_timer(t).timeout.connect(func(): cone.emitting = false; l.queue_free())
            get_tree().create_timer(t + 1.0).timeout.connect(cone.queue_free)
        "fireball":
            var ball := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.45; sm.height = 0.9; ball.mesh = sm
            var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color("#ffd27a"); ball.material_override = m
            var l := OmniLight3D.new(); l.light_color = Color("#ff8a2a"); l.light_energy = 3.0; l.omni_range = 9.0; ball.add_child(l)
            var trail := _flames(30, 0.5, Vector3.UP, 30.0, 1.0, 0.6); trail.local_coords = false; ball.add_child(trail)
            add_child(ball); ball.global_position = a
            Synth.play_at("growl", a, 0.0, 1.6)
            var tw := create_tween()
            tw.tween_method(func(u: float): ball.global_position = a.lerp(b, u) + Vector3(0, sin(u * PI) * (3.0 + a.distance_to(b) * 0.15), 0), 0.0, 1.0, t)
            tw.tween_callback(func():
                ball.queue_free()
                _explode(b))
            # the ground keeps burning for a while where it lands
            get_tree().create_timer(t).timeout.connect(func(): _burn_patch(b, 5.0))
        "windup":
            Synth.play_at("g_storm_roar", a, 3.0, 1.15)
        "iceball":
            var ball := MeshInstance3D.new(); var sm2 := SphereMesh.new(); sm2.radius = 0.8; sm2.height = 1.4; sm2.radial_segments = 8; sm2.rings = 4; ball.mesh = sm2
            var im := StandardMaterial3D.new(); im.albedo_color = Color(0.75, 0.9, 1.0); im.metallic = 0.3; im.roughness = 0.15
            im.emission_enabled = true; im.emission = Color("#5fb8e0"); im.emission_energy_multiplier = 0.6; ball.material_override = im
            var trail := _wind_particles(30, 0.5); (trail.color_ramp as Gradient).set_color(1, Color(0.85, 0.95, 1.0, 0.8)); trail.local_coords = false; ball.add_child(trail)
            add_child(ball); ball.global_position = a
            Synth.play_at("growl", a, 2.0, 0.7)
            var tw := create_tween()
            tw.tween_method(func(u: float):
                ball.global_position = a.lerp(b, u) + Vector3(0, sin(u * PI) * (4.0 + a.distance_to(b) * 0.18), 0)
                ball.rotation = Vector3(u * 9.0, u * 5.0, 0), 0.0, 1.0, t)
            tw.tween_callback(func():
                ball.queue_free()
                var burst := _wind_particles(80, 0.9); burst.one_shot = true; burst.explosiveness = 0.9
                (burst.color_ramp as Gradient).set_color(1, Color(0.85, 0.95, 1.0, 0.9))
                burst.direction = Vector3.UP; burst.spread = 80.0; burst.initial_velocity_min = 4.0; burst.initial_velocity_max = 8.0; burst.gravity = Vector3(0, -12, 0); burst.scale_amount_max = 2.0
                add_child(burst); burst.global_position = b
                for k in 5:
                    var shard := MeshInstance3D.new(); var pm := PrismMesh.new(); pm.size = Vector3(0.5, 1.2, 0.5); shard.mesh = pm; shard.material_override = im
                    add_child(shard); shard.global_position = b + Vector3(randf_range(-1.5, 1.5), 0.4, randf_range(-1.5, 1.5)); shard.rotation = Vector3(randf_range(-0.5, 0.5), randf() * TAU, randf_range(-0.5, 0.5))
                    get_tree().create_timer(4.0).timeout.connect(shard.queue_free)
                Synth.play_at("slam", b, 3.0, 1.4)
                get_tree().create_timer(1.5).timeout.connect(burst.queue_free))
        "plate":
            var plate := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.42; pm.bottom_radius = 0.3; pm.height = 0.07; plate.mesh = pm
            var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color(0.96, 0.95, 0.9); pmat.emission_enabled = true; pmat.emission = Color("#8fb8ff"); pmat.emission_energy_multiplier = 0.5
            plate.material_override = pmat; add_child(plate); plate.global_position = a
            Synth.play_at("click", a, 2.0, 1.6)
            var tw3 := create_tween()
            tw3.tween_method(func(u: float):
                plate.global_position = a.lerp(b, u) + Vector3(0, sin(u * PI) * 3.0, 0)
                plate.rotation = Vector3(0.3, u * 30.0, 0), 0.0, 1.0, t)
            tw3.tween_callback(func():
                plate.queue_free()
                var bits := _wind_particles(30, 0.6); bits.one_shot = true; bits.explosiveness = 0.95; bits.direction = Vector3.UP; bits.spread = 80.0
                bits.initial_velocity_min = 2.0; bits.initial_velocity_max = 4.0; bits.gravity = Vector3(0, -9, 0)
                add_child(bits); bits.global_position = b + Vector3(0, 0.2, 0)
                Synth.play_at("chest", b, 2.0, 2.2)
                get_tree().create_timer(1.2).timeout.connect(bits.queue_free))
        "boo":
            Synth.play_at("g_ghost_attack", a, 8.0, 1.25)
            var label := Label3D.new(); label.text = "BOO!"; label.font_size = 160; label.outline_size = 24; label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
            label.modulate = Color("#e8f0ff"); label.outline_modulate = Color(0.2, 0.1, 0.4); add_child(label); label.global_position = a + Vector3(0, 8.5, 0)
            var bt := create_tween(); bt.tween_property(label, "scale", Vector3.ONE * 1.6, 0.8); bt.parallel().tween_property(label, "modulate:a", 0.0, 0.9); bt.tween_callback(label.queue_free)
        "vanish":
            var puff := _wind_particles(80, 1.0); puff.one_shot = true; puff.explosiveness = 0.9
            puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; puff.emission_sphere_radius = 2.5; puff.scale_amount_max = 2.0
            add_child(puff); puff.global_position = a + Vector3(0, 3, 0)
            Synth.play_at("g_ghost_roar", a, 2.0, 1.0)      # giggles as it fades away
            get_tree().create_timer(1.6).timeout.connect(puff.queue_free)
        "spikes":
            var im2 := StandardMaterial3D.new(); im2.albedo_color = Color(0.72, 0.88, 1.0); im2.metallic = 0.3; im2.roughness = 0.15
            im2.emission_enabled = true; im2.emission = Color("#4fb0e0"); im2.emission_energy_multiplier = 0.4
            var count := int(SPIKE_LEN / 1.6)
            for k in count:
                var dist := 2.0 + k * 1.6
                var at: Vector3 = a + b * dist
                at.y = ground(at.x, -at.z)
                get_tree().create_timer(dist / SPIKE_SPEED).timeout.connect(func():
                    var spike := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.0; cm.bottom_radius = randf_range(0.35, 0.6); cm.height = randf_range(1.8, 3.0); cm.radial_segments = 5
                    spike.mesh = cm; spike.material_override = im2; add_child(spike)
                    spike.global_position = at + Vector3(randf_range(-0.4, 0.4), -1.5, randf_range(-0.4, 0.4)); spike.rotation = Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))
                    var up := create_tween(); up.tween_property(spike, "global_position:y", at.y + cm.height * 0.45, 0.12)
                    up.tween_interval(1.6); up.tween_property(spike, "global_position:y", at.y - 2.0, 0.6); up.tween_callback(spike.queue_free)
                    if k % 3 == 0: Synth.play_at("slam", at, -4.0, 1.8))
        "nova":
            var nv := _wind_particles(240, 1.0); nv.one_shot = true; nv.explosiveness = 0.95
            (nv.color_ramp as Gradient).set_color(1, Color(0.8, 0.95, 1.0, 0.9))
            nv.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; nv.emission_ring_axis = Vector3.UP; nv.emission_ring_radius = 2.0; nv.emission_ring_inner_radius = 1.0; nv.emission_ring_height = 1.0
            nv.radial_accel_min = 20.0; nv.radial_accel_max = 28.0; nv.gravity = Vector3.ZERO; nv.scale_amount_max = 2.4
            add_child(nv); nv.global_position = a + Vector3(0, 1.0, 0)
            var cold := OmniLight3D.new(); cold.light_color = Color("#bfeeff"); cold.light_energy = 5.0; cold.omni_range = 14.0; add_child(cold); cold.global_position = a + Vector3(0, 2, 0)
            var fade := create_tween(); fade.tween_property(cold, "light_energy", 0.0, 1.0); fade.tween_callback(cold.queue_free)
            Synth.play_at("g_ice_roar", a, 5.0, 1.0)
            get_tree().create_timer(2.0).timeout.connect(nv.queue_free)
        "wave":
            # a curling wall of water rolling across the courtyard
            var wv := Node3D.new(); add_child(wv); wv.global_position = a + Vector3(0, 0.2, 0)
            wv.rotation.y = atan2(-b.x, -b.z)
            var sheet := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(14.0, 1.6, 0.8); sheet.mesh = sm
            var wmat := StandardMaterial3D.new(); wmat.albedo_color = Color(0.35, 0.65, 0.8, 0.7); wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            wmat.roughness = 0.1; wmat.metallic_specular = 0.9; sheet.material_override = wmat; sheet.position.y = 0.8; wv.add_child(sheet)
            var foam := _wind_particles(90, 0.6); (foam.color_ramp as Gradient).set_color(1, Color(0.9, 0.97, 1.0, 0.9))
            foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; foam.emission_box_extents = Vector3(7.0, 0.2, 0.3); foam.position.y = 1.6
            foam.initial_velocity_min = 1.0; foam.initial_velocity_max = 2.5; foam.gravity = Vector3(0, -6.0, 0); foam.scale_amount_max = 1.4; wv.add_child(foam)
            Synth.play_at("surf", a, 6.0, 1.2)
            var mv := create_tween()
            mv.tween_method(func(u: float):
                var p: Vector3 = a + b * WAVE_SPEED * t * u
                wv.global_position = Vector3(p.x, Island.c4_ph(p.x) + 0.1, p.z)
                wv.scale = Vector3(1.0 + u * 0.6, 1.0 - u * 0.4, 1.0), 0.0, 1.0, t)
            mv.tween_callback(wv.queue_free)
        "geyser_warn":
            var ring := _wind_particles(40, 0.6); (ring.color_ramp as Gradient).set_color(1, Color(0.7, 0.9, 1.0, 0.9))
            ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; ring.emission_ring_axis = Vector3.UP; ring.emission_ring_radius = 2.2; ring.emission_ring_inner_radius = 1.8; ring.emission_ring_height = 0.1
            ring.initial_velocity_min = 0.2; ring.initial_velocity_max = 0.8; ring.gravity = Vector3.ZERO
            add_child(ring); ring.global_position = a + Vector3(0, 0.1, 0)
            Synth.play_at("gulp", a, 0.0, 0.6)
            get_tree().create_timer(t).timeout.connect(ring.queue_free)
        "geyser":
            var jet := _wind_particles(140, 1.2); jet.one_shot = true; jet.explosiveness = 0.7
            (jet.color_ramp as Gradient).set_color(1, Color(0.75, 0.92, 1.0, 0.9))
            jet.direction = Vector3.UP; jet.spread = 8.0; jet.initial_velocity_min = 9.0; jet.initial_velocity_max = 14.0; jet.gravity = Vector3(0, -12.0, 0)
            jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; jet.emission_sphere_radius = 0.8; jet.scale_amount_min = 0.8; jet.scale_amount_max = 1.8
            add_child(jet); jet.global_position = a
            Synth.play_at("splash", a, 4.0, 0.7)
            get_tree().create_timer(2.0).timeout.connect(jet.queue_free)
        "whirlpool", "splash_big":
            var wp := _wind_particles(220, 1.4); (wp.color_ramp as Gradient).set_color(1, Color(0.55, 0.8, 0.95, 0.85))
            wp.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; wp.emission_ring_axis = Vector3.UP; wp.emission_ring_radius = 9.0 if kind == "whirlpool" else 4.0
            wp.emission_ring_inner_radius = 1.0; wp.emission_ring_height = 0.2; wp.orbit_velocity_min = 0.6; wp.orbit_velocity_max = 1.0
            wp.radial_accel_min = -4.0 if kind == "whirlpool" else 6.0; wp.radial_accel_max = -2.0 if kind == "whirlpool" else 10.0
            wp.initial_velocity_min = 0.5; wp.initial_velocity_max = 1.5 if kind == "whirlpool" else 6.0; wp.gravity = Vector3.ZERO if kind == "whirlpool" else Vector3(0, -6, 0)
            wp.direction = Vector3.UP; wp.scale_amount_max = 1.8
            add_child(wp); wp.global_position = a + Vector3(0, 0.3, 0)
            Synth.play_at("surf", a, 8.0, 0.6)
            get_tree().create_timer(t).timeout.connect(func(): wp.emitting = false)
            get_tree().create_timer(t + 1.6).timeout.connect(wp.queue_free)
        "heal", "still", "camo", "supply":
            var col: Color = {"heal": Color("#7dff8a"), "still": Color("#9fd8ff"), "camo": Color("#6f9a4a"), "supply": Color("#ffd27a")}[kind]
            var radius: float = {"heal": 9.0, "still": 14.0, "camo": 1.2, "supply": 10.0}[kind]
            var ring := CPUParticles3D.new(); ring.one_shot = true; ring.explosiveness = 0.8; ring.amount = 120; ring.lifetime = 1.4
            ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; ring.emission_ring_axis = Vector3.UP
            ring.emission_ring_radius = radius; ring.emission_ring_inner_radius = radius * 0.9; ring.emission_ring_height = 0.2
            ring.direction = Vector3.UP; ring.spread = 10.0; ring.initial_velocity_min = 1.0; ring.initial_velocity_max = 2.5; ring.gravity = Vector3.ZERO
            var q := QuadMesh.new(); q.size = Vector2(0.35, 0.35)
            var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(col, 0.85); q.material = m; ring.mesh = q
            add_child(ring); ring.global_position = a + Vector3(0, 0.2, 0)
            var l := OmniLight3D.new(); l.light_color = col; l.light_energy = 2.0; l.omni_range = radius + 2.0; add_child(l); l.global_position = a + Vector3(0, 1.5, 0)
            var tw := create_tween(); tw.tween_property(l, "light_energy", 0.0, 1.4); tw.tween_callback(l.queue_free)
            Synth.play_at("chime" if kind != "camo" else "pickup", a, -2.0, 1.0)
            get_tree().create_timer(2.0).timeout.connect(ring.queue_free)
            if kind == "supply":
                var crate := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.8, 0.5, 0.6); crate.mesh = bm
                var cm := StandardMaterial3D.new(); cm.albedo_color = Color("#8a6a3e"); crate.material_override = cm
                add_child(crate); crate.global_position = a + Vector3(0, 6.0, 0)
                var fall := create_tween(); fall.tween_property(crate, "global_position", a + Vector3(0, 0.25, 0), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
                get_tree().create_timer(8.0).timeout.connect(crate.queue_free)
            if kind == "still":
                for id in foes:
                    var f: Dictionary = foes[id]
                    if (f.node.position - a).length() < 14.0 and not f.sp.kind in ["prey", "neutral"]:
                        var ice := _wind_particles(30, 1.0); (ice.color_ramp as Gradient).set_color(1, Color(0.6, 0.85, 1.0, 0.8))
                        ice.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; ice.emission_sphere_radius = 1.0; ice.position.y = 1.0
                        f.node.add_child(ice)
                        get_tree().create_timer(t).timeout.connect(ice.queue_free)
        "turret":
            var tur := Node3D.new(); add_child(tur); tur.global_position = a
            var legs := MeshInstance3D.new(); var lc := CylinderMesh.new(); lc.top_radius = 0.08; lc.bottom_radius = 0.35; lc.height = 0.9; legs.mesh = lc
            var metal := StandardMaterial3D.new(); metal.albedo_color = Color("#4a4f55"); metal.metallic = 0.6; metal.roughness = 0.4; legs.material_override = metal
            legs.position.y = 0.45; tur.add_child(legs)
            var head := MeshInstance3D.new(); var hb := BoxMesh.new(); hb.size = Vector3(0.35, 0.3, 0.7); head.mesh = hb; head.material_override = metal; head.position.y = 1.05; tur.add_child(head)
            var lamp := OmniLight3D.new(); lamp.light_color = Color("#ffcf6a"); lamp.light_energy = 0.8; lamp.omni_range = 3.0; lamp.position.y = 1.3; tur.add_child(lamp)
            tur.set_meta("head", head)
            _turret_nodes.append(tur)
            Synth.play_at("chest", a, 0.0, 0.7)
            get_tree().create_timer(t).timeout.connect(func(): _turret_nodes.erase(tur); tur.queue_free())
        "turret_shot":
            for tur in _turret_nodes:
                if is_instance_valid(tur) and tur.global_position.distance_to(a) < 2.0:
                    (tur.get_meta("head") as Node3D).look_at(b, Vector3.UP)
            world.tracer(a, b, Color("#ffd27a"))
            Synth.play_at("pistol", a, -8.0, 1.3)
        "gust":
            var g := _wind_particles(120, 0.9); g.one_shot = true; g.explosiveness = 0.85
            g.direction = b; g.spread = 38.0; g.initial_velocity_min = 20.0; g.initial_velocity_max = 28.0; g.gravity = Vector3.ZERO; g.amount = 180
            g.scale_amount_min = 1.0; g.scale_amount_max = 2.2; g.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; g.emission_sphere_radius = 1.0
            add_child(g); g.global_position = a + Vector3(0, 2.0, 0) + b * 1.5
            Synth.play_at("surf", a, 6.0, 1.6)
            get_tree().create_timer(2.0).timeout.connect(g.queue_free)
        "storm":
            var s := _wind_particles(260, 1.2); s.one_shot = true; s.explosiveness = 0.9
            s.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; s.emission_ring_axis = Vector3.UP; s.emission_ring_radius = 2.5; s.emission_ring_inner_radius = 1.5; s.emission_ring_height = 2.0
            s.radial_accel_min = 18.0; s.radial_accel_max = 26.0; s.orbit_velocity_min = 0.4; s.orbit_velocity_max = 0.7; s.scale_amount_max = 2.5
            add_child(s); s.global_position = a + Vector3(0, 1.0, 0)
            Synth.play_at("g_storm_roar", a, 5.0, 0.95)
            get_tree().create_timer(2.5).timeout.connect(s.queue_free)
        "twister":
            var tw := _twister_node(); add_child(tw); tw.global_position = a
            Synth.play_at("surf", a, 0.0, 2.2)
            var end: Vector3 = a + b * TWISTER_SPEED * t
            var mv := create_tween()
            mv.tween_method(func(u: float):
                var p: Vector3 = a.lerp(end, u)
                var fy: float = p.y if Island.cave_zone(p.x) else ground(p.x, -p.z)
                tw.global_position = Vector3(p.x, fy, p.z), 0.0, 1.0, t)
            mv.tween_callback(func():
                for c in tw.get_children():
                    if c is CPUParticles3D: c.emitting = false
                get_tree().create_timer(1.6).timeout.connect(tw.queue_free))
        "ring":
            var ring := _flames(140, 0.8, Vector3.UP, 15.0, 3.0, 1.3)
            ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; ring.emission_ring_radius = 6.0; ring.emission_ring_inner_radius = 5.0
            ring.emission_ring_height = 0.2; ring.emission_ring_axis = Vector3.UP; ring.one_shot = true
            add_child(ring); ring.global_position = a + Vector3(0, 0.3, 0)
            Synth.play_at("slam", a, 6.0, 0.7)
            get_tree().create_timer(2.0).timeout.connect(ring.queue_free)


## A ring of dust and grit thrown out across the floor.
func _dust_ring(at: Vector3, radius: float) -> void:
    var p := _wind_particles(120, 1.3); p.one_shot = true; p.explosiveness = 0.9
    p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; p.emission_ring_axis = Vector3.UP; p.emission_ring_radius = radius * 0.4; p.emission_ring_inner_radius = 1.0; p.emission_ring_height = 0.2
    p.radial_accel_min = 8.0; p.radial_accel_max = 14.0; p.gravity = Vector3(0, -1.0, 0); p.scale_amount_max = 2.6
    (p.color_ramp as Gradient).set_color(0, Color(0.6, 0.5, 0.4, 0.7)); (p.color_ramp as Gradient).set_color(1, Color(0.5, 0.42, 0.35, 0.0))
    add_child(p); p.global_position = at + Vector3(0, 0.3, 0)
    get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func _wind_particles(amount: int, life: float) -> CPUParticles3D:
    var p := CPUParticles3D.new(); p.amount = amount; p.lifetime = life
    p.direction = Vector3.UP; p.spread = 30.0; p.initial_velocity_min = 0.3; p.initial_velocity_max = 1.0; p.gravity = Vector3(0, 0.6, 0)
    p.scale_amount_min = 0.25; p.scale_amount_max = 0.7
    var q := QuadMesh.new(); q.size = Vector2(0.5, 0.18)
    var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; q.material = m; p.mesh = q
    var g := Gradient.new(); g.set_color(0, Color(0.85, 0.95, 1.0, 0.0)); g.add_point(0.3, Color(0.82, 0.92, 1.0, 0.8)); g.set_color(2, Color(0.72, 0.66, 0.55, 0.0)); p.color_ramp = g
    return p


func _twister_node() -> Node3D:
    var root := Node3D.new()
    var funnel := _wind_particles(160, 1.4)
    funnel.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; funnel.emission_ring_axis = Vector3.UP
    funnel.emission_ring_radius = 0.6; funnel.emission_ring_inner_radius = 0.2; funnel.emission_ring_height = 0.2
    funnel.initial_velocity_min = 3.0; funnel.initial_velocity_max = 4.5; funnel.spread = 8.0; funnel.gravity = Vector3.ZERO
    funnel.orbit_velocity_min = 1.2; funnel.orbit_velocity_max = 1.8; funnel.radial_accel_min = 1.6; funnel.radial_accel_max = 2.2
    funnel.scale_amount_min = 0.6; funnel.scale_amount_max = 1.4
    root.add_child(funnel)
    var dust := _wind_particles(40, 1.0)
    dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; dust.emission_sphere_radius = 1.4; dust.scale_amount_max = 1.6
    (dust.color_ramp as Gradient).set_color(1, Color(0.65, 0.55, 0.42, 0.6)); root.add_child(dust)
    return root


func _flames(amount: int, life: float, dir: Vector3, spread: float, speed: float, size: float) -> CPUParticles3D:
    var p := CPUParticles3D.new(); p.amount = amount; p.lifetime = life; p.direction = dir; p.spread = spread
    p.initial_velocity_min = speed * 0.6; p.initial_velocity_max = speed; p.gravity = Vector3(0, 2.0, 0)
    p.scale_amount_min = size * 0.5; p.scale_amount_max = size
    var q := QuadMesh.new(); q.size = Vector2(0.7, 0.7)
    var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; m.albedo_texture = _soft_puff(); m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
    q.material = m; p.mesh = q
    var g := Gradient.new(); g.set_color(0, Color(1.0, 0.8, 0.3, 0.85)); g.add_point(0.4, Color(0.95, 0.35, 0.05, 0.6)); g.set_color(2, Color(0.25, 0.05, 0.0, 0.0)); p.color_ramp = g
    return p


## A soft round blob, so fire and smoke particles are puffs instead of squares.
var _puff_tex: Texture2D
func _soft_puff() -> Texture2D:
    if _puff_tex: return _puff_tex
    var gt := GradientTexture2D.new(); gt.width = 64; gt.height = 64; gt.fill = GradientTexture2D.FILL_RADIAL
    gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(0.5, 0.0)
    var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.add_point(0.45, Color(1, 1, 1, 0.55)); g.set_color(2, Color(1, 1, 1, 0)); gt.gradient = g
    _puff_tex = gt
    return gt


func _explode(at: Vector3) -> void:
    var p := _flames(60, 0.7, Vector3.UP, 80.0, 7.0, 1.4); p.one_shot = true; p.explosiveness = 0.95
    add_child(p); p.global_position = at
    var l := OmniLight3D.new(); l.light_color = Color("#ff8a2a"); l.light_energy = 6.0; l.omni_range = 10.0; add_child(l); l.global_position = at + Vector3(0, 1, 0)
    Synth.play_at("slam", at, 3.0, 1.2)
    var tw := create_tween(); tw.tween_property(l, "light_energy", 0.0, 0.6); tw.tween_callback(l.queue_free)
    get_tree().create_timer(1.5).timeout.connect(p.queue_free)


func _burn_patch(at: Vector3, t: float) -> void:
    var p := _flames(40, 0.9, Vector3.UP, 15.0, 1.5, 0.9)
    p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = 1.6
    add_child(p); p.global_position = at + Vector3(0, 0.2, 0)
    var l := OmniLight3D.new(); l.light_color = Color("#ff6a1a"); l.light_energy = 2.0; l.omni_range = 5.0; p.add_child(l)
    get_tree().create_timer(t).timeout.connect(func(): p.emitting = false; l.queue_free())
    get_tree().create_timer(t + 1.0).timeout.connect(p.queue_free)


func _wander(f: Dictionary, delta: float) -> void:
    f.timer -= delta
    if f.mode == "walk":
        if f.timer <= 0.0 or not _move(f, f.goal, f.sp.walk, delta) or (f.goal - f.pos).length() < 0.4:
            f.mode = "idle"; f.timer = _rng.randf_range(2.5, 7.0)
            _play(f, "eat" if f.sp.kind in ["prey", "neutral"] and _rng.randf() < 0.5 else "idle")
        else:
            _play(f, "walk")
    else:
        if f.anim not in ["idle", "eat"]: _play(f, "idle")
        if f.timer <= 0.0:
            var r: float = 6.0 if f.sp.kind != "boss" else 2.0
            f.goal = f.origin + Vector3(_rng.randf_range(-r, r), 0, _rng.randf_range(-r, r))
            f.mode = "walk"; f.timer = 8.0


func _hunt(f: Dictionary, sp: Dictionary, target_pos: Vector3, pid: int, delta: float, now: float) -> void:
    var d: Vector3 = target_pos - f.pos; d.y = 0
    var dist: float = d.length()
    if dist > sp.reach * 0.85:
        var goal := target_pos
        # pack wolves fan out and come at you from different sides, then close in together
        if f.has("pack") and dist > 3.2:
            var around: float = f.get("flank", 0.0)
            var away: Vector3 = f.pos - target_pos; away.y = 0
            var ring: Vector3 = away.normalized().rotated(Vector3.UP, around * clampf((dist - 3.2) / 6.0, 0.0, 1.0)) * 2.6
            goal = target_pos + ring
        if _move(f, goal, sp.run, delta):
            _play(f, "run")
        else:
            _play(f, "idle")
    else:
        f.yaw = lerp_angle(f.yaw, atan2(-d.x, -d.z), clampf(delta * 8.0, 0, 1))
        if now > f.next_hit:
            f.next_hit = now + sp.rate
            f.windup = 0.75 if (f.species.begins_with("guardian") or f.species in ["fireboss", "riverboss", "icegiant", "phantom", "dragon"]) else 0.35
            f.strike_target = pid
            _play(f, "attack")
            _sound(_attack_sound(f), f.pos)
        elif f.anim != "attack" or not (f.has("player") and f.player.is_playing()):
            _play(f, "idle")


func _land_blow(f: Dictionary, ps: Dictionary) -> void:
    var sp: Dictionary = f.sp
    if f.species.begins_with("guardian") or f.species in ["fireboss", "riverboss", "icegiant", "phantom", "dragon"]:
        # The slam hits everyone close to the fists
        var impact: Vector3 = f.pos + Vector3(-sin(f.yaw), 0, -cos(f.yaw)) * 1.8
        _sound("slam", impact)
        for pid in ps:
            if (ps[pid] - impact).length() < 2.6:
                Net.strike(pid, sp.dmg)
        Net.quake.rpc(impact)
        return
    var pid: int = f.get("strike_target", -1)
    if ps.has(pid) and (ps[pid] - f.pos).length() < sp.reach + 0.6:
        Net.strike(pid, sp.dmg)


## Each giant has its own voice: footsteps, attack, roar, hurt grunt and death.
const GIANT_VOICE := {"guardian": "stone", "guardian2": "storm", "fireboss": "fire", "icegiant": "ice", "phantom": "ghost", "riverboss": "river", "dragon": "dragon"}
const GIANT_STRIDE := {"guardian": 3.0, "guardian2": 3.2, "fireboss": 3.4, "icegiant": 4.0, "phantom": 6.0, "riverboss": 3.4, "dragon": 3.6}


func _gs(f: Dictionary, what: String) -> String:
    return "g_%s_%s" % [GIANT_VOICE.get(f.species, "stone"), what]


func _warn_sound(species: String) -> String:
    match species:
        "phantomhound": return "g_ghost_hurt"
        "armourknight": return "rattle"
        "lion": return "roar_lion"
        "tiger": return "roar_tiger"
        "wolf", "frostwolf", "jackal": return "growl"
    return "roar"


func _attack_sound(f: Dictionary) -> String:
    if GIANT_VOICE.has(f.species): return _gs(f, "attack")
    if f.species == "lion": return "snarl_lion"
    if f.species == "armourknight": return "sword"
    if f.species == "phantomhound": return "g_ghost_attack"
    if f.species == "tiger": return "snarl_tiger"
    return "growl" if f.sp.kind == "predator" else "axe"


func _giant_steps(f: Dictionary, before: Vector3, after: Vector3) -> void:
    var moved := Vector2(after.x - before.x, after.z - before.z).length()
    if moved > 4.0: return      # a jump back to its post, not a step
    f["stride_acc"] = f.get("stride_acc", 0.0) + moved
    var stride: float = GIANT_STRIDE.get(f.species, 3.2)
    if f.stride_acc >= stride:
        f.stride_acc = 0.0
        var st: Dictionary = Net.state.get("foes", {}).get(f.id, {})
        if not st.get("alive", true): return
        var quiet := -8.0 if f.species == "phantom" else 1.0
        Synth.play_at(_gs(f, "step"), after, quiet, randf_range(0.9, 1.08))


func _sound(name: String, at: Vector3) -> void:
    if multiplayer.multiplayer_peer:
        Net.flash_sound.rpc(name, at)
    else:
        Synth.play_at(name, at, 3.0)


# ------------------------------------------------------------------ everyone: show what the host says
func _on_poses(poses: Dictionary) -> void:
    if Net.is_host():
        return
    for id in poses:
        if not foes.has(id): continue
        var f: Dictionary = foes[id]
        var v: Array = poses[id]
        var np := Vector3(v[0], v[1], v[2])
        if (np - f.target_pos).length() > 8.0:
            f.node.position = np
        f.target_pos = np; f.target_yaw = v[3]
        var code := int(v[4])
        if code >= 0 and ANIM_CODES[code] != f.anim and ANIM_CODES[code] != "dead":
            _play(f, ANIM_CODES[code])


func _apply_state() -> void:
    if not Net.peaceful() and foes.is_empty() and Net.state.get("foes", {}).size() > 0:
        for c in Island.CREATURES:      # out of Peaceful: everyone comes back
            _spawn(c[0], c[1], c[2], c[3])
        _make_packs()
    if Net.peaceful() and not foes.is_empty():
        # Peaceful: take every animal, bandit and Guardian out of the world
        for id in foes:
            if is_instance_valid(foes[id].node): foes[id].node.queue_free()
        foes.clear()
        return
    var ph: Dictionary = foes.get("csphantom", {})
    if not ph.is_empty(): ph["look_st"] = Net.state.get("foes", {}).get("csphantom", {})
    if Net.state.is_empty() or not Net.state.has("foes"):
        return
    for id in foes:
        var f: Dictionary = foes[id]
        var st: Dictionary = Net.state.foes.get(id, {})
        if st.is_empty(): continue
        var hurt: bool = st.alive and int(st.hp) < int(st.max)
        # Floating damage numbers
        var last: int = f.get("last_hp", int(st.hp))
        if int(st.hp) < last and f.node.visible:
            _damage_number(f, last - int(st.hp))
            var t_now := Time.get_ticks_msec() * 0.001
            if GIANT_VOICE.has(f.species) and st.alive and t_now > f.get("hurt_snd", 0.0):
                f.hurt_snd = t_now + 1.1
                Synth.play_at(_gs(f, "hurt"), f.node.position, 2.0, randf_range(0.92, 1.08))
        f.last_hp = int(st.hp)
        # Hunters and bulls always show their health; prey only once hurt. Guardians use the big bar at the top.
        var show: bool = st.alive and not (f.species.begins_with("guardian") or f.species in ["fireboss", "riverboss", "icegiant", "phantom", "dragon"]) and (hurt or f.sp.kind in ["predator", "neutral"])
        f.tag.visible = show
        f.bar_root.visible = show
        var ratio := clampf(float(st.hp) / maxf(1.0, float(st.max)), 0.0, 1.0)
        (f.bar as MeshInstance3D).scale.x = maxf(ratio, 0.02)
        (f.bar as MeshInstance3D).position.x = 0.0
        ((f.bar as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color("#6fcf6a") if ratio > 0.5 else (Color("#f0b545") if ratio > 0.25 else Color("#f0574a"))
        if f.has("avatar"):
            f.tag.visible = false; f.bar_root.visible = false
            (f.avatar as Avatar).set_hp(100.0 * int(st.hp) / maxf(1.0, int(st.max)))
        var nice: String = {"gunner": "Bandit marksman", "guardian": "Stone Guardian", "guardian2": "Storm Guardian", "fireboss": "Fire Guardian", "magmahound": "Magma hound", "cavebear": "Cave bear", "jackal": "Jackal", "sentinel": "Clay sentinel", "riverboss": "River Guardian", "frostwolf": "Frost wolf", "frostbear": "Frost bear", "icegiant": "Ice Giant", "phantomhound": "Phantom hound", "armourknight": "Dancing armour", "phantom": "The Giggling Phantom"}.get(f.species, f.species.capitalize())
        f.tag.text = "%s  %d/%d" % [nice, st.hp, st.max]
        if not st.alive and f.anim != "dead":
            _play(f, "dead")
            if GIANT_VOICE.has(f.species): Synth.play_at(_gs(f, "death"), f.node.position, 5.0)
            else: Synth.play_at("kill", f.node.position)
            (f.body as StaticBody3D).collision_layer = 0
            var dead_node: Node3D = f.node
            var tw := dead_node.create_tween(); tw.tween_interval(5.0)
            tw.tween_property(dead_node, "position:y", dead_node.position.y - 2.5, 3.0)
            tw.tween_callback(func(): if is_instance_valid(dead_node): dead_node.visible = false)
        elif st.alive and f.anim == "dead":
            f.node.visible = true
            f.node.position = f.origin; f.target_pos = f.origin
            if f.has("model"): f.model.rotation.z = 0.0
            (f.body as StaticBody3D).collision_layer = 1
            _play(f, "idle")


func _damage_number(f: Dictionary, amount: int) -> void:
    var l := Label3D.new(); l.text = "-%d" % amount; l.font_size = 64; l.outline_size = 12
    l.modulate = Color("#ffd34a"); l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true
    l.position = f.tag.position + Vector3(randf_range(-0.3, 0.3), 0.1, 0)
    f.node.add_child(l)
    var tw := create_tween(); tw.set_parallel(true)
    tw.tween_property(l, "position:y", l.position.y + 0.9, 0.9)
    tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
    tw.chain().tween_callback(l.queue_free)


# ------------------------------------------------------------------ wolf packs
## Wolves that start close together form a pack. Each gets a different angle to circle in from.
func _make_packs() -> void:
    var wolves := []
    for id in foes:
        if foes[id].species in ["wolf", "jackal", "magmahound", "frostwolf", "phantomhound"]: wolves.append(id)
    var seen := {}
    for id in wolves:
        if seen.has(id): continue
        var pack := []
        for other in wolves:
            if not seen.has(other) and (foes[other].origin - foes[id].origin).length() < 12.0:
                pack.append(other); seen[other] = true
        if pack.size() < 2: continue
        for k in pack.size():
            foes[pack[k]].pack = pack
            foes[pack[k]].flank = (float(k) - (pack.size() - 1) * 0.5) * 1.1     # spread around the prey
            foes[pack[k]].bite_offset = k * 0.35                                  # bites come one after another


## When one wolf hunts, the whole pack joins in on the same target with a howl.
func _rally_pack(f: Dictionary, pid: int, now: float) -> void:
    if f.get("rallied", 0.0) > now:
        return
    var called := false
    for mate_id in f.pack:
        var mate: Dictionary = foes[mate_id]
        var st: Dictionary = Net.state.foes.get(mate_id, {})
        if not st.get("alive", false): continue
        mate.rallied = now + 4.0
        if not st.get("angry", false) or st.get("target", -1) != pid:
            st.angry = true; st.target = pid
            called = true
        if mate.mode != "hunt" and mate != f:
            mate.mode = "hunt"; mate.next_hit = now + 1.0 + mate.get("bite_offset", 0.0)
    if called:
        _sound("howl", f.pos)


## The nearest awake Guardian to a point, for the boss health bar.
func awake_boss_near(p: Vector3, radius := 30.0) -> Dictionary:
    for id in foes:
        var f: Dictionary = foes[id]
        if not (f.species.begins_with("guardian") or f.species in ["fireboss", "riverboss", "icegiant", "phantom", "dragon"]): continue
        var st: Dictionary = Net.state.get("foes", {}).get(id, {})
        var reach: float = radius + 30.0 if f.species in ["icegiant", "dragon"] else radius
        if st.get("awake", false) and st.get("alive", false) and (f.node.position - p).length() < reach:
            return {"hp": st.hp, "max": st.get("max", f.sp.hp), "name": {"guardian2": "STORM GUARDIAN", "fireboss": "FIRE GUARDIAN", "riverboss": "RIVER GUARDIAN", "icegiant": "ICE GIANT", "phantom": "THE GIGGLING PHANTOM", "dragon": "VRITRA, THE DROUGHT DRAGON"}.get(f.species, "STONE GUARDIAN")}
    return {}


# ------------------------------------------------------------------ VRITRA, the dragon (host)
## On the ground it stalks, bites, lashes its tail at anyone behind it and pours fire in a cone
## (hide behind the broken pillars). Every so often, or when hurt enough, it takes off, circles the
## roost spitting fireballs, then crashes down: the landing shakes the floor and leaves it STUNNED
## for a few seconds, which is the moment to cut it. Only the Talwar hurts it, and only on the ground.
var _dragon_balls := []      # {at, land}
const DRAGON_C := Vector3(2231.0, 0.0, 0.0)


func _dragon_fwd(f: Dictionary) -> Vector3:
    return Vector3(-sin(f.yaw), 0, -cos(f.yaw))


func _dragon_mouth(f: Dictionary) -> Vector3:
    var lowered: float = 6.5 if f.get("phase", "") == "breath" else 9.0
    return f.pos + _dragon_fwd(f) * 15.5 + Vector3(0, lowered, 0)


func _covered(from: Vector3, to: Vector3) -> bool:
    var q := PhysicsRayQueryParameters3D.create(from, to)
    var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
    if hit.is_empty(): return false
    var c = hit.collider
    if c and c.has_meta("foe"): return false
    return hit.position.distance_to(to) > 0.8


func _dragon_ai(f: Dictionary, st: Dictionary, ps: Dictionary, pid: int, d: float, target_pos: Vector3, delta: float, now: float) -> void:
    var sp: Dictionary = f.sp
    var x0 := Island.CS_ROOST_X + 6.0
    var x1: float = Island.CS_ROOMS[Island.CS_ROOMS.size() - 1][2] - 9.0
    # only players up on the roost count: the dragon never leaves its rooftop
    var here := {}
    for p2 in ps:
        if ps[p2].x > Island.CS_ROOST_X + 0.5 and ps[p2].x < x1 + 10.0: here[p2] = ps[p2]
    ps = here
    var near := _nearest(f, ps)
    pid = near[0]; d = near[1]; target_pos = ps.get(pid, f.pos)
    if f.awake and ps.is_empty():
        f["empty_t"] = f.get("empty_t", 0.0) + delta
        if f.empty_t > 12.0:
            # everyone fled or fell: Vritra settles back on its perch and its wounds close
            f.awake = false; st["awake"] = false; st.hp = st.max; f.empty_t = 0.0
            f.pos = f.origin; f.phase = "ground"; _dragon_balls.clear(); _play(f, "idle")
            st["flying"] = false; st["breath"] = false; st["stunned"] = false
            Net.set_state.rpc(Net.state)
            return
        if f.get("phase", "ground") in ["fly", "takeoff"]: f.phase_until = minf(f.get("phase_until", 0.0), Time.get_ticks_msec() * 0.001)
    else:
        f["empty_t"] = 0.0
    if not f.awake:
        for p2 in ps:
            if ps[p2].x > Island.CS_ROOST_X + 2.0 and ps[p2].x < x1 + 9.0:
                f.awake = true; st["awake"] = true
                st.max = Net.scaled_hp(int(sp.hp) + 160 * maxi(0, Net.players.size() - 1)); st.hp = st.max
                f.phase = "roar"; f.phase_until = now + 3.2; f.ground_hp = st.hp
                f.next_breath = now + 8.0; f.next_tail = now + 5.0; f.next_fly = now + 26.0; f.next_hit = now + 4.5
                _play(f, "warn")
                Net.say("VRITRA, the drought dragon, rises over the roost! Only the Talwar (8) can cut its scales. When it crashes down, strike!")
                Net.boss_fx.rpc("dragon_roar", f.pos, Vector3.ZERO, 0.0)
                Net.set_state.rpc(Net.state)
                return
        return
    var enraged: bool = st.hp < st.max * 0.4
    if enraged and not f.get("raged", false):
        f.raged = true
        Net.say("Vritra is ENRAGED! Its fire burns hotter and it takes to the sky more often.")
        Net.boss_fx.rpc("dragon_roar", f.pos, Vector3.ZERO, 0.0)
    var face := atan2(-(target_pos.x - f.pos.x), -(target_pos.z - f.pos.z))
    var fwd := _dragon_fwd(f)
    match f.get("phase", "ground"):
        "roar":
            f.yaw = lerp_angle(f.yaw, face, clampf(delta * 2.0, 0, 1))
            if now > f.phase_until: f.phase = "ground"; _play(f, "idle")
        "ground":
            if pid == -1:
                _play(f, "idle")
            elif now > f.next_fly or (float(f.ground_hp) - st.hp) > st.max * 0.22:
                f.phase = "takeoff"; f.phase_until = now + 1.8; _play(f, "warn")
                Net.boss_fx.rpc("dragon_takeoff", f.pos, Vector3.ZERO, 0.0)
            else:
                f.yaw = lerp_angle(f.yaw, face, clampf(delta * 2.2, 0, 1))
                var behind := false
                for p2 in ps:
                    var rel: Vector3 = ps[p2] - f.pos; rel.y = 0
                    if rel.length() < 12.0 and fwd.dot(rel.normalized()) < -0.15: behind = true
                if behind and now > f.next_tail:
                    f.phase = "tail"; f.phase_until = now + 1.3; f.tail_at = now + 0.6; f.next_tail = now + (4.5 if enraged else 6.5)
                    _play(f, "eat")
                    Net.boss_fx.rpc("dragon_tail", f.pos, Vector3.ZERO, 0.0)
                elif now > f.next_breath and d < 30.0:
                    var windup := 0.9
                    var pour := 3.2 if enraged else 2.4
                    f.phase = "breath"; f.breath_start = now + windup; f.phase_until = now + windup + pour; f.next_tick = f.breath_start
                    _play(f, "warn")
                    Net.boss_fx.rpc("dragon_breath", f.pos, Vector3(windup, pour, 0), 0.0)
                elif d < float(sp.reach) + 3.0:
                    if now > f.next_hit:
                        f.next_hit = now + (1.6 if enraged else 2.2); f.bite_at = now + 0.55
                        _play(f, "attack"); _sound(_gs(f, "attack"), f.pos)
                    elif f.anim != "attack" or now > f.get("bite_at", 0.0) + 0.6:
                        _play(f, "idle")
                else:
                    var spd: float = float(sp.run if enraged else sp.walk)
                    var np: Vector3 = f.pos + fwd * spd * delta
                    np.x = clampf(np.x, x0, x1); np.z = clampf(np.z, -17.0, 17.0); np.y = Island.CS_Y
                    f.pos = np
                    _play(f, "run" if enraged else "walk")
        "tail":
            if f.get("tail_at", 0.0) > 0.0 and now >= f.tail_at:
                f.tail_at = 0.0
                for p2 in ps:
                    var rel: Vector3 = ps[p2] - f.pos; rel.y = 0
                    if rel.length() < 13.0 and fwd.dot(rel.normalized()) < 0.3:
                        Net.strike(p2, 14)
                        Net.push(p2, rel.normalized() * 15.0 + Vector3(0, 5, 0))
            if now > f.phase_until: f.phase = "ground"; _play(f, "idle")
        "breath":
            # it sweeps its head slowly after you while the fire pours
            f.yaw = lerp_angle(f.yaw, face, clampf(delta * 0.7, 0, 1))
            if now >= f.breath_start and now >= f.next_tick:
                f.next_tick = now + 0.25
                var mouth := _dragon_mouth(f)
                for p2 in ps:
                    var to: Vector3 = ps[p2] - mouth
                    var flat := Vector3(to.x, 0, to.z)
                    if flat.length() < 28.0 and fwd.angle_to(flat.normalized()) < deg_to_rad(24.0) and not _covered(mouth, ps[p2] + Vector3(0, 1.0, 0)):
                        Net.strike(p2, 9 if enraged else 6)
            if now > f.phase_until:
                f.phase = "ground"; f.next_breath = now + (6.0 if enraged else 9.0); _play(f, "idle")
        "takeoff":
            f.pos.y = minf(f.pos.y + delta * 9.0, Island.CS_Y + 14.0)
            if now > f.phase_until:
                f.phase = "fly"; f.phase_until = now + (9.0 if enraged else 12.0); f.next_ball = now + 1.0
                var rel0: Vector3 = f.pos - DRAGON_C
                f.orbit = atan2(rel0.z / 11.0, rel0.x / 15.0)
                _play(f, "run")
        "fly":
            f.orbit = float(f.orbit) + delta * 0.42
            var np2 := DRAGON_C + Vector3(cos(f.orbit) * 15.0, Island.CS_Y + 14.0 + sin(now * 1.3), sin(f.orbit) * 11.0)
            var vel: Vector3 = np2 - f.pos
            if vel.length() > 0.001: f.yaw = lerp_angle(f.yaw, atan2(-vel.x, -vel.z), clampf(delta * 3.0, 0, 1))
            f.pos = f.pos.lerp(np2, clampf(delta * 2.0, 0, 1))
            if now > f.next_ball and not ps.is_empty():
                f.next_ball = now + (1.0 if enraged else 1.5)
                var keys := ps.keys()
                var aim: Vector3 = ps[keys[randi() % keys.size()]] + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
                aim.y = Island.CS_Y
                var flight := 1.1
                _dragon_balls.append({"at": aim, "land": now + flight})
                Net.boss_fx.rpc("fireball", _dragon_mouth(f), aim, flight)
            if now > f.phase_until:
                var land: Vector3 = target_pos if pid != -1 else DRAGON_C
                land = Vector3(clampf(land.x, x0, x1), Island.CS_Y, clampf(land.z, -14.0, 14.0))
                f.phase = "dive"; f.dive_from = f.pos; f.dive_to = land - _dragon_fwd(f) * 2.0; f.dive_t0 = now; f.phase_until = now + 1.3
                Net.say("Vritra folds its wings and DIVES! Get out of the way!")
        "dive":
            var u := clampf((now - float(f.dive_t0)) / 1.3, 0.0, 1.0)
            var from: Vector3 = f.dive_from; var to2: Vector3 = f.dive_to
            f.pos = from.lerp(to2, u * u)
            if u >= 1.0:
                f.pos.y = Island.CS_Y
                Net.boss_fx.rpc("dragon_land", f.pos, Vector3.ZERO, 0.0)
                Net.quake.rpc(f.pos)
                for p2 in ps:
                    var rel: Vector3 = ps[p2] - f.pos; rel.y = 0
                    if rel.length() < 9.0:
                        Net.strike(p2, 18)
                        Net.push(p2, rel.normalized() * 13.0 + Vector3(0, 6, 0))
                f.phase = "stunned"; f.phase_until = now + (4.0 if enraged else 5.5)
                _play(f, "idle")
                Net.say("Vritra crashed into the stones and is STUNNED! Cut it with the Talwar, now!")
        "stunned":
            _play(f, "idle")
            if now > f.phase_until:
                f.phase = "ground"; f.ground_hp = st.hp; f.next_fly = now + (18.0 if enraged else 25.0); f.next_breath = now + 3.5
                _play(f, "warn"); f.phase = "roar"; f.phase_until = now + 1.4
                Net.boss_fx.rpc("dragon_roar", f.pos, Vector3.ZERO, 0.0)
    # the bite lands a moment after the jaws start to snap
    if f.get("bite_at", 0.0) > 0.0 and now >= f.bite_at:
        f.bite_at = 0.0
        var head_at: Vector3 = f.pos + fwd * 12.0
        for p2 in ps:
            var rel2: Vector3 = ps[p2] - f.pos; rel2.y = 0
            if (ps[p2] - head_at).length() < 7.5 or (rel2.length() < float(sp.reach) + 2.0 and fwd.dot(rel2.normalized()) > 0.4):
                Net.strike(p2, int(sp.dmg))
    # fireballs from the air
    for b in _dragon_balls.duplicate():
        if now >= b.land:
            _dragon_balls.erase(b)
            for p2 in ps:
                if (ps[p2] - b.at).length() < 3.4: Net.strike(p2, 12)
    var flying: bool = f.get("phase", "") in ["takeoff", "fly", "dive"]
    var breathing: bool = f.get("phase", "") == "breath" and now >= f.get("breath_start", 0.0)
    var stunned: bool = f.get("phase", "") == "stunned"
    if st.get("flying", false) != flying or st.get("breath", false) != breathing or st.get("stunned", false) != stunned:
        st["flying"] = flying; st["breath"] = breathing; st["stunned"] = stunned
        Net.set_state.rpc(Net.state)


## Everyone: pose the dragon from what the host says it is doing, and beat its wings with a whoosh.
func _dragon_look(f: Dictionary, delta: float) -> void:
    var st: Dictionary = Net.state.get("foes", {}).get(f.id, {})
    var model: Node3D = f.get("model")
    if model == null or not st.get("alive", true): return
    var t := Time.get_ticks_msec() * 0.001
    var flying: bool = st.get("flying", false)
    DragonModel.animate(model, f.anim, t, delta, flying, st.get("breath", false), st.get("stunned", false))
    if flying:
        var s := sin(t * 3.1)
        if s < 0.0 and f.get("wing_s", 1.0) >= 0.0:
            Synth.play_at("wing", f.node.position, 4.0, randf_range(0.85, 1.0), 22.0)
        f.wing_s = s
