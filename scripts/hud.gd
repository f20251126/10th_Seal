extends CanvasLayer
## In-game screen: health, ammo and kit, crew health, messages, prompts, gate puzzle,
## crew stats (Tab) and the Esc menu with sound, volume, mouse, graphics and leave/quit.

signal leave_requested

var player: Node
var _hp_bar: ProgressBar
var _hp_label: Label
var _kit: Label
var _skill: Label
var _slot: Label
var _crew: VBoxContainer
var _prompt: Label
var _log: VBoxContainer
var _objective: Label
var _cross: Control
var _hurt: ColorRect
var _menu: PanelContainer
var _gate: PanelContainer
var _stats: PanelContainer
var _stats_text: RichTextLabel
var _sound_btn: Button
var _gate_index := 0
var _gate_chapter := 1
var _banner: Label
var _chest: PanelContainer
var _chest_key := ""
var _chest_grid: GridContainer
var _bag_grid: GridContainer
var _chest_title: Label
var _chest_hint: Label
var _boss: VBoxContainer
var _boss_bar: ProgressBar
var _boss_name: Label
var map_open := false
var _diff_pick: OptionButton
var _blind: ColorRect      # M toggles the big map; holding Tab shows it too
var _ridge_hint := -99.0


## Where the cave entrance is from here, in words: "about 40 m ahead and to the right".
func _cave_directions() -> String:
    if player == null: return ""
    var target := Vector3(Island.C2_SHRINE_X[2], 0.0, -(Island.FALL_N - 0.8))
    var to: Vector3 = target - player.global_position; to.y = 0.0
    var dist := to.length()
    if dist < 4.0: return "you are there! Walk into the falling water and press E."
    var fwd: Vector3 = -player.global_transform.basis.z; fwd.y = 0.0
    var ang := rad_to_deg(fwd.normalized().signed_angle_to(to.normalized(), Vector3.UP))
    var way := "ahead"
    if absf(ang) > 135.0: way = "behind you"
    elif ang > 35.0: way = "to your left"
    elif ang < -35.0: way = "to your right"
    elif ang > 12.0: way = "ahead, a little left"
    elif ang < -12.0: way = "ahead, a little right"
    return "about %d m %s (follow the orange light beam), then walk into the waterfall and press E." % [int(dist), way]


func now_s() -> float:
    return Time.get_ticks_msec() * 0.001
var _music_btn: Button
var chat: VBoxContainer
var minimap: Control
var bigmap: Control
var _water_tint: ColorRect
var _under := false
var _pack: PanelContainer
var _pack_grid: GridContainer
var _pack_stats: Label
var _pack_ability: Label
var _craft_box: VBoxContainer


func _ready() -> void:
    add_to_group("hud")
    var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(root)
    _water_tint = ColorRect.new(); _water_tint.color = Color(0.05, 0.28, 0.36, 0.55); _water_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
    _water_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE; _water_tint.visible = false; root.add_child(_water_tint)
    # the Phantom's BOO!: the screen goes dark for a moment
    _blind = ColorRect.new(); _blind.color = Color(0.02, 0.0, 0.05, 0.0); _blind.set_anchors_preset(Control.PRESET_FULL_RECT)
    _blind.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(_blind)
    Net.blinded.connect(func(secs: float):
        var tw := create_tween(); tw.tween_property(_blind, "color:a", 0.96, 0.15); tw.tween_interval(secs); tw.tween_property(_blind, "color:a", 0.0, 0.9)
        show_message("BOO! You can't see a thing!"))
    _hurt = ColorRect.new(); _hurt.color = Color(0.7, 0.05, 0.02, 0.0); _hurt.set_anchors_preset(Control.PRESET_FULL_RECT); _hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(_hurt)
    _cross = preload("res://scripts/crosshair.gd").new(); root.add_child(_cross)
    # Bottom-left: health and kit
    var box := VBoxContainer.new(); box.position = Vector2(28, 0); box.anchor_top = 1.0; box.anchor_bottom = 1.0; box.offset_top = -132; root.add_child(box)
    _hp_label = _label(box, "Health 100", 20)
    _hp_bar = ProgressBar.new(); _hp_bar.custom_minimum_size = Vector2(300, 16); _hp_bar.max_value = 100; _hp_bar.show_percentage = false; box.add_child(_hp_bar)
    _style_bar(_hp_bar, Color("#6fcf6a"))
    _kit = _label(box, "", 18)
    _skill = _label(box, "", 18, Color("#bfe6ff"))
    _slot = _label(box, "", 18, Color("#ffd99a"))
    # Top-left: chapter and objective
    _objective = _label(root, "", 18); _objective.position = Vector2(28, 22)
    # Top-right: crew
    minimap = preload("res://scripts/map.gd").new(); minimap.hud = self; minimap.mode = "mini"
    minimap.anchor_left = 1.0; minimap.anchor_right = 1.0; minimap.offset_left = -244; minimap.offset_right = -24; minimap.offset_top = 22; minimap.offset_bottom = 242
    root.add_child(minimap)
    _crew = VBoxContainer.new(); _crew.anchor_left = 1.0; _crew.anchor_right = 1.0; _crew.offset_left = -290; _crew.offset_top = 252; root.add_child(_crew)
    # Bottom-centre: prompt; right: messages
    _prompt = _label(root, "", 22, Color("#fff3dc")); _prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); _prompt.offset_top = -170; _prompt.offset_left = -400; _prompt.offset_right = 400; _prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _log = VBoxContainer.new(); _log.anchor_left = 1.0; _log.anchor_right = 1.0; _log.anchor_top = 1.0; _log.anchor_bottom = 1.0
    _log.offset_left = -640; _log.offset_top = -330; _log.offset_right = -24; _log.offset_bottom = -24; _log.alignment = BoxContainer.ALIGNMENT_END
    _log.add_theme_constant_override("separation", 6); root.add_child(_log)
    if Settings.is_touch():
        # on phones the right side is full of buttons: messages go to the top middle instead
        _log.anchor_left = 0.5; _log.anchor_right = 0.5; _log.anchor_top = 0.0; _log.anchor_bottom = 0.0
        _log.offset_left = -330; _log.offset_right = 230; _log.offset_top = 96; _log.offset_bottom = 330
        _log.alignment = BoxContainer.ALIGNMENT_BEGIN
    _banner = _label(root, "", 40, Color("#ffd27a")); _banner.set_anchors_preset(Control.PRESET_CENTER_TOP); _banner.offset_top = 120; _banner.offset_left = -500; _banner.offset_right = 500; _banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _build_menu(root)
    _build_mixer(root)
    _build_gate(root)
    _build_stats(root)
    _build_chest(root)
    _build_pack(root)
    chat = preload("res://scripts/chat.gd").new(); chat.hud = self; root.add_child(chat)
    _boss = VBoxContainer.new(); _boss.set_anchors_preset(Control.PRESET_CENTER_TOP); _boss.offset_top = 70; _boss.offset_left = -260; _boss.offset_right = 260; root.add_child(_boss)
    var bl := _label(_boss, "STONE GUARDIAN", 20, Color("#ffcf7a")); _boss_name = bl; bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _boss_bar = ProgressBar.new(); _boss_bar.custom_minimum_size = Vector2(520, 16); _boss_bar.show_percentage = false; _boss.add_child(_boss_bar)
    _style_bar(_boss_bar, Color("#d9a441")); _boss.visible = false
    Net.chest_opened.connect(open_chest)
    Net.roster_changed.connect(refresh)
    Net.state_changed.connect(refresh)
    Net.notice.connect(show_message)
    Net.hurt.connect(_on_hurt)
    Settings.changed.connect(_sync_sound)
    refresh()


