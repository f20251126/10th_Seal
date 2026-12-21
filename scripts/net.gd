extends Node
## Multiplayer for LAN and internet play. The host's game is the authority for shared state
## (gates, chests, creatures, loot, everyone's supplies); each player moves their own character.
## All RPCs live on this autoload so node paths always match between computers.

signal roster_changed
signal state_changed
signal notice(text: String)
signal pose_received(id: int, pos: Vector3, yaw: float, pitch: float, held: String)
signal shot_fx(id: int, from: Vector3, to: Vector3)
signal hurt(amount: int)
signal respawned
signal foes_moved(poses: Dictionary)
signal chest_opened(key: String)
signal consumed(kind: String)
signal foe_shot(from: Vector3, to: Vector3)
signal connection_failed(reason: String)
signal session_started
signal session_ended(reason: String)

const PORT := 24565
const MAX_PLAYERS := 7

var my_name := "Traveller"
var my_role := 0
var players := {}            # peer id -> {name, role, hp, ammo, bandages, flares, kills, damage}
var state := {}


func _ready() -> void:
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    multiplayer.connected_to_server.connect(_on_connected)
    multiplayer.connection_failed.connect(func(): connection_failed.emit("Could not reach the host. Check the address, port and firewall."); close())
    multiplayer.server_disconnected.connect(func(): session_ended.emit("The host closed the expedition."); close())


## Difficulty, chosen by the host. dmg: damage you take · hp: enemy health · aggro: how far enemies notice you
const DIFFICULTY := [
    {"name": "Easy", "dmg": 0.5, "hp": 0.75, "aggro": 0.85},
    {"name": "Medium", "dmg": 1.0, "hp": 1.0, "aggro": 1.0},
    {"name": "Hard", "dmg": 1.5, "hp": 1.3, "aggro": 1.15},
    {"name": "Hardcore", "dmg": 2.0, "hp": 1.5, "aggro": 1.3},
    {"name": "Peaceful", "dmg": 0.0, "hp": 1.0, "aggro": 1.0},     # explore and test: nothing spawns, nothing hurts
]
const PEACEFUL := 4


func peaceful() -> bool:
    return int(state.get("difficulty", difficulty)) == PEACEFUL


## In Peaceful every Guardian counts as beaten and every bandit camp as cleared, so all the altars,
## stashes and passages open as you get to them.
func _peaceful_flags() -> Dictionary:
    var f := {"c3camp": true, "c4dacoits": true, "sngorge": true, "cs_gem_sapphire": true}
    for c in Island.CREATURES:
        if Island.SPECIES[c[1]].kind in ["boss", "fireboss", "riverboss", "iceboss", "ghostboss", "dragonboss"]: f[c[0] + "_down"] = true
    return f
var difficulty := 1


func diff() -> Dictionary:
    return DIFFICULTY[clampi(int(state.get("difficulty", difficulty)), 0, DIFFICULTY.size() - 1)]


func scaled_hp(base: int) -> int:
    return maxi(1, int(round(base * float(diff().hp))))


func fresh_state() -> Dictionary:
    return {
        "flags": _peaceful_flags() if difficulty == PEACEFUL else {}, "score": 100, "won": false, "log": [], "difficulty": difficulty,
        "chests": {
            "chest0": {"ammo": 8, "bandages": 1, "meals": 1, "wood": 3},
            "chest1": {"ammo": 6, "flares": 1, "water": 1, "wood": 3},
            "chest2": {"ammo": 6, "bandages": 1, "meals": 2},
            "arena0": {"ammo": 12, "bandages": 2, "flares": 1, "meals": 2},
            "arena1": {"ammo": 12, "bandages": 2, "flares": 1, "meals": 2},
            "arena2": {"ammo": 12, "bandages": 2, "flares": 1, "meals": 2},
            "stash": {"ammo": 10, "meals": 2, "bandages": 1, "water": 1, "wood": 2},
            "stash2": {"ammo": 16, "meals": 3, "bandages": 2, "water": 2, "flares": 1},
            "c2arena0": {"ammo": 16, "bandages": 3, "flares": 1, "meals": 3}, "c2arena1": {"ammo": 16, "bandages": 3, "flares": 1, "meals": 3},
            "c2arena2": {"ammo": 16, "bandages": 3, "flares": 2, "meals": 3},
            "satchel0": {"ammo": 4, "bandages": 1}, "satchel1": {"water": 2}, "satchel2": {"ammo": 6},
            "satchel3": {"meals": 2, "bandages": 1}, "satchel4": {"ammo": 5, "flares": 1}, "satchel5": {"water": 1, "meals": 1, "bandages": 1},
            "stash3": {"ammo": 40, "bandages": 3, "meals": 3, "wood": 6, "flares": 1}, "c3arena": {"ammo": 60, "bandages": 4, "meals": 4, "flares": 3},
            "c3satchel0": {"wood": 3, "ammo": 6}, "c3satchel1": {"ammo": 10}, "c3satchel2": {"meals": 2, "water": 2}, "c3satchel3": {"bandages": 2, "ammo": 8},
            "c3satchel4": {"wood": 6}, "c3satchel5": {"ammo": 15, "bandages": 2},
            "cscamp": {"meals": 3, "water": 2, "ammo": 18, "bandages": 2}, "cstea": {"meals": 4, "water": 3, "bandages": 3, "ammo": 20},
            "csarena": {"ammo": 100, "bandages": 6, "meals": 6, "flares": 4},
            "sncamp": {"meals": 3, "water": 2, "ammo": 14, "wood": 4}, "snhut": {"meals": 3, "water": 2, "bandages": 3, "ammo": 20},
            "snstash": {"ammo": 50, "bandages": 3, "meals": 2, "flares": 2}, "snarena": {"ammo": 90, "bandages": 6, "meals": 5, "flares": 3},
            "snsatchel0": {"ammo": 10}, "snsatchel1": {"bandages": 2, "meals": 1}, "snsatchel2": {"meals": 2, "water": 1},
            "snsatchel3": {"ammo": 12, "flares": 1}, "snsatchel4": {"bandages": 2, "ammo": 8},
            "c4camp": {"meals": 2, "water": 2, "ammo": 12, "wood": 4}, "stash4": {"ammo": 45, "bandages": 3, "meals": 3, "flares": 2},
            "c4potter": {"ammo": 15, "meals": 3, "water": 2, "bandages": 2}, "c4arena": {"ammo": 80, "bandages": 5, "meals": 5, "flares": 3},
            "c4satchel0": {"ammo": 8, "water": 1}, "c4satchel1": {"bandages": 2}, "c4satchel2": {"meals": 2, "wood": 3},
            "c4satchel3": {"ammo": 12}, "c4satchel4": {"bandages": 1, "meals": 1, "ammo": 6}, "c4satchel5": {"flares": 1, "ammo": 10},
        },
        "foes": _fresh_foes(), "drops": {},
    }


