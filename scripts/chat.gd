extends VBoxContainer
## In-game chat (bottom-left). Enter (or Y) opens it; "/" opens it ready for a command.
## Lines fade after a while but all come back while the chat is open. /help lists commands.

const COMMANDS := [
    ["/help", "show these commands"],
    ["/players", "everyone's role, health, kills"],
    ["/stats", "your kills, damage and supplies"],
    ["/role", "what your traveller is good at"],
    ["/time", "time of day (beasts roam wider at night)"],
    ["/roles", "every traveller's ability"],
    ["/me <action>", "do an action, e.g. /me waves"],
    ["/w <name> <message>", "whisper to one player"],
    ["/camp", "go back to camp if you are stuck"],
    ["/ip", "addresses friends can join"],
    ["/pos", "your position on the island"],
    ["/fps", "show or hide frames per second"],
    ["/music", "music on or off"],
    ["/voice", "hear other players' voices on or off (press V to talk)"],
    ["/mic", "test your microphone: hear yourself while your mic is on (V)"],
    ["/sound", "all sound on or off"],
    ["/controls", "list the keys"],
    ["/clear", "clear the chat"],
]

var hud: Node
var log_box: VBoxContainer
var input: LineEdit
var hints: Label
var fps_label: Label
var _sent: Array[String] = []
var _sent_i := -1


func _ready() -> void:
    anchor_top = 1.0; anchor_bottom = 1.0
    offset_left = 24; offset_right = 640; offset_top = -560; offset_bottom = -150
    alignment = BoxContainer.ALIGNMENT_END
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_theme_constant_override("separation", 4)
    log_box = VBoxContainer.new(); log_box.alignment = BoxContainer.ALIGNMENT_END; log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    log_box.add_theme_constant_override("separation", 3); log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
    add_child(log_box)
    hints = Label.new(); hints.visible = false; hints.add_theme_font_size_override("font_size", 18)
    hints.add_theme_color_override("font_color", Color("#ffe2a8"))
    var hsb := StyleBoxFlat.new(); hsb.bg_color = Color(0.05, 0.04, 0.03, 0.8); hsb.set_corner_radius_all(6); hsb.content_margin_left = 12; hsb.content_margin_right = 12; hsb.content_margin_top = 6; hsb.content_margin_bottom = 6
    hints.add_theme_stylebox_override("normal", hsb)
    add_child(hints)
    input = LineEdit.new(); input.visible = false; input.max_length = 200; input.custom_minimum_size = Vector2(0, 44)
    input.placeholder_text = "Say something, or type / for commands (Enter to send, Esc to close)"
    input.add_theme_font_size_override("font_size", 21)
    var isb := StyleBoxFlat.new(); isb.bg_color = Color(0.05, 0.04, 0.03, 0.88); isb.border_color = Color("#c79a6c"); isb.set_border_width_all(2); isb.set_corner_radius_all(6)
    isb.content_margin_left = 12; isb.content_margin_right = 12
    input.add_theme_stylebox_override("normal", isb); input.add_theme_stylebox_override("focus", isb)
    input.text_submitted.connect(_submit)
    input.text_changed.connect(_update_hints)
    input.gui_input.connect(_on_input_key)
    add_child(input)
    Net.chat_received.connect(_on_chat)
    fps_label = Label.new(); fps_label.visible = false; fps_label.add_theme_font_size_override("font_size", 18)
    fps_label.add_theme_color_override("font_color", Color("#cfe8a8")); fps_label.add_theme_color_override("font_outline_color", Color.BLACK); fps_label.add_theme_constant_override("outline_size", 5)
    fps_label.position = Vector2(0, 0)


func is_open() -> bool:
    return input.visible


func open(prefill := "") -> void:
    input.visible = true
    input.text = prefill
    input.grab_focus()
    input.caret_column = prefill.length()
    _sent_i = -1
    _trim_visible()
    _update_hints(prefill)
    hud.chat_opened(true)


func close() -> void:
    input.visible = false
    hints.visible = false
    input.release_focus()
    for line in log_box.get_children():
        if line.get_meta("faded", false): line.visible = false
    hud.chat_opened(false)


