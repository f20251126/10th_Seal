extends Node
## Title screen (host or join, LAN or internet), then the island.
## Command-line options for quick testing: --host, --join=IP, --name=NAME, --role=N,
## --shot=FILE (save a screenshot after a few seconds and quit), --view=x,n,yaw,pitch.

var world: Node3D
var player: CharacterBody3D
var hud: CanvasLayer
var menu: Control
var orbit: Camera3D
var _status: Label
var _name: LineEdit
var _role: OptionButton
var _diff: OptionButton
var _addr: LineEdit
var _port: SpinBox
var _args := {}
var _t := 0.0


func _ready() -> void:
    if OS.get_name() == "Android":
        OS.request_permissions()      # the microphone, for voice chat
    for a in OS.get_cmdline_user_args():
        var kv := a.trim_prefix("--").split("=", true, 1)
        _args[kv[0]] = kv[1] if kv.size() > 1 else ""
    if not OS.is_debug_build():
        # the exported game only accepts the hosting options; the testing shortcuts (god mode, skipping chapters...) are off
        for k in _args.keys():
            if not k in ["host", "join", "name", "port", "role", "difficulty"]: _args.erase(k)
    world = preload("res://scripts/world.gd").new(); world.name = "World"; add_child(world)
    orbit = Camera3D.new(); orbit.current = true; orbit.fov = 62; world.add_child(orbit)
    _build_menu()
    Net.session_started.connect(_start)
    Net.session_ended.connect(_ended)
    Net.connection_failed.connect(func(r): _status.text = r)
    if _args.has("name"): _name.text = _args.name
    if _args.has("port"): _port.value = int(_args.port)
    if _args.has("god"): Net.invulnerable = true
    if _args.has("role"): _role.selected = int(_args.role)
    if _args.has("difficulty"): _diff.select(_diff.get_item_index(int(_args.difficulty)))
    if _args.has("host"): _host()
    elif _args.has("join"): _addr.text = _args.join; _join()
    if _args.has("log"):
        Net.roster_changed.connect(func(): print("[%s] roster: %s" % [_args.get("name", "?"), str(Net.players.values().map(func(p): return "%s/%s hp%d ammo%d" % [p.name, Island.ROLES[p.role], p.hp, p.ammo]))]))
        Net.notice.connect(func(t): print("[%s] notice: %s" % [_args.get("name", "?"), t]))
        Net.chat_received.connect(func(f, r, t, k): print("[%s] chat %s from %s: %s" % [_args.get("name", "?"), k, f, t]))
        Net.foes_moved.connect(func(p): if randi() % 15 == 0: print("[%s] creature poses: %d, tiger1 at %s" % [_args.get("name", "?"), p.size(), str(p.get("tiger1"))]))
        Net.chest_opened.connect(func(k): print("[%s] chest window: %s %s" % [_args.get("name", "?"), k, str(Net.state.chests[k])]))
    if _args.has("script_test"):
        Net.session_started.connect(func():
            await get_tree().create_timer(1.0).timeout
            Net.act("seal"); Net.act("gate", {"i": 1, "answer": 2}); Net.act("gate", {"i": 0, "answer": 0}); Net.act("shot"); Net.act("hit_foe", {"id": "bandit1", "dmg": 30}); Net.act("chest", {"key": "chest0"}); Net.act("take", {"key": "chest0", "item": "meals"}); Net.act("eat")
            await get_tree().create_timer(1.5).timeout
            print("[%s] flags: %s bandit1: %s" % [_args.get("name", "?"), str(Net.state.flags), str(Net.state.foes.bandit1)]))
    if _args.has("c2test"):
        Net.session_started.connect(func():
            await get_tree().create_timer(1.0).timeout
            Net.act("seal", {"chapter": 2}); Net.act("remains", {"i": 2}); Net.act("gate", {"i": 0, "answer": 0, "chapter": 2})
            Net.act("gate", {"i": 2, "answer": 2, "chapter": 2}); Net.act("claim", {"i": 2, "chapter": 2})
            Net.act("hit_foe", {"id": "c2guardian2", "dmg": 40}); Net.act("chest", {"key": "satchel1"}); Net.act("take", {"key": "satchel1", "item": "all"})
            await get_tree().create_timer(1.5).timeout
            print("[%s] c2 flags: %s guardian: %s" % [_args.get("name", "?"), str(Net.state.flags), str(Net.state.foes.c2guardian2)]))
    if _args.has("c3test") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            Net.state.won = true; Net.state.won2 = true; Net.set_state.rpc(Net.state)
            var cr: Node = world.creatures
            var bad := []
            for id in cr.foes:
                if not id.begins_with("c3"): continue
                var f: Dictionary = cr.foes[id]
                if not Island.in_cave(f.pos, 0.0) or absf(f.pos.y - Island.cave_floor(f.pos.x)) > 0.6: bad.append(id)
            print("c3 creatures: ", cr.foes.keys().filter(func(k): return k.begins_with("c3")).size(), " misplaced: ", bad)
            world.player._focus = {"kind": "cave"}; world.player.interact()
            await get_tree().create_timer(0.5).timeout
            print("entered cave at ", world.player.global_position, " checkpoint ", world.player.checkpoint, " on floor ", world.player.is_on_floor())
            for id in cr.foes:
                if id.begins_with("c3bandit") or id.begins_with("c3gunner"): Net.act("hit_foe", {"id": id, "dmg": 999})
            Net.act("chest", {"key": "stash3"}); Net.act("take", {"key": "stash3", "item": "all"})
            for t in ["t5", "t5", "t5", "t5", "t5", "t6", "t6", "t6", "t7", "t7"]: Net.act("chop", {"id": t})
            Net.act("craft", {"item": "torch"}); Net.act("craft", {"item": "ladder"}); Net.act("ladder", {"i": 1})
            await get_tree().create_timer(1.0).timeout
            world.player.toggle_torch()
            print("flags ", Net.state.flags, " torch lit ", world.player.torch_light != null and world.player.torch_light.visible, " unlocked7 ", world.player.unlocked(7))
            # lava
            var lava := Island.cave_point((Island.LAVA_X[0] + Island.LAVA_X[1]) * 0.5, 0.0, 0.2)
            print("lava hall: in_lava=", Island.in_lava(lava), " stones=", Island.lava_stones().size(), " stone0 in_lava=", Island.in_lava(Island.cave_point(Island.lava_stones()[2][0], Island.lava_stones()[2][1], 0.5)))
            # boss
            var hp0 := int(Net.my_info().hp)
            world.player.global_position = Island.cave_point(Island.BOSS_X - 6.0, 0.0, 0.4)
            world.player.rotation.y = -PI / 2
            for k in 6:
                await get_tree().create_timer(2.0).timeout
                print("  t=", k * 2, " me ", world.player.global_position.snapped(Vector3.ONE * 0.1), " hp ", Net.my_info().hp, " boss ", cr.foes.c3fireboss.pos.snapped(Vector3.ONE * 0.1), " breath ", cr.foes.c3fireboss.get("breath_until", 0.0) > Time.get_ticks_msec() * 0.001)
            var b: Dictionary = Net.state.foes.c3fireboss
            print("boss awake=", b.get("awake"), " hp=", b.hp, "/", b.get("max"), " player hp ", hp0, " -> ", Net.my_info().hp, " burns=", cr._burns.size())
            Net.act("claim", {"i": 0, "chapter": 3})
            for k in 4: Net.act("hit_foe", {"id": "c3fireboss", "dmg": 40})
            await get_tree().create_timer(3.0).timeout
            print("boss raged=", cr.foes.c3fireboss.get("raged"), " hp=", Net.state.foes.c3fireboss.hp)
            for k in 12: Net.act("hit_foe", {"id": "c3fireboss", "dmg": 40})
            await get_tree().create_timer(0.5).timeout
            Net.act("claim", {"i": 0, "chapter": 3}); Net.act("chest", {"key": "c3arena"})
            await get_tree().create_timer(1.0).timeout
            print("won3=", Net.state.get("won3"), " score=", Net.state.score)
            world.player._focus = {"kind": "cave_exit"}; world.player.interact()
            await get_tree().create_timer(0.5).timeout
            print("exit at ", world.player.global_position))
    if _args.has("stormtest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            Net.state.won = true; Net.state.flags["c2gate1"] = true; Net.set_state.rpc(Net.state)
            var cr: Node = world.creatures
            var g: Dictionary = cr.foes.c2guardian1
            world.player.global_position = g.origin + Vector3(0, 1.0, 9.0)
            for k in 14:
                await get_tree().create_timer(1.0).timeout
                var me: Vector3 = world.player.global_position
                print("  t=", k, " dist ", snappedf((me - g.pos).length(), 0.1), " vel ", world.player.velocity.snapped(Vector3.ONE * 0.1), " hp ", Net.my_info().hp, " twisters ", cr._twisters.size(), " awake ", Net.state.foes.c2guardian1.get("awake"))
                if k == 6: world.player.global_position = g.pos + Vector3(0, 1.0, 14.0)
                if k == 9:
                    for j in 2: Net.act("hit_foe", {"id": "c2guardian1", "dmg": 40})
            print("raged ", g.get("raged"), " hp ", Net.state.foes.c2guardian1.hp, "/", Net.state.foes.c2guardian1.get("max")))
    if _args.has("voicetest"):
        get_tree().create_timer(4.0).timeout.connect(func():
            world.set_meta("voice_test", true)
            await get_tree().create_timer(1.5).timeout
            world.remove_meta("voice_test")
            print("[%s] voice sent, talking=%s" % [_args.get("name", "?"), world.voice.talking]))
    if _args.has("voicelog"):
        get_tree().create_timer(3.0).timeout.connect(func():
            for k in 24:
                await get_tree().create_timer(0.4).timeout
                var v: Node = world.voice
                var info := []
                for id in v._voices:
                    var p: Node = v._voices[id]
                    var pb := p.get_stream_playback() as AudioStreamGeneratorPlayback
                    info.append("%d:%s free=%d skips=%d parent=%s" % [id, p.get_class(), pb.get_frames_available() if pb else -1, pb.get_skips() if pb else -1, p.get_parent().name])
                print("[%s] talkers=%s voices=%s" % [_args.get("name", "?"), str(v.talkers()), str(info)]))
    if _args.has("skilltest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            var cr: Node = world.creatures
            var w: Dictionary = cr.foes.wolf1 if cr.foes.has("wolf1") else cr.foes.values()[0]
            world.player.global_position = w.pos + Vector3(5, 1, 0)
            Net.positions[1] = world.player.global_position
            Net.state.foes[w.id].angry = true
            await get_tree().create_timer(0.3).timeout
            world.player.use_skill()
            await get_tree().create_timer(4.0).timeout
            print("skill role ", Net.my_role, " target ", w.id, " hp ", Net.state.foes[w.id].hp, "/", Net.state.foes[w.id].max, " stun ", w.get("stun_until", 0.0) > Time.get_ticks_msec() * 0.001 - 4.0, " turrets ", cr._turrets.size(), " me hp ", Net.my_info().hp, " ready in ", snappedf(world.player.skill_ready - Time.get_ticks_msec() * 0.001, 1)))
    if _args.has("c4test") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            Net.state.won = true; Net.state.won2 = true; Net.state.won3 = true; Net.state.wonice = true; Net.set_state.rpc(Net.state)
            var cr: Node = world.creatures
            var bad := []
            for id in cr.foes:
                if not id.begins_with("c4"): continue
                var f: Dictionary = cr.foes[id]
                if absf(f.pos.y - Island.height(f.pos.x, -f.pos.z)) > 0.6 and f.species != "riverboss": bad.append(id)
            print("c4 creatures: ", cr.foes.keys().filter(func(k): return k.begins_with("c4")).size(), " misplaced: ", bad)
            for holder in world.chapter4.get_children():
                if holder.get_child_count() == 0 or not String(holder.get_child(0).scene_file_path).ends_with(".glb"): continue
                var box := AABB(); var first := true
                for m in holder.find_children("*", "MeshInstance3D", true, false):
                    var b: AABB = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
                    box = b if first else box.merge(b); first = false
                var cx := box.get_center().x
                print("  ", String(holder.get_child(0).scene_file_path).get_file(), " x ", snappedf(box.position.x, 0.1), "..", snappedf(box.end.x, 0.1), " north ", snappedf(-box.end.z, 0.1), "..", snappedf(-box.position.z, 0.1), " road north at centre ", snappedf(Island.c4_n(cx), 0.1))
            world.player._focus = {"kind": "sn_pass"}; world.player.interact()
            await get_tree().create_timer(1.0).timeout
            print("valley at ", world.player.global_position.snapped(Vector3.ONE * 0.1), " on floor ", world.player.is_on_floor(), " checkpoint ", world.player.checkpoint, " water ", world.water_surface(world.player.global_position.x, -world.player.global_position.z))
            for id in cr.foes:
                if id.begins_with("c4") and (id.contains("bandit") or id.contains("gunner")) and float(cr.foes[id].origin.x) < 600.0:
                    for k in 3: Net.act("hit_foe", {"id": id, "dmg": 40})
            Net.act("chest", {"key": "stash4"})
            Net.act("seal", {"chapter": 4}); Net.act("gate", {"i": 0, "answer": 0, "chapter": 4}); Net.act("gate", {"i": 0, "answer": 1, "chapter": 4})
            await get_tree().create_timer(0.5).timeout
            print("flags ", Net.state.flags, " door visible ", world.chapter4.gate_door.visible)
            var hp0 := int(Net.my_info().hp)
            var probe := Island.c4_point(Island.C4_BATH_X - 18.0, 8.0, 6.0)
            var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(probe, probe + Vector3(0, -20, 0)))
            var bath: Node = world.chapter4.get_node_or_null("GreatBath")
            print("probe ", probe, " hit ", hit.get("position", "miss"), " collider ", hit.get("collider"), " bath bodies ", bath.find_children("*", "StaticBody3D", true, false).size() if bath else -1, " bath at ", bath.global_position if bath else null)
            world.player.global_position = Vector3(Island.C4_BATH_X - 18.0, Island.c4_ph(Island.C4_BATH_X) + 0.6, -8.0); world.player.rotation.y = -PI / 2
            for k in 7:
                await get_tree().create_timer(2.0).timeout
                var b: Dictionary = cr.foes.c4riverboss
                print("  t=", k * 2, " me ", world.player.global_position.snapped(Vector3.ONE * 0.1), " hp ", Net.my_info().hp, " boss ", b.pos.snapped(Vector3.ONE * 0.1), " waves ", cr._waves.size(), " geysers ", cr._geysers.size())
            for k in 6: Net.act("hit_foe", {"id": "c4riverboss", "dmg": 40})
            await get_tree().create_timer(2.5).timeout
            print("raged ", cr.foes.c4riverboss.get("raged"), " pool ", cr.foes.c4riverboss.get("pool_until", 0.0) > Time.get_ticks_msec() * 0.001, " hp ", Net.my_info().hp)
            for k in 12: Net.act("hit_foe", {"id": "c4riverboss", "dmg": 40})
            await get_tree().create_timer(0.5).timeout
            Net.act("claim", {"i": 0, "chapter": 4}); Net.act("chest", {"key": "c4arena"})
            await get_tree().create_timer(1.0).timeout
            print("won4=", Net.state.get("won4"), " score=", Net.state.score))
    if _args.has("sntest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            Net.state.won = true; Net.state.won2 = true; Net.state.won3 = true; Net.set_state.rpc(Net.state)
            var cr: Node = world.creatures
            var bad := []
            for id in cr.foes:
                if not id.begins_with("sn"): continue
                var f: Dictionary = cr.foes[id]
                if absf(f.pos.y - Island.height(f.pos.x, -f.pos.z)) > 0.6: bad.append(id)
            var trees := 0
            for mmi in world.find_children("*", "MultiMeshInstance3D", false, false):
                var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
                for k in mm.instance_count:
                    if mm.get_instance_transform(k).origin.x > Island.SN_X0: trees += 1
            var all_mmi := world.find_children("*", "MultiMeshInstance3D", true, false)
            var maxx := -1e9
            for mmi in all_mmi:
                var mm2: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
                for k in mm2.instance_count: maxx = maxf(maxx, mm2.get_instance_transform(k).origin.x)
            print("snow plants: ", trees, " total mmi ", all_mmi.size(), " max x ", maxx)
            print("snow creatures: ", cr.foes.keys().filter(func(k): return k.begins_with("sn")).size(), " misplaced: ", bad)
            world.player._focus = {"kind": "c4_exit"}; world.player.interact()
            await get_tree().create_timer(1.0).timeout
            print("snow at ", world.player.global_position.snapped(Vector3.ONE * 0.1), " on floor ", world.player.is_on_floor(), " checkpoint ", world.player.checkpoint, " snowfall ", world._snow_fx != null and world._snow_fx.emitting)
            for r in 3:
                print("  route ", r, " at x=1400: n=", snappedf(Island.sn_n(1400.0, r), 0.1), " floor y=", snappedf(Island.height(1400.0, Island.sn_n(1400.0, r)), 0.1))
            for id in cr.foes:
                if id.begins_with("sns") and (id.contains("bandit") or id.contains("gunner")):
                    for k in 3: Net.act("hit_foe", {"id": id, "dmg": 40})
            Net.act("chest", {"key": "snstash"})
            world.player.global_position = Island.sn_point(Island.SN_HUT_X, 1, 0.0, 0.4)
            await get_tree().create_timer(0.6).timeout
            print("checkpoint at hut ", world.player.checkpoint)
            world.player.global_position = Island.pos(Island.SN_ARENA_X - 20.0, 0.0, 0.5); world.player.rotation.y = -PI / 2
            for k in 6:
                await get_tree().create_timer(2.0).timeout
                var b: Dictionary = cr.foes.snmicegiant
                print("  t=", k * 2, " me ", world.player.global_position.snapped(Vector3.ONE * 0.1), " hp ", Net.my_info().hp, " chilled ", world.player.chill_until > Time.get_ticks_msec() * 0.001, " giant ", b.pos.snapped(Vector3.ONE * 0.1), " spikes ", cr._spike_lines.size(), " boulders ", cr._boulders.size())
            # run far away: it should follow
            world.player.global_position = Island.sn_point(1560.0, 1, 0.0, 0.5)
            await get_tree().create_timer(6.0).timeout
            print("after running away: giant at ", cr.foes.snmicegiant.pos.snapped(Vector3.ONE * 0.1), " dist ", snappedf((cr.foes.snmicegiant.pos - world.player.global_position).length(), 0.1), " awake ", Net.state.foes.snmicegiant.awake)
            for k in 6: Net.act("hit_foe", {"id": "snmicegiant", "dmg": 40})
            await get_tree().create_timer(2.0).timeout
            print("raged ", cr.foes.snmicegiant.get("raged"))
            for k in 14: Net.act("hit_foe", {"id": "snmicegiant", "dmg": 40})
            await get_tree().create_timer(0.5).timeout
            Net.act("claim", {"i": 0, "chapter": 6}); Net.act("chest", {"key": "snarena"})
            await get_tree().create_timer(0.5).timeout
            world.player._focus = {"kind": "sn_pass"}; world.player.interact()
            await get_tree().create_timer(0.5).timeout
            print("wonice=", Net.state.get("wonice"), " now at ", world.player.global_position.snapped(Vector3.ONE * 0.1), " checkpoint ", world.player.checkpoint))
    if _args.has("loottest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            var cr: Node = world.creatures
            var b: Dictionary = cr.foes.c3bandit1
            world.player.global_position = b.pos + Vector3(6, 0.5, 0)
            await get_tree().create_timer(0.3).timeout
            var ammo0 := int(Net.my_info().ammo)
            for k in 3: Net.act("hit_foe", {"id": "c3bandit1", "dmg": 40})
            await get_tree().create_timer(0.5).timeout
            for id in world.drops:
                var d: Node3D = world.drops[id]
                print("drop ", id, " at ", d.global_position.snapped(Vector3.ONE * 0.1), " cave floor ", snappedf(Island.cave_floor(d.global_position.x), 0.1), " items ", Net.state.drops[id].items)
                world.player.global_position = d.global_position + Vector3(0, 0.3, 0)
            await get_tree().create_timer(1.0).timeout
            print("drops left ", Net.state.drops.size(), " ammo ", ammo0, " -> ", Net.my_info().ammo))
    if _args.has("halltest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            for x in [425.0, 432.0, 436.0, 438.5]:
                world.player.global_position = Island.cave_point(x, 0.0, 0.5)
                await get_tree().create_timer(1.5).timeout
                print("stood at x=", x, " -> now ", world.player.global_position.snapped(Vector3.ONE * 0.1), " checkpoint ", world.player.checkpoint))
    if _args.has("peacetest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            print("difficulty ", Net.diff().name, " creatures spawned ", world.creatures.foes.size())
            var hp0 := int(Net.my_info().hp)
            Net.act("burn"); Net.strike(1, 50)
            Net.act("claim", {"i": 0, "chapter": 1}); Net.act("chest", {"key": "stash"}); Net.act("chest", {"key": "stash3"})
            Net.state.won2 = true
            Net.act("claim", {"i": 0, "chapter": 3}); Net.act("claim", {"i": 0, "chapter": 6}); Net.act("claim", {"i": 0, "chapter": 4})
            await get_tree().create_timer(0.5).timeout
            print("hp ", hp0, " -> ", Net.my_info().hp, " won ", Net.state.get("won"), " won3 ", Net.state.get("won3"), " wonice ", Net.state.get("wonice"), " won4 ", Net.state.get("won4"), " carbine unlocked ", world.player.unlocked(7)))
    if _args.has("cstest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            for k in ["won", "won2", "won3", "wonice"]: Net.state[k] = true
            Net.set_state.rpc(Net.state)
            var cr: Node = world.creatures; var cs: Node = world.castle; var pl: Node = world.player
            var bad := []
            for id in cr.foes:
                if id.begins_with("cs") and absf(cr.foes[id].pos.y - Island.CS_Y) > 0.6: bad.append(id)
            print("castle creatures ", cr.foes.keys().filter(func(k): return k.begins_with("cs")).size(), " misplaced ", bad)
            pl._focus = {"kind": "sn_pass"}; pl.interact()
            await get_tree().create_timer(1.0).timeout
            print("castle at ", pl.global_position.snapped(Vector3.ONE * 0.1), " floor ", pl.is_on_floor(), " cp ", pl.checkpoint, " boo ", cs.boo.visible)
            # library: Boo holds the plate, then the lever
            Net.act("cs_boo_plate")
            await get_tree().create_timer(0.5).timeout
            print("plate pressed ", Net.state.flags.get("cs_plate"), " gate1 y ", snappedf(cs._gate1.get_child(0).position.y, 0.1))
            Net.act("cs_lever", {"i": 1})
            # lantern: Boo carries it; stones near Boo appear
            Net.act("cs_lantern")
            pl.global_position = Vector3(1936.0, 0.5, 0.0)
            await get_tree().create_timer(1.0).timeout
            var shown := 0
            for s in cs._stones: if s[1].visible: shown += 1
            print("lantern holder ", cs.lantern_holder(), " stones shown ", shown, "/", cs._stones.size(), " player y ", snappedf(pl.global_position.y, 0.1))
            Net.act("cs_lever", {"i": 2})
            Net.act("cs_lever", {"i": 3})
            await get_tree().create_timer(2.0).timeout
            print("flags ", Net.state.flags.keys().filter(func(k): return k.begins_with("cs")))
            # boss
            pl.global_position = Vector3(2130.0, 0.5, 0.0); pl.rotation.y = -PI / 2
            var ph: Dictionary = cr.foes.csphantom
            for k in 8:
                await get_tree().create_timer(1.5).timeout
                var st: Dictionary = Net.state.foes.csphantom
                print("  t=", snappedf(k * 1.5, 0.1), " awake ", st.get("awake"), " hp ", st.hp, "/", st.get("max"), " hidden ", st.get("hidden"), " lit ", st.get("lit"), " me hp ", Net.my_info().hp)
                if st.get("hidden", false) and k == 6:
                    Net.act("hit_foe", {"id": "csphantom", "dmg": 40})
                    print("   hit while hidden+unlit -> hp ", Net.state.foes.csphantom.hp)
                    pl.toggle_torch(); pl.global_position = ph.pos + Vector3(3, 0.5, 0)
            await get_tree().create_timer(0.5).timeout
            print("with torch close: lit ", Net.state.foes.csphantom.get("lit"))
            for k in 14: Net.act("hit_foe", {"id": "csphantom", "dmg": 40})
            await get_tree().create_timer(0.5).timeout
            # the Talwar puzzle: a wrong book order resets, the right one gives the ruby; the clock gives the emerald at ten
            Net.act("cs_sword")
            print("sword early: ", Net.state.flags.get("cs_sword", false))
            for c in ["green", "blue"]: Net.act("cs_book", {"color": c})
            print("wrong order resets: ", Net.state.get("cs_books"))
            for c in Island.CS_BOOK_ORDER: Net.act("cs_book", {"color": c})
            for k in 10: Net.act("cs_clock")
            print("gems ruby ", Net.state.flags.get("cs_gem_ruby"), " emerald ", Net.state.flags.get("cs_gem_emerald"), " sapphire ", Net.state.flags.get("cs_gem_sapphire"), " clock ", Net.state.get("cs_clock"))
            Net.act("cs_sword")
            await get_tree().create_timer(0.5).timeout
            print("sword drawn ", Net.state.flags.get("cs_sword"), " slot8 unlocked ", pl.unlocked(8), " gate3 y ", snappedf(cs._gate3.get_child(0).position.y, 0.1))
            Net.act("claim", {"i": 0, "chapter": 7})
            print("claim before dragon: ", Net.state.get("wonghost", false))
            # the dragon
            pl.global_position = Vector3(2210.0, 0.5, 0.0); pl.rotation.y = -PI / 2
            var seen := {}
            for k in 40:
                await get_tree().create_timer(1.0).timeout
                var dst: Dictionary = Net.state.foes.csdragon
                var df: Dictionary = cr.foes.csdragon
                seen[df.get("phase", "?")] = true
                if k % 4 == 0: print("  dragon t=", k, " phase ", df.get("phase"), " hp ", dst.hp, "/", dst.get("max"), " y ", snappedf(df.pos.y, 0.1), " fly ", dst.get("flying"), " me hp ", Net.my_info().hp)
                if k == 3:
                    var before: int = dst.hp
                    Net.act("hit_foe", {"id": "csdragon", "dmg": 40, "w": 5})
                    print("   rifle on dragon: ", before, " -> ", Net.state.foes.csdragon.hp)
                if not dst.get("flying", false) and k > 4:
                    Net.act("hit_foe", {"id": "csdragon", "dmg": 40, "w": 8})
                if not dst.alive: break
            print("dragon phases seen ", seen.keys(), " alive ", Net.state.foes.csdragon.alive)
            for k in 30: Net.act("hit_foe", {"id": "csdragon", "dmg": 40, "w": 8})
            await get_tree().create_timer(0.5).timeout
            Net.act("claim", {"i": 0, "chapter": 7}); Net.act("chest", {"key": "csarena"})
            await get_tree().create_timer(0.5).timeout
            pl._focus = {"kind": "cs_exit"}; pl.interact()
            await get_tree().create_timer(0.5).timeout
            print("wonghost=", Net.state.get("wonghost"), " now at ", pl.global_position.snapped(Vector3.ONE * 0.1), " cp ", pl.checkpoint))
    if _args.has("coop_host") and Net.is_host():
        get_tree().create_timer(9.0).timeout.connect(func():
            var cs: Node = world.castle; var pl: Node = world.player
            print("[host] players ", Net.players.size(), " boo active ", cs.boo_active())
            await get_tree().create_timer(2.5).timeout
            print("[host] plate (guest standing on it) ", Net.state.flags.get("cs_plate"), " gate rising ", snappedf(cs._gate1.get_child(0).position.y, 0.1), " positions ", Net.positions, " crew ", cs._crew_positions())
            Net.act("cs_lever", {"i": 3})
            await get_tree().create_timer(4.0).timeout
            print("[host] twin after host+guest pulls: ", Net.state.flags.get("cs_twin"))
            pl.global_position = Vector3(1926.0, 0.5, -7.0)
            Net.act("cs_lantern")
            await get_tree().create_timer(0.5).timeout
            print("[host] lantern holder ", cs.lantern_holder(), " (me ", Net.me(), ")")
            pl.global_position = Vector3(1940.0, 0.5, 0.0)
            await get_tree().create_timer(1.0).timeout
            print("[host] after walking off the balcony, holder ", cs.lantern_holder())
            for g in ["cs_gem_ruby", "cs_gem_emerald", "cs_gem_sapphire"]: Net.state.flags[g] = true
            Net.act("cs_sword")
            pl.global_position = Vector3(2210.0, 0.5, 6.0)
            await get_tree().create_timer(14.0).timeout
            print("[host] dragon hp after guest talwar hits ", Net.state.foes.csdragon.hp, "/", Net.state.foes.csdragon.get("max"), " phase ", world.creatures.foes.csdragon.get("phase")))
    if _args.has("coop_guest"):
        get_tree().create_timer(7.0).timeout.connect(func():
            world.player.global_position = Vector3(Island.CS_PLATE.x, Island.CS_Y + 0.4, -Island.CS_PLATE.y)
            await get_tree().create_timer(2.0).timeout
            Net.act("cs_lever", {"i": 4})
            print("[guest] pulled lever 4")
            await get_tree().create_timer(6.0).timeout
            world.player.global_position = Vector3(2212.0, 0.5, -4.0)
            await get_tree().create_timer(5.0).timeout
            var df: Dictionary = world.creatures.foes.csdragon
            print("[guest] sword unlocked ", world.player.unlocked(8), " dragon awake ", Net.state.foes.csdragon.get("awake"), " anim ", df.anim, " node at ", df.node.position.snapped(Vector3.ONE * 0.1), " fly blend ", snappedf(df.model.get_meta("blend_fly"), 0.01))
            for k in 3: Net.act("hit_foe", {"id": "csdragon", "dmg": 40, "w": 8}))
    if _args.has("sfxtest"):
        get_tree().create_timer(2.0).timeout.connect(func():
            var missing := []
            for n in ["roar_lion", "roar_tiger", "snarl_lion", "snarl_tiger"]:
                if not Synth.sounds.has(n): missing.append(n)
            for who in Synth.GIANTS:
                for what in Synth.GIANT_PARTS:
                    if not Synth.sounds.has("g_%s_%s" % [who, what]): missing.append(who + "_" + what)
            print("sfx loaded ", Synth.sounds.size(), " missing ", missing)
            print("buses ", ["Weapons", "Creatures", "Footsteps", "Effects"].map(func(b): return AudioServer.get_bus_index(b)))
            print("routes pistol=", Synth.bus_for("pistol"), " roar_lion=", Synth.bus_for("roar_lion"), " g_ice_step=", Synth.bus_for("g_ice_step"), " step=", Synth.bus_for("step"), " chest=", Synth.bus_for("chest"))
            Settings.creatures_volume = 0.5; Settings.apply()
            print("creatures bus db ", snappedf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Creatures")), 0.1))
            Settings.creatures_volume = 1.0; Settings.apply()
            print("dash cd ", Island.SKILLS[0].cd)
            var cr = world.creatures
            for sp in ["lion", "tiger", "wolf", "bear"]: print(sp, " warns with ", cr._warn_sound(sp))
            for id in ["guardian0", "c2guardian1", "c3fireboss", "snicegiant", "csphantom", "c4riverboss"]:
                if cr.foes.has(id): print(id, " attack=", cr._attack_sound(cr.foes[id]), " roar=", cr._gs(cr.foes[id], "roar"))
            for id in ["lion1", "tiger1"]:
                if cr.foes.has(id): print(id, " attack=", cr._attack_sound(cr.foes[id]))
            for k in 12: Synth.play_at("g_stone_step", Vector3(k, 0, 0))
            Synth.play_at("g_ice_roar", Vector3.ZERO)
            print("sfx played ok"))
    if _args.has("difftest") and Net.is_host():
        get_tree().create_timer(2.5).timeout.connect(func():
            print("start ", Net.diff().name, " creatures ", world.creatures.foes.size())
            Net.state.won = true; Net.state.won2 = true
            Net.act("set_difficulty", {"d": 1})
            await get_tree().create_timer(1.0).timeout
            print("now ", Net.diff().name, " creatures ", world.creatures.foes.size(), " guardian0 alive ", Net.state.foes.guardian0.alive, " c3fireboss alive ", Net.state.foes.c3fireboss.alive)
            Net.act("set_difficulty", {"d": 4})
            await get_tree().create_timer(1.0).timeout
            print("back to ", Net.diff().name, " creatures ", world.creatures.foes.size()))
    if _args.has("crafttest"):
        Net.session_started.connect(func():
            await get_tree().create_timer(1.0).timeout
            for t in ["t5", "t5", "t5", "t5", "t5", "t6", "t6", "t6"]: Net.act("chop", {"id": t})
            Net.act("ladder"); Net.act("craft", {"item": "picks"}); Net.act("craft", {"item": "ladder"}); Net.act("ladder")
            Net.act("drink"); Net.act("drink"); Net.act("drink")
            await get_tree().create_timer(1.5).timeout
            var me: Dictionary = Net.my_info()
            print("[%s] wood %d ladder %d picks %d water %d flags %s" % [_args.get("name", "?"), me.wood, me.ladder, me.picks, me.water, str(Net.state.flags)]))
    if _args.has("packtest") and Net.is_host():
        get_tree().create_timer(2.0).timeout.connect(func():
            Net.state.foes.c2wolf1.angry = true; Net.state.foes.c2wolf1.target = 1
            var w: Dictionary = world.creatures.foes.c2wolf1
            world.player.global_position = w.pos + Vector3(4, 1, 0)
            await get_tree().create_timer(2.5).timeout
            for id in ["c2wolf1", "c2wolf2", "c2wolf3", "c2wolf4"]:
                var f: Dictionary = world.creatures.foes[id]
                print("pack ", id, " mode=", f.mode, " angry=", Net.state.foes[id].angry, " dist=", snappedf((f.pos - world.player.global_position).length(), 0.1), " flank=", f.get("flank")))
    if _args.has("quit_in"):
        get_tree().create_timer(float(_args.quit_in)).timeout.connect(get_tree().quit)
    if _args.has("shot"):
        get_tree().create_timer(float(_args.get("wait", "6"))).timeout.connect(_screenshot)


func _process(delta: float) -> void:
    _t += delta
    if orbit and orbit.current:
        var a := _t * 0.05
        orbit.global_position = Vector3(sin(a) * 26.0, 9.0, -14.0 + cos(a) * 22.0)
        orbit.look_at(Vector3(0, 2.0, -20.0))


# ------------------------------------------------------------------ title screen
func _build_menu() -> void:
    var layer := CanvasLayer.new(); add_child(layer)
    menu = Control.new(); menu.set_anchors_preset(Control.PRESET_FULL_RECT); layer.add_child(menu)
    var shade := ColorRect.new(); shade.color = Color(0.05, 0.04, 0.03, 0.35); shade.set_anchors_preset(Control.PRESET_FULL_RECT); menu.add_child(shade)
    var panel := PanelContainer.new(); panel.anchor_top = 0.5; panel.anchor_bottom = 0.5; panel.offset_left = 70; panel.offset_top = -330; panel.custom_minimum_size = Vector2(560, 0)
    var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.1, 0.08, 0.06, 0.9); sb.border_color = Color("#c79a6c"); sb.set_border_width_all(2); sb.set_corner_radius_all(12)
    sb.content_margin_left = 34; sb.content_margin_right = 34; sb.content_margin_top = 28; sb.content_margin_bottom = 28
    panel.add_theme_stylebox_override("panel", sb); menu.add_child(panel)
    var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); panel.add_child(v)
    var title := Label.new(); title.text = "THE TENTH SEAL"; title.add_theme_font_size_override("font_size", 46); title.add_theme_color_override("font_color", Color("#ffd99a")); v.add_child(title)
    var sub := Label.new(); sub.text = "A co-op expedition to the lost seals of Mohenjo-daro"; sub.add_theme_color_override("font_color", Color("#e5d4b6")); v.add_child(sub)
    v.add_child(HSeparator.new())
    _name = _field(v, "Your name", LineEdit.new()); _name.text = OS.get_environment("USERNAME") if OS.get_environment("USERNAME") != "" else "Traveller"; _name.max_length = 18
    _role = _field(v, "Role", OptionButton.new())
    for r in Island.ROLES: _role.add_item(r)
    var ability := Label.new(); ability.autowrap_mode = TextServer.AUTOWRAP_WORD; ability.add_theme_color_override("font_color", Color("#ffd99a"))
    ability.custom_minimum_size = Vector2(480, 0); v.add_child(ability)
    var show := func(i: int): ability.text = Island.ability_text(i)
    _role.item_selected.connect(show); show.call(0)
    _diff = _field(v, "Difficulty (host)", OptionButton.new())
    _diff.add_item("Peaceful (explore, no enemies)", Net.PEACEFUL)
    for k in 4: _diff.add_item(Net.DIFFICULTY[k].name, k)
    _diff.select(_diff.get_item_index(1))
    _diff.tooltip_text = "Peaceful: no animals, bandits or Guardians, and nothing hurts you: every altar and passage opens, to explore the world. Easy: enemies hit half as hard. Hard: they hit 1.5x harder and are tougher. Hardcore: 2x damage, and if you are knocked out you lose half your supplies and restart the chapter."
    var host_btn := Button.new(); host_btn.text = "Host an expedition"; host_btn.custom_minimum_size = Vector2(0, 48); host_btn.add_theme_font_size_override("font_size", 21); host_btn.pressed.connect(_host); v.add_child(host_btn)
    v.add_child(HSeparator.new())
    _addr = _field(v, "Host address", LineEdit.new()); _addr.placeholder_text = "e.g. 192.168.1.12 or 100.x.y.z"; _addr.text = "127.0.0.1"
    _port = _field(v, "Port", SpinBox.new()); _port.min_value = 1024; _port.max_value = 65535; _port.value = Net.PORT
    var join_btn := Button.new(); join_btn.text = "Join"; join_btn.custom_minimum_size = Vector2(0, 48); join_btn.add_theme_font_size_override("font_size", 21); join_btn.pressed.connect(_join); v.add_child(join_btn)
    _status = Label.new(); _status.autowrap_mode = TextServer.AUTOWRAP_WORD; _status.add_theme_color_override("font_color", Color("#ffcf8a")); v.add_child(_status)
    var ips := Net.local_addresses()
    var help := Label.new(); help.autowrap_mode = TextServer.AUTOWRAP_WORD; help.add_theme_font_size_override("font_size", 14); help.add_theme_color_override("font_color", Color("#cdbb9c"))
    help.text = "Same Wi-Fi: friends type this computer's address: %s\nOver the internet: use Tailscale, ZeroTier or playit.gg, or forward UDP port %d on your router (see README). Up to %d players." % [", ".join(ips) if ips.size() else "(no network found)", Net.PORT, Net.MAX_PLAYERS]
    v.add_child(help)
    var row := HBoxContainer.new(); v.add_child(row)
    var snd := Button.new(); snd.toggle_mode = true; row.add_child(snd)
    var sync := func(): snd.text = "Sound: OFF (K)" if Settings.muted else "Sound: ON (K)"
    sync.call(); Settings.changed.connect(sync); snd.pressed.connect(func(): Settings.toggle_mute())
    var mus := Button.new(); row.add_child(mus)
    var msync := func(): mus.text = "Music: ON (N)" if Settings.music_on else "Music: OFF (N)"
    msync.call(); Settings.changed.connect(msync); mus.pressed.connect(func(): Settings.music_on = not Settings.music_on; Settings.apply())
    var quit := Button.new(); quit.text = "Quit"; quit.pressed.connect(func(): get_tree().quit()); row.add_child(quit)