func _fresh_foes() -> Dictionary:
    var out := {}
    for c in Island.CREATURES:
        var hp: int = scaled_hp(int(Island.SPECIES[c[1]].hp))
        out[c[0]] = {"hp": hp, "max": hp, "alive": difficulty != PEACEFUL, "angry": false}
    return out


func new_player(nick: String, role: int) -> Dictionary:
    var p := {"name": nick, "role": role, "hp": 100, "ammo": 24, "bandages": 2, "flares": 2, "meals": 1, "water": 2, "raw": 0, "wood": 0,
              "ladder": 0, "picks": 0, "kills": 0, "damage": 0}
    if role == 6:   # Quartermaster
        p.ammo += 12; p.bandages += 1; p.meals += 1; p.water += 1
    return p


var _tree_chops := {}     # host: how many times each tree has been chopped


## Names shown in the chest window and backpack.
const ITEM_NAMES := {"ammo": "Pistol rounds", "bandages": "Bandages", "flares": "Flares", "meals": "Bread (cooked meals)",
    "water": "Canteens", "raw": "Raw meat", "wood": "Timber", "ladder": "Rope ladder", "picks": "Climbing picks", "torch": "Torch"}


# ------------------------------------------------------------------ sessions
func host(port := PORT) -> Error:
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_server(port, MAX_PLAYERS)
    if err != OK:
        return err
    multiplayer.multiplayer_peer = peer
    state = fresh_state()
    players = {1: new_player(my_name, my_role)}
    session_started.emit()
    roster_changed.emit()
    state_changed.emit()
    return OK


func join(address: String, port := PORT) -> Error:
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_client(address.strip_edges(), port)
    if err != OK:
        return err
    multiplayer.multiplayer_peer = peer
    return OK


func close() -> void:
    if multiplayer.multiplayer_peer:
        multiplayer.multiplayer_peer.close()
    multiplayer.multiplayer_peer = null
    players = {}
    state = {}


func is_host() -> bool:
    return multiplayer.multiplayer_peer != null and multiplayer.is_server()


func me() -> int:
    return multiplayer.get_unique_id() if multiplayer.multiplayer_peer else 1


func my_info() -> Dictionary:
    return players.get(me(), new_player(my_name, my_role))


## Local IP addresses, to show friends what to type.
## This computer's addresses that friends on the same network can use, best first.
## Home/hostel Wi-Fi addresses (192.168.x, 10.x, 172.16-31.x) come first; placeholder and
## virtual-adapter addresses (192.0.2.x, 169.254.x, 127.x) are skipped.
func local_addresses() -> PackedStringArray:
    var ranked := []
    for a in IP.get_local_addresses():
        if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254") or a.begins_with("192.0.2.") or a.begins_with("0."):
            continue
        var rank := 3
        if a.begins_with("192.168."): rank = 0
        elif a.begins_with("10."): rank = 1
        elif a.begins_with("172."):
            var second := int(a.split(".")[1])
            rank = 2 if second >= 16 and second <= 31 else 3
        elif a.begins_with("100."): rank = 4   # Tailscale / carrier addresses
        ranked.append([rank, a])
    ranked.sort_custom(func(x, y): return x[0] < y[0])
    var out := PackedStringArray()
    for r in ranked: out.append(r[1])
    return out


# ------------------------------------------------------------------ chat
signal chat_received(from: String, role: int, text: String, kind: String)


## Send a chat line. kind: "say", "me" (an action), or "whisper" (to one player by name).
func chat(text: String, kind := "say", to := "") -> void:
    if not multiplayer.multiplayer_peer:
        return
    if is_host():
        _relay_chat(1, text, kind, to)
    else:
        chat_in.rpc_id(1, text, kind, to)


@rpc("any_peer", "reliable")
func chat_in(text: String, kind: String, to: String) -> void:
    if is_host():
        _relay_chat(multiplayer.get_remote_sender_id(), text, kind, to)


func _relay_chat(from_id: int, text: String, kind: String, to: String) -> void:
    var p: Dictionary = players.get(from_id, {})
    if p.is_empty():
        return
    text = text.strip_edges().left(200)
    if text == "":
        return
    if kind == "whisper":
        var target := -1
        for id in players:
            if String(players[id].name).to_lower() == to.to_lower():
                target = id
        if target == -1:
            var msg := "Nobody called '%s' is here." % to
            if from_id == 1: chat_out("", 0, msg, "system")
            else: chat_out.rpc_id(from_id, "", 0, msg, "system")
            return
        for id in [target, from_id]:
            if id == 1: chat_out(p.name, p.role, text, "whisper")
            else: chat_out.rpc_id(id, p.name, p.role, text, "whisper")
        return
    chat_out.rpc(p.name, p.role, text, kind)
    chat_out(p.name, p.role, text, kind)


@rpc("authority", "reliable")
func chat_out(from: String, role: int, text: String, kind: String) -> void:
    chat_received.emit(from, role, text, kind)


func _on_connected() -> void:
    register.rpc_id(1, my_name, my_role)


func _on_peer_connected(_id: int) -> void:
    pass