func _on_input_key(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed:
        if event.keycode == KEY_ESCAPE:
            close(); accept_event()
        elif event.keycode == KEY_UP and _sent.size():
            _sent_i = clampi(_sent_i + 1, 0, _sent.size() - 1); input.text = _sent[_sent.size() - 1 - _sent_i]; input.caret_column = input.text.length(); accept_event()
        elif event.keycode == KEY_DOWN and _sent.size():
            _sent_i = clampi(_sent_i - 1, -1, _sent.size() - 1); input.text = "" if _sent_i < 0 else _sent[_sent.size() - 1 - _sent_i]; input.caret_column = input.text.length(); accept_event()
        elif event.keycode == KEY_TAB:
            var m := _matches(input.text)
            if m.size() == 1:
                input.text = String(m[0][0]).get_slice(" ", 0) + " "; input.caret_column = input.text.length()
            accept_event()


func _matches(text: String) -> Array:
    if not text.begins_with("/"):
        return []
    var word := text.get_slice(" ", 0).to_lower()
    var out := []
    for c in COMMANDS:
        if String(c[0]).begins_with(word) or (text.contains(" ") and String(c[0]).get_slice(" ", 0) == word):
            out.append(c)
    return out


func _update_hints(text: String) -> void:
    var m := _matches(text)
    hints.visible = not m.is_empty()
    var lines := PackedStringArray()
    for c in m:
        lines.append("%s   —  %s" % [c[0], c[1]])
    hints.text = "\n".join(lines) + ("\n(Tab completes)" if m.size() == 1 else "")


func _submit(text: String) -> void:
    text = text.strip_edges()
    close()
    if text == "":
        return
    _sent.append(text)
    if text.begins_with("/"):
        _command(text)
    else:
        Net.chat(text)


func _command(text: String) -> void:
    var parts := text.split(" ", false)
    var cmd := parts[0].to_lower()
    var rest := text.substr(cmd.length()).strip_edges()
    match cmd:
        "/help", "/?", "/commands":
            system("Commands:")
            for c in COMMANDS: system("  %s — %s" % [c[0], c[1]])
        "/players", "/crew", "/list":
            for id in Net.players:
                var p: Dictionary = Net.players[id]
                system("%s · %s · health %d · kills %d%s" % [p.name, Island.ROLES[p.role], p.hp, p.kills, "  (host)" if id == 1 else ""])
        "/stats":
            var me: Dictionary = Net.my_info()
            system("Kills %d · damage %d · ammo %d · bread %d · canteens %d · raw meat %d · score %d" % [me.kills, me.damage, me.ammo, me.get("meals", 0), me.get("water", 0), me.get("raw", 0), Net.state.get("score", 0)])
        "/time":
            system(Net.clock_text() + ("  ·  Night: beasts hunt from further away. Stay near fires." if hud.player and hud.player.world.night > 0.5 else ""))
        "/role":
            system(Island.ability_text(int(Net.my_info().get("role", 0))))
        "/roles":
            for line in Island.ABILITIES: system(line)
        "/me":
            if rest == "": system("Usage: /me <action>, for example /me waves")
            else: Net.chat(rest, "me")
        "/w", "/whisper", "/msg", "/tell":
            if parts.size() < 3: system("Usage: /w <name> <message>")
            else: Net.chat(text.substr(text.find(parts[2], cmd.length() + parts[1].length())), "whisper", parts[1])
        "/camp", "/unstuck", "/stuck":
            hud._unstuck()
        "/ip":
            var ips := Net.local_addresses()
            system("Port %d. Same Wi-Fi: %s" % [Net.PORT, ", ".join(ips) if ips.size() else "no network found"])
            system("Over the internet use Tailscale, ZeroTier or playit.gg (see README).")
        "/pos":
            var p: Vector3 = hud.player.global_position
            system("x %.1f · north %.1f · height %.1f" % [p.x, -p.z, p.y])
        "/fps":
            fps_label.visible = not fps_label.visible
            if fps_label.get_parent() == null: hud.get_child(0).add_child(fps_label); fps_label.position = Vector2(24, 92)
        "/music":
            Settings.music_on = not Settings.music_on; Settings.apply(); system("Music " + ("on" if Settings.music_on else "off"))
        "/voice":
            var vc: Node = hud.player.world.voice
            vc.hear_others = not vc.hear_others
            system("Voice chat from others " + ("on" if vc.hear_others else "muted") + ". Hold V to talk.")
        "/mic":
            var vc2: Node = hud.player.world.voice
            vc2.loopback = not vc2.loopback
            system("Mic test " + ("on: press V and you will hear yourself." if vc2.loopback else "off.") + " If it stays silent, check Windows Settings > Privacy > Microphone.")
        "/sound", "/mute":
            Settings.toggle_mute(); system("Sound " + ("off" if Settings.muted else "on"))
        "/controls", "/keys":
            for line in ["WASD move · Shift sprint · Space jump · Mouse look · Left click attack", "1 2 3 weapons · E use · B backpack · Tab crew stats", "F eat · G drink · H bandage · X flare · C smoke", "Enter chat · / commands · V voice chat on/off · T torch · R class skill · M map · U back to camp · K sound · N music · Esc menu"]:
                system(line)
        "/clear":
            for c in log_box.get_children(): c.queue_free()
        _:
            system("Unknown command %s. Type /help for the list." % cmd)


func system(text: String) -> void:
    _add_line(text, Color("#ffe2a8"))


## Game messages (loot, kills, gates, hosting details) are kept in the chat history too.
## They stay hidden in the chat box until you open it (Enter), since they already pop up on the right.
func history(text: String) -> void:
    if log_box.get_child_count() > 0:
        var prev: Control = log_box.get_child(log_box.get_child_count() - 1)
        if prev.get_meta("plain", "") == text:
            var n: int = prev.get_meta("count", 1) + 1
            prev.set_meta("count", n)
            (prev as RichTextLabel).text = "%s  ×%d" % [text, n]
            return
    _add_line(text, Color("#cfc6b4"))
    log_box.get_child(log_box.get_child_count() - 1).set_meta("plain", text)
    var line: Control = log_box.get_child(log_box.get_child_count() - 1)
    line.set_meta("faded", true)
    if not is_open():
        line.visible = false


func _on_chat(from: String, role: int, text: String, kind: String) -> void:
    var col: Color = Island.ROLE_COLORS[role].lightened(0.35)
    match kind:
        "me": _add_line("* %s %s" % [from, text], Color("#d9b8ff"))
        "whisper": _add_line("%s whispers: %s" % [from, text], Color("#b8e0ff"))
        "system": system(text)
        _:
            _add_line("[color=#%s][b]%s[/b][/color]: %s" % [col.to_html(false), from, text.replace("[", "[lb]")], Color.WHITE, true)
    Synth.play("click", -10.0)


func _add_line(text: String, color: Color, bbcode := false) -> void:
    var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.scroll_active = false
    l.autowrap_mode = TextServer.AUTOWRAP_WORD; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.add_theme_font_size_override("normal_font_size", 21); l.add_theme_font_size_override("bold_font_size", 21)
    l.add_theme_color_override("default_color", color)
    l.add_theme_color_override("font_outline_color", Color.BLACK); l.add_theme_constant_override("outline_size", 4)
    var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.04, 0.03, 0.6); sb.set_corner_radius_all(5)
    sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 3; sb.content_margin_bottom = 4
    l.add_theme_stylebox_override("normal", sb)
    l.text = text if bbcode else text.replace("[", "[lb]")
    log_box.add_child(l)
    # while the chat is open, show only the latest lines that fit
    _trim_visible()
    while log_box.get_child_count() > 40:
        log_box.get_child(0).free()
    var tw := create_tween(); tw.tween_interval(14.0)
    tw.tween_callback(func():
        l.set_meta("faded", true)
        if not is_open():
            var t2 := create_tween(); t2.tween_property(l, "modulate:a", 0.0, 1.2); t2.tween_callback(func(): if not is_open(): l.visible = false))


func _trim_visible() -> void:
    if not is_open():
        return
    var shown := 0
    for k in range(log_box.get_child_count() - 1, -1, -1):
        var c: Control = log_box.get_child(k)
        shown += 1
        c.visible = shown <= 14
        c.modulate.a = 1.0


func _process(_delta: float) -> void:
    if fps_label.visible:
        fps_label.text = "%d FPS" % Engine.get_frames_per_second()
