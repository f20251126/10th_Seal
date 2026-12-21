extends Control
## The island map. "mini" follows you in the corner; "full" shows the whole island (hold Tab).
## Shows every player (you as an arrow), camps, gates, shrines, stepwells and the bandit camps.

var mode := "mini"
var hud: Node
var view_m := 110.0          # metres across the minimap
var _font: Font


func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    clip_contents = true
    _font = ThemeDB.fallback_font


func _process(_delta: float) -> void:
    if visible:
        queue_redraw()


## Map pixel (metres from the north-west corner) for a world spot (x, north).
func _px(x: float, n: float) -> Vector2:
    return Vector2(x - Island.MIN_X, Island.MAX_N - n)


func _draw() -> void:
    _placed = []
    var world: Node3D = hud.player.world if hud and hud.player else null
    if world == null or world.map_texture == null:
        return
    var tex: Texture2D = world.map_texture
    var me: Vector3 = hud.player.global_position
    if Island.castle_zone(me.x):
        _draw_region(world.castle, me, "The Giggling Castle", world.castle.marks())
        return
    if Island.snow_zone(me.x):
        _draw_region(world.snow, me, "The Frozen Pass", world.snow.marks())
        return
    if Island.valley_zone(me.x):
        _draw_valley(world, me)
        return
    if me.x > Island.CAVE_X0 - 15.0:
        _draw_cave(world, me)
        return
    var scale: float
    var origin: Vector2       # where map pixel (0,0) lands in this control
    draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.1))
    if mode == "mini":
        scale = size.x / view_m
        origin = size * 0.5 - _px(me.x, -me.z) * scale
    else:
        scale = minf(size.x / tex.get_width(), size.y / tex.get_height())
        origin = (size - Vector2(tex.get_width(), tex.get_height()) * scale) * 0.5
    draw_texture_rect(tex, Rect2(origin, Vector2(tex.get_width(), tex.get_height()) * scale), false)
    var to_screen := func(x: float, n: float) -> Vector2: return origin + _px(x, n) * scale
    var small := 13 if mode == "mini" else 15
    # gate walls
    for line_n in Island.GATE_LINES:
        draw_line(to_screen.call(-72.0, line_n), to_screen.call(72.0, line_n), Color(0.55, 0.25, 0.15, 0.9), maxf(1.5, scale * 0.8))
    var flags: Dictionary = Net.state.get("flags", {})
    # places
    var places := [
        [Island.BONFIRE, "Camp", Color("#ffb04a"), "fire"], [Island.rest_point(), "Traveller's Rest", Color("#ffb04a"), "fire"],
        [Vector2(-6.0, Island.PLAZA_N + 1.0), "Mountain Foot", Color("#ffb04a"), "fire"],
        [Island.SEAL, "Seal stone", Color("#e7c27a"), "seal"], [Vector2(3.5, Island.PLAZA_N), "Second seal stone", Color("#9fc3c9"), "seal"],
        [Island.BANDIT_CAMP, "Bandit camp", Color("#e05a4a"), "x"], [Vector2(Island.path_x(Island.AMBUSH_N) + 13.0, Island.AMBUSH_N), "Bandit camp", Color("#e05a4a"), "x"],
        [Vector2(0.0, Island.JUNGLE_GATE_N), "Jungle Gate", Color("#d9a441"), "gate"], [Island.ladder_point(), "Broken Ridge (rope ladder here)", Color("#ffd27a"), "x"],
    ]
    if Island.has_method("cave_entrance"):
        places.append([Island.cave_entrance(), "Cave", Color("#ff7a3a"), "seal"])
    for w in Island.STEPWELLS:
        places.append([Vector2(w[0], w[1]), w[3], Color("#5fb3d4"), "well"])
    for i in 3:
        places.append([Vector2(Island.TRAIL_X[i] * 0.7, 28.0), Island.OPTIONS[i], Color("#d9a441") if not flags.get("gate%d" % i, false) else Color("#7fd46a"), "gate"])
        places.append([Vector2(Island.TRAIL_X[i], Island.SHRINE_N), "", Color("#f0e0b0"), "shrine"])
        places.append([Vector2(Island.C2_GATE_X[i], Island.C2_GATE_N), Island.OPTIONS2[i], Color("#d9a441") if not flags.get("c2gate%d" % i, false) else Color("#7fd46a"), "gate"])
        places.append([Vector2(Island.C2_SHRINE_X[i], Island.C2_SHRINE_N), "", Color("#f0e0b0"), "shrine"])
    for p in places:
        var at: Vector2 = to_screen.call(p[0].x, p[0].y)
        if not Rect2(Vector2(-20, -20), size + Vector2(40, 40)).has_point(at):
            continue
        var col: Color = p[2]
        match p[3]:
            "fire": draw_circle(at, 5.0, Color(0, 0, 0, 0.6)); draw_circle(at, 3.6, col)
            "seal": draw_circle(at, 5.5, Color(0, 0, 0, 0.6)); draw_arc(at, 4.0, 0, TAU, 12, col, 2.0)
            "x": draw_line(at - Vector2(4, 4), at + Vector2(4, 4), col, 2.5); draw_line(at + Vector2(-4, 4), at + Vector2(4, -4), col, 2.5)
            "gate": draw_rect(Rect2(at - Vector2(5, 3), Vector2(10, 6)), col)
            "shrine": draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Color(0, 0, 0, 0.6)); draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5, 5)), col)
            "well": draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), Color(0, 0, 0, 0.5)); draw_rect(Rect2(at - Vector2(3.5, 3.5), Vector2(7, 7)), col)
        if mode == "full" and String(p[1]) != "":
            _text(at + Vector2(7, 4), p[1], small, Color(1, 1, 1, 0.85))
    # other travellers
    for id in world.avatars:
        var av: Node3D = world.avatars[id]
        var info: Dictionary = Net.players.get(id, {})
        var at: Vector2 = to_screen.call(av.position.x, -av.position.z)
        at = at.clamp(Vector2(6, 6), size - Vector2(6, 6))     # keep crew on the edge of the minimap when far away
        var col: Color = Island.ROLE_COLORS[info.get("role", 0)]
        draw_circle(at, 6.0, Color(0, 0, 0, 0.7)); draw_circle(at, 4.6, col.lightened(0.2))
        _label(at, info.get("name", "?"), small, Color.WHITE)
    # you: an arrow pointing where you look
    var here: Vector2 = to_screen.call(me.x, -me.z)
    var yaw: float = hud.player.rotation.y
    var fwd := Vector2(-sin(yaw), -cos(yaw))
    var side := Vector2(-fwd.y, fwd.x)
    var tip := here + fwd * 9.0
    var pts := PackedVector2Array([tip, here - fwd * 5.0 + side * 6.0, here - fwd * 2.0, here - fwd * 5.0 - side * 6.0])
    draw_colored_polygon(PackedVector2Array([tip + fwd, here - fwd * 6.0 + side * 7.5, here - fwd * 3.0, here - fwd * 6.0 - side * 7.5]), Color(0, 0, 0, 0.7))
    draw_colored_polygon(pts, Color.WHITE)
    # frame and compass
    draw_rect(Rect2(Vector2.ZERO, size), Color("#c79a6c"), false, 2.0)
    _text(Vector2(size.x * 0.5 - 4, 16), "N", 15, Color("#ffe2a8"))
    if mode == "full":
        _text(Vector2(14, size.y - 14), "M or hold Tab for this map · arrow = you · dots = your crew", 15, Color(1, 1, 1, 0.8))


