class_name Avatar
extends Node3D
## A low-poly traveller (or the bandit) built from simple shapes, with a name tag and health bar.
## Moves smoothly toward the latest position received over the network.

var target := Vector3.ZERO
var target_yaw := 0.0
var held := ""
var attacking := false
var follow: Node3D
var _arm_l: Node3D
var _items := {}
var _emote := ""
var _emote_t := 0.0            # when set, the avatar is carried by this node (creatures) instead of lerping
var _label: Label3D
var _talking := false
var _shown_name := ""


## Voice chat: the name tag turns green with a speaker mark while this player talks.
func set_talking(on: bool) -> void:
    if on == _talking or _label == null: return
    _talking = on
    _label.text = ("» " + _shown_name + " «") if on else _shown_name
    _label.modulate = Color("#9dff8a") if on else Color.WHITE
var _bar: MeshInstance3D
var _legs := []
var _arm_r: Node3D
var _gun: Node3D
var _phase := 0.0
var _last := Vector3.ZERO


func setup(display_name: String, color: Color, hostile := false) -> void:
    var skin := _mat(Color("#c9956c")); var cloth := _mat(color); var dark := _mat(color.darkened(0.45)); var hat_mat := _mat(Color("#6b5434") if hostile else Color("#e8dcc0"))
    # Body proportions in metres: about 1.8 m tall
    var torso := MeshInstance3D.new(); var tm := CapsuleMesh.new(); tm.radius = 0.23; tm.height = 0.8; torso.mesh = tm; torso.material_override = cloth
    torso.position = Vector3(0, 1.2, 0); torso.scale = Vector3(1.0, 1.0, 0.72); add_child(torso)
    var belt := MeshInstance3D.new(); var bm2 := CylinderMesh.new(); bm2.top_radius = 0.235; bm2.bottom_radius = 0.235; bm2.height = 0.07; belt.mesh = bm2
    belt.material_override = _mat(Color("#3b2a1c")); belt.position = Vector3(0, 0.92, 0); belt.scale = Vector3(1, 1, 0.74); add_child(belt)
    var head := MeshInstance3D.new(); var hm := SphereMesh.new(); hm.radius = 0.135; hm.height = 0.29; head.mesh = hm; head.material_override = skin
    head.position = Vector3(0, 1.72, 0); add_child(head)
    if hostile:
        # a cloth scarf over the face and a wrapped head cloth
        var scarf := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(0.25, 0.11, 0.2); scarf.mesh = sm; scarf.material_override = dark
        scarf.position = Vector3(0, 1.66, -0.06); add_child(scarf)
        var wrap := MeshInstance3D.new(); var wm := SphereMesh.new(); wm.radius = 0.15; wm.height = 0.2; wrap.mesh = wm; wrap.material_override = hat_mat
        wrap.position = Vector3(0, 1.82, 0); add_child(wrap)
    else:
        var brim := MeshInstance3D.new(); var br := CylinderMesh.new(); br.top_radius = 0.27; br.bottom_radius = 0.27; br.height = 0.025; brim.mesh = br; brim.material_override = hat_mat
        brim.position = Vector3(0, 1.82, 0); add_child(brim)
        var crown := MeshInstance3D.new(); var cr := CylinderMesh.new(); cr.top_radius = 0.13; cr.bottom_radius = 0.15; cr.height = 0.12; crown.mesh = cr; crown.material_override = hat_mat
        crown.position = Vector3(0, 1.89, 0); add_child(crown)
    for side in [-1, 1]:
        var leg := Node3D.new(); leg.position = Vector3(side * 0.11, 0.86, 0); add_child(leg)
        var lm := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.15, 0.84, 0.17); lm.mesh = b; lm.material_override = dark; lm.position.y = -0.42; leg.add_child(lm)
        _legs.append(leg)
    _arm_r = Node3D.new(); _arm_r.position = Vector3(0.29, 1.5, 0); add_child(_arm_r)
    var am := MeshInstance3D.new(); var ab := BoxMesh.new(); ab.size = Vector3(0.11, 0.6, 0.12); am.mesh = ab; am.material_override = cloth; am.position.y = -0.28; _arm_r.add_child(am)
    var arm_l := Node3D.new(); arm_l.position = Vector3(-0.29, 1.5, 0); add_child(arm_l)
    var alm := MeshInstance3D.new(); alm.mesh = ab; alm.material_override = cloth; alm.position.y = -0.28; arm_l.add_child(alm)
    _arm_l = arm_l
    var hand_mat := skin
    for arm in [_arm_r, arm_l]:
        var hand := MeshInstance3D.new(); var hb := BoxMesh.new(); hb.size = Vector3(0.1, 0.1, 0.1); hand.mesh = hb; hand.material_override = hand_mat
        hand.position.y = -0.6; arm.add_child(hand)
    # What the traveller is holding. With the arm raised forward, local -Y points ahead and local -Z points up.
    var metal := _mat(Color("#33393d")); metal.metallic = 0.6; metal.roughness = 0.4
    var wood := _mat(Color("#6b4a2e")); var steel := _mat(Color("#c9ced2")); steel.metallic = 0.8; steel.roughness = 0.25
    var red := _mat(Color("#a83a32"))
    _items["pistol"] = _item(_arm_r, [[Vector3(0, -0.74, -0.05), Vector3(0.07, 0.3, 0.1), metal], [Vector3(0, -0.63, 0.06), Vector3(0.06, 0.08, 0.16), wood]])
    _items["knife"] = _item(_arm_r, [[Vector3(0, -0.62, 0.02), Vector3(0.05, 0.05, 0.13), wood], [Vector3(0, -0.62, -0.17), Vector3(0.02, 0.06, 0.26), steel]])
    _items["long"] = _item(_arm_r, [[Vector3(0, -0.85, -0.06), Vector3(0.07, 0.75, 0.1), metal], [Vector3(0, -0.5, 0.02), Vector3(0.07, 0.25, 0.14), wood], [Vector3(0, -0.72, 0.08), Vector3(0.06, 0.06, 0.16), metal]])
    _items["axe"] = _item(_arm_r, [[Vector3(0, -0.62, -0.2), Vector3(0.05, 0.05, 0.75), wood], [Vector3(0, -0.7, -0.52), Vector3(0.04, 0.2, 0.16), red], [Vector3(0, -0.8, -0.52), Vector3(0.045, 0.03, 0.17), steel]])
    var amber := _mat(Color(0.86, 0.55, 0.13)); var froth := _mat(Color("#fbf3dc")); var crust := _mat(Color("#b9783a"))
    _items["bread"] = _item(arm_l, [[Vector3(0, -0.66, -0.02), Vector3(0.22, 0.12, 0.12), crust]])
    _items["beer"] = _item(arm_l, [[Vector3(0, -0.68, -0.03), Vector3(0.11, 0.11, 0.16), amber], [Vector3(0, -0.68, -0.12), Vector3(0.115, 0.115, 0.03), froth]])
    _items["smoke"] = _item(arm_l, [[Vector3(0, -0.72, -0.01), Vector3(0.02, 0.14, 0.02), _mat(Color("#8b6b45"))]])
    _gun = _items["pistol"]
    _shown_name = display_name
    _label = Label3D.new(); _label.text = display_name; _label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _label.font_size = 40; _label.outline_size = 8
    _label.position.y = 2.3; _label.modulate = Color("#fff3dc") if not hostile else Color("#ffb4a0"); _label.no_depth_test = false; add_child(_label)
    _bar = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.8, 0.07); _bar.mesh = q
    var bm := StandardMaterial3D.new(); bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; bm.albedo_color = Color("#6fcf6a"); bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; bm.billboard_keep_scale = true
    _bar.material_override = bm; _bar.position.y = 2.14; add_child(_bar)
    bm.no_depth_test = true; bm.render_priority = 1; bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    var back := MeshInstance3D.new(); var bq := QuadMesh.new(); bq.size = Vector2(0.84, 0.1); back.mesh = bq
    var bkm := StandardMaterial3D.new(); bkm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; bkm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    bkm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bkm.albedo_color = Color(0, 0, 0, 0.6); back.material_override = bkm; back.position.y = 2.14; add_child(back)
    target = position; _last = position