func _field(parent: Control, title: String, control: Control) -> Control:
    var row := HBoxContainer.new(); parent.add_child(row)
    var l := Label.new(); l.text = title; l.custom_minimum_size = Vector2(140, 0); row.add_child(l)
    control.size_flags_horizontal = Control.SIZE_EXPAND_FILL; control.custom_minimum_size = Vector2(0, 36); row.add_child(control)
    return control


func _unhandled_input(event: InputEvent) -> void:
    if menu.visible and event.is_action_pressed("mute"):
        Settings.toggle_mute()
    elif menu.visible and event.is_action_pressed("music"):
        Settings.music_on = not Settings.music_on; Settings.apply()


func _host() -> void:
    Net.my_name = _name.text.strip_edges() if _name.text.strip_edges() != "" else "Traveller"
    Net.my_role = _role.selected
    Net.difficulty = _diff.get_selected_id()
    var err: Error = Net.host(int(_port.value))
    if err != OK:
        _status.text = "Could not host on port %d (is another copy already hosting?)." % int(_port.value)


func _join() -> void:
    Net.my_name = _name.text.strip_edges() if _name.text.strip_edges() != "" else "Traveller"
    Net.my_role = _role.selected
    var err: Error = Net.join(_addr.text, int(_port.value))
    _status.text = "Connecting to %s…" % _addr.text if err == OK else "That address does not look right."