func _label(parent: Control, text: String, size := 18, color := Color("#f4ead8")) -> Label:
    var l := Label.new(); l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8)); l.add_theme_constant_override("outline_size", 6)
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(l)
    return l


func _style_bar(bar: ProgressBar, color: Color) -> void:
    var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.45); bg.set_corner_radius_all(4)
    var fg := StyleBoxFlat.new(); fg.bg_color = color; fg.set_corner_radius_all(4)
    bar.add_theme_stylebox_override("background", bg); bar.add_theme_stylebox_override("fill", fg)


func _panel(parent: Control, width: float) -> Array:
    var p := PanelContainer.new(); p.set_anchors_preset(Control.PRESET_CENTER)
    p.grow_horizontal = Control.GROW_DIRECTION_BOTH; p.grow_vertical = Control.GROW_DIRECTION_BOTH
    p.custom_minimum_size = Vector2(width, 0)
    var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.11, 0.09, 0.07, 0.94); sb.border_color = Color("#c79a6c"); sb.set_border_width_all(2); sb.set_corner_radius_all(10)
    sb.content_margin_left = 28; sb.content_margin_right = 28; sb.content_margin_top = 22; sb.content_margin_bottom = 22
    p.add_theme_stylebox_override("panel", sb)
    var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); p.add_child(v)
    parent.add_child(p); p.visible = false
    p.visibility_changed.connect(func(): p.reset_size())
    return [p, v]


func _center(p: Control) -> void:
    p.reset_size()
    p.position = (p.get_parent_area_size() - p.size) * 0.5


func _button(parent: Control, text: String, cb: Callable) -> Button:
    var b := Button.new(); b.text = text; b.custom_minimum_size = Vector2(0, 44); b.add_theme_font_size_override("font_size", 20)
    b.pressed.connect(cb); parent.add_child(b); return b


func _slider(parent: Control, title: String, lo: float, hi: float, value: float, step: float, cb: Callable, label_w := 170.0) -> HSlider:
    var row := HBoxContainer.new(); parent.add_child(row)
    var l := Label.new(); l.text = title; l.custom_minimum_size = Vector2(label_w, 0); row.add_child(l)
    var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = step; s.value = value; s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    s.custom_minimum_size = Vector2(220, 28); s.value_changed.connect(cb); row.add_child(s)
    return s


# ------------------------------------------------------------------ Esc menu
func _build_menu(root: Control) -> void:
    var pv := _panel(root, 520); _menu = pv[0]; var v: VBoxContainer = pv[1]
    var t := Label.new(); t.text = "Paused"; t.add_theme_font_size_override("font_size", 32); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
    _button(v, "Resume", close_menus)
    _sound_btn = _button(v, "", func(): Settings.toggle_mute())
    _music_btn = _button(v, "", func(): Settings.music_on = not Settings.music_on; Settings.apply())
    _slider(v, "Volume", 0.0, 1.0, Settings.volume, 0.01, func(x): Settings.volume = x; Settings.apply())
    _button(v, "Sound volumes...", func(): _menu.visible = false; _mixer.visible = true)
    _slider(v, "Mouse sensitivity", 0.2, 3.0, Settings.sensitivity, 0.05, func(x): Settings.sensitivity = x; Settings.save())
    _slider(v, "Field of view", 60, 100, Settings.fov, 1, func(x): Settings.fov = x; Settings.apply())
    var inv := CheckBox.new(); inv.text = "Invert mouse Y"; inv.button_pressed = Settings.invert_y; inv.toggled.connect(func(on): Settings.invert_y = on; Settings.save()); v.add_child(inv)
    var row := HBoxContainer.new(); v.add_child(row)
    var ql := Label.new(); ql.text = "Graphics"; ql.custom_minimum_size = Vector2(170, 0); row.add_child(ql)
    var q := OptionButton.new(); q.add_item("High (shadows, SSAO, fog)"); q.add_item("Low (faster laptops)"); q.selected = 0 if Settings.quality == "high" else 1
    q.item_selected.connect(func(i): Settings.quality = "high" if i == 0 else "low"; Settings.apply()); q.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(q)
    # difficulty: the host can change it during the game (everyone else sees it)
    var drow := HBoxContainer.new(); v.add_child(drow)
    var dl := Label.new(); dl.text = "Difficulty"; dl.custom_minimum_size = Vector2(170, 0); drow.add_child(dl)
    _diff_pick = OptionButton.new(); _diff_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL; drow.add_child(_diff_pick)
    _diff_pick.add_item("Peaceful (explore, no enemies)", Net.PEACEFUL)
    for k in 4: _diff_pick.add_item(Net.DIFFICULTY[k].name, k)
    _diff_pick.item_selected.connect(func(idx): Net.act("set_difficulty", {"d": _diff_pick.get_item_id(idx)}))
    var fs := CheckBox.new(); fs.text = "Fullscreen"; fs.button_pressed = Settings.fullscreen; fs.toggled.connect(func(on): Settings.fullscreen = on; Settings.apply()); v.add_child(fs)
    _button(v, "Stuck? Go back to camp (U)", func(): close_menus(); _unstuck())
    var hint := Label.new(); hint.text = "K: all sound on/off   ·   N: music on/off   ·   M: map"; hint.add_theme_color_override("font_color", Color("#cdbb9c")); v.add_child(hint)
    _button(v, "Leave expedition", func(): leave_requested.emit())
    _button(v, "Quit to desktop", func(): get_tree().quit())
    _sync_sound()


