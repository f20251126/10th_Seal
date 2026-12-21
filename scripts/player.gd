extends CharacterBody3D
## First-person traveller: walk, sprint, jump, look, use things with E, and carry a pistol, knife and axe.

signal prompt_changed(text: String)
signal slot_changed(slot: int)

const WALK := 4.6
const SPRINT := 7.4
const JUMP := 5.2
const GRAVITY := 14.0
const WEAPONS := {
    1: {"name": "Pistol", "dmg": 12, "range": 80.0, "rate": 0.28, "melee": false},
    2: {"name": "Knife", "dmg": 10, "range": 2.3, "rate": 0.45, "melee": true},
    3: {"name": "Axe", "dmg": 18, "range": 2.7, "rate": 0.8, "melee": true},
    4: {"name": "Shotgun", "dmg": 7, "pellets": 7, "spread": 0.075, "range": 28.0, "rate": 0.85, "melee": false, "kick": 1.8, "pitch": 0.62,
        "model": "res://assets/guns/shotgun.glb", "length": 0.78, "turn": 90.0, "unlock": "won", "why": "the first seal"},
    5: {"name": "Hunting rifle", "dmg": 34, "range": 170.0, "rate": 1.2, "melee": false, "kick": 1.6, "pitch": 0.8, "zoom": 30.0,
        "model": "res://assets/guns/rifle.glb", "length": 0.98, "turn": 0.0, "unlock": "c2seal", "why": "reaching the mountain"},
    6: {"name": "Assault rifle", "dmg": 9, "spread": 0.018, "range": 95.0, "rate": 0.11, "melee": false, "kick": 0.5, "pitch": 1.15,
        "model": "res://assets/guns/assault_rifle.glb", "length": 0.74, "turn": 90.0, "unlock": "won2", "why": "the second seal"},
    7: {"name": "Raider carbine", "dmg": 12, "spread": 0.012, "range": 110.0, "rate": 0.14, "melee": false, "kick": 0.6, "pitch": 1.0,
        "model": "res://assets/guns/assault_rifle_zsky.glb", "length": 0.78, "turn": 0.0, "unlock": "c3camp", "why": "the cave raiders' camp"},
    8: {"name": "Talwar", "dmg": 40, "range": 3.6, "rate": 0.55, "melee": true, "unlock": "cs_sword", "why": "freeing the Talwar of the Tenth Seal in the Giggling Castle"},
}


## Guns unlock for the whole crew as the expedition progresses.
func unlocked(n: int) -> bool:
    var flag: String = WEAPONS[n].get("unlock", "")
    if flag == "": return true
    return Net.state.get(flag, false) or Net.state.get("flags", {}).get(flag, false)

var world: Node3D
var head: Node3D
var camera: Camera3D
var hands: Node3D
var held := {}
var slot := 1
var pitch := 0.0
var controls_enabled := true
var _cool := 0.0
var _bob := 0.0
var _step := 0.0
var _kick := 0.0
var _swing := 0.0
var _send := 0.0
var _focus: Dictionary = {}
var _muzzle: OmniLight3D
var _left: Node3D            # left hand with bread or mug for eating and drinking
var _bread: Node3D
var _mug: Node3D
var _consume_t := -1.0
var _consume_kind := ""
var _smoke: Node3D
var _beer: MeshInstance3D
var _foam: MeshInstance3D
var _bubbles: CPUParticles3D
var _ember: StandardMaterial3D
var _puff: CPUParticles3D
const CONSUME_TIME := {"bread": 2.4, "beer": 2.2, "smoke": 3.4}
var _shake := 0.0
var skin_mat: StandardMaterial3D
var sleeve_mat: StandardMaterial3D


func _ready() -> void:
    var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.38; cap.height = 1.75; cs.shape = cap; cs.position.y = 0.875
    add_child(cs)
    floor_snap_length = 0.5
    floor_max_angle = deg_to_rad(50)
    Net.chilled.connect(func(secs: float):
        var now := Time.get_ticks_msec() * 0.001
        if now > chill_until: get_tree().call_group("hud", "show_message", "You are frozen! You move slowly for a moment.")
        chill_until = maxf(chill_until, now + secs))
    Net.knocked.connect(func(v: Vector3):
        _knock = Vector3(v.x, 0, v.z)
        velocity += Vector3(v.x, 0, v.z) * 0.35
        velocity.y = maxf(velocity.y, v.y)
        global_position.y += 0.05      # unstick from the floor so the shove lifts you
        Synth.play("surf", -4.0, 1.8))
    head = Node3D.new(); head.position.y = 1.62; add_child(head)
    camera = Camera3D.new(); camera.current = true; camera.near = 0.05; camera.far = 600.0; head.add_child(camera)
    hands = Node3D.new(); camera.add_child(hands)
    _build_held()
    _muzzle = OmniLight3D.new(); _muzzle.light_color = Color("#ffc36b"); _muzzle.omni_range = 5.0; _muzzle.light_energy = 0.0
    _muzzle.position = Vector3(0.22, -0.12, -0.75); camera.add_child(_muzzle)
    select(1)
    Settings.changed.connect(func(): camera.fov = Settings.fov)
    camera.fov = Settings.fov
    Net.respawned.connect(respawn)
    Net.consumed.connect(_on_consumed)
    Net.quaked.connect(func(at): if at.distance_to(global_position) < 14.0: _shake = 1.0 - at.distance_to(global_position) / 16.0)


## Checkpoints: once you reach the Traveller's Rest or the Mountain Foot, you come back there.
var checkpoint := 0     # 0 landing camp, 1 Traveller's Rest, 2 Mountain Foot, 3 cave mouth, 4 Ember Camp
var torch_light: OmniLight3D
var _knock := Vector3.ZERO      # wind gusts and blasts: a shove that fades out
var chill_until := 0.0          # frozen by the Ice Giant: slow for a while
var _burn := 0.0
var swimming := false
var was_wet := false
var _stroke := 0.0


## Checkpoints in the order you reach them: 0 landing camp, 1 Traveller's Rest, 2 Mountain Foot,
## 3 cave mouth, 4 Ember Camp, 7 Frostgate Camp, 8 Shepherd's Hut, 5 Sunrise Camp, 6 Potter's Rest.
const CHECKPOINT_ORDER := {0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 7: 5, 8: 6, 9: 7, 10: 8, 11: 9, 5: 10, 6: 11}


var _loot_t := 0.0


## Walking over loot picks it up (no need to press E).
func _auto_loot(delta: float) -> void:
    _loot_t -= delta
    if _loot_t > 0.0 or world == null: return
    _loot_t = 0.25
    for id in world.drops:
        var d: Node3D = world.drops[id]
        if is_instance_valid(d) and d.global_position.distance_to(global_position) < 1.8:
            Net.act("collect", {"id": id})
            d.set_meta("taken", true)
            return


func _reach(cp: int, place: String) -> void:
    if CHECKPOINT_ORDER[cp] <= CHECKPOINT_ORDER.get(checkpoint, 0): return
    checkpoint = cp
    get_tree().call_group("hud", "show_message", "Checkpoint: %s. If you fall, you will wake up here." % place)


func _check_checkpoints() -> void:
    var p := global_position
    var here := Vector2(p.x, -p.z)
    if Island.castle_zone(p.x):
        if absf(p.x - Island.CS_CAMP_X) < 10.0: _reach(9, "Lantern Camp")
        elif absf(p.x - Island.CS_TEA_X) < 9.0: _reach(10, "the Ghost Tea Party")
        elif p.x > Island.CS_THRONE_X - 8.0 and p.x < Island.CS_ROOST_X: _reach(11, "the Throne Room")
    elif Island.snow_zone(p.x):
        if p.x < Island.SN_CAMP_X + 10.0: _reach(7, "Frostgate Camp")
        elif absf(p.x - Island.SN_HUT_X) < 10.0: _reach(8, "Shepherd's Hut")
    elif Island.valley_zone(p.x):
        if p.x < Island.C4_CAMP_X + 10.0: _reach(5, "Sunrise Camp")
        elif absf(p.x - Island.C4_POTTER_X) < 9.0: _reach(6, "Potter's Rest")
    elif Island.cave_zone(p.x):
        if absf(p.x - Island.EMBER_X) < 7.0: _reach(4, "Ember Camp")
    else:
        if (here - Island.rest_point()).length() < 9.0: _reach(1, "Traveller's Rest")
        elif (here - Vector2(-6.0, Island.PLAZA_N + 1.0)).length() < 9.0: _reach(2, "Mountain Foot")