## A map of a far-off area built with its own map picture (the Frozen Pass). marks: [x, north, label, colour]
func _draw_region(region: Node3D, me: Vector3, title: String, marks: Array) -> void:
    if region == null or region.map_texture == null: return
    var tex: Texture2D = region.map_texture
    var o: Vector2 = region.get_meta("map_origin"); var step: float = region.get_meta("map_step")
    var world_w: float = tex.get_width() * step; var world_h: float = tex.get_height() * step
    draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.11))
    var px_m: float
    var origin: Vector2
    if mode == "mini":
        px_m = size.x / 110.0
        origin = size * 0.5 - Vector2(me.x - o.x, o.y - (-me.z)) * px_m
    else:
        px_m = minf((size.x - 20.0) / world_w, (size.y - 40.0) / world_h)
        origin = (size - Vector2(world_w, world_h) * px_m) * 0.5
    var to_screen := func(x: float, n: float) -> Vector2: return origin + Vector2(x - o.x, o.y - n) * px_m
    draw_texture_rect(tex, Rect2(origin, Vector2(world_w, world_h) * px_m), false)
    var small := 13 if mode == "mini" else 15
    for m in marks:
        var at: Vector2 = to_screen.call(m[0], m[1])
        draw_circle(at, 5.0, Color(0, 0, 0, 0.6)); draw_circle(at, 3.6, m[3])
        if mode == "full" or (at - size * 0.5).length() < size.x * 0.45:
            _label(at, m[2], small, Color(1, 1, 1, 0.9))
    var world: Node3D = hud.player.world
    for id in world.avatars:
        var av: Node3D = world.avatars[id]
        if Island.castle_zone(me.x) != Island.castle_zone(av.position.x) or not (Island.snow_zone(av.position.x) or Island.castle_zone(av.position.x)): continue
        var info: Dictionary = Net.players.get(id, {})
        var at: Vector2 = (to_screen.call(av.position.x, -av.position.z) as Vector2).clamp(Vector2(6, 6), size - Vector2(6, 6))
        draw_circle(at, 6.0, Color(0, 0, 0, 0.7)); draw_circle(at, 4.6, Island.ROLE_COLORS[info.get("role", 0)].lightened(0.2))
        _label(at, info.get("name", "?"), small, Color.WHITE)
    var here: Vector2 = to_screen.call(me.x, -me.z)
    var yaw: float = hud.player.rotation.y
    var fwd := Vector2(-sin(yaw), -cos(yaw)); var side := Vector2(-fwd.y, fwd.x)
    draw_colored_polygon(PackedVector2Array([here + fwd * 9.0, here - fwd * 5.0 + side * 6.0, here - fwd * 2.0, here - fwd * 5.0 - side * 6.0]), Color(0.1, 0.1, 0.1))
    draw_rect(Rect2(Vector2.ZERO, size), Color("#c79a6c"), false, 2.0)
    _text(Vector2(10, 18), title, 15, Color("#ffcf8a"))