## Separate volumes for music, ambience, weapons, animals & giants, footsteps, other effects and voice.
var _mixer: PanelContainer


func _build_mixer(root: Control) -> void:
    var pv := _panel(root, 620); _mixer = pv[0]; var v: VBoxContainer = pv[1]
    var t := Label.new(); t.text = "Sound volumes"; t.add_theme_font_size_override("font_size", 30); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
    var W := 250.0
    _slider(v, "Master", 0.0, 1.0, Settings.volume, 0.01, func(x): Settings.volume = x; Settings.apply(), W)
    _slider(v, "Music", 0.0, 1.0, Settings.music_volume, 0.01, func(x): Settings.music_volume = x; Settings.apply(), W)
    _slider(v, "Sea, wind & fire", 0.0, 1.0, Settings.ambience_volume, 0.01, func(x): Settings.ambience_volume = x; Settings.apply(), W)
    _slider(v, "Guns & weapons", 0.0, 1.0, Settings.weapons_volume, 0.01, func(x): Settings.weapons_volume = x; Settings.apply(), W)
    _slider(v, "Animals & giants", 0.0, 1.5, Settings.creatures_volume, 0.01, func(x): Settings.creatures_volume = x; Settings.apply(), W)
    _slider(v, "Your footsteps & swimming", 0.0, 1.0, Settings.steps_volume, 0.01, func(x): Settings.steps_volume = x; Settings.apply(), W)
    _slider(v, "Chests, menus & other effects", 0.0, 1.0, Settings.effects_volume, 0.01, func(x): Settings.effects_volume = x; Settings.apply(), W)
    _slider(v, "Voice chat (V to talk)", 0.0, 1.5, Settings.voice_volume, 0.01, func(x): Settings.voice_volume = x; Settings.apply(), W)
    var test := HBoxContainer.new(); test.add_theme_constant_override("separation", 8); v.add_child(test)
    for pair in [["Test roar", "roar_lion"], ["Test giant", "g_ice_roar"], ["Test gun", "pistol"]]:
        var b := Button.new(); b.text = pair[0]; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.custom_minimum_size = Vector2(0, 40)
        var snd: String = pair[1]
        b.pressed.connect(func(): Synth.play(snd, -4.0)); test.add_child(b)
    _button(v, "Back", func(): _mixer.visible = false; _menu.visible = true)


func _sync_sound() -> void:
    if _sound_btn:
        _sound_btn.text = "Sound: OFF  (M)" if Settings.muted else "Sound: ON  (M)"
    if _music_btn:
        _music_btn.text = "Music: OFF  (N)" if not Settings.music_on else "Music: ON  (N)"


func menu_open() -> bool:
    return _menu.visible or _mixer.visible or _gate.visible or _chest.visible or _pack.visible


func toggle_menu() -> void:
    if _mixer.visible:
        _mixer.visible = false; _menu.visible = true      # Esc in the volume panel steps back to the menu
    elif _gate.visible or _menu.visible or _chest.visible or _pack.visible:
        close_menus()
    else:
        _menu.visible = true
        _set_paused(true)


func close_menus() -> void:
    _menu.visible = false
    _mixer.visible = false
    _gate.visible = false
    _chest.visible = false
    _pack.visible = false
    _chest_key = ""
    _set_paused(false)


func _set_paused(open: bool) -> void:
    if player:
        player.controls_enabled = not open
    # Desktop builds can recapture the mouse straight away, so there is no extra click after closing a menu.
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ gate puzzle
func _build_gate(root: Control) -> void:
    var pv := _panel(root, 560); _gate = pv[0]; var v: VBoxContainer = pv[1]
    var t := Label.new(); t.name = "Title"; t.add_theme_font_size_override("font_size", 26); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
    var q := Label.new(); q.text = "Three symbols are carved into the lock. Which one completes the seal's riddle?"; q.autowrap_mode = TextServer.AUTOWRAP_WORD; v.add_child(q)
    for i in 3:
        var b := _button(v, Island.OPTIONS[i], func(): Net.act("gate", {"i": _gate_index, "answer": i, "chapter": _gate_chapter}); Synth.play("click"); close_menus())
        b.name = "Option%d" % i
    _button(v, "Step back", close_menus)


func open_gate(i: int, chapter := 1) -> void:
    _gate_index = i
    _gate_chapter = chapter
    var opts: Array = Island.OPTIONS4 if chapter == 4 else (Island.OPTIONS2 if chapter == 2 else Island.OPTIONS)
    (_gate.get_child(0).get_node("Title") as Label).text = "The city gate asks: where does the seal point?" if chapter == 4 else opts[i] + " gate"
    for k in 3:
        (_gate.get_child(0).get_node("Option%d" % k) as Button).text = opts[k]
    _gate.visible = true
    _set_paused(true)


# ------------------------------------------------------------------ chest window
func _build_chest(root: Control) -> void:
    var pv := _panel(root, 560); _chest = pv[0]; var v: VBoxContainer = pv[1]
    _chest_title = Label.new(); _chest_title.add_theme_font_size_override("font_size", 30); v.add_child(_chest_title)
    var cl := Label.new(); cl.text = "IN THE CHEST"; cl.add_theme_color_override("font_color", Color("#cdbb9c")); v.add_child(cl)
    _chest_grid = GridContainer.new(); _chest_grid.columns = 3; _chest_grid.add_theme_constant_override("h_separation", 6); _chest_grid.add_theme_constant_override("v_separation", 6); v.add_child(_chest_grid)
    _chest_hint = Label.new(); _chest_hint.add_theme_color_override("font_color", Color("#cdbb9c")); _chest_hint.autowrap_mode = TextServer.AUTOWRAP_WORD; v.add_child(_chest_hint)
    v.add_child(HSeparator.new())
    var bl := Label.new(); bl.text = "YOUR BACKPACK"; bl.add_theme_color_override("font_color", Color("#cdbb9c")); v.add_child(bl)
    _bag_grid = GridContainer.new(); _bag_grid.columns = 3; _bag_grid.add_theme_constant_override("h_separation", 6); _bag_grid.add_theme_constant_override("v_separation", 6); v.add_child(_bag_grid)
    var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); v.add_child(row)
    var all := _button(row, "Take all", func(): Net.act("take", {"key": _chest_key, "item": "all"}); Synth.play("click"))
    all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var close := _button(row, "Close (E / Esc)", close_menus); close.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func open_chest(key: String) -> void:
    _chest_key = key
    _chest_title.text = {"stash": "Bandits' stash", "stash2": "Bandit camp supplies"}.get(key, "Guardian chest" if key.contains("arena") else ("Traveller's satchel" if key.begins_with("satchel") else "Trail chest"))
    Synth.play("chest", -4.0)
    _fill_chest()
    _chest.visible = true
    _chest.reset_size()
    _set_paused(true)