# ------------------------------------------------------------------ session
func _start() -> void:
    menu.visible = false
    player = preload("res://scripts/player.gd").new(); player.name = "Player"
    player.world = world
    world.add_child(player)
    world.player = player
    player.respawn()
    hud = preload("res://scripts/hud.gd").new(); add_child(hud)
    hud.player = player
    player.prompt_changed.connect(hud.set_prompt)
    player.slot_changed.connect(hud.set_slot)
    hud.set_slot(1)
    if Settings.is_touch():
        var touch := preload("res://scripts/touch.gd").new(); touch.player = player; touch.hud = hud; add_child(touch)
    hud.leave_requested.connect(func(): Net.close(); _ended("You left the expedition."))
    if Settings.is_touch():
        hud.show_message("Welcome to %s. Left thumb: move (push to the edge to run). Right side: drag to look. Buttons: shoot, jump, use and more." % Island.CHAPTER)
    else:
        hud.show_message("Welcome to %s. Press Enter to chat, / for commands, T for your torch, M for the map, B for your backpack, Esc for the menu." % Island.CHAPTER)
    hud.chat.system("Chat: Enter to talk · / for commands · /help lists them all")
    if Net.is_host():
        var ips := Net.local_addresses()
        hud.show_message("Hosting on port %d. Friends on the same Wi-Fi type one of these addresses: %s" % [Net.PORT, ", ".join(ips.slice(0, 4)) if ips.size() else "(no network found)"])
    if _args.has("view"):
        var p: PackedStringArray = String(_args.view).split(",")
        player.global_position = Island.pos(float(p[0]), float(p[1]), 0.1)
        if Island.cave_zone(float(p[0])):     # inside the caves the second number is the side offset
            player.global_position = Island.cave_point(float(p[0]), float(p[1]), 0.1)
        elif Island.snow_zone(float(p[0])):      # in the snow the second number is the sideways offset from the middle route
            player.global_position = Island.sn_point(float(p[0]), 1, float(p[1]), 0.1)
        elif Island.valley_zone(float(p[0])):   # in the valley too
            player.global_position = Island.c4_point(float(p[0]), float(p[1]), 0.1)
        player.rotation.y = deg_to_rad(float(p[2])); player.pitch = deg_to_rad(float(p[3]) if p.size() > 3 else 0.0); player.head.rotation.x = player.pitch
        if p.size() > 4:   # testing: hover above the ground for an overview shot
            player.global_position.y += float(p[4]); player.set_physics_process(false)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if _args.has("state") and Net.is_host():
        for k in String(_args.state).split(","):
            if k.begins_with("f:"): Net.state.flags[k.substr(2)] = true
            else: Net.state[k] = true
        Net.set_state.rpc(Net.state)
    world._sync_avatars()
    if _args.has("menu"): hud.toggle_menu()
    if _args.has("slot"): player.select(int(_args.slot))
    if _args.has("chest"): Net.act("chest", {"key": _args.chest})
    if _args.has("take"): Net.act("take", {"key": _args.take, "item": "all"})
    if _args.has("pack"): hud.open_pack()
    if _args.has("bigmap"): hud.set_meta("force_bigmap", true)
    if _args.has("torch"): player.toggle_torch()
    if _args.has("time"): Net.day_time = float(_args.time)
    if _args.has("flag") and Net.is_host():
        Net.state.flags[String(_args.flag)] = true; Net.state_changed.emit()
    if _args.has("skip1") and Net.is_host():
        Net.state.won = true; Net.state.flags["gate0"] = true; Net.set_state.rpc(Net.state); Net.state_changed.emit()
    if _args.has("chat"):
        get_tree().create_timer(1.0).timeout.connect(func():
            Net.chat("hello crew, meet at the stepwell"); hud.chat._command("/players"); hud.chat._command("/me waves"); hud.chat._command("/w Host psst over here"); hud.chat._command("/w Nobody hi")
            hud.chat.open(String(_args.chat)))
    if _args.has("fire"):
        var t := get_tree().create_timer(2.0)
        t.timeout.connect(func():
            for k in 40:
                player.attack(); await get_tree().create_timer(0.3).timeout)
    if _args.has("consume"):
        var kv: PackedStringArray = String(_args.consume).split(":")
        if kv.size() > 2: player.set_meta("freeze_u", float(kv[2]))
        get_tree().create_timer(float(kv[1])).timeout.connect(func(): player.play_consume(kv[0]))
    if _args.has("raytest"):
        await get_tree().create_timer(2.0).timeout
        for fid in String(_args.raytest).split("+"):
            var node: Node3D = world.creatures.foes[fid].node
            var to := node.global_position + Vector3(0, 1.2, 0)
            var from := to + Vector3(3, 0.3, 0)
            var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
            print("raytest ", fid, " -> ", hit.get("collider"), " meta=", hit.get("collider").get_meta("foe", "-") if hit.get("collider") else "none")
            Net.act("hit_foe", {"id": fid, "dmg": 12})
        await get_tree().create_timer(0.5).timeout
        for fid in String(_args.raytest).split("+"):
            print("hp ", fid, " ", Net.state.foes[fid].hp, " avatar label: ", world.creatures.foes[fid].avatar._label.text if world.creatures.foes[fid].has("avatar") else "")
    if _args.has("hurt"):
        for fid in String(_args.hurt).split("+"): Net.act("hit_foe", {"id": fid, "dmg": 9})


func _ended(reason: String) -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().reload_current_scene()
    await get_tree().process_frame
    var m := get_tree().current_scene
    if m and m.has_method("set_status"): m.set_status(reason)


func set_status(text: String) -> void:
    _status.text = text


func _screenshot() -> void:
    var img := get_viewport().get_texture().get_image()
    img.save_png(_args.shot)
    print("saved ", _args.shot)
    get_tree().quit()