func _on_peer_disconnected(id: int) -> void:
    if is_host() and players.has(id):
        var who: String = players[id].name
        players.erase(id)
        set_roster.rpc(players)
        say(who + " left the expedition.")


# ------------------------------------------------------------------ RPCs: setup
@rpc("any_peer", "reliable")
func register(nick: String, role: int) -> void:
    if not is_host():
        return
    var id := multiplayer.get_remote_sender_id()
    if players.size() >= MAX_PLAYERS:
        reject.rpc_id(id, "The crew is full.")
        return
    for p in players.values():
        if p.role == role:
            role = _free_role()
            break
    players[id] = new_player(nick.left(18), role)
    set_roster.rpc(players)
    set_state.rpc_id(id, state)
    say(nick.left(18) + " joined as " + Island.ROLES[role] + ".")


func _free_role() -> int:
    var used := players.values().map(func(p): return p.role)
    for r in Island.ROLES.size():
        if not used.has(r):
            return r
    return 0


@rpc("authority", "reliable")
func reject(reason: String) -> void:
    connection_failed.emit(reason)
    close()


@rpc("authority", "call_local", "reliable")
func set_roster(p: Dictionary) -> void:
    var first := players.is_empty() and not is_host()
    players = p
    roster_changed.emit()
    if first:
        session_started.emit()


@rpc("authority", "call_local", "reliable")
func set_state(s: Dictionary) -> void:
    state = s
    state_changed.emit()


@rpc("authority", "call_local", "reliable")
func tell(to: int, text: String) -> void:
    if to == 0 or to == me():
        notice.emit(text)


func say(text: String, to := 0) -> void:
    if is_host():
        if to == 0:
            var entries: Array = state.get("log", [])
            entries.push_front(text)
            state["log"] = entries.slice(0, 6)
        tell.rpc(to, text)


# ------------------------------------------------------------------ RPCs: movement and effects
@rpc("any_peer", "unreliable_ordered")
func pose(pos: Vector3, yaw: float, pitch: float, held: String) -> void:
    if is_host():
        positions[multiplayer.get_remote_sender_id()] = pos
    pose_received.emit(multiplayer.get_remote_sender_id(), pos, yaw, pitch, held)


@rpc("any_peer", "unreliable")
func shot(from: Vector3, to: Vector3) -> void:
    shot_fx.emit(multiplayer.get_remote_sender_id(), from, to)


@rpc("authority", "unreliable_ordered")
func foe_poses(poses: Dictionary) -> void:
    foes_moved.emit(poses)


signal quaked(at: Vector3)


signal emote_received(id: int, kind: String)


@rpc("any_peer", "call_remote", "unreliable")
func emote(kind: String) -> void:
    emote_received.emit(multiplayer.get_remote_sender_id(), kind)


@rpc("authority", "call_local", "unreliable")
func flash_sound(name: String, at: Vector3) -> void:
    Synth.play_at(name, at, 3.0)


signal boss_fx_played(kind: String, a: Vector3, b: Vector3, t: float)
signal knocked(v: Vector3)
signal skill_used(kind: String, by: int, at: Vector3)
var hidden_until := {}      # Forager camouflage: player id -> time


## The host shoves one player (wind gusts, explosions). Sent only to that player.
@rpc("authority", "call_local", "reliable")
func knock(v: Vector3) -> void:
    knocked.emit(v)


signal chilled(secs: float)
signal blinded(secs: float)


@rpc("authority", "call_local", "reliable")
func blind_rpc(secs: float) -> void:
    blinded.emit(secs)


## The Phantom's "BOO!": the player's screen goes dark for a moment.
func blind(id: int, secs: float) -> void:
    if not is_host() or not players.has(id): return
    if id == multiplayer.get_unique_id(): blinded.emit(secs)
    else: blind_rpc.rpc_id(id, secs)


## Frozen by the Ice Giant: you move slowly for a few seconds.
@rpc("authority", "call_local", "reliable")
func chill_rpc(secs: float) -> void:
    chilled.emit(secs)


func chill(id: int, secs: float) -> void:
    if not is_host() or not players.has(id): return
    if id == multiplayer.get_unique_id(): chilled.emit(secs)
    else: chill_rpc.rpc_id(id, secs)


func push(id: int, v: Vector3) -> void:
    if not is_host() or not players.has(id): return
    if id == multiplayer.get_unique_id(): knocked.emit(v)
    else: knock.rpc_id(id, v)


@rpc("authority", "call_local", "reliable")
func boss_fx(kind: String, a: Vector3, b: Vector3, t: float) -> void:
    boss_fx_played.emit(kind, a, b, t)


@rpc("authority", "call_local", "unreliable")
func quake(at: Vector3) -> void:
    quaked.emit(at)


@rpc("authority", "unreliable")
func gunner_shot(from: Vector3, to: Vector3) -> void:
    foe_shot.emit(from, to)


@rpc("authority", "call_local", "reliable")
func open_chest(to: int, key: String) -> void:
    if to == me():
        chest_opened.emit(key)


@rpc("authority", "call_local", "reliable")
func consume_fx(to: int, kind: String) -> void:
    if to == me():
        consumed.emit(kind)


@rpc("authority", "call_local", "reliable")
func damage(to: int, amount: int) -> void:
    if to == me():
        hurt.emit(amount)


@rpc("authority", "call_local", "reliable")
func respawn(to: int) -> void:
    if to == me():
        respawned.emit()


# ------------------------------------------------------------------ actions (validated by the host)
func act(action: String, args := {}) -> void:
    if is_host():
        _handle(1, action, args)
    else:
        request.rpc_id(1, action, args)


@rpc("any_peer", "reliable")
func request(action: String, args: Dictionary) -> void:
    if is_host():
        _handle(multiplayer.get_remote_sender_id(), action, args)