func _item_slot(parent: Control, item: String, count: int, clickable: bool) -> void:
    var b := Button.new()
    b.text = "%s\n×%d" % [Net.ITEM_NAMES.get(item, item), count]
    b.custom_minimum_size = Vector2(160, 58); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    b.add_theme_font_size_override("font_size", 15)
    var sb := StyleBoxFlat.new(); sb.bg_color = Color("#e2d9c2") if clickable else Color("#3a3128"); sb.set_corner_radius_all(4); sb.set_border_width_all(1); sb.border_color = Color("#b5a78a")
    sb.content_margin_left = 8; sb.content_margin_top = 4
    var hover := sb.duplicate(); hover.bg_color = Color("#f5dca5") if clickable else sb.bg_color
    b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("hover", hover); b.add_theme_stylebox_override("pressed", hover); b.add_theme_stylebox_override("disabled", sb)
    b.add_theme_color_override("font_color", Color("#2a1d10") if clickable else Color("#f4ead8"))
    b.add_theme_color_override("font_hover_color", Color("#2a1d10") if clickable else Color("#f4ead8"))
    b.add_theme_color_override("font_disabled_color", Color("#f4ead8"))
    b.disabled = not clickable
    if clickable:
        b.pressed.connect(func(): Net.act("take", {"key": _chest_key, "item": item}); Synth.play("click"))
    parent.add_child(b)


func _fill_chest() -> void:
    for c in _chest_grid.get_children(): _chest_grid.remove_child(c); c.queue_free()
    for c in _bag_grid.get_children(): _bag_grid.remove_child(c); c.queue_free()
    var items: Dictionary = Net.state.get("chests", {}).get(_chest_key, {})
    for k in items:
        _item_slot(_chest_grid, k, int(items[k]), true)
    _chest_hint.text = "The chest is empty." if items.is_empty() else "Click a stack to move it into your backpack."
    var me: Dictionary = Net.my_info()
    for k in Net.ITEM_NAMES:
        if int(me.get(k, 0)) > 0:
            _item_slot(_bag_grid, k, int(me[k]), false)


# ------------------------------------------------------------------ backpack (B)
func _build_pack(root: Control) -> void:
    var pv := _panel(root, 600); _pack = pv[0]; var v: VBoxContainer = pv[1]
    var t := Label.new(); t.text = "Backpack"; t.add_theme_font_size_override("font_size", 30); v.add_child(t)
    _pack_stats = Label.new(); _pack_stats.add_theme_color_override("font_color", Color("#cdbb9c")); v.add_child(_pack_stats)
    _pack_ability = Label.new(); _pack_ability.autowrap_mode = TextServer.AUTOWRAP_WORD; _pack_ability.add_theme_color_override("font_color", Color("#ffd99a")); v.add_child(_pack_ability)
    _pack_grid = GridContainer.new(); _pack_grid.columns = 3; _pack_grid.add_theme_constant_override("h_separation", 6); _pack_grid.add_theme_constant_override("v_separation", 6); v.add_child(_pack_grid)
    v.add_child(HSeparator.new())
    var ct := Label.new(); ct.text = "CRAFT"; ct.add_theme_color_override("font_color", Color("#cdbb9c")); v.add_child(ct)
    _craft_box = VBoxContainer.new(); _craft_box.add_theme_constant_override("separation", 6); v.add_child(_craft_box)
    var hint := Label.new(); hint.autowrap_mode = TextServer.AUTOWRAP_WORD; hint.add_theme_color_override("font_color", Color("#cdbb9c"))
    hint.text = "Timber: chop trees with the axe (3). Click Bread, Canteens, Bandages or Flares to use them. Shortcuts: F eat · G drink · H bandage · X flare.\nRaw meat: cook it at the camp fire. Canteens: refill at the stepwell bucket."
    v.add_child(hint)
    _button(v, "Close (B / Esc)", close_menus)


func open_pack() -> void:
    _fill_pack()
    _pack.visible = true
    _set_paused(true)
    Synth.play("click", -6.0)


func _fill_pack() -> void:
    for c in _pack_grid.get_children(): _pack_grid.remove_child(c); c.queue_free()
    var me: Dictionary = Net.my_info()
    _pack_stats.text = "Health %d   ·   %s   ·   Kills %d   ·   Damage dealt %d" % [me.hp, Island.ROLES[me.role], me.kills, me.damage]
    _pack_ability.text = Island.ability_text(int(me.role))
    for c in _craft_box.get_children(): _craft_box.remove_child(c); c.queue_free()
    for key in Island.RECIPES:
        var r: Dictionary = Island.RECIPES[key]
        var wood: int = int(ceil(r.wood / 2.0)) if me.role == 3 else int(r.wood)
        var can: bool = int(me.get("wood", 0)) >= wood and int(me.get("ammo", 0)) >= int(r.ammo)
        var cb := Button.new()
        cb.text = "%s   ·   %d timber%s   ·   have %d" % [r.name, wood, (" + %d rounds" % r.ammo) if r.ammo > 0 else "", int(me.get(key, 0))]
        cb.tooltip_text = r.about
        cb.custom_minimum_size = Vector2(0, 40); cb.alignment = HORIZONTAL_ALIGNMENT_LEFT; cb.add_theme_font_size_override("font_size", 16)
        cb.disabled = not can
        var item: String = key
        cb.pressed.connect(func(): Net.act("craft", {"item": item}); Synth.play("click"))
        _craft_box.add_child(cb)
    var uses := {"meals": "eat", "water": "drink", "bandages": "bandage", "flares": "flare"}   # ladder/picks: passive or placed
    var any := false
    for k in Net.ITEM_NAMES:
        var n := int(me.get(k, 0))
        if n <= 0: continue
        any = true
        var b := Button.new()
        var verb: String = {"meals": "Eat", "water": "Drink", "bandages": "Use", "flares": "Light"}.get(k, "")
        b.text = "%s\n×%d%s" % [Net.ITEM_NAMES[k], n, ("   ·  " + verb) if verb != "" else ""]
        b.custom_minimum_size = Vector2(176, 58); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 15)
        var usable := uses.has(k)
        var sb := StyleBoxFlat.new(); sb.bg_color = Color("#e2d9c2") if usable else Color("#3a3128"); sb.set_corner_radius_all(4); sb.set_border_width_all(1); sb.border_color = Color("#b5a78a")
        sb.content_margin_left = 8; sb.content_margin_top = 4
        var hover := sb.duplicate(); hover.bg_color = Color("#f5dca5") if usable else sb.bg_color
        b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("hover", hover); b.add_theme_stylebox_override("pressed", hover); b.add_theme_stylebox_override("disabled", sb)
        for state_name in ["font_color", "font_hover_color", "font_pressed_color"]:
            b.add_theme_color_override(state_name, Color("#2a1d10") if usable else Color("#f4ead8"))
        b.add_theme_color_override("font_disabled_color", Color("#f4ead8"))
        b.disabled = not usable
        if usable:
            var action: String = uses[k]
            b.pressed.connect(func():
                if action == "flare":
                    Net.act("flare", {"at": player.global_position + Vector3(0, 0.1, 0)}); close_menus()
                else:
                    Net.act(action)
                Synth.play("click"))
        _pack_grid.add_child(b)
    if not any:
        var l := Label.new(); l.text = "Your backpack is empty."; _pack_grid.add_child(l)


