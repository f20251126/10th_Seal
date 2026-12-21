extends CanvasLayer
## Touch controls for phones and tablets: a joystick on the left to move (push to the edge to sprint),
## drag anywhere on the right to look around, and buttons for everything else. Shown only on mobile
## (or with --touch for testing on a computer). Multi-touch: move, look and shoot at the same time.

var player: Node3D
var hud: Node
var _stick_center := Vector2.ZERO
var _stick_index := -1
var _stick_vec := Vector2.ZERO
var _look_index := -1
var _base: Control
var _knob: Control
var _buttons := []         # TouchScreenButtons, so look-drags that start on them are ignored
var _root: Control
const STICK_R := 110.0


func _ready() -> void:
    layer = 3
    _root = Control.new(); _root.set_anchors_preset(Control.PRESET_FULL_RECT); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_root)
    _base = _circle(STICK_R, Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.35))
    _knob = _circle(46.0, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.7))
    _root.add_child(_base); _root.add_child(_knob)
    # right side: the main buttons, sized for thumbs
    _button("fire", "SHOOT", Vector2(-170, -200), 78.0, Color("#e0584a"))
    _button("aim", "AIM", Vector2(-330, -130), 46.0, Color("#8a8f99"))
    _button("jump", "JUMP", Vector2(-110, -360), 54.0, Color("#6fa8dc"))
    _button("interact", "USE", Vector2(-300, -290), 50.0, Color("#e0b44a"))
    _button("next_weapon", "GUN", Vector2(-420, -230), 44.0, Color("#9a7ad8"))
    _button("skill", "SKILL", Vector2(-60, -540), 44.0, Color("#5fc8a0"))
    _button("torch", "TORCH", Vector2(-190, -470), 40.0, Color("#ffae5c"))
    # small ones along the top
    var top := [["map", "MAP"], ["backpack", "BAG"], ["chat", "CHAT"], ["voice", "MIC"], ["crew_stats", "CREW"], ["menu", "MENU"]]
    for k in top.size():
        _button(top[k][0], top[k][1], Vector2(-270.0 - (top.size() - k) * 84.0, 0), 34.0, Color("#c79a6c"), true)
    get_viewport().size_changed.connect(_layout)
    _layout()


func _circle(r: float, fill: Color, edge: Color) -> Control:
    var c := Panel.new(); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var sb := StyleBoxFlat.new(); sb.bg_color = fill; sb.border_color = edge; sb.set_border_width_all(3); sb.set_corner_radius_all(int(r))
    c.add_theme_stylebox_override("panel", sb); c.size = Vector2(r, r) * 2.0
    return c


func _button(action: String, text: String, offset: Vector2, r: float, col: Color, top := false) -> void:
    var tex := GradientTexture2D.new(); tex.width = int(r * 2); tex.height = int(r * 2)
    tex.fill = GradientTexture2D.FILL_RADIAL; tex.fill_from = Vector2(0.5, 0.5); tex.fill_to = Vector2(1.0, 0.5)
    var g := Gradient.new(); g.set_color(0, Color(col, 0.55)); g.add_point(0.86, Color(col, 0.45)); g.add_point(0.9, Color(1, 1, 1, 0.7)); g.set_color(3, Color(1, 1, 1, 0.0))
    tex.gradient = g
    var pressed := GradientTexture2D.new(); pressed.width = tex.width; pressed.height = tex.height; pressed.fill = GradientTexture2D.FILL_RADIAL
    pressed.fill_from = Vector2(0.5, 0.5); pressed.fill_to = Vector2(1.0, 0.5)
    var g2 := Gradient.new(); g2.set_color(0, Color(col.lightened(0.3), 0.85)); g2.add_point(0.9, Color(1, 1, 1, 0.9)); g2.set_color(2, Color(1, 1, 1, 0.0)); pressed.gradient = g2
    var b := TouchScreenButton.new(); b.texture_normal = tex; b.texture_pressed = pressed; b.action = action
    b.passby_press = action == "fire"
    var shape := CircleShape2D.new(); shape.radius = r; b.shape = shape; b.shape_centered = true
    var l := Label.new(); l.text = text; l.add_theme_font_size_override("font_size", int(clampf(r * 0.42, 14.0, 28.0)))
    l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8)); l.add_theme_constant_override("outline_size", 5)
    l.size = Vector2(r * 2, r * 2); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    b.add_child(l)
    b.set_meta("offset", offset); b.set_meta("r", r); b.set_meta("top", top)
    _root.add_child(b)
    _buttons.append(b)