func _handle(id: int, action: String, a: Dictionary) -> void:
    if not players.has(id):
        return
    var p: Dictionary = players[id]
    var flags: Dictionary = state.flags
    match action:
        "seal":
            if int(a.get("chapter", 1)) == 4:
                flags["c4seal"] = true
                say(Island.CHAPTER4 + " seal: " + Island.CLUE4 + (" Your translation points to the " + Island.OPTIONS4[Island.ANSWER4] + "." if p.role == 4 else ""), id)
            elif int(a.get("chapter", 1)) == 2:
                flags["c2seal"] = true
                say(Island.CHAPTER2 + " seal: " + Island.CLUE2 + (" Your translation points to the " + Island.OPTIONS2[Island.ANSWER2] + "." if p.role == 4 else ""), id)
            else:
                flags["seal"] = true
                say(Island.CHAPTER + " seal: " + Island.CLUE + (" Your translation points to the " + Island.OPTIONS[Island.ANSWER] + "." if p.role == 4 else ""), id)
        "chop":
            var tid: String = a.get("id", "")
            var done: int = _tree_chops.get(tid, 0)
            if done >= 4:
                say("This tree is stripped bare. Try another one.", id)
                return
            _tree_chops[tid] = done + 1
            var got := 2 if p.role == 5 else 1
            p.wood = int(p.wood) + got
            say("+%d timber (you have %d)" % [got, p.wood], id)
        "craft":
            var item: String = a.get("item", "")
            if not Island.RECIPES.has(item):
                return
            var r: Dictionary = Island.RECIPES[item]
            var wood: int = int(ceil(r.wood / 2.0)) if p.role == 3 else int(r.wood)
            if int(p.wood) < wood or int(p.ammo) < int(r.ammo):
                say("Not enough for a %s: needs %d timber%s. Chop trees with the axe (3)." % [r.name.to_lower(), wood, (" and %d rounds" % r.ammo) if r.ammo > 0 else ""], id)
                return
            p.wood = int(p.wood) - wood
            p.ammo = int(p.ammo) - int(r.ammo)
            p[item] = int(p.get(item, 0)) + 1
            say("Crafted: %s. %s" % [r.name, r.about], id)
            consume_fx.rpc(id, "pickup")
        "ladder":
            var key := "ladder2" if int(a.get("i", 0)) == 1 else "ladder"
            if flags.get(key, false):
                return
            if int(p.get("ladder", 0)) <= 0:
                say("The Broken Ridge is too steep to climb. Craft a rope ladder (6 timber) in your backpack (B), or bring climbing picks.", id)
                return
            p.ladder = int(p.ladder) - 1
            flags[key] = true
            say(p.name + " fixed a rope ladder to the " + ("high ledge" if key == "ladder2" else "Broken Ridge") + ". Everyone can climb up now.")
        "cs_lantern":
            var holder := int(state.get("cs_lantern", 0))
            if holder == id or (holder == -2 and players.size() <= 1):
                state["cs_lantern"] = 0
                say("You put the ghost lantern back on its stand.", id)
            elif holder == 0:
                if players.size() <= 1:
                    state["cs_lantern"] = -2
                    say("Boo grabs the ghost lantern and floats ahead of you, lighting the hidden stones. \"Follow me!\"")
                else:
                    state["cs_lantern"] = id
                    say(p.name + " picked up the ghost lantern. Hidden stones glow near it, but its chain only reaches the edge of the balcony.")
            else:
                say("Someone else is holding the lantern.", id)
        "cs_boo_plate":
            if players.size() <= 1 and not flags.get("cs_boo_plate", false):
                flags["cs_boo_plate"] = true
                say("Boo plops down on the golden plate with a giggle. The gate creaks up! Run through and pull the lever.")
        "cs_lever":
            var li := int(a.get("i", 0))
            match li:
                1:
                    if not flags.get("cs_lever1", false):
                        flags["cs_lever1"] = true; flags.erase("cs_boo_plate")
                        say(p.name + " pulled the lever. The library gate stays open now.")
                2:
                    if not flags.get("cs_bridge", false):
                        flags["cs_bridge"] = true
                        if int(state.get("cs_lantern", 0)) != 0: state["cs_lantern"] = 0
                        say(p.name + " pulled the lever. A creaky bridge swings across the chasm for everyone!")
                3, 4:
                    if flags.get("cs_twin", false): return
                    var now := Time.get_ticks_msec() * 0.001
                    var other := 7 - li
                    if players.size() <= 1:
                        say("You pull your lever... Boo zooms over to the other one!")
                        if world_castle(): world_castle().boo_pull(other)
                        get_tree().create_timer(1.2).timeout.connect(func():
                            flags["cs_twin"] = true
                            say("Boo pulls the other lever. *clunk* The kitchen door opens!")
                            set_state.rpc(state))
                    elif now - float(state.get("cs_lever_t%d" % other, -99.0)) < 2.5:
                        flags["cs_twin"] = true
                        say("Both levers at once! The kitchen door rumbles open.")
                    else:
                        state["cs_lever_t%d" % li] = now
                        say(p.name + " pulled a lever... it springs back. Pull BOTH within two seconds!")
        "bonk":
            strike(id, 4)
        "cs_book":
            # the riddle shelf: press the books in the order of the chapters you walked
            if flags.get("cs_gem_ruby", false): return
            var col: String = a.get("color", "")
            var seq: Array = state.get("cs_books", [])
            if col == Island.CS_BOOK_ORDER[seq.size()]:
                seq.append(col); state["cs_books"] = seq
                if seq.size() == Island.CS_BOOK_ORDER.size():
                    flags["cs_gem_ruby"] = true
                    say("The shelf swings open with a creak... a glowing RUBY! (1 of 3 gems for the sword)")
                else:
                    say("The %s book glows and stays pushed in. (%d of 4)" % [col, seq.size()], id)
            else:
                state["cs_books"] = []
                say("Thunk. All the books pop back out. That is not the order the riddle tells.", id)
        "cs_clock":
            if flags.get("cs_gem_emerald", false): return
            var hour := int(state.get("cs_clock", 12)) % 12 + 1
            state["cs_clock"] = hour
            if hour == Island.CS_CLOCK_HOUR:
                flags["cs_gem_emerald"] = true
                say("The clock strikes TEN. Its little door pops open: an EMERALD! (a gem for the sword)")
            else:
                say("Dong... the clock hands move to %d o'clock." % hour, id)
        "cs_sword":
            if flags.get("cs_sword", false): return
            var have := 0
            for g in ["cs_gem_ruby", "cs_gem_emerald", "cs_gem_sapphire"]:
                if flags.get(g, false): have += 1
            if have < 3:
                say("The talwar will not move. The pedestal has three empty sockets: %d of 3 gems found." % have, id)
                return
            flags["cs_sword"] = true
            state.score += 500
            say("%s set the three gems and drew the TALWAR OF THE TENTH SEAL! The whole crew feels its weight (press 8). The door to the Dragon's Roost grinds open. +500" % p.name)
        "enter_castle":
            if not flags.get("castle", false):
                flags["castle"] = true
                say(p.name + " crossed the pass and found a castle... it is giggling.")
        "remains_sn":
            var rs: Array = Island.REMAINS_SN[clampi(int(a.get("i", 0)), 0, Island.REMAINS_SN.size() - 1)]
            say("A traveller's journal: \"" + rs[3] + "\"")
        "enter_snow":
            if not flags.get("snow", false):
                flags["snow"] = true
                say(p.name + " came out of the caves into deep snow. Three paths lead east across the mountains.")
        "remains4":
            var r4: Array = Island.REMAINS4[clampi(int(a.get("i", 0)), 0, Island.REMAINS4.size() - 1)]
            say("A traveller's journal: \"" + r4[2] + "\"")
        "enter_valley":
            if not flags.get("valley", false):
                flags["valley"] = true
                say(p.name + " came down from the mountains into a warm river valley. Far to the east stands a city.")
        "remains3":
            var r3: Array = Island.REMAINS3[clampi(int(a.get("i", 0)), 0, Island.REMAINS3.size() - 1)]
            say("A traveller's journal: \"" + r3[1] + "\"")
        "burn":
            strike(id, 6)
        "enter_cave":
            if not flags.get("cave", false):
                flags["cave"] = true
                say(p.name + " stepped into the Ember Caves behind the waterfall.")
        "remains":
            var r: Array = Island.REMAINS[clampi(int(a.get("i", 0)), 0, Island.REMAINS.size() - 1)]
            flags["remains%d" % int(a.get("i", 0))] = true
            say("A traveller's journal: \"" + r[2] + "\"")
        "sign":
            say("Trail sign: " + Island.OPTIONS[int(a.get("i", 0))], id)
        "journal":
            say(Island.JOURNAL, id)
        "chest":
            var key: String = a.get("key", "")
            if key.begins_with("arena") and state.foes.get("guardian" + key.right(1), {}).get("alive", false):
                say("The Guardian still stands watch over this chest.", id)
                return
            if key == "c3arena" and state.foes.get("c3fireboss", {}).get("alive", false):
                say("The Fire Guardian still guards this chest.", id)
                return
            if key == "csarena" and state.foes.get("csphantom", {}).get("alive", false):
                say("The Phantom still guards this chest.", id)
                return
            if key == "snstash" and _gorge_bandits() > 0:
                say("The bandits are guarding their winter camp. Deal with them first.", id)
                return
            if key == "snarena" and state.foes.get("snmicegiant", {}).get("alive", false):
                say("The Ice Giant still guards this chest.", id)
                return
            if key == "stash4" and _dacoits_alive() > 0:
                say("The dacoits are guarding their hideout. Deal with them first.", id)
                return
            if key == "c4arena" and state.foes.get("c4riverboss", {}).get("alive", false):
                say("The River Guardian still guards this chest.", id)
                return
            if key == "stash3" and _bandits_alive("c3") > 0:
                say("The cave raiders are guarding their camp. Deal with them first.", id)
                return
            if key.begins_with("c2arena") and state.foes.get("c2guardian" + key.right(1), {}).get("alive", false):
                say("The Mountain Guardian still stands watch over this chest.", id)
                return
            if key == "stash2" and _bandits_alive("c2") > 0:
                say("The bandits are guarding their camp. Deal with them first.", id)
                return
            if key == "stash" and _bandits_alive() > 0:
                say("The bandits are guarding their stash. Deal with them first.", id)
                return
            open_chest.rpc(id, key)
        "take":
            var key: String = a.get("key", "")
            var items: Dictionary = state.chests.get(key, {})
            var which: String = a.get("item", "all")
            var got := PackedStringArray()
            for k in items.keys():
                if which != "all" and k != which:
                    continue
                var amount := int(items[k])
                if k == "ammo" and p.role == 6:   # Quartermaster finds more rounds
                    amount = int(ceil(amount * 1.5))
                p[k] = int(p.get(k, 0)) + amount
                got.append("%d %s" % [amount, ITEM_NAMES.get(k, k).to_lower()])
                items.erase(k)
            if items.is_empty():
                flags[key] = true
            if got.size():
                say("You take " + ", ".join(got) + ".", id)
                consume_fx.rpc(id, "pickup")
        "collect":
            var did: String = a.get("id", "")
            var drop: Dictionary = state.drops.get(did, {})
            if drop.is_empty():
                return
            var got := PackedStringArray()
            for k in drop.items:
                p[k] = int(p.get(k, 0)) + int(drop.items[k])
                got.append("%d %s" % [drop.items[k], ITEM_NAMES.get(k, k).to_lower()])
            state.drops.erase(did)
            say("Collected " + ", ".join(got) + ".", id)
            consume_fx.rpc(id, "pickup")
        "fire":
            if int(p.raw) > 0:
                say("You cook %d raw meat over the fire. Press F to eat." % p.raw, id)
                p.meals = int(p.meals) + int(p.raw)
                p.raw = 0
                consume_fx.rpc(id, "cook")
            else:
                say("Camp is safe from beasts. Hunt animals and bring raw meat here to cook.", id)
        "spring":
            p.water = maxi(int(p.water), 3)
            say("Canteens filled with fresh water (3). Press G to drink.", id)
            consume_fx.rpc(id, "fill")
        "eat":
            if int(p.meals) <= 0:
                say("No food. Cook raw meat at the camp fire, or search chests.", id)
                return
            p.meals = int(p.meals) - 1
            p.hp = mini(100, int(p.hp) + 25)
            consume_fx.rpc(id, "bread")
        "drink":
            if int(p.water) <= 0:
                say("Canteens are empty. Refill at the stepwell bucket, a water barrel at a camp, or a pool.", id)
                return
            p.water = int(p.water) - 1
            p.hp = mini(100, int(p.hp) + 10)
            consume_fx.rpc(id, "beer")
        "gate":
            var i := int(a.get("i", 0))
            if int(a.get("chapter", 1)) == 4:
                if flags.get("c4gate", false): return
                if int(a.get("answer", -1)) == Island.ANSWER4:
                    flags["c4gate"] = true
                    say(p.name + " answered the gate: the " + Island.OPTIONS4[Island.ANSWER4] + ". The great doors swing open!")
                else:
                    strike(id, 10)
                    say("Wrong answer. The gate's guardians strike at you. Read the seal stone again.", id)
                set_roster.rpc(players); set_state.rpc(state)
                return
            var two := int(a.get("chapter", 1)) == 2
            var key := ("c2gate%d" if two else "gate%d") % i
            if flags.get(key, false):
                return
            if int(a.get("answer", -1)) == (Island.ANSWER2 if two else Island.ANSWER):
                flags[key] = true
                say(p.name + " opened the " + (Island.OPTIONS2 if two else Island.OPTIONS)[i] + " gate.")
            else:
                say("The gate stays shut. Read the seal again.", id)
        "claim":
            var i := int(a.get("i", 0))
            if int(a.get("chapter", 1)) == 7:
                if state.foes.get("csdragon", {}).get("alive", false):
                    say("Vritra still rules the roost. Slay the dragon first.", id)
                    return
                if not state.get("wonghost", false):
                    state["wonghost"] = true
                    state.score += 2000
                    say(p.name + " claimed the seal of the Giggling Castle! +2000 The way down to the river valley is open.")
                    set_state.rpc(state)
                return
            if int(a.get("chapter", 1)) == 6:
                if state.foes.get("snmicegiant", {}).get("alive", false):
                    say("The Ice Giant still stands. Bring it down first.", id)
                    return
                if not state.get("wonice", false):
                    state["wonice"] = true
                    state.score += 1800
                    say(p.name + " claimed the seal of the Frozen Pass! +1800 The pass down to the river valley is open.")
                    set_state.rpc(state)
                return
            if int(a.get("chapter", 1)) == 4:
                if state.foes.get("c4riverboss", {}).get("alive", false):
                    say("The River Guardian guards the altar. Defeat it first.", id)
                    return
                if not state.get("won4", false):
                    state["won4"] = true
                    state.score += 2000
                    say(p.name + " claimed the fourth seal of the seal-makers! +2000")
                    set_state.rpc(state)
                return
            if int(a.get("chapter", 1)) == 3:
                if state.foes.get("c3fireboss", {}).get("alive", false):
                    say("The Fire Guardian guards the altar. Defeat it first.", id)
                    return
                if not state.get("won3", false):
                    state["won3"] = true
                    state.score += 1500
                    say(p.name + " claimed the third seal from the Fire Guardian's hall! +1500")
                    set_state.rpc(state)
                return
            if int(a.get("chapter", 1)) == 2:
                if not flags.get("c2gate%d" % i, false):
                    return
                if state.foes.get("c2guardian%d" % i, {}).get("alive", false):
                    say("The Mountain Guardian blocks the altar. Defeat it first.", id)
                    return
                if i == Island.ANSWER2:
                    if not state.get("won2", false):
                        state["won2"] = true
                        state.score += 800
                        say(p.name + " claimed the second seal behind the waterfall! +800")
                else:
                    say("The altar is bare. The seal sleeps behind the falling water.", id)
                return
            if not flags.get("gate%d" % i, false):
                return
            if state.foes.get("guardian%d" % i, {}).get("alive", false):
                say("The stone Guardian blocks the altar. Defeat it first.", id)
                return
            if i == Island.ANSWER:
                if not state.won:
                    state.won = true
                    state.score += 500
                    say(p.name + " claimed the first seal at the " + Island.OPTIONS[i] + "! +500")
                    say("Far to the north, the Jungle Gate grinds open. The path to the mountain is clear.")
            else:
                say("The altar is bare. This was not the tree that drinks the tide.", id)
        "shot":
            p.ammo = maxi(0, int(p.ammo) - 1)
        "set_difficulty":
            if id != 1: return            # only the host decides
            var d := clampi(int(a.get("d", 1)), 0, DIFFICULTY.size() - 1)
            var was := peaceful()
            state["difficulty"] = d; difficulty = d
            if d == PEACEFUL and not was:
                for fid in state.foes: state.foes[fid].alive = false
                for k in _peaceful_flags(): flags[k] = true
            elif was and d != PEACEFUL:
                # bring the world back to life; Guardians whose seal is already taken stay beaten
                state.foes = _fresh_foes()
                var beaten := {"guardian": "won", "guardian2": "won2", "fireboss": "won3", "icegiant": "wonice", "riverboss": "won4", "ghostboss": "cs_gem_sapphire", "dragonboss": "wonghost"}
                for c in Island.CREATURES:
                    var sp: Dictionary = Island.SPECIES[c[1]]
                    var key: String = beaten.get(c[1], beaten.get(sp.kind, ""))
                    if key != "" and (state.get(key, false) or flags.get(key, false)): state.foes[c[0]].alive = false
            say("%s set the difficulty to %s." % [p.name, DIFFICULTY[d].name])
        "skill":
            var role := int(p.role)
            var sk: Dictionary = Island.SKILLS[role]
            var now := Time.get_ticks_msec() * 0.001
            if now < float(p.get("skill_ready", 0.0)) - 0.5:
                return
            p["skill_ready"] = now + float(sk.cd)
            var at: Vector3 = positions.get(id, Vector3.ZERO)
            match role:
                2:   # Medic: healing circle
                    for pid in players:
                        if pid == id or positions.get(pid, Vector3(1e6, 0, 0)).distance_to(at) < 9.0:
                            players[pid].hp = mini(100, int(players[pid].hp) + 35)
                    boss_fx.rpc("heal", at, Vector3.ZERO, 1.5)
                    say(p.name + " cast a healing circle.")
                3:   # Mechanic: turret
                    boss_fx.rpc("turret", at, Vector3.ZERO, 20.0)
                    skill_used.emit("turret", id, at)
                    say(p.name + " set down a turret.")
                4:   # Historian: freeze enemies
                    boss_fx.rpc("still", at, Vector3.ZERO, 5.0)
                    skill_used.emit("still", id, at)
                    say(p.name + " raised the Seal of Stillness. Enemies nearby are frozen!")
                5:   # Forager: camouflage
                    hidden_until[id] = now + 10.0
                    boss_fx.rpc("camo", at, Vector3.ZERO, 10.0)
                    say(p.name + " melted into the undergrowth.", id)
                6:   # Quartermaster: supply drop
                    for pid in players:
                        if pid == id or positions.get(pid, Vector3(1e6, 0, 0)).distance_to(at) < 10.0:
                            players[pid].ammo = int(players[pid].ammo) + 12
                            players[pid].bandages = int(players[pid].bandages) + 1
                    boss_fx.rpc("supply", at, Vector3.ZERO, 1.0)
                    say(p.name + " dropped supplies: +12 rounds and a bandage for everyone close by.")
        "hit_foe":
            var fid: String = a.get("id", "")
            var fst: Dictionary = state.foes.get(fid, {})
            if fid == "csdragon":
                # only the Talwar cuts the dragon, and only when it is on the ground
                if int(a.get("w", 0)) != 8:
                    if randf() < 0.25: say("Sparks fly off its scales! Only the Talwar (8) can cut Vritra.", id)
                    return
                if fst.get("flying", false):
                    if randf() < 0.3: say("It's in the air! Wait for it to land, then strike.", id)
                    return
                if fst.get("stunned", false): a["dmg"] = int(a.get("dmg", 0)) + 15
            if fst.get("hidden", false) and not fst.get("lit", false):
                if randf() < 0.3: say("Your shots pass straight through! Light it up (torch or ghost lantern) to hit it.", id)
                return
            var f: Dictionary = state.foes.get(fid, {})
            if f.is_empty() or not f.alive:
                return
            var dmg := clampi(int(a.get("dmg", 0)), 0, 55)
            var dealt := mini(dmg, int(f.hp))
            f.hp -= dmg
            f.angry = true
            f["target"] = id
            p.damage = int(p.damage) + dealt
            if f.hp <= 0:
                _kill(fid, id)
        "bandage":
            if int(p.bandages) <= 0:
                say("No bandages left.", id)
                return
            if int(p.hp) >= 100:
                say("You are not hurt.", id)
                return
            p.bandages = int(p.bandages) - 1
            p.hp = mini(100, int(p.hp) + (50 if p.role == 2 else 30))
            if p.role == 2:   # Medic: patches up everyone close by too
                for other in players:
                    if other != id and players[other].hp > 0 and _near(id, other, 4.0):
                        players[other].hp = mini(100, int(players[other].hp) + 20)
                        say(p.name + " bandaged you too. +20", other)
            say("Wound dressed.", id)
        "flare":
            if int(p.flares) <= 0:
                say("No flares left.", id)
                return
            p.flares = int(p.flares) - 1
            say(p.name + " lit a flare.")
            flare_fx.rpc(a.get("at", Vector3.ZERO), p.role)
    set_roster.rpc(players)
    set_state.rpc(state)