# ------------------------------------------------------------------ crew stats (Tab)
func _build_stats(root: Control) -> void:
    bigmap = preload("res://scripts/map.gd").new(); bigmap.hud = self; bigmap.mode = "full"
    bigmap.anchor_top = 0.08; bigmap.anchor_bottom = 0.92; bigmap.anchor_left = 0.02; bigmap.anchor_right = 0.02
    bigmap.offset_right = 520; bigmap.visible = false
    root.add_child(bigmap)
    var pv := _panel(root, 640); _stats = pv[0]; var v: VBoxContainer = pv[1]
    _stats_text = RichTextLabel.new(); _stats_text.bbcode_enabled = true; _stats_text.fit_content = true; _stats_text.custom_minimum_size = Vector2(580, 0); v.add_child(_stats_text)


var _refresh_t := 0.0


func _process(delta: float) -> void:
    if player and _skill:
        var sk: Dictionary = Island.SKILLS[Net.my_role]
        var left: float = player.skill_ready - Time.get_ticks_msec() * 0.001
        var secs := int(ceil(left))
        _skill.text = "R  %s: %s" % [sk.name, "ready" if left <= 0.0 else ("%d:%02d" % [secs / 60, secs % 60] if secs >= 60 else "%d s" % secs)]
        _skill.modulate = Color.WHITE if left <= 0.0 else Color(1, 1, 1, 0.55)
    _refresh_t -= delta
    if _refresh_t <= 0.0:
        _refresh_t = 1.0
        refresh()
    _hurt.color.a = move_toward(_hurt.color.a, 0.0, delta * 0.9)
    for p in [_menu, _gate, _chest, _stats, _pack]:
        if p.visible:
            p.size = p.get_combined_minimum_size()
            p.position = ((p.get_parent_area_size() - p.size) * 0.5).floor()
    _stats.visible = Input.is_action_pressed("crew_stats") and not menu_open() and not (chat and chat.is_open())
    if bigmap:
        bigmap.visible = _stats.visible or map_open or has_meta("force_bigmap")
        var wide: bool = player != null and player.global_position.x > Island.MAX_X + 20.0
        if wide:
            # caves, mountains, castle and valley run long from west to east: a wide map across the screen
            bigmap.anchor_left = 0.03; bigmap.anchor_right = 0.97; bigmap.offset_right = 0.0
            bigmap.anchor_top = 0.1; bigmap.anchor_bottom = 0.6
        else:
            # the island is tall: a tall map on the left, as wide as the island's shape allows
            bigmap.anchor_left = 0.02; bigmap.anchor_right = 0.02; bigmap.anchor_top = 0.08; bigmap.anchor_bottom = 0.92
            var tall := get_viewport().get_visible_rect().size.y * 0.84
            bigmap.offset_right = tall * float(Island.MAX_X - Island.MIN_X + 1) / float(Island.MAX_N - Island.MIN_N + 1)
        if _stats.visible:
            if wide:
                _stats.position.y = maxf(_stats.position.y, get_viewport().get_visible_rect().size.y * 0.62)
            else:
                _stats.position.x = maxf(_stats.position.x, bigmap.offset_right + 60.0)
    _cross.visible = not menu_open()
    if _diff_pick and _diff_pick.is_visible_in_tree():
        var cur := int(Net.state.get("difficulty", 1))
        if _diff_pick.get_selected_id() != cur: _diff_pick.select(_diff_pick.get_item_index(cur))
        _diff_pick.disabled = not Net.is_host()
        _diff_pick.tooltip_text = "" if Net.is_host() else "Only the host can change the difficulty."
    if player:
        _cross.spread = maxf(_cross.spread, Vector2(player.velocity.x, player.velocity.z).length() * 1.6)
    var boss: Dictionary = {}
    if player and player.world and player.world.creatures:
        boss = player.world.creatures.awake_boss_near(player.global_position)
    _boss.visible = not boss.is_empty()
    if _boss.visible:
        _boss_bar.max_value = boss.max; _boss_bar.value = boss.hp
        if _boss_name.text != boss.name:
            _boss_name.text = boss.name
            _style_bar(_boss_bar, {"STORM GUARDIAN": Color("#c8e4ee"), "FIRE GUARDIAN": Color("#ff6a2a"), "RIVER GUARDIAN": Color("#3fa8e0"), "ICE GIANT": Color("#bfeeff"), "THE GIGGLING PHANTOM": Color("#c88aff"), "VRITRA, THE DROUGHT DRAGON": Color("#ff4a1a")}.get(boss.name, Color("#d9a441")))



## The throne room's goal: how many gems the crew has found and what is left to do.
func _sword_goal(flags: Dictionary) -> String:
    if flags.get("cs_sword", false): return "You hold the Talwar. Go through the door to the Dragon's Roost and slay Vritra."
    var have := []
    var need := []
    for pair in [["cs_gem_ruby", "the ruby (library riddle shelf)"], ["cs_gem_emerald", "the emerald (the clock in the Bouncy Bedroom)"], ["cs_gem_sapphire", "the sapphire (the Phantom has it)"]]:
        if flags.get(pair[0], false): have.append(pair[0])
        else: need.append(pair[1])
    if need.is_empty(): return "All three gems found! Press E at the pedestal to draw the Talwar."
    return "Free the Talwar from the stone: %d of 3 gems. Still to find: %s." % [have.size(), ", ".join(need)]