func puff() -> void:
    var p := CPUParticles3D.new(); p.one_shot = true; p.amount = 18; p.lifetime = 2.0; p.explosiveness = 0.2
    p.direction = Vector3(0, 0.5, -1); p.spread = 25.0; p.initial_velocity_min = 0.3; p.initial_velocity_max = 0.6; p.gravity = Vector3(0, 0.2, 0)
    p.scale_amount_min = 0.15; p.scale_amount_max = 0.4
    var q := QuadMesh.new(); q.size = Vector2(0.4, 0.4)
    var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(0.85, 0.85, 0.85, 0.4); q.material = m; p.mesh = q
    p.position = Vector3(0, 1.66, -0.2); add_child(p)
    get_tree().create_timer(2.2).timeout.connect(func(): p.emitting = true)
    get_tree().create_timer(5.0).timeout.connect(p.queue_free)


func set_hp(hp: float) -> void:
    var r := clampf(hp / 100.0, 0.0, 1.0)
    _bar.scale.x = maxf(r, 0.02)
    (_bar.material_override as StandardMaterial3D).albedo_color = Color("#6fcf6a") if r > 0.5 else (Color("#f0b545") if r > 0.25 else Color("#f0574a"))
    _label.text = _label.text.split("  ")[0] + "  " + str(int(hp))