signal flare_lit(at: Vector3, role: int)
signal foe_killed(id: String)


## Host: are two players within a distance of each other (from their latest positions)?
var positions := {}


func _near(a: int, b: int, dist: float) -> bool:
    return positions.has(a) and positions.has(b) and (positions[a] as Vector3).distance_to(positions[b]) < dist


func world_castle() -> Node:
    var w := get_tree().get_first_node_in_group("world")
    return w.castle if w else null


func _gorge_bandits() -> int:
    var n := 0
    for c in Island.CREATURES:
        if String(c[0]).begins_with("sns") and Island.SPECIES[c[1]].kind in ["bandit", "gunner"] and state.foes[c[0]].alive: n += 1
    return n


func _dacoits_alive() -> int:
    var n := 0
    for c in Island.CREATURES:
        if String(c[0]).begins_with("c4") and float(c[2]) < 600.0 and Island.SPECIES[c[1]].kind in ["bandit", "gunner"] and state.foes[c[0]].alive:
            n += 1
    return n


func _bandits_alive(prefix := "") -> int:
    var n := 0
    for c in Island.CREATURES:
        var mine: bool = String(c[0]).left(2) == prefix if prefix != "" else not (String(c[0]).left(2) in ["c2", "c3", "c4", "sn", "cs"])
        if mine and Island.SPECIES[c[1]].kind in ["bandit", "gunner"] and state.foes[c[0]].alive:
            n += 1
    return n