func spawn_point() -> Vector3:
    if checkpoint == 11:
        return Vector3(Island.CS_THRONE_X - 6.0, Island.CS_Y + 0.4, 3.0)
    if checkpoint == 10:
        return Vector3(Island.CS_TEA_X - 4.0, Island.CS_Y + 0.4, 4.0)
    if checkpoint == 9:
        return Vector3(Island.CS_CAMP_X + 2.0, Island.CS_Y + 0.4, 2.0)
    if checkpoint == 8:
        return Island.sn_point(Island.SN_HUT_X + 2.0, 1, -6.0, 0.4)
    if checkpoint == 7:
        return Island.sn_point(Island.SN_CAMP_X + 2.0, 1, -2.0, 0.4)
    if checkpoint == 6:
        return Island.c4_point(Island.C4_POTTER_X + 1.0, -6.0, 0.4)
    if checkpoint == 5:
        return Island.c4_point(Island.C4_CAMP_X + 2.0, -2.0, 0.4)
    if checkpoint == 4:
        return Island.cave_point(Island.EMBER_X - 2.0, -2.5, 0.4)
    if checkpoint == 3:
        return Island.cave_point(Island.CAVE_X0 + 6.0, 0.0, 0.4)
    if checkpoint == 1:
        var r := Island.rest_point()
        return Island.pos(r.x + 2.5, r.y - 3.0, 0.3)
    if checkpoint == 2:
        return Island.pos(-3.0, Island.PLAZA_N - 3.0, 0.3)
    var i: int = Net.players.keys().find(Net.me())
    var a := 0.8 + maxi(i, 0) * 0.55
    return Island.pos(cos(a) * 3.5, 1.0 + sin(a) * 2.5, 0.3)


func respawn() -> void:
    if int(Net.state.get("difficulty", 1)) == 3:
        # Hardcore: back to where this chapter began
        checkpoint = 3 if Net.state.get("won2", false) else 0
        if Net.state.get("won3", false): checkpoint = 7
        if Net.state.get("wonice", false): checkpoint = 9
        if Net.state.get("wonghost", false): checkpoint = 5
    global_position = spawn_point()
    velocity = Vector3.ZERO
    rotation.y = 0.0