## Underwater: blue-green tint and muffled sound.
func set_underwater(on: bool) -> void:
    if on == _under:
        return
    _under = on
    _water_tint.visible = on
    var bus := AudioServer.get_bus_index("Master")
    if AudioServer.get_bus_effect_count(bus) == 0:
        var lp := AudioEffectLowPassFilter.new(); lp.cutoff_hz = 600.0
        AudioServer.add_bus_effect(bus, lp)
    AudioServer.set_bus_effect_enabled(bus, 0, on)


func chat_opened(open: bool) -> void:
    if player:
        player.controls_enabled = not open and not menu_open()


func _unhandled_input(event: InputEvent) -> void:
    if chat and chat.is_open():
        return
    if (event.is_action_pressed("chat") or event.is_action_pressed("command")) and not menu_open():
        chat.open("/" if event.is_action_pressed("command") else "")
        get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("menu"):
        toggle_menu(); get_viewport().set_input_as_handled()
    elif event.is_action_pressed("backpack") and not _menu.visible and not _gate.visible and not _chest.visible:
        if _pack.visible: close_menus()
        else: open_pack()
        get_viewport().set_input_as_handled()
    elif event.is_action_pressed("unstuck") and not menu_open():
        _unstuck()
    elif event.is_action_pressed("music"):
        Settings.music_on = not Settings.music_on; Settings.apply()
        show_message("Music " + ("on" if Settings.music_on else "off") + " (press N to switch)")
    elif event.is_action_pressed("interact") and _chest.visible:
        close_menus(); get_viewport().set_input_as_handled()
    elif event.is_action_pressed("mute"):
        Settings.toggle_mute()
        show_message("Sound " + ("off" if Settings.muted else "on") + " (press K to switch)")
    elif event.is_action_pressed("map") and not menu_open():
        map_open = not map_open