## Host-side: a creature fell. Credit the killer, score, and leave loot on the ground.
func _kill(fid: String, killer: int) -> void:
    var f: Dictionary = state.foes[fid]
    f.alive = false
    f.hp = 0
    f["died"] = Time.get_ticks_msec()
    var species: String = ""
    for c in Island.CREATURES:
        if c[0] == fid: species = c[1]
    var sp: Dictionary = Island.SPECIES[species]
    var p: Dictionary = players.get(killer, {})
    if not p.is_empty():
        p.kills = int(p.kills) + 1
    var who: String = p.get("name", "Someone")
    var items := {}
    match sp.kind:
        "bandit", "gunner":
            # bandits carry a bit of everything
            if sp.kind == "bandit":
                items = {"ammo": randi_range(5, 9)}
                if randf() < 0.5: items["meals"] = 1
                if randf() < 0.35: items["bandages"] = 1
                if randf() < 0.3: items["wood"] = randi_range(1, 2)
            else:
                items = {"ammo": randi_range(9, 14), "bandages": 1}
                if randf() < 0.4: items["flares"] = 1
                if randf() < 0.3: items["water"] = 1
            state.score += 40
            say("%s took down a %s. +40" % [who, species])
            if fid.begins_with("sns") and _gorge_bandits() == 0 and not flags_get("sngorge"):
                flags_set("sngorge")
                say("The gorge bandits are beaten. Their winter stash is open.")
            if fid.begins_with("c4"):
                if _dacoits_alive() == 0 and not flags_get("c4dacoits"):
                    flags_set("c4dacoits")
                    say("The dacoits are beaten. Their hideout stash is open.")
            elif fid.begins_with("c3"):
                if _bandits_alive("c3") == 0 and not flags_get("c3camp"):
                    flags_set("c3camp")
                    say("The cave raiders are beaten. Their stash is open, and the Raider carbine is yours.")
            elif fid.begins_with("c2"):
                if _bandits_alive("c2") == 0:
                    say("The ambush camp is cleared. Their supplies are yours.")
            elif _bandits_alive() == 0:
                say("The bandit gang is broken. Their stash is open at the bandit camp.")
        "ghostboss":
            state.score += 1000
            flags_set(fid + "_down")
            flags_set("cs_gem_sapphire")
            say("%s and the crew sent the GIGGLING PHANTOM packing! +1000 It dropped a glittering SAPPHIRE. (a gem for the sword)" % who)
        "dragonboss":
            state.score += 2500
            flags_set(fid + "_down")
            say("%s and the crew slew VRITRA, the drought dragon! +2500 The castle's seal waits on the altar." % who)
        "iceboss":
            state.score += 900
            flags_set(fid + "_down")
            say("%s and the crew shattered the ICE GIANT! +900 The seal waits on the altar." % who)
        "riverboss":
            state.score += 800
            flags_set(fid + "_down")
            say("%s and the crew brought down the RIVER GUARDIAN! +800 The fourth seal waits on the altar." % who)
        "fireboss":
            state.score += 600
            flags_set(fid + "_down")
            say("%s and the crew brought down the FIRE GUARDIAN! +600 The third seal waits on the altar." % who)
        "boss":
            state.score += 150
            flags_set(fid + "_down")
            say("%s and the crew toppled the %s! +150 Search the altar." % [who, "Storm Guardian" if species == "guardian2" else "stone Guardian"])
        _:
            if int(sp.get("meat", 0)) > 0:
                items = {"raw": int(sp.meat) + (1 if p.get("role", -1) == 5 else 0)}   # Forager gets extra
            if species == "sentinel":       # clay statues break open: old offerings inside
                items = {"ammo": randi_range(6, 10)}
                if randf() < 0.5: items["bandages"] = 1
            elif sp.kind == "predator" and randf() < 0.35:
                items["bandages"] = 1        # what's left of an earlier traveller
            state.score += 10 if sp.kind == "prey" else 30
            say("%s brought down a %s." % [who, species])
    if not items.is_empty():
        state.drops["drop_" + fid + "_" + str(f.died)] = {"items": items, "at": a_pos(fid)}
    foe_killed.emit(fid)