## In the river valley (Chapter 5) the map shows the valley.
func _draw_valley(world: Node3D, me: Vector3) -> void:
    var c4: Node3D = world.chapter4
    if c4 == null or c4.map_texture == null: return
    var tex: Texture2D = c4.map_texture
    var o: Vector2 = c4.get_meta("map_origin"); var step: float = c4.get_meta("map_step")
    draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.07, 0.05))
    var px_m: float          # screen pixels per metre
    var origin: Vector2      # screen position of world (o.x, north o.y)
    if mode == "mini":
        px_m = size.x / 110.0
        origin = size * 0.5 - Vector2(me.x - o.x, o.y - (-me.z)) * px_m
    else:
        px_m = (size.x - 20.0) / (Island.C4_X1 + 16.0 - o.x)
        origin = Vector2(10.0, size.y * 0.5 - (o.y) * px_m)
    var to_screen := func(x: float, n: float) -> Vector2: return origin + Vector2(x - o.x, o.y - n) * px_m
    draw_texture_rect(tex, Rect2(origin, Vector2(tex.get_width(), tex.get_height()) * step * px_m), false)
    var small := 13 if mode == "mini" else 15
    var flags: Dictionary = Net.state.get("flags", {})
    var marks := [[Island.C4_X0 + 3.0, 0.0, "To the mountains", Color("#bfeeff")], [Island.C4_CAMP_X, 0.0, "Sunrise Camp", Color("#ffb04a")],
                  [Island.C4_DACOIT_X, -12.0, "Dacoits", Color("#e05a4a")], [Island.C4_POTTER_X, -9.0, "Potter's Rest", Color("#ffb04a")],
                  [Island.C4_TOWN[0] + 40.0, 0.0, "Lower Town", Color("#c8a97a")], [Island.C4_WALL_X - 9.0, 5.5, "Seal stone", Color("#e7c27a")],
                  [Island.C4_WALL_X, 0.0, "City gate", Color("#7fd46a") if flags.get("c4gate", false) else Color("#d9a441")],
                  [Island.C4_BATH_X, 0.0, "Great Bath", Color("#5fb3d4")], [Island.C4_ALTAR_X, 0.0, "Altar", Color("#f0e0b0")]]
    for m in marks:
        var at: Vector2 = to_screen.call(m[0], Island.c4_n(m[0]) + m[1])
        draw_circle(at, 5.0, Color(0, 0, 0, 0.6)); draw_circle(at, 3.6, m[3])
        if mode == "full" or (at - size * 0.5).length() < size.x * 0.45:
            _label(at, m[2], small, Color(1, 1, 1, 0.85))
    draw_line(to_screen.call(Island.C4_WALL_X, -45.0), to_screen.call(Island.C4_WALL_X, -4.0), Color(0.55, 0.25, 0.15, 0.9), 2.0)
    draw_line(to_screen.call(Island.C4_WALL_X, 4.0), to_screen.call(Island.C4_WALL_X, 45.0), Color(0.55, 0.25, 0.15, 0.9), 2.0)
    for id in world.avatars:
        var av: Node3D = world.avatars[id]
        if not Island.valley_zone(av.position.x): continue
        var info: Dictionary = Net.players.get(id, {})
        var at: Vector2 = (to_screen.call(av.position.x, -av.position.z) as Vector2).clamp(Vector2(6, 6), size - Vector2(6, 6))
        draw_circle(at, 6.0, Color(0, 0, 0, 0.7)); draw_circle(at, 4.6, Island.ROLE_COLORS[info.get("role", 0)].lightened(0.2))
        _label(at, info.get("name", "?"), small, Color.WHITE)
    var here: Vector2 = to_screen.call(me.x, -me.z)
    var yaw: float = hud.player.rotation.y
    var fwd := Vector2(-sin(yaw), -cos(yaw)); var side := Vector2(-fwd.y, fwd.x)
    draw_colored_polygon(PackedVector2Array([here + fwd * 9.0, here - fwd * 5.0 + side * 6.0, here - fwd * 2.0, here - fwd * 5.0 - side * 6.0]), Color.WHITE)
    draw_rect(Rect2(Vector2.ZERO, size), Color("#c79a6c"), false, 2.0)
    _text(Vector2(10, 18), "The Seal-Makers' Valley", 15, Color("#ffcf8a"))