# ------------------------------------------------------------------ held items
## A forearm and hand. The hand sits at the node's origin; the arm runs back toward the camera along `dir`.
func _arm(dir: Vector3, left := false) -> Node3D:
    var root := Node3D.new()
    var d := dir.normalized()
    # a rounded hand: a soft palm, four curled fingers and a thumb
    var side := 1.0 if left else -1.0
    var palm := MeshInstance3D.new(); var pb := SphereMesh.new(); pb.radius = 0.05; pb.height = 0.1; pb.radial_segments = 16; pb.rings = 8
    palm.mesh = pb; palm.material_override = skin_mat; palm.scale = Vector3(0.9, 1.0, 1.15); root.add_child(palm)
    for k in 4:
        var fx := (-0.03 + k * 0.02) * side
        var seg1 := MeshInstance3D.new(); var c1 := CapsuleMesh.new(); c1.radius = 0.0115; c1.height = 0.05; c1.radial_segments = 10; c1.rings = 3
        seg1.mesh = c1; seg1.material_override = skin_mat; seg1.position = Vector3(fx, 0.03, -0.06); seg1.rotation.x = -1.1; root.add_child(seg1)
        var seg2 := MeshInstance3D.new(); var c2 := CapsuleMesh.new(); c2.radius = 0.0105; c2.height = 0.04; c2.radial_segments = 10; c2.rings = 3
        seg2.mesh = c2; seg2.material_override = skin_mat; seg2.position = Vector3(fx, 0.012, -0.088); seg2.rotation.x = -2.3; root.add_child(seg2)
    var thumb := MeshInstance3D.new(); var tb := CapsuleMesh.new(); tb.radius = 0.014; tb.height = 0.065; tb.radial_segments = 10; tb.rings = 3
    thumb.mesh = tb; thumb.material_override = skin_mat
    thumb.position = Vector3(0.05 * side, 0.025, -0.035); thumb.rotation = Vector3(-1.2, 0.5 * side, 0.4 * side); root.add_child(thumb)
    for part in [[0.0, 0.34, 0.042, 0.05, skin_mat], [0.3, 0.55, 0.062, 0.068, sleeve_mat]]:
        var m := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = part[2]; c.bottom_radius = part[3]; c.height = part[1]
        c.radial_segments = 10; m.mesh = c; m.material_override = part[4]
        m.quaternion = Quaternion(Vector3.UP, -d)
        m.position = d * (0.05 + part[0] + part[1] * 0.5)
        root.add_child(m)
    for m in root.get_children():
        (m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return root


func _build_held() -> void:
    skin_mat = StandardMaterial3D.new(); skin_mat.albedo_color = Color("#b98262"); skin_mat.roughness = 0.75
    sleeve_mat = StandardMaterial3D.new(); sleeve_mat.albedo_color = Island.ROLE_COLORS[Net.my_role].darkened(0.15); sleeve_mat.roughness = 0.9
    var metal := StandardMaterial3D.new(); metal.albedo_color = Color("#2f3438"); metal.metallic = 0.7; metal.roughness = 0.35
    var grip := StandardMaterial3D.new(); grip.albedo_color = Color("#5a3d27"); grip.roughness = 0.7
    var pistol := Node3D.new()
    for part in [[Vector3(0, 0.0, -0.1), Vector3(0.05, 0.065, 0.26), metal], [Vector3(0, -0.075, 0.0), Vector3(0.045, 0.13, 0.07), grip],
                 [Vector3(0, 0.012, -0.24), Vector3(0.025, 0.025, 0.06), metal], [Vector3(0, -0.04, -0.05), Vector3(0.012, 0.04, 0.05), metal]]:
        var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = part[1]; m.mesh = b; m.material_override = part[2]; m.position = part[0]
        m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        pistol.add_child(m)
    pistol.position = Vector3(0.2, -0.17, -0.5)
    pistol.scale = Vector3.ONE * 0.72
    hands.add_child(pistol)
    var right := _arm(Vector3(0.25, -0.75, 1.0)); right.position = Vector3(0, -0.085, 0.01); right.scale = Vector3.ONE / 0.72; right.rotation.x = 0.25; pistol.add_child(right)
    var support := _arm(Vector3(-0.9, -0.7, 0.8), true); support.position = Vector3(-0.055, -0.11, 0.0); support.scale = Vector3.ONE / 0.72; support.rotation.z = -0.4; pistol.add_child(support)
    held[1] = pistol
    held[2] = _held_model("res://assets/survival/knife.glb", 0.32, Vector3(0.26, -0.24, -0.42), Vector3(-0.3, 0.2, -0.4))
    held[3] = _held_model("res://assets/survival/axe.glb", 0.62, Vector3(0.3, -0.32, -0.5), Vector3(-0.15, 0.25, -0.3))
    for k in [4, 5, 6, 7]:
        held[k] = _gun_model(WEAPONS[k])
    held[8] = _talwar_model()
    for k in [2, 3]:
        var hand := _arm(Vector3(0.3, -0.35, 1.0)); hand.position = Vector3(0, -0.32 * (0.32 if k == 2 else 0.62) * 0.45, 0); hand.rotation = Vector3(-0.2, 0, 0)
        held[k].add_child(hand)
    # Left hand for eating and drinking, out of view until needed
    _left = _arm(Vector3(-0.35, -0.8, 0.9), true); _left.position = Vector3(-0.2, -0.75, -0.4); _left.visible = false; camera.add_child(_left)   # not under the weapon, which dips away
    _bread = Node3D.new(); _left.add_child(_bread)
    var crust := StandardMaterial3D.new(); crust.albedo_color = Color("#b9783a"); crust.roughness = 0.85
    var crumb := StandardMaterial3D.new(); crumb.albedo_color = Color("#ecd3a3"); crumb.roughness = 0.9
    var loaf := MeshInstance3D.new(); var lm := CapsuleMesh.new(); lm.radius = 0.075; lm.height = 0.3; loaf.mesh = lm; loaf.rotation.z = PI / 2
    loaf.position = Vector3(0.05, 0.08, -0.06); loaf.material_override = crust; loaf.name = "Loaf"; _bread.add_child(loaf)
    var bite := MeshInstance3D.new(); var bm := SphereMesh.new(); bm.radius = 0.06; bm.height = 0.12; bite.mesh = bm; bite.material_override = crumb
    bite.position = Vector3(0.17, 0.09, -0.06); bite.visible = false; bite.name = "Bite"; _bread.add_child(bite)
    # A glass beer mug, like the browser version: thick base, amber beer that drains as you
    # drink, a foam head, clear glass above it, a glass handle and bubbles rising through the beer.
    _mug = Node3D.new(); _left.add_child(_mug)
    var amber := StandardMaterial3D.new(); amber.albedo_color = Color(0.86, 0.55, 0.13, 0.88); amber.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    amber.roughness = 0.15; amber.emission_enabled = true; amber.emission = Color("#8a4c0e"); amber.emission_energy_multiplier = 0.35
    var clear := StandardMaterial3D.new(); clear.albedo_color = Color(0.85, 0.93, 0.9, 0.22); clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    clear.roughness = 0.05; clear.metallic_specular = 0.9; clear.cull_mode = BaseMaterial3D.CULL_DISABLED
    var thick := StandardMaterial3D.new(); thick.albedo_color = Color(0.72, 0.5, 0.2, 0.75); thick.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; thick.roughness = 0.1
    var froth := StandardMaterial3D.new(); froth.albedo_color = Color("#fbf3dc"); froth.roughness = 0.9
    var base_y := 0.035
    var glass_base := MeshInstance3D.new(); var gb := CylinderMesh.new(); gb.top_radius = 0.054; gb.bottom_radius = 0.056; gb.height = 0.022; glass_base.mesh = gb
    glass_base.material_override = thick; glass_base.position = Vector3(0, base_y, -0.07); _mug.add_child(glass_base)
    _beer = MeshInstance3D.new(); var bm2 := CylinderMesh.new(); bm2.top_radius = 0.05; bm2.bottom_radius = 0.05; bm2.height = 1.0; _beer.mesh = bm2
    _beer.material_override = amber; _mug.add_child(_beer)
    _foam = MeshInstance3D.new(); var fm2 := CylinderMesh.new(); fm2.top_radius = 0.053; fm2.bottom_radius = 0.051; fm2.height = 0.024; _foam.mesh = fm2
    _foam.material_override = froth; _mug.add_child(_foam)
    var wall := MeshInstance3D.new(); var wm := CylinderMesh.new(); wm.top_radius = 0.058; wm.bottom_radius = 0.055; wm.height = 0.17; wm.cap_top = false; wall.mesh = wm
    wall.material_override = clear; wall.position = Vector3(0, base_y + 0.094, -0.07); _mug.add_child(wall)
    var rim := MeshInstance3D.new(); var rm := TorusMesh.new(); rm.inner_radius = 0.054; rm.outer_radius = 0.061; rim.mesh = rm
    rim.material_override = clear; rim.position = Vector3(0, base_y + 0.18, -0.07); _mug.add_child(rim)
    var handle := MeshInstance3D.new(); var hm := TorusMesh.new(); hm.inner_radius = 0.026; hm.outer_radius = 0.042; handle.mesh = hm
    handle.material_override = clear; handle.rotation.z = PI / 2; handle.position = Vector3(0.07, base_y + 0.09, -0.07); _mug.add_child(handle)
    _bubbles = CPUParticles3D.new(); _bubbles.amount = 40; _bubbles.lifetime = 1.1; _bubbles.local_coords = true
    _bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; _bubbles.emission_box_extents = Vector3(0.035, 0.004, 0.035)
    _bubbles.direction = Vector3.UP; _bubbles.spread = 6.0; _bubbles.gravity = Vector3(0, 0.03, 0)
    _bubbles.initial_velocity_min = 0.05; _bubbles.initial_velocity_max = 0.1
    _bubbles.scale_amount_min = 0.5; _bubbles.scale_amount_max = 1.2
    var bub := SphereMesh.new(); bub.radius = 0.0035; bub.height = 0.007; bub.radial_segments = 6; bub.rings = 3
    var bmat := StandardMaterial3D.new(); bmat.albedo_color = Color(1, 0.97, 0.85, 0.75); bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    bub.material = bmat; _bubbles.mesh = bub
    _bubbles.position = Vector3(0, base_y + 0.016, -0.07); _mug.add_child(_bubbles)
    _set_beer_level(1.0)
    # A hand-rolled smoke with a glowing tip
    _smoke = Node3D.new(); _left.add_child(_smoke)
    # a bidi: a thin tapered roll of leaf tied with thread, grey ash and a glowing tip, held between two fingers
    var leaf := StandardMaterial3D.new(); leaf.albedo_color = Color("#7a5634"); leaf.roughness = 0.85
    var body := MeshInstance3D.new(); var bc := CylinderMesh.new(); bc.top_radius = 0.0045; bc.bottom_radius = 0.0075; bc.height = 0.1
    bc.radial_segments = 24; bc.rings = 2; body.mesh = bc; body.material_override = leaf
    body.rotation.x = PI / 2; body.position = Vector3(0.0, 0.065, -0.11); _smoke.add_child(body)
    var thread := MeshInstance3D.new(); var tc := CylinderMesh.new(); tc.top_radius = 0.0052; tc.bottom_radius = 0.0052; tc.height = 0.006; tc.radial_segments = 24
    var tmat := StandardMaterial3D.new(); tmat.albedo_color = Color("#c8402a"); thread.mesh = tc; thread.material_override = tmat
    thread.rotation.x = PI / 2; thread.position = Vector3(0.0, 0.065, -0.075); _smoke.add_child(thread)
    var ash := MeshInstance3D.new(); var ac := CylinderMesh.new(); ac.top_radius = 0.0073; ac.bottom_radius = 0.0075; ac.height = 0.012; ac.radial_segments = 24
    var amat := StandardMaterial3D.new(); amat.albedo_color = Color("#9a958e"); amat.roughness = 1.0; ash.mesh = ac; ash.material_override = amat
    ash.rotation.x = PI / 2; ash.position = Vector3(0.0, 0.065, -0.163); _smoke.add_child(ash)
    var tip := MeshInstance3D.new(); var tm := SphereMesh.new(); tm.radius = 0.0068; tm.height = 0.009; tm.radial_segments = 16; tm.rings = 6; tip.mesh = tm
    _ember = StandardMaterial3D.new(); _ember.albedo_color = Color("#ff6a2a"); _ember.emission_enabled = true; _ember.emission = Color("#ff5a1a"); _ember.emission_energy_multiplier = 1.5
    tip.material_override = _ember; tip.rotation.x = PI / 2; tip.position = Vector3(0.0, 0.065, -0.17); _smoke.add_child(tip)
    var glow := OmniLight3D.new(); glow.light_color = Color("#ff7a2a"); glow.light_energy = 0.25; glow.omni_range = 0.25; glow.position = Vector3(0, 0.065, -0.175); _smoke.add_child(glow)
    var wisp := CPUParticles3D.new(); wisp.amount = 14; wisp.lifetime = 1.6; wisp.local_coords = false
    wisp.direction = Vector3.UP; wisp.spread = 8.0; wisp.gravity = Vector3(0.02, 0.12, 0); wisp.initial_velocity_min = 0.03; wisp.initial_velocity_max = 0.06
    wisp.scale_amount_min = 0.4; wisp.scale_amount_max = 1.0
    var wq := QuadMesh.new(); wq.size = Vector2(0.035, 0.035)
    var wm2 := StandardMaterial3D.new(); wm2.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; wm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    wm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; wm2.vertex_color_use_as_albedo = true; wm2.albedo_texture = _soft_dot(); wq.material = wm2; wisp.mesh = wq
    wisp.scale_amount_min = 0.6; wisp.scale_amount_max = 1.8
    var grow := Curve.new(); grow.add_point(Vector2(0, 0.4)); grow.add_point(Vector2(1, 1.6)); wisp.scale_amount_curve = grow
    var wg := Gradient.new(); wg.set_color(0, Color(0.9, 0.9, 0.9, 0.35)); wg.set_color(1, Color(0.85, 0.85, 0.85, 0.0)); wisp.color_ramp = wg
    wisp.position = Vector3(0, 0.072, -0.17); _smoke.add_child(wisp)
    _puff = CPUParticles3D.new(); _puff.emitting = false; _puff.amount = 16; _puff.lifetime = 2.0; _puff.one_shot = true; _puff.explosiveness = 0.15
    _puff.direction = Vector3(0, 0.4, -1); _puff.spread = 25.0; _puff.initial_velocity_min = 0.25; _puff.initial_velocity_max = 0.6; _puff.gravity = Vector3(0, 0.18, 0)
    _puff.scale_amount_min = 0.12; _puff.scale_amount_max = 0.35; _puff.local_coords = false
    var pq := QuadMesh.new(); pq.size = Vector2(0.22, 0.22)
    var pmat2 := StandardMaterial3D.new(); pmat2.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; pmat2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    pmat2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; pmat2.vertex_color_use_as_albedo = true; pmat2.albedo_texture = _soft_dot(); pq.material = pmat2; _puff.mesh = pq
    var pg := Gradient.new(); pg.set_color(0, Color(0.88, 0.88, 0.88, 0.18)); pg.set_color(1, Color(0.8, 0.8, 0.8, 0.0)); _puff.color_ramp = pg
    _puff.position = Vector3(0.02, -0.13, -0.55); camera.add_child(_puff)
    for n in [_bread, _mug, _smoke]:
        for m in n.get_children():
            if m is GeometryInstance3D: (m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A soft round blob (bright in the middle, fading to nothing at the edge) so smoke looks like smoke, not squares.
func _soft_dot() -> GradientTexture2D:
    var t := GradientTexture2D.new(); t.width = 64; t.height = 64; t.fill = GradientTexture2D.FILL_RADIAL
    t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5)
    var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.add_point(0.45, Color(1, 1, 1, 0.55)); g.set_color(2, Color(1, 1, 1, 0)); t.gradient = g
    return t


## The Talwar of the Tenth Seal: a curved Indian sword with a soft golden glow along the blade.
func _talwar_model() -> Node3D:
    var t := _held_model("res://assets/castle/talwar/talwar.glb", 0.95, Vector3(0.3, -0.36, -0.55), Vector3(-0.35, 0.3, -0.25))
    var glow := OmniLight3D.new(); glow.light_color = Color("#ffd27a"); glow.light_energy = 0.7; glow.omni_range = 2.2; glow.position = Vector3(0, 0.25, 0); t.add_child(glow)
    for m in t.find_children("*", "MeshInstance3D", true, false):
        var mi: MeshInstance3D = m
        for si in mi.get_surface_override_material_count():
            var base: Material = mi.mesh.surface_get_material(si)
            if base is StandardMaterial3D and String(base.resource_name).to_lower().contains("blade") and not String(base.resource_name).to_lower().contains("cover"):
                var g: StandardMaterial3D = base.duplicate(); g.emission_enabled = true; g.emission = Color("#ffcf6a"); g.emission_energy_multiplier = 0.35; g.metallic = 0.9; g.roughness = 0.2
                mi.set_surface_override_material(si, g)
    var hand := _arm(Vector3(0.3, -0.35, 1.0)); hand.position = Vector3(0, -0.2, 0); hand.rotation = Vector3(-0.2, 0, 0); t.add_child(hand)
    return t


func _held_model(path: String, length: float, at: Vector3, rot: Vector3) -> Node3D:
    var holder := Node3D.new()
    var inst: Node3D = (load(path) as PackedScene).instantiate()
    holder.add_child(inst)
    var aabb: AABB = world._scene_aabb(inst) if world else AABB(Vector3.ZERO, Vector3.ONE)
    var s := length / maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
    inst.scale = Vector3.ONE * s
    inst.position = -aabb.get_center() * s
    # Stand the longest axis upright so the blade/handle points forward-up
    if aabb.size.x >= aabb.size.y and aabb.size.x >= aabb.size.z:
        inst.rotate_z(PI / 2)
    elif aabb.size.z >= aabb.size.y:
        inst.rotate_x(PI / 2)
    for m in inst.find_children("*", "MeshInstance3D", true, false):
        (m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    holder.position = at; holder.rotation = rot
    holder.set_meta("rest", at); holder.set_meta("rest_rot", rot)
    hands.add_child(holder)
    return holder


## A long gun from the uploaded models, turned so its barrel points ahead, held in both hands.
func _gun_model(w: Dictionary) -> Node3D:
    var holder := Node3D.new()
    var inst: Node3D = (load(w.model) as PackedScene).instantiate()
    var pivot := Node3D.new(); pivot.add_child(inst); holder.add_child(pivot)
    pivot.rotation_degrees.y = w.turn
    var aabb: AABB = world._scene_aabb(inst) if world else AABB(Vector3.ZERO, Vector3.ONE)
    var s: float = w.length / maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
    inst.scale = Vector3.ONE * s
    inst.position = -aabb.get_center() * s
    for m in inst.find_children("*", "MeshInstance3D", true, false):
        (m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var L: float = w.length
    var right := _arm(Vector3(0.3, -0.7, 1.0)); right.position = Vector3(0, -0.07, L * 0.18); right.rotation.x = 0.2; holder.add_child(right)
    var left := _arm(Vector3(-0.8, -0.6, 0.7), true); left.position = Vector3(-0.01, -0.05, -L * 0.22); holder.add_child(left)
    holder.position = Vector3(0.17, -0.2, -0.5)
    hands.add_child(holder)
    holder.visible = false
    return holder


func select(n: int) -> void:
    if not unlocked(n):
        get_tree().call_group("hud", "show_message", "%s unlocks with %s." % [WEAPONS[n].name, WEAPONS[n].why])
        return
    slot = n
    for k in held:
        held[k].visible = k == n
    Synth.play("click", -8.0)
    slot_changed.emit(n)


## Looking around by dragging a finger on the right side of the screen (phones).
func touch_look(rel: Vector2) -> void:
    if not controls_enabled: return
    var s := 0.0045 * Settings.sensitivity
    rotate_y(-rel.x * s)
    pitch = clampf(pitch - rel.y * s * (-1.0 if Settings.invert_y else 1.0), -1.45, 1.45)
    head.rotation.x = pitch


func held_name() -> String:
    return String(WEAPONS[slot].name).to_lower()


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
    if not controls_enabled:
        return
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        var s := 0.0022 * Settings.sensitivity
        rotate_y(-event.relative.x * s)
        pitch = clampf(pitch - event.relative.y * s * (-1.0 if Settings.invert_y else 1.0), -1.45, 1.45)
        head.rotation.x = pitch
    elif event.is_action_pressed("next_weapon"):
        var next := slot
        for k in 8:
            next = wrapi(next + 1, 1, 9)
            if unlocked(next): break
        select(next)
    elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Settings.is_touch():
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        get_viewport().set_input_as_handled()
    elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
        var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
        var next := slot
        for k in 8:
            next = wrapi(next + step, 1, 9)
            if unlocked(next): break
        select(next)
    elif event.is_action_pressed("slot_1"): select(1)
    elif event.is_action_pressed("slot_2"): select(2)
    elif event.is_action_pressed("slot_3"): select(3)
    elif event.is_action_pressed("slot_4"): select(4)
    elif event.is_action_pressed("slot_5"): select(5)
    elif event.is_action_pressed("slot_6"): select(6)
    elif event.is_action_pressed("slot_7"): select(7)
    elif event.is_action_pressed("slot_8"): select(8)
    elif event.is_action_pressed("interact"): interact()
    elif event.is_action_pressed("bandage"): Net.act("bandage")
    elif event.is_action_pressed("flare"): Net.act("flare", {"at": global_position + Vector3(0, 0.1, 0)})
    elif event.is_action_pressed("eat"): Net.act("eat")
    elif event.is_action_pressed("torch"): toggle_torch()
    elif event.is_action_pressed("skill"): use_skill()
    elif event.is_action_pressed("drink"): Net.act("drink")
    elif event.is_action_pressed("smoke") and _consume_t < 0.0: play_consume("smoke")


func _physics_process(delta: float) -> void:
    _cool -= delta
    var input := Vector2.ZERO
    if controls_enabled:
        input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
    var sprint := SPRINT * (1.16 if Net.my_role == 0 else 1.0)    # Scouts run faster
    var speed := sprint if controls_enabled and Input.is_action_pressed("sprint") and input.y < 0 else WALK
    if Time.get_ticks_msec() * 0.001 < _dash_until: speed = SPRINT * 1.9     # Scout's dash
    if Time.get_ticks_msec() * 0.001 < chill_until: speed *= 0.5              # frozen
    # Climbers, and anyone carrying climbing picks, can scale cliffs and steep slopes
    var climber: bool = Net.my_role == 1 or int(Net.my_info().get("picks", 0)) > 0
    floor_max_angle = deg_to_rad(78.0 if climber else 50.0)
    # ---- water: wading slows you, deep water floats you (Space swims up, Ctrl or Q dives)
    var surface: float = world.water_surface(global_position.x, -global_position.z) if world else -INF
    var depth := surface - global_position.y
    var was_swimming := swimming
    swimming = depth > 1.15
    if depth > 0.15 and not was_wet:
        _splash(Vector3(global_position.x, surface, global_position.z), clampf(-velocity.y / 6.0, 0.3, 1.0))
    was_wet = depth > 0.15
    if depth > 0.15:
        speed *= lerpf(1.0, 0.55, clampf(depth / 1.1, 0.0, 1.0))
    if swimming:
        var swim_speed := 3.4 if controls_enabled and Input.is_action_pressed("sprint") else 2.6
        var look_dir := (-camera.global_transform.basis.z * -input.y + transform.basis.x * input.x)
        velocity.x = lerpf(velocity.x, look_dir.x * swim_speed, clampf(delta * 3.0, 0, 1))
        velocity.z = lerpf(velocity.z, look_dir.z * swim_speed, clampf(delta * 3.0, 0, 1))
        var float_at := surface - 1.32 + sin(Time.get_ticks_msec() * 0.003) * 0.04     # head and shoulders above water
        if controls_enabled and Input.is_action_pressed("jump"): float_at = surface - 0.95
        if controls_enabled and Input.is_action_pressed("dive"): float_at = surface - 3.0
        velocity.y = lerpf(velocity.y, (float_at - global_position.y) * 3.0, clampf(delta * 4.0, 0, 1))
        if Vector2(velocity.x, velocity.z).length() > 0.6:
            _stroke -= delta
            if _stroke <= 0.0:
                _stroke = 1.1; Synth.play("stroke", -10.0, randf_range(0.9, 1.1))
        move_and_slide()
        get_tree().call_group("hud", "set_underwater", camera.global_position.y < surface - 0.05)
        _animate_hands(delta, 0.0)
        _update_focus()
        _send_pose(delta)
        return
    get_tree().call_group("hud", "set_underwater", false)
    if is_on_floor():
        velocity.x = lerpf(velocity.x, dir.x * speed, clampf(delta * 12.0, 0, 1))
        velocity.z = lerpf(velocity.z, dir.z * speed, clampf(delta * 12.0, 0, 1))
        if controls_enabled and Input.is_action_just_pressed("jump"):
            velocity.y = JUMP
    else:
        velocity.x = lerpf(velocity.x, dir.x * speed, clampf(delta * 2.5, 0, 1))
        velocity.z = lerpf(velocity.z, dir.z * speed, clampf(delta * 2.5, 0, 1))
        velocity.y -= GRAVITY * delta
    if _knock.length() > 0.05:
        velocity.x += _knock.x * delta * 9.0; velocity.z += _knock.z * delta * 9.0
        _knock = _knock.move_toward(Vector3.ZERO, delta * 22.0)
    if is_on_floor() and dir != Vector3.ZERO:
        _step_up(dir * maxf(speed * delta, 0.12))
    move_and_slide()
    var floor_limit := Island.CAVE_Y - 14.0 if Island.cave_zone(global_position.x) else (-25.0 if Island.valley_zone(global_position.x) or Island.snow_zone(global_position.x) else Island.SEA - 6.0)
    if global_position.y < floor_limit:
        respawn()
    var flat := Vector2(velocity.x, velocity.z).length()
    if is_on_floor() and flat > 0.5:
        _bob += delta * flat * 1.9
        _step += flat * delta
        if _step > (1.9 if speed > WALK else 1.5):
            _step = 0.0
            Synth.play("stroke" if was_wet else "step", -14.0, randf_range(0.9, 1.1))
    if controls_enabled and Input.is_action_pressed("fire") and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Settings.is_touch()):
        attack()
    _animate_hands(delta, flat)
    _check_checkpoints()
    _auto_loot(delta)
    _ridge_hint(delta)
    # molten floor in the lava hall
    if Island.in_lava(global_position) and is_on_floor():
        _burn -= delta
        if _burn <= 0.0:
            _burn = 0.5
            Net.act("burn")
            if not Net.peaceful():
                get_tree().call_group("hud", "show_message", "The molten rock burns! Get back on the stones.")
    _update_focus()
    _send_pose(delta)


func _send_pose(delta: float) -> void:
    _send -= delta
    if _send <= 0.0 and multiplayer.multiplayer_peer:
        _send = 0.05
        Net.pose.rpc(global_position, rotation.y, pitch, held_name() + ("+torch" if torch_light and torch_light.visible else ""))
        if Net.is_host(): Net.positions[1] = global_position


## Climb stairs and ledges up to 0.55 m (stepwell steps, shrine steps, rocks) instead of getting stuck.
func _step_up(motion: Vector3) -> void:
    var t := global_transform
    if not test_move(t, motion):
        return
    for h in [0.3, 0.55]:
        var up := Vector3(0, h, 0)
        if test_move(t, up):
            return
        var t2 := t.translated(up + motion)
        if not test_move(t.translated(up), motion):
            # only step onto real footing (a stair tread or ledge), never up a cliff face
            var hit := KinematicCollision3D.new()
            if test_move(t2, Vector3(0, -(h + 0.25), 0), hit) and hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
                global_position += up + motion * 0.5
            return


func _animate_hands(delta: float, flat: float) -> void:
    _kick = move_toward(_kick, 0.0, delta * 6.0)
    _swing = move_toward(_swing, 0.0, delta * 3.2)
    var amt := clampf(flat / SPRINT, 0.0, 1.0)
    hands.position = Vector3(cos(_bob) * 0.012 * amt, -absf(sin(_bob)) * 0.02 * amt, _kick * 0.08)
    hands.rotation = Vector3(_kick * 0.25, 0, 0)
    _muzzle.light_energy = maxf(0.0, _muzzle.light_energy - delta * 40.0)
    for k in [2, 3]:
        var h: Node3D = held[k]
        var rest: Vector3 = h.get_meta("rest_rot")
        var t := sin(clampf(_swing, 0.0, 1.0) * PI)
        h.rotation = rest + Vector3(-1.1 * t, 0.6 * t, -0.5 * t)
        h.position = (h.get_meta("rest") as Vector3) + Vector3(-0.12 * t, 0.04 * t, -0.12 * t)
    camera.rotation.x = _kick * 0.03
    var want_fov: float = Settings.fov
    if WEAPONS[slot].has("zoom") and controls_enabled and Input.is_action_pressed("aim"):
        want_fov = WEAPONS[slot].zoom
    camera.fov = lerpf(camera.fov, want_fov, clampf(delta * 12.0, 0, 1))
    _shake = move_toward(_shake, 0.0, delta * 1.5)
    camera.h_offset = randf_range(-1, 1) * 0.06 * _shake
    camera.v_offset = randf_range(-1, 1) * 0.06 * _shake
    # the gun or blade (and the hands holding it) go away while eating, drinking or smoking
    hands.visible = _consume_t < 0.0 and not (WEAPONS[slot].has("zoom") and camera.fov < 45.0)
    if _consume_t >= 0.0:
        _consume_t += delta
        var total: float = CONSUME_TIME[_consume_kind]
        if has_meta("freeze_u"): _consume_t = total * float(get_meta("freeze_u"))   # testing only
        var u := _consume_t / total
        # raise (0-0.2), hold at the mouth (0.2-0.75), lower (0.75-1)
        var lift := smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.75, 1.0, u))
        var rest := Vector3(-0.12, -0.7, -0.42)
        var mouth: Vector3 = {"bread": Vector3(-0.09, -0.2, -0.31), "beer": Vector3(-0.07, -0.21, -0.34), "smoke": Vector3(-0.1, -0.19, -0.28)}[_consume_kind]
        _left.position = rest.lerp(mouth, lift)
        var chew := sin(_consume_t * 14.0) * 0.012 * lift
        match _consume_kind:
            "bread":
                _left.rotation = Vector3(0.1 * lift, 0.4 * lift, 0)
                _left.position.y += chew
                # the loaf gets shorter with each bite
                var bites := floorf(clampf((u - 0.3) / 0.15, 0.0, 3.0))
                _bread.get_node("Loaf").scale = Vector3(1.0, 1.0 - bites * 0.2, 1.0)
            "beer":
                var sip := smoothstep(0.26, 0.5, u) * (1.0 - smoothstep(0.72, 0.85, u))
                _left.rotation = Vector3(sip * 0.95, 0.15 * lift, 0)
                _left.position.y += sin(_consume_t * 40.0) * 0.003 * sip    # gulping
                _set_beer_level(1.0 - 0.6 * smoothstep(0.3, 0.75, u))
                _bubbles.emitting = true
            "smoke":
                _left.rotation = Vector3(0.1 * lift, -0.6 * lift, 0)
                _ember.emission_energy_multiplier = 1.5 + 5.0 * smoothstep(0.25, 0.6, u) * (1.0 - smoothstep(0.6, 0.7, u))
                if u > 0.72 and not _puff.emitting and _puff.get_meta("done", false) == false:
                    _puff.set_meta("done", true); _puff.restart(); _puff.emitting = true
        hands.position.y -= lift * 0.18
        hands.rotation.z = -0.25 * lift
        if u >= 1.0:
            _consume_t = -1.0; _left.visible = false; _bubbles.emitting = false