func flags_set(k: String) -> void:
    state.flags[k] = true


func flags_get(k: String) -> bool:
    return state.flags.get(k, false)


## The creatures node registers how to read a creature's current position (host only).
var foe_position: Callable


func a_pos(fid: String) -> Vector3:
    return foe_position.call(fid) if foe_position.is_valid() else Vector3.ZERO


## Host-side: bring a creature back after a while (animals only).
func revive(fid: String) -> void:
    var f: Dictionary = state.foes[fid]
    f.alive = true; f.hp = f.max; f.angry = false; f.erase("target")
    set_state.rpc(state)

@rpc("authority", "call_local", "reliable")
func flare_fx(at: Vector3, role: int) -> void:
    flare_lit.emit(at, role)


## Host-side: a creature struck a player.
var invulnerable := false     # testing only (--god)

# ------------------------------------------------------------------ the shared clock
const DAY_SECONDS := 1200.0   # one full day and night takes 20 minutes
var day_time := 0.3           # 0 midnight, 0.25 dawn, 0.5 noon, 0.75 dusk
var day_count := 1
var _time_send := 0.0


func _process(delta: float) -> void:
    day_time += delta / DAY_SECONDS
    if day_time >= 1.0:
        day_time -= 1.0; day_count += 1
    if is_host() and multiplayer.multiplayer_peer:
        _time_send -= delta
        if _time_send <= 0.0:
            _time_send = 4.0
            sync_time.rpc(day_time, day_count)