# ------------------------------------------------------------------ updates
func refresh() -> void:
    if Net.players.is_empty():
        return
    var me: Dictionary = Net.my_info()
    _hp_bar.value = me.hp
    _hp_label.text = "Health %d   ·   %s" % [me.hp, Island.ROLES[me.role]]
    _style_bar(_hp_bar, Color("#6fcf6a") if me.hp > 50 else (Color("#f0b545") if me.hp > 25 else Color("#f0574a")))
    _kit.add_theme_font_size_override("font_size", 20)
    _kit.text = "Ammo %d   Bandages %d (H)   Flares %d (X)   Bread %d (F)   Canteens %d (G)   Raw meat %d   Timber %d" % [me.ammo, me.bandages, me.flares, me.get("meals", 0), me.get("water", 0), me.get("raw", 0), me.get("wood", 0)]
    for c in _crew.get_children(): c.queue_free()
    for id in Net.players:
        var p: Dictionary = Net.players[id]
        var row := VBoxContainer.new(); _crew.add_child(row)
        _label(row, ("● " if id == Net.me() else "") + p.name + " · " + Island.ROLES[p.role], 16, Island.ROLE_COLORS[p.role].lightened(0.25))
        var bar := ProgressBar.new(); bar.max_value = 100; bar.value = p.hp; bar.show_percentage = false; bar.custom_minimum_size = Vector2(260, 8); row.add_child(bar)
        _style_bar(bar, Color("#6fcf6a") if p.hp > 50 else (Color("#f0b545") if p.hp > 25 else Color("#f0574a")))
    var flags: Dictionary = Net.state.get("flags", {})
    var goal := "Read the seal stone by the fire."
    if flags.get("seal", false): goal = "Find the trail that matches the riddle, then open its gate."
    for i in 3:
        if flags.get("gate%d" % i, false): goal = "Reach the shrine beyond the open gate and search the altar."
    var chapter := "Chapter 1 · " + Island.CHAPTER
    if Net.state.get("won", false):
        chapter = "Chapter 2 · " + Island.CHAPTER2
        goal = "The Jungle Gate is open. Follow the path north through the jungle to the mountain."
        var climber: bool = Net.my_role == 1 or int(me.get("picks", 0)) > 0
        var below_ridge: bool = player != null and -player.global_position.z > Island.JUNGLE_GATE_N - 4.0 and -player.global_position.z < Island.RIDGE_N + 6.0 \
            and player.global_position.y < Island.path_height(Island.RIDGE_N) + Island.RIDGE_H - 1.0
        if below_ridge and climber and not flags.get("ladder", false):
            goal = "The Broken Ridge: you can climb it (Climber / picks). Walk straight up the cliff."
        if not flags.get("ladder", false) and below_ridge and not climber:
            var wood := int(me.get("wood", 0))
            if int(me.get("ladder", 0)) > 0:
                goal = "You have a rope ladder! Walk to the glowing posts on the path at the foot of the Broken Ridge and press E."
            elif wood >= 6:
                goal = "Broken Ridge ahead: too steep to climb. You have %d timber: press B and craft a Rope ladder, then press E at the glowing posts." % wood
            else:
                goal = "Broken Ridge ahead: too steep to climb. Chop trees with the axe (3) for timber (%d/6), craft a Rope ladder (B), fix it at the glowing posts (E)." % wood
            # walked up against the cliff? say it straight away
            var pn: float = -player.global_position.z
            if pn > Island.RIDGE_N - 5.0 and now_s() - _ridge_hint > 25.0:
                _ridge_hint = now_s()
                show_message("The Broken Ridge is too steep to climb. " + ("Craft a Rope ladder in your backpack (B), then fix it at the glowing posts on the path (E)." if wood >= 6 or int(me.get("ladder", 0)) > 0 else "Get 6 timber with the axe (3), craft a Rope ladder (B), and fix it at the glowing posts on the path (E)."))
        if player and -player.global_position.z > Island.PLAZA_N - 12.0: goal = "Read the second seal stone at the Mountain Foot."
        if flags.get("c2seal", false): goal = "Choose the mountain gate that matches the riddle. The travellers' journals hold clues."
        for i in 3:
            if flags.get("c2gate%d" % i, false): goal = "Climb to the shrine, defeat the Storm Guardian and search the altar. Sidestep its whirlwinds!"
        if Net.state.get("won2", false):
            chapter = "Chapter 3 · " + Island.CHAPTER3
            goal = "The second seal is yours. A cave mouth has opened behind the waterfall (east shrine)."
            var px: float = player.global_position.x if player else 0.0
            if Island.cave_zone(px):
                goal = "Head deep into the Ember Caves. Raiders camp ahead. Press T to light your torch."
                if flags.get("c3camp", false): goal = "Rest at Ember Camp, then cross the lava hall on the stones."
                if px > Island.LAVA_X[1]: goal = "The high ledge needs a rope ladder (or picks). The Fire Guardian waits beyond."
                if Net.state.foes.get("c3fireboss", {}).get("awake", false): goal = "Defeat the FIRE GUARDIAN. Hide behind pillars from its breath, dodge the fireballs."
                if flags.get("c3fireboss_down", false): goal = "Take the third seal from the altar."
        if Net.state.get("won3", false) and not Net.state.get("wonice", false):
            chapter = "Chapter 4 · " + Island.CHAPTER_ICE
            goal = "The third seal is yours. A passage at the back of the Fire Guardian's hall leads up into the cold."
            var sx: float = player.global_position.x if player else 0.0
            if Island.snow_zone(sx):
                goal = "Cross the snowy mountains east. At the fork, choose a way: the north ridge, the frozen lake or the south gorge."
                if sx > Island.SN_FORK[0] + 10.0: goal = "All three ways meet at the Shepherd's Hut. Rest there before the last climb."
                if sx > Island.SN_HUT_X + 8.0: goal = "Climb to the plateau above the hut. Something huge waits there."
                if Net.state.foes.get("snmicegiant", {}).get("awake", false): goal = "The ICE GIANT is hunting you and will not stop. Dodge its ice boulders and the spike lines, hide behind the pillars."
                if flags.get("snmicegiant_down", false): goal = "Take the seal from the altar on the plateau."
        if Net.state.get("wonice", false) and not Net.state.get("wonghost", false):
            chapter = "Chapter 5 · " + Island.CHAPTER_CASTLE
            goal = "The seal of the Frozen Pass is yours. Take the pass beyond the altar: a castle waits on the next peak."
            var cx: float = player.global_position.x if player else 0.0
            if Island.castle_zone(cx):
                var room: Array = Island.cs_room(cx)
                goal = {"Courtyard": "Enter the Giggling Castle. Its rooms need teamwork; alone, Boo the friendly ghost helps.",
                        "Hall of Dancing Skeletons": "Get past the dancing skeletons without being bonked.",
                        "Library": "One of you stands on the golden plate; the other runs through the gate and pulls the lever." if Net.players.size() > 1 else "Press E on the golden plate: Boo will sit on it. Run through the gate and pull the lever.",
                        "Hall of Hidden Floors": "Carry the ghost lantern to the edge of the balcony: it shows the hidden stones. Cross, then pull the bridge lever." if Net.players.size() > 1 else "Pick up the ghost lantern: Boo carries it ahead of you across the hidden stones. Then pull the bridge lever.",
                        "Bouncy Bedroom": "Bounce on the beds to get over the wall! The old clock in the corner has forgotten its hour..." if not flags.get("cs_gem_emerald", false) else "Bounce on the beds to get over the wall!",
                        "Kitchen": "Pull both kitchen levers within two seconds of each other." if Net.players.size() > 1 else "Pull a lever: Boo will pull the other one.",
                        "Ghost Tea Party": "Rest at the tea party. The Phantom waits in the ballroom.",
                        "Gallery": "Through the gallery to the ballroom. The paintings are watching...",
                        "Ballroom": "Beat the Giggling Phantom! When it vanishes, light it up with your torch (T) or the ghost lantern. Its BOO! blinds you.",
                        "Throne Room": _sword_goal(flags),
                        "Dragon's Roost": "Slay VRITRA with the Talwar (8)! Hide behind pillars from its fire. When it dives and crashes down, it's stunned: strike!"}.get(room[0], goal)
                if room[0] == "Library" and not flags.get("cs_gem_ruby", false) and (flags.get("cs_plate", false) or flags.get("cs_lever1", false)):
                    goal += "  The riddle shelf on the north wall hides a ruby."
                if Net.state.foes.get("csphantom", {}).get("awake", false) and room[0] in ["Ballroom", "Gallery"]:
                    goal = "Beat the Giggling Phantom! When it vanishes it heals: light it up with your torch (T) or the ghost lantern so you can hit it."
                if flags.get("csphantom_down", false) and room[0] == "Ballroom": goal = _sword_goal(flags)
                if flags.get("csdragon_down", false): goal = "Vritra is slain! Take the castle's seal from the altar at the end of the roost."
        if Net.state.get("wonghost", false):
            chapter = "Chapter 6 · " + Island.CHAPTER4
            goal = "The castle's seal is yours. The door at the end of the Dragon's Roost leads down to the river valley."
            var vx: float = player.global_position.x if player else 0.0
            if Island.valley_zone(vx):
                goal = "Follow the road east along the river to the city. Dacoits and jackal packs roam the valley."
                if vx > Island.C4_DACOIT_X + 20.0: goal = "Rest at Potter's Rest, then cross the ruined Lower Town. Beware the clay sentinels."
                if vx > Island.C4_TOWN[0]: goal = "Through the Lower Town to the city wall. Read the seal stone by the gate."
                if flags.get("c4seal", false): goal = "Answer the city gate's question (E at the doors). The journals and the seal hold the answer."
                if flags.get("c4gate", false): goal = "The city is open. Go to the Great Bath at the heart of the citadel."
                if Net.state.foes.get("c4riverboss", {}).get("awake", false): goal = "Defeat the RIVER GUARDIAN. Jump or sidestep its waves; move when the ground bubbles."
                if flags.get("c4riverboss_down", false): goal = "Take the fourth seal from the altar beyond the Great Bath."
        if Net.state.get("won4", false): goal = "Six seals are yours! The story of the seal-makers continues in the next chapter."
    _objective.text = "%s     Score %d     %s     %s\n%s" % [chapter, Net.state.get("score", 0), Net.clock_text(), Net.diff().name, goal]
    _check_new_guns()
    if Net.state.get("won", false) and _banner.text == "":
        _banner.text = "First seal claimed! The Jungle Gate is open."; Synth.play("chime")
        show_message("Just past the Jungle Gate is the Broken Ridge, a cliff. Bring 6 timber (chop trees with the axe, key 3) to craft a rope ladder.")
        get_tree().create_timer(7.0).timeout.connect(func(): _banner.text = " ")
    if Net.state.get("wonice", false) and not _banner.has_meta("wonice"):
        _banner.set_meta("wonice", true)
        _banner.text = "The seal of the Frozen Pass is yours! The Ice Giant lies shattered."; Synth.play("chime")
        get_tree().create_timer(8.0).timeout.connect(func(): _banner.text = " ")
    if Net.state.get("wonghost", false) and not _banner.has_meta("wonghost"):
        _banner.set_meta("wonghost", true)
        _banner.text = "The castle's seal is yours! Vritra the dragon is slain."; Synth.play("chime")
        get_tree().create_timer(8.0).timeout.connect(func(): _banner.text = " ")
    var fl: Dictionary = Net.state.get("flags", {})
    for pair in [["cs_gem_ruby", "A RUBY! (1 of 3 gems for the Talwar)"], ["cs_gem_emerald", "An EMERALD! (a gem for the Talwar)"], ["cs_gem_sapphire", "A SAPPHIRE! (a gem for the Talwar)"],
                 ["cs_sword", "THE TALWAR OF THE TENTH SEAL is drawn! Press 8."], ["csdragon_down", "VRITRA IS SLAIN!"]]:
        if fl.get(pair[0], false) and not _banner.has_meta(pair[0]) and not Net.peaceful():
            _banner.set_meta(pair[0], true)
            _banner.text = pair[1]; Synth.play("chime", -2.0, 1.3)
            get_tree().create_timer(5.0).timeout.connect(func(): _banner.text = " ")
    if Net.state.get("won4", false) and not _banner.has_meta("won4"):
        _banner.set_meta("won4", true)
        _banner.text = "Sixth seal claimed! The River Guardian sinks into the Great Bath."; Synth.play("chime")
        get_tree().create_timer(8.0).timeout.connect(func(): _banner.text = " ")
    if Net.state.get("won3", false) and not _banner.has_meta("won3"):
        _banner.set_meta("won3", true)
        _banner.text = "Third seal claimed! The Fire Guardian is ash."; Synth.play("chime")
        get_tree().create_timer(8.0).timeout.connect(func(): _banner.text = " ")
    if Net.state.get("won2", false) and not _banner.has_meta("won2"):
        _banner.set_meta("won2", true)
        _banner.text = "Second seal claimed!"; Synth.play("chime")
        get_tree().create_timer(7.0).timeout.connect(func(): _banner.text = " ")
    var lines := ["[b]Crew[/b]\n"]
    for id in Net.players:
        var p: Dictionary = Net.players[id]
        lines.append("[color=#%s]%s[/color]  %s    HP %d   Kills %d   Damage %d   Ammo %d" % [Island.ROLE_COLORS[p.role].to_html(false), p.name, Island.ROLES[p.role], p.hp, p.kills, p.damage, p.ammo])
    _stats_text.text = "\n".join(lines)
    if _chest.visible:
        _fill_chest()
    if _pack.visible:
        _fill_pack()