## Inside the Ember Caves the map shows the tunnel instead of the island.
func _draw_cave(world: Node3D, me: Vector3) -> void:
    draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.04, 0.03))
    var scale: float
    var origin: Vector2
    if mode == "mini":
        scale = size.x / 70.0
        origin = size * 0.5 - Vector2(me.x, me.z) * scale
    else:
        scale = (size.x - 150.0) / (Island.CAVE_X1 - Island.CAVE_X0)
        origin = Vector2(40.0 - Island.CAVE_X0 * scale, size.y * 0.5)
    var to_screen := func(x: float, z: float) -> Vector2: return origin + Vector2(x, z) * scale
    var x := Island.CAVE_X0
    var top := PackedVector2Array(); var bottom := PackedVector2Array()
    while x <= Island.CAVE_X1:
        top.append(to_screen.call(x, Island.cave_z(x) - Island.cave_half(x)))
        bottom.append(to_screen.call(x, Island.cave_z(x) + Island.cave_half(x)))
        x += 2.0
    var poly := top.duplicate(); bottom.reverse(); poly.append_array(bottom)
    draw_colored_polygon(poly, Color(0.32, 0.24, 0.19))
    draw_polyline(poly, Color(0.6, 0.42, 0.3), 1.5)
    var lava0: Vector2 = to_screen.call(Island.LAVA_X[0], Island.cave_z(Island.LAVA_X[0]) - Island.cave_half(Island.LAVA_X[0]))
    var lava1: Vector2 = to_screen.call(Island.LAVA_X[1], Island.cave_z(Island.LAVA_X[1]) + Island.cave_half(Island.LAVA_X[1]))
    draw_rect(Rect2(lava0, lava1 - lava0), Color(1.0, 0.35, 0.05, 0.55))
    for s in Island.lava_stones():
        draw_circle(to_screen.call(s[0], Island.cave_z(s[0]) + s[1]), maxf(1.5, scale * 0.6), Color(0.45, 0.35, 0.3))
    var small := 13 if mode == "mini" else 15
    var marks := [[Island.CAVE_X0 + 2.0, "Way out", Color("#9fd4ff")], [Island.RAIDER_X, "Raider camp", Color("#e05a4a")],
                  [Island.EMBER_X, "Ember Camp", Color("#ffb04a")], [(Island.LAVA_X[0] + Island.LAVA_X[1]) * 0.5, "Lava hall", Color("#ff7a2a")],
                  [Island.LEDGE_X, "High ledge", Color("#c8a97a")], [Island.BOSS_X, "Fire Guardian", Color("#ff4a2a")],
                  [Island.BOSS_X + 16.5, "Way on (after the seal)" if not Net.state.get("won3", false) else "Way to the mountains", Color("#bfeeff")]]
    for m in marks:
        var at: Vector2 = to_screen.call(m[0], Island.cave_z(m[0]))
        draw_circle(at, 5.0, Color(0, 0, 0, 0.6)); draw_circle(at, 3.6, m[2])
        if mode == "full" or (at - size * 0.5).length() < size.x * 0.4:
            _label(at, m[1], small, Color(1, 1, 1, 0.85))
    for id in world.avatars:
        var av: Node3D = world.avatars[id]
        if av.position.x < Island.CAVE_X0 - 15.0: continue
        var info: Dictionary = Net.players.get(id, {})
        var at: Vector2 = (to_screen.call(av.position.x, av.position.z) as Vector2).clamp(Vector2(6, 6), size - Vector2(6, 6))
        draw_circle(at, 6.0, Color(0, 0, 0, 0.7)); draw_circle(at, 4.6, Island.ROLE_COLORS[info.get("role", 0)].lightened(0.2))
        _label(at, info.get("name", "?"), small, Color.WHITE)
    var here: Vector2 = to_screen.call(me.x, me.z)
    var yaw: float = hud.player.rotation.y
    var fwd := Vector2(-sin(yaw), -cos(yaw)); var side := Vector2(-fwd.y, fwd.x)
    draw_colored_polygon(PackedVector2Array([here + fwd * 9.0, here - fwd * 5.0 + side * 6.0, here - fwd * 2.0, here - fwd * 5.0 - side * 6.0]), Color.WHITE)
    draw_rect(Rect2(Vector2.ZERO, size), Color("#c79a6c"), false, 2.0)
    _text(Vector2(10, 18), "Ember Caves", 15, Color("#ffcf8a"))


var _placed: Array = []      # label boxes already drawn this frame


## A place name next to its dot, moved around (right, below, left, above) so names don't pile up; skipped if no room.
func _label(dot: Vector2, text: String, size_px: int, col: Color) -> void:
    var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
    var h := float(size_px)
    for off in [Vector2(7, 5), Vector2(-w * 0.5, h + 7), Vector2(-w - 7, 5), Vector2(-w * 0.5, -9), Vector2(7, h + 5), Vector2(-w - 7, -8)]:
        var box := Rect2(dot + off - Vector2(2, h), Vector2(w + 4, h + 4))
        if box.position.x < 2 or box.end.x > size.x - 2 or box.position.y < 22 or box.end.y > size.y - 2: continue
        var clash := false
        for r in _placed:
            if (r as Rect2).intersects(box): clash = true; break
        if not clash:
            _placed.append(box)
            _text(dot + off, text, size_px, col)
            return


func _text(at: Vector2, text: String, size_px: int, col: Color) -> void:
    draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 4, Color(0, 0, 0, 0.8))
    draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)