@rpc("authority", "unreliable")
func sync_time(t: float, d: int) -> void:
    day_time = t; day_count = d


func clock_text() -> String:
    var minutes := int(day_time * 24.0 * 60.0)
    var night := day_time < 0.23 or day_time > 0.79
    return "%s Day %d · %02d:%02d" % ["☾" if night else "☀", day_count, minutes / 60, minutes % 60]


func strike(id: int, amount: int) -> void:
    if not is_host() or not players.has(id) or (invulnerable and id == 1):
        return
    var p: Dictionary = players[id]
    if peaceful(): return          # nothing hurts in Peaceful (not even lava)
    amount = maxi(1, int(round(amount * float(diff().dmg))))
    p.hp = int(p.hp) - amount
    damage.rpc(id, amount)
    if p.hp <= 0:
        p.hp = 100
        if int(state.get("difficulty", 1)) == 3:
            # Hardcore: you drop half your supplies and wake at the start of the chapter
            for k in ["ammo", "meals", "water", "bandages", "flares", "raw", "wood"]:
                p[k] = int(p.get(k, 0)) / 2
            say(p.name + " was knocked out (Hardcore): lost half their supplies and woke at the start of the chapter.")
        else:
            say(p.name + " was knocked out and carried back to camp.")
        respawn.rpc(id)
    set_roster.rpc(players)