var _shown_slot := 1
var _known_guns := {}


func set_slot(n: int) -> void:
    _shown_slot = n
    var parts := PackedStringArray()
    for k in player.WEAPONS:
        if player.unlocked(k):
            parts.append(("▶ " if k == n else "") + "[%d] %s" % [k, player.WEAPONS[k].name])
    _slot.text = "   ".join(parts)


## Announce guns the crew has just earned.
func _check_new_guns() -> void:
    if not player: return
    for k in [4, 5, 6, 7]:
        var on: bool = player.unlocked(k)
        if on and not _known_guns.get(k, false):
            if _known_guns.has(k) or Net.state.get("won", false):
                _banner.text = "New weapon: %s (press %d)" % [player.WEAPONS[k].name, k]
                Synth.play("chime")
                get_tree().create_timer(5.0).timeout.connect(func(): _banner.text = " ")
                show_message("New weapon for the whole crew: %s. Press %d to use it." % [player.WEAPONS[k].name, k])
        _known_guns[k] = on
    set_slot(_shown_slot)


func set_prompt(text: String) -> void:
    _prompt.text = text


func show_message(text: String) -> void:
    if chat:
        chat.history(text)
    # the same message again (like the lava burning every half second): count it on the last strip instead
    if _log.get_child_count() > 0:
        var last: Control = _log.get_child(_log.get_child_count() - 1)
        if last.get_meta("text", "") == text and is_instance_valid(last) and last.modulate.a > 0.2:
            var n: int = last.get_meta("count", 1) + 1
            last.set_meta("count", n)
            (last.get_child(0) as Label).text = "%s  ×%d" % [text, n]
            last.modulate.a = 1.0
            if last.has_meta("fade"): (last.get_meta("fade") as Tween).kill()
            var tw2 := create_tween(); tw2.tween_interval(6.0); tw2.tween_property(last, "modulate:a", 0.0, 1.5); tw2.tween_callback(last.queue_free)
            last.set_meta("fade", tw2)
            return
    # Each message sits on its own dark strip so it stays readable over sand, sky or water.
    var strip := PanelContainer.new(); strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.06, 0.05, 0.04, 0.62); sb.set_corner_radius_all(6)
    sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 6; sb.content_margin_bottom = 7
    strip.add_theme_stylebox_override("panel", sb)
    strip.size_flags_horizontal = Control.SIZE_SHRINK_END
    _log.add_child(strip)
    strip.set_meta("text", text)
    var l := _label(strip, text, 23, Color("#fff6e4"))
    l.autowrap_mode = TextServer.AUTOWRAP_WORD
    l.custom_minimum_size = Vector2(minf(560, 14.0 * text.length()), 0)
    while _log.get_child_count() > (3 if Settings.is_touch() else 5):
        _log.get_child(0).free()
    var tw := create_tween(); tw.tween_interval(8.0); tw.tween_property(strip, "modulate:a", 0.0, 1.5); tw.tween_callback(strip.queue_free)
    strip.set_meta("fade", tw)


func _unstuck() -> void:
    if player:
        player.respawn()
        show_message("Back at camp.")


func hit_marker() -> void:
    _cross.mark_hit()


func shot_fired() -> void:
    _cross.kick(9.0)


func _on_hurt(amount: int) -> void:
    _hurt.color.a = clampf(0.25 + amount * 0.02, 0.0, 0.55)
    Synth.play("hurt", -2.0)