func _layout() -> void:
    var vs := get_viewport().get_visible_rect().size
    var k := clampf(vs.y / 900.0, 0.6, 1.6)      # scale for small and big screens
    for b in _buttons:
        var off: Vector2 = b.get_meta("offset"); var r: float = b.get_meta("r")
        var at: Vector2
        if b.get_meta("top"): at = Vector2(vs.x - 270.0 + (off.x + 270.0) * k, 10.0 * k)
        else: at = vs + off * k
        b.scale = Vector2.ONE * k
        b.position = at - Vector2(r, r) * k if not b.get_meta("top") else at
    _stick_center = Vector2(200.0, vs.y - 200.0) * Vector2(k, 1.0) + Vector2(0, (1.0 - k) * 60.0)
    _stick_center = Vector2(maxf(170.0 * k, 150.0), vs.y - maxf(190.0 * k, 160.0))
    _base.scale = Vector2.ONE * k; _knob.scale = Vector2.ONE * k
    _base.position = _stick_center - Vector2(STICK_R, STICK_R) * k
    _knob.position = _stick_center - Vector2(46.0, 46.0) * k


func _on_button(pos: Vector2) -> bool:
    for b in _buttons:
        var r: float = b.get_meta("r") * b.scale.x
        var c: Vector2 = b.position + Vector2(r, r)
        if (pos - c).length() < r * 1.1: return true
    return false


func _blocked() -> bool:
    return hud == null or hud.menu_open() or (hud.chat and hud.chat.is_open())


func _input(event: InputEvent) -> void:
    if not visible: return
    if event is InputEventScreenTouch:
        var vs := get_viewport().get_visible_rect().size
        if event.pressed:
            if _blocked() or _on_button(event.position): return
            if event.position.x < vs.x * 0.42 and event.position.y > vs.y * 0.35 and _stick_index == -1:
                _stick_index = event.index
                _stick_center = event.position         # the stick appears under your thumb
                _base.position = _stick_center - _base.size * _base.scale * 0.5
                _update_stick(event.position)
            elif event.position.x >= vs.x * 0.42 and _look_index == -1:
                _look_index = event.index
        else:
            if event.index == _stick_index:
                _stick_index = -1; _update_stick(_stick_center); _layout()
            if event.index == _look_index:
                _look_index = -1
    elif event is InputEventScreenDrag:
        if event.index == _stick_index:
            _update_stick(event.position)
        elif event.index == _look_index and player and not _blocked():
            player.touch_look(event.relative)


func _update_stick(pos: Vector2) -> void:
    var d := pos - _stick_center
    var k := _base.scale.x
    var max_r := STICK_R * k
    if d.length() > max_r: d = d.normalized() * max_r
    _knob.position = _stick_center + d - _knob.size * _knob.scale * 0.5
    _stick_vec = d / max_r


func _process(_delta: float) -> void:
    var hide := _blocked()
    for b in _buttons:
        b.visible = not hide or b.action == "menu" or (hud and hud.chat and hud.chat.is_open() and b.action == "chat")
    _base.visible = not hide; _knob.visible = not hide
    var v := _stick_vec if not hide else Vector2.ZERO
    _hold("move_right", maxf(v.x, 0.0)); _hold("move_left", maxf(-v.x, 0.0))
    _hold("move_back", maxf(v.y, 0.0)); _hold("move_forward", maxf(-v.y, 0.0))
    _hold("sprint", 1.0 if v.length() > 0.92 and v.y < -0.5 else 0.0)


func _hold(action: String, strength: float) -> void:
    if strength > 0.05: Input.action_press(action, strength)
    elif Input.is_action_pressed(action): Input.action_release(action)