# ------------------------------------------------------------------ actions
func _ray(length: float, dir := Vector3.ZERO) -> Dictionary:
    var from := camera.global_position
    if dir == Vector3.ZERO:
        dir = -camera.global_transform.basis.z
    var to := from + dir * length
    var q := PhysicsRayQueryParameters3D.create(from, to)
    q.exclude = [get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    if hit.is_empty():
        return {"position": to, "collider": null}
    return hit


func attack() -> void:
    if _cool > 0.0 or _consume_t >= 0.0:
        return
    var w: Dictionary = WEAPONS[slot]
    _cool = w.rate
    if not w.melee:
        if int(Net.my_info().get("ammo", 0)) <= 0:
            Synth.play("empty", -6.0)
            _cool = 0.4
            return
        Net.act("shot")
        Synth.play("pistol", -3.0 + (3.0 if slot == 4 else 0.0), w.get("pitch", 1.0) * randf_range(0.96, 1.04))
        _kick = 1.0
        _muzzle.light_energy = 6.0
        get_tree().call_group("hud", "shot_fired")
    else:
        _swing = 1.0
        Synth.play("sword" if slot == 8 else ("knife" if slot == 2 else "axe"), -4.0 if slot != 8 else -1.0)
    var muzzle := camera.global_position + camera.global_transform.basis * Vector3(0.22, -0.14, -0.7)
    if not w.melee:
        _kick = w.get("kick", 1.0)
        # shotguns throw a spread of pellets; automatic rifles drift a little as you hold the trigger
        var pellets: int = w.get("pellets", 1)
        for k in pellets:
            var spread: float = w.get("spread", 0.0)
            var dir := -camera.global_transform.basis.z
            if spread > 0.0:
                dir = (dir + camera.global_transform.basis.x * randf_range(-spread, spread) + camera.global_transform.basis.y * randf_range(-spread, spread)).normalized()
            var h := _ray(w.range, dir)
            if k < 3:
                world.tracer(muzzle, h.position, Island.ROLE_COLORS[Net.my_role])
                if multiplayer.multiplayer_peer:
                    Net.shot.rpc(muzzle, h.position)
            _apply_hit(w, h)
        return
    var hit := _ray(w.range)
    var c = hit.collider
    if c and c.has_meta("foe"):
        var dmg: int = w.dmg + (4 if Net.my_info().get("role", 0) == 0 and not w.melee else 0)
        Net.act("hit_foe", {"id": c.get_meta("foe"), "dmg": dmg, "w": slot})
        if slot == 8: _talwar_spark(hit.position)
        Synth.play("hit", -2.0)
        get_tree().call_group("hud", "hit_marker")
    elif c and c.has_meta("tree") and w.melee:
        # chop timber: the axe gets a good bite, the knife barely scratches
        if slot == 3:
            Net.act("chop", {"id": c.get_meta("tree")})
            Synth.play("hit", -3.0, 0.7)
            _wood_chips(hit.position, hit.get("normal", Vector3.UP))
        else:
            get_tree().call_group("hud", "show_message", "Use the axe (3) to chop timber.")
    elif c and not w.melee:
        _impact(hit.position, hit.get("normal", Vector3.UP))


func _apply_hit(w: Dictionary, hit: Dictionary) -> void:
    var c = hit.collider
    if c and c.has_meta("foe"):
        var dmg: int = w.dmg + (4 if Net.my_info().get("role", 0) == 0 and slot == 1 else 0)
        Net.act("hit_foe", {"id": c.get_meta("foe"), "dmg": dmg, "w": slot})
        Synth.play("hit", -2.0)
        get_tree().call_group("hud", "hit_marker")
    elif c:
        _impact(hit.position, hit.get("normal", Vector3.UP))


## The Talwar bites: a burst of golden sparks where it lands.
func _talwar_spark(at: Vector3) -> void:
    var p := CPUParticles3D.new(); p.one_shot = true; p.emitting = true; p.amount = 24; p.lifetime = 0.5; p.explosiveness = 1.0
    p.spread = 180.0; p.initial_velocity_min = 2.0; p.initial_velocity_max = 5.0; p.gravity = Vector3(0, -6, 0); p.scale_amount_min = 0.5; p.scale_amount_max = 1.2
    var q := SphereMesh.new(); q.radius = 0.03; q.height = 0.06
    var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color("#ffd27a"); q.material = m; p.mesh = q
    world.add_child(p); p.global_position = at
    get_tree().create_timer(1.0).timeout.connect(p.queue_free)


func _impact(at: Vector3, normal: Vector3) -> void:
    var p := CPUParticles3D.new(); p.one_shot = true; p.emitting = true; p.amount = 10; p.lifetime = 0.45; p.explosiveness = 1.0
    p.direction = normal; p.spread = 35.0; p.initial_velocity_min = 1.5; p.initial_velocity_max = 3.5; p.gravity = Vector3(0, -9, 0)
    var box := BoxMesh.new(); box.size = Vector3.ONE * 0.03
    var m := StandardMaterial3D.new(); m.albedo_color = Color("#8a7a62"); box.material = m; p.mesh = box
    world.add_child(p); p.global_position = at
    get_tree().create_timer(1.0).timeout.connect(p.queue_free)


var _hint_cd := 0.0


## Bumping into the Broken Ridge (or the cave's high ledge) without a way up explains what to do.
func _ridge_hint(delta: float) -> void:
    _hint_cd -= delta
    if _hint_cd > 0.0 or floor_max_angle > deg_to_rad(60.0): return
    var n := -global_position.z
    var at_ridge: bool = absf(n - Island.RIDGE_N) < 3.5 and not Net.state.get("flags", {}).get("ladder", false) and global_position.x < Island.CAVE_X0
    var at_ledge: bool = absf(global_position.x - Island.LEDGE_X) < 3.5 and not Net.state.get("flags", {}).get("ladder2", false)
    if not (at_ridge or at_ledge): return
    if not (is_on_wall() or (is_on_floor() and get_floor_angle() > deg_to_rad(40.0))): return
    _hint_cd = 10.0
    var have := int(Net.my_info().get("ladder", 0)) > 0
    var msg := "Too steep to climb. " + ("You have a rope ladder: go to the glowing anchor and press E." if have else "Chop 6 timber with the axe (3), craft a Rope ladder in your backpack (B), then fix it at the glowing anchor (E). Climbing picks or the Climber role also work.")
    get_tree().call_group("hud", "show_message", msg)


var skill_ready := 0.0
var _dash_until := 0.0


## R: this traveller's class skill.
func use_skill() -> void:
    var now := Time.get_ticks_msec() * 0.001
    var sk: Dictionary = Island.SKILLS[Net.my_role]
    if now < skill_ready:
        get_tree().call_group("hud", "show_message", "%s is ready in %d s." % [sk.name, int(ceil(skill_ready - now))])
        return
    skill_ready = now + float(sk.cd)
    match Net.my_role:
        0:
            _dash_until = now + 3.0
            Synth.play("surf", -6.0, 2.0)
            get_tree().call_group("hud", "show_message", "Dash!")
        1:
            var fwd := -transform.basis.z
            velocity = Vector3(fwd.x * 9.0, 11.5, fwd.z * 9.0); global_position.y += 0.1
            _knock = Vector3(fwd.x, 0, fwd.z) * 6.0
            Synth.play("stroke", -4.0, 0.8)
    Net.act("skill")


## A burning torch held high: lights up the caves and the night.
func toggle_torch() -> void:
    if torch_light == null:
        # just a warm glow around you (no flame in front of your eyes): bright close by, fading out over a few metres
        torch_light = OmniLight3D.new(); torch_light.light_color = Color("#ffbe78"); torch_light.light_energy = 3.2
        torch_light.omni_range = 9.0; torch_light.omni_attenuation = 1.2; torch_light.shadow_enabled = false
        torch_light.position = Vector3(0.0, 0.5, 0.2); head.add_child(torch_light)
        torch_light.visible = false
        # the torch itself, held low in the left hand at the edge of the view, so you can still aim and shoot
        var held := Node3D.new(); held.name = "HeldTorch"; held.position = Vector3(-0.46, -0.46, -0.62); held.rotation = Vector3(0.35, 0.0, 0.25)
        camera.add_child(held)
        var stick := MeshInstance3D.new(); var sc := CylinderMesh.new(); sc.top_radius = 0.022; sc.bottom_radius = 0.017; sc.height = 0.42; stick.mesh = sc
        var wood := StandardMaterial3D.new(); wood.albedo_color = Color("#5a3d22"); wood.roughness = 0.9; stick.material_override = wood; held.add_child(stick)
        var wrap := MeshInstance3D.new(); var wc := CylinderMesh.new(); wc.top_radius = 0.034; wc.bottom_radius = 0.028; wc.height = 0.08; wrap.mesh = wc
        var cloth := StandardMaterial3D.new(); cloth.albedo_color = Color("#3a2a1c"); wrap.material_override = cloth; wrap.position.y = 0.2; held.add_child(wrap)
        var hand := MeshInstance3D.new(); var hb := BoxMesh.new(); hb.size = Vector3(0.07, 0.08, 0.07); hand.mesh = hb
        var skin := StandardMaterial3D.new(); skin.albedo_color = Color("#d8a07a"); hand.material_override = skin; hand.position.y = -0.1; held.add_child(hand)
        var flame := CPUParticles3D.new(); flame.amount = 18; flame.lifetime = 0.35; flame.local_coords = true
        flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; flame.emission_sphere_radius = 0.015
        flame.direction = Vector3.UP; flame.spread = 12.0; flame.gravity = Vector3(0, 0.6, 0); flame.initial_velocity_min = 0.12; flame.initial_velocity_max = 0.25
        flame.scale_amount_min = 0.5; flame.scale_amount_max = 1.0
        var fq := QuadMesh.new(); fq.size = Vector2(0.05, 0.07)
        var fm := StandardMaterial3D.new(); fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; fm.vertex_color_use_as_albedo = true; fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
        fm.albedo_texture = world._flame_tex(); fq.material = fm; flame.mesh = fq
        var g := Gradient.new(); g.set_color(0, Color(1.0, 0.85, 0.4, 0.95)); g.set_color(1, Color(0.9, 0.25, 0.02, 0.0)); flame.color_ramp = g
        flame.position.y = 0.25; held.add_child(flame)
        torch_light.set_meta("held", held)
    torch_light.visible = not torch_light.visible
    (torch_light.get_meta("held") as Node3D).visible = torch_light.visible
    Synth.play("fire" if torch_light.visible else "click", -8.0)


func _on_consumed(kind: String) -> void:
    match kind:
        "bread", "beer", "smoke":
            play_consume(kind)
        "fill":   # refilling canteens: take a long drink
            Synth.play("pickup", -8.0); play_consume("beer")
        "cook":   # cooking at the fire: taste the first bread
            Synth.play("fire", -6.0); play_consume("bread")
        "pickup":
            Synth.play("pickup", -8.0)


## Beer fill: 1 = full glass, 0 = empty. Moves the liquid top and the foam head together.
func _set_beer_level(fill: float) -> void:
    var bottom := 0.046
    var h := lerpf(0.02, 0.135, clampf(fill, 0.0, 1.0))
    _beer.scale = Vector3(1, h, 1)
    _beer.position = Vector3(0, bottom + h * 0.5, -0.07)
    _foam.position = Vector3(0, bottom + h + 0.011, -0.07)
    _bubbles.emission_box_extents.y = 0.004
    _bubbles.lifetime = maxf(0.25, h / 0.08)


func play_consume(kind: String) -> void:
    _consume_kind = kind; _consume_t = 0.0; _left.visible = true
    _bread.visible = kind == "bread"; _mug.visible = kind == "beer"; _smoke.visible = kind == "smoke"
    _bread.get_node("Bite").visible = false; _bread.get_node("Loaf").scale = Vector3.ONE
    _set_beer_level(1.0); _bubbles.emitting = kind == "beer"
    _puff.set_meta("done", false)
    var snd: String = {"bread": "eat", "beer": "gulp", "smoke": "click"}[kind]
    for k in 3:
        get_tree().create_timer(0.5 + k * 0.45).timeout.connect(func(): if kind != "smoke": Synth.play(snd, -5.0))
    if multiplayer.multiplayer_peer:
        Net.emote.rpc(kind)     # your crew sees you eat, drink or smoke


func _splash(at: Vector3, strength: float) -> void:
    Synth.play("splash", lerpf(-12.0, -2.0, strength), randf_range(0.9, 1.1))
    var p := CPUParticles3D.new(); p.one_shot = true; p.emitting = true; p.amount = int(20 + 30 * strength); p.lifetime = 0.9; p.explosiveness = 0.9
    p.direction = Vector3.UP; p.spread = 35.0; p.initial_velocity_min = 1.5 * strength + 1.0; p.initial_velocity_max = 4.0 * strength + 1.5; p.gravity = Vector3(0, -9.8, 0)
    p.scale_amount_min = 0.4; p.scale_amount_max = 1.0
    var q := QuadMesh.new(); q.size = Vector2(0.18, 0.18)
    var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(0.9, 0.97, 1.0, 0.75); m.albedo_texture = world._flame_tex(); q.material = m; p.mesh = q
    world.add_child(p); p.global_position = at
    get_tree().create_timer(1.5).timeout.connect(p.queue_free)


func _wood_chips(at: Vector3, normal: Vector3) -> void:
    var p := CPUParticles3D.new(); p.one_shot = true; p.emitting = true; p.amount = 14; p.lifetime = 0.7; p.explosiveness = 1.0
    p.direction = normal; p.spread = 50.0; p.initial_velocity_min = 1.5; p.initial_velocity_max = 3.5; p.gravity = Vector3(0, -9, 0)
    var box := BoxMesh.new(); box.size = Vector3(0.05, 0.02, 0.08)
    var m := StandardMaterial3D.new(); m.albedo_color = Color("#c79a5c"); box.material = m; p.mesh = box
    world.add_child(p); p.global_position = at
    get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func _update_focus() -> void:
    var hit := _ray(3.6)
    var c = hit.collider
    var info: Dictionary = {}
    if c and c.has_meta("interact"):
        info = c.get_meta("interact")
    elif c and c.get_parent() and c.get_parent().has_meta("interact"):
        info = c.get_parent().get_meta("interact")
    if info != _focus:
        _focus = info
        prompt_changed.emit(_prompt_for(info))


func _prompt_for(info: Dictionary) -> String:
    if info.is_empty():
        return ""
    var flags: Dictionary = Net.state.get("flags", {})
    match info.kind:
        "seal": return "E  Read the seal"
        "sign": return "E  Read the sign: " + (Island.OPTIONS2 if info.get("chapter", 1) == 2 else Island.OPTIONS)[info.i]
        "remains": return "E  Read the traveller's journal"
        "remains3": return "E  Read the traveller's journal"
        "cave": return "E  Enter the cave behind the waterfall" if Net.state.get("won2", false) else "A cave behind the falling water... claim the second seal first."
        "cave_exit": return "E  Go back out to the waterfall"
        "ladder":
            if flags.get("ladder2" if info.i == 1 else "ladder", false): return "Rope ladder: walk up it"
            if int(Net.my_info().get("ladder", 0)) > 0: return "E  Fix your rope ladder to the ridge"
            return "Too steep. Craft a rope ladder (B, 6 timber) or climbing picks to get up."

        "jgate": return "The Jungle Gate is open." if Net.state.get("won", false) else "Sealed. Claim the first seal to open the Jungle Gate."
        "warm": return "E  Cook %d raw meat" % Net.my_info().get("raw", 0) if int(Net.my_info().get("raw", 0)) > 0 else "E  Warm your hands"
        "journal": return "E  Read the castaway's journal"
        "fire": return "E  Cook %d raw meat" % Net.my_info().get("raw", 0) if int(Net.my_info().get("raw", 0)) > 0 else "E  Warm your hands (bring raw meat to cook)"
        "drop": return "E  Collect loot"
        "spring": return "E  Fill canteens"
        "chest":
            var key: String = info.key
            if flags.get(key, false): return "Empty"
            if key.begins_with("satchel") or key.begins_with("c3satchel"): return "E  Search the traveller's satchel"
            if key.begins_with("stash"): return "E  Open the bandits' stash"
            if key.contains("arena"): return "E  Open the Guardian's chest"
            return "E  Open the chest"
        "gate":
            if info.get("chapter", 1) == 4:
                return "" if flags.get("c4gate", false) else "E  Answer the city gate's question"
            var two: bool = info.get("chapter", 1) == 2
            return "" if flags.get(("c2gate%d" if two else "gate%d") % info.i, false) else "E  Inspect the " + (Island.OPTIONS2 if two else Island.OPTIONS)[info.i] + " gate"
        "claim": return {3: "E  Take the third seal", 4: "E  Take the sixth seal", 6: "E  Take the fourth seal", 7: "E  Take the fifth seal"}.get(info.get("chapter", 1), "E  Search the altar")
        "remains4": return "E  Read the traveller's journal"
        "c4_exit": return "E  Follow the cold air up to daylight" if Net.state.get("won3", false) else "A cold draught... the way is blocked until the Fire Guardian falls."
        "sn_back": return "E  Go back into the Ember Caves"
        "sn_pass": return "E  Take the pass to the castle on the next peak" if Net.state.get("wonice", false) else "The pass is choked with ice... take the seal from the altar first."
        "cs_back": return "E  Go back to the Frozen Pass"
        "cs_exit": return "E  Go down to the river valley" if Net.state.get("wonghost", false) else "Locked. Take the castle's seal first."
        "cs_lantern":
            var h := int(Net.state.get("cs_lantern", 0))
            if h == Net.me() or h == -2: return "E  Put the ghost lantern back"
            return "E  Pick up the ghost lantern" if h == 0 else "Someone is carrying the lantern"
        "cs_plate":
            if Net.players.size() <= 1 and not flags.get("cs_boo_plate", false) and not flags.get("cs_lever1", false): return "E  Ask Boo to sit on the plate"
            return "Stand on the plate to lift the gate"
        "cs_lever":
            var on: bool = flags.get({1: "cs_lever1", 2: "cs_bridge", 3: "cs_twin", 4: "cs_twin"}[info.i], false)
            return "" if on else "E  Pull the lever"
        "cs_book":
            if flags.get("cs_gem_ruby", false): return ""
            return "E  Push the %s book" % info.get("key", "")
        "cs_clock":
            if flags.get("cs_gem_emerald", false): return ""
            return "E  Move the clock hands (now %d o'clock)" % int(Net.state.get("cs_clock", 12))
        "cs_sword":
            if flags.get("cs_sword", false): return ""
            var have := 0
            for g in ["cs_gem_ruby", "cs_gem_emerald", "cs_gem_sapphire"]:
                if flags.get(g, false): have += 1
            return "E  Set the gems and draw the Talwar" if have == 3 else "The Talwar is locked in the stone: %d of 3 gems" % have
        "remains_sn": return "E  Read the traveller's journal"
        "c4_back": return "E  Climb back up to the castle"
    return ""


func interact() -> void:
    if _focus.is_empty():
        return
    match _focus.kind:
        "seal": Net.act("seal", {"chapter": _focus.get("chapter", 1)}); Synth.play("chime", -6.0)
        "sign":
            if _focus.get("chapter", 1) == 2: get_tree().call_group("hud", "show_message", "Trail sign: " + Island.OPTIONS2[_focus.i])
            else: Net.act("sign", {"i": _focus.i})
        "remains": Net.act("remains", {"i": _focus.i}); Synth.play("chest", -8.0, 1.3)
        "ladder": Net.act("ladder", {"i": _focus.i})
        "remains3": Net.act("remains3", {"i": _focus.i}); Synth.play("chest", -8.0, 1.3)
        "remains4": Net.act("remains4", {"i": _focus.i}); Synth.play("chest", -8.0, 1.3)
        "c4_exit":
            if Net.state.get("won3", false):
                global_position = Island.sn_point(Island.SN_X0 + 9.0, 1, 0.0, 0.4); rotation.y = -PI / 2; velocity = Vector3.ZERO
                checkpoint = 7
                Net.act("enter_snow")
                get_tree().call_group("hud", "show_message", "You climb a long, cold passage and come out into deep snow. Checkpoint reached.")
        "sn_back":
            global_position = Island.cave_point(Island.BOSS_X + 6.0, 0.0, 0.4); rotation.y = PI / 2; velocity = Vector3.ZERO
        "remains_sn": Net.act("remains_sn", {"i": _focus.i}); Synth.play("chest", -8.0, 1.3)
        "sn_pass":
            if Net.state.get("wonice", false):
                global_position = Vector3(Island.CS_CAMP_X - 10.0, Island.CS_Y + 0.4, 0.0); rotation.y = -PI / 2; velocity = Vector3.ZERO
                checkpoint = 9
                Net.act("enter_castle")
                get_tree().call_group("hud", "show_message", "Over the pass stands a crooked castle. Somewhere inside, something giggles. Checkpoint reached.")
        "cs_back":
            global_position = Island.sn_point(Island.SN_ALTAR_X + 4.0, 1, 0.0, 0.4); rotation.y = PI / 2; velocity = Vector3.ZERO
        "cs_exit":
            if Net.state.get("wonghost", false):
                global_position = Island.c4_point(Island.C4_X0 + 8.0, 0.0, 0.4); rotation.y = -PI / 2; velocity = Vector3.ZERO
                checkpoint = 5
                Net.act("enter_valley")
                get_tree().call_group("hud", "show_message", "You leave the castle by a long stair down the mountain. A warm river valley stretches east. Checkpoint reached.")
        "cs_lantern": Net.act("cs_lantern")
        "cs_plate":
            if Net.players.size() <= 1: Net.act("cs_boo_plate")
        "cs_lever": Net.act("cs_lever", {"i": _focus.i}); Synth.play("chest", -6.0, 0.7)
        "cs_book": Net.act("cs_book", {"color": _focus.get("key", "")}); Synth.play("click", -4.0, 0.7)
        "cs_clock": Net.act("cs_clock"); Synth.play("chime", -6.0, 0.5)
        "cs_sword": Net.act("cs_sword"); Synth.play("chime", -2.0, 0.8)
        "c4_back":
            global_position = Vector3(Island.CS_ALTAR_X + 4.0, Island.CS_Y + 0.4, 0.0); rotation.y = PI / 2; velocity = Vector3.ZERO
        "cave":
            if Net.state.get("won2", false):
                global_position = Island.cave_point(Island.CAVE_X0 + 4.0, 0.0, 0.4); rotation.y = -PI / 2; velocity = Vector3.ZERO
                checkpoint = maxi(checkpoint, 3)
                Net.act("enter_cave")
                get_tree().call_group("hud", "show_message", "You squeeze through behind the waterfall into the Ember Caves. Checkpoint reached.")
        "cave_exit":
            global_position = Island.pos(Island.C2_SHRINE_X[2], Island.C2_SHRINE_N - 3.0, 0.5); rotation.y = PI; velocity = Vector3.ZERO
        "warm": Net.act("fire")
        "jgate": pass
        "journal": Net.act("journal")
        "fire": Net.act("fire")
        "drop": Net.act("collect", {"id": _focus.key})
        "spring": Net.act("spring")
        "chest": Net.act("chest", {"key": _focus.key}); Synth.play("chest", -4.0)
        "gate": get_tree().call_group("hud", "open_gate", _focus.i, _focus.get("chapter", 1))
        "claim": Net.act("claim", {"i": _focus.i, "chapter": _focus.get("chapter", 1)})
    _focus = {}