func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = 0.85; return m


func _part(mesh: PrimitiveMesh, mat: Material, at: Vector3, sc: Vector3) -> MeshInstance3D:
    var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.position = at; mi.scale = sc * 2.0
    if mesh is CapsuleMesh: mi.scale = sc * Vector3(2.0, 1.0, 2.0)
    add_child(mi); return mi


func _process(delta: float) -> void:
    var speed := 0.0
    if follow:
        speed = (follow.global_position - _last).length() / maxf(delta, 0.0001); _last = follow.global_position
    else:
        position = position.lerp(target, clampf(delta * 10.0, 0.0, 1.0))
        rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 10.0, 0.0, 1.0))
        speed = (position - _last).length() / maxf(delta, 0.0001); _last = position
    _phase += delta * clampf(speed, 0.0, 6.0) * 2.2
    var swing := sin(_phase) * clampf(speed / 4.0, 0.0, 1.0) * 0.6
    if _legs.size() == 2:
        _legs[0].rotation.x = swing; _legs[1].rotation.x = -swing
    # right arm: weapon raised forward; melee swings chop down when attacking
    var tool := held if held != "" else "pistol"
    if tool.contains("rifle") or tool.contains("shotgun") or tool.contains("carbine"): tool = "long"
    var aim := 1.25 if tool == "pistol" else 0.95
    if attacking:
        aim = 0.4 + 1.6 * absf(sin(Time.get_ticks_msec() * 0.012)) if tool != "pistol" else 1.4
    _arm_r.rotation.x = lerpf(_arm_r.rotation.x, aim, clampf(delta * 14.0, 0, 1))
    for k in ["pistol", "knife", "axe", "long"]:
        _items[k].visible = k == tool and _emote == ""
    # left arm: swings while walking, or lifts food, drink or a smoke to the mouth
    _emote_t -= delta
    if _emote_t <= 0.0: _emote = ""
    for k in ["bread", "beer", "smoke"]:
        _items[k].visible = k == _emote
    var lift := 2.6 if _emote != "" else (1.15 if tool == "long" else (1.3 if _torch and _torch.visible else swing * 0.6))    # both hands on a long gun, or a torch held up
    _arm_l.rotation.x = lerpf(_arm_l.rotation.x, lift, clampf(delta * 8.0, 0, 1))
    _arm_l.rotation.z = lerpf(_arm_l.rotation.z, -0.5 if _emote != "" else 0.0, clampf(delta * 8.0, 0, 1))


var _torch: Node3D


## A lit torch in the left hand, so the crew can see each other at night and in the caves.
func set_torch(on: bool) -> void:
    if _torch == null:
        if not on: return
        _torch = Node3D.new(); _arm_l.add_child(_torch)
        var stick := MeshInstance3D.new(); var sb := CylinderMesh.new(); sb.top_radius = 0.035; sb.bottom_radius = 0.025; sb.height = 0.55; stick.mesh = sb
        stick.material_override = _mat(Color("#5a3d22")); stick.position = Vector3(0, -0.65, -0.18); stick.rotation.x = PI / 2; _torch.add_child(stick)
        var fl := CPUParticles3D.new(); fl.amount = 16; fl.lifetime = 0.5; fl.direction = Vector3.UP; fl.spread = 15.0; fl.gravity = Vector3(0, 2.0, 0)
        fl.initial_velocity_min = 0.3; fl.initial_velocity_max = 0.7; fl.scale_amount_min = 0.12; fl.scale_amount_max = 0.24; fl.local_coords = false
        var q := QuadMesh.new(); q.size = Vector2(0.5, 0.5)
        var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; q.material = m; fl.mesh = q
        var g := Gradient.new(); g.set_color(0, Color(1.0, 0.8, 0.3, 0.9)); g.set_color(1, Color(0.8, 0.15, 0.0, 0.0)); fl.color_ramp = g
        fl.position = Vector3(0, -0.66, -0.46); _torch.add_child(fl)
        var l := OmniLight3D.new(); l.light_color = Color("#ffb062"); l.light_energy = 1.8; l.omni_range = 10.0; l.position = Vector3(0, -0.66, -0.5); _torch.add_child(l)
    _torch.visible = on


func emote(kind: String) -> void:
    _emote = kind
    _emote_t = 2.4 if kind != "smoke" else 3.4
    if kind == "smoke": puff()


func _item(arm: Node3D, parts: Array) -> Node3D:
    var holder := Node3D.new(); arm.add_child(holder)
    for p in parts:
        var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = p[1]; m.mesh = b; m.material_override = p[2]; m.position = p[0]
        holder.add_child(m)
    return holder
