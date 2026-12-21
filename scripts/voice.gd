extends Node
## Voice chat: press V to switch your microphone on, press V again to switch it off.
## Your voice plays from your traveller's body, so crew nearby hear you clearly and crew far away
## hear you faintly. Sent as 16 kHz mono, 8-bit mu-law (about 16 KB/s while talking), relayed by the host.

const RATE := 16000            # samples per second sent over the network
const CHUNK := 800             # samples per packet (50 ms)
const MU := 255.0

var world: Node3D
var talking := false
var mic_on := false            # V toggles this
var hear_others := true        # /voice off mutes everyone else
var loopback := false          # /mic test: hear yourself
var level := 0.0               # your mic loudness, for the meter

var _mic: AudioStreamPlayer
var _capture: AudioEffectCapture
var _buf := PackedFloat32Array()
var _phase := 0.0
var _acc := 0.0
var _acc_n := 0
var _decode := PackedFloat32Array()
var _voices := {}              # peer id -> AudioStreamPlayer3D (or AudioStreamPlayer for loopback)
var speaking := {}             # peer id -> time we last heard them
var _ui: Label
var _test_t := 0.0


func _ready() -> void:
    name = "Voice"
    _decode.resize(256)
    for b in 256:
        var y := float(b) / 127.5 - 1.0
        _decode[b] = signf(y) * (pow(1.0 + MU, absf(y)) - 1.0) / MU
    # the microphone goes into its own silent bus where we pick up the samples
    var bus := Settings.bus_index("VoiceMic")
    AudioServer.set_bus_volume_db(bus, -80.0)
    for i in AudioServer.get_bus_effect_count(bus):
        if AudioServer.get_bus_effect(bus, i) is AudioEffectCapture:
            _capture = AudioServer.get_bus_effect(bus, i)
    if _capture == null:
        _capture = AudioEffectCapture.new(); _capture.buffer_length = 0.5
        AudioServer.add_bus_effect(bus, _capture)
    Settings.bus_index("Voice")
    var layer := CanvasLayer.new(); layer.layer = 5; add_child(layer)
    _ui = Label.new(); _ui.add_theme_font_size_override("font_size", 20)
    _ui.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85)); _ui.add_theme_constant_override("outline_size", 6)
    _ui.anchor_top = 1.0; _ui.anchor_bottom = 1.0; _ui.offset_left = 24; _ui.offset_top = -170
    layer.add_child(_ui)


func _typing() -> bool:
    var f := get_viewport().gui_get_focus_owner()
    return f is LineEdit or f is TextEdit


func _process(delta: float) -> void:
    if Input.is_action_just_pressed("voice") and not _typing():
        mic_on = not mic_on
        get_tree().call_group("hud", "show_message", "Voice chat: microphone ON. Press V again to mute." if mic_on else "Voice chat: microphone OFF.")
    var want := mic_on
    if world and world.has_meta("voice_test"):
        want = true
    if want and not talking:
        talking = true
        if _mic == null:
            _mic = AudioStreamPlayer.new(); _mic.stream = AudioStreamMicrophone.new(); _mic.bus = "VoiceMic"; add_child(_mic)
        if not _mic.playing: _mic.play()
        _capture.clear_buffer()
        Synth.play("click", -14.0, 1.4)
    elif not want and talking:
        talking = false
        _send_buffer(true)
        Synth.play("click", -14.0, 0.9)
    if talking:
        _gather(delta)
        _send_buffer(false)
    elif _mic and _mic.playing:
        _capture.clear_buffer()
    _update_ui()


func _gather(delta: float) -> void:
    var step := float(RATE) / AudioServer.get_mix_rate()
    var frames: PackedVector2Array
    if world and world.has_meta("voice_test"):
        # headless test: a 440 Hz tone instead of a real microphone
        var n := int(AudioServer.get_mix_rate() * delta)
        frames.resize(n)
        for i in n:
            _test_t += 1.0 / AudioServer.get_mix_rate()
            var s := 0.4 * sin(TAU * 440.0 * _test_t)
            frames[i] = Vector2(s, s)
    else:
        frames = _capture.get_buffer(_capture.get_frames_available())
    var peak := 0.0
    for fr in frames:
        var m := (fr.x + fr.y) * 0.5
        _acc += m; _acc_n += 1
        _phase += step
        if _phase >= 1.0:
            _phase -= 1.0
            var s := clampf(_acc / _acc_n * 1.6, -1.0, 1.0)
            _buf.append(s)
            peak = maxf(peak, absf(s))
            _acc = 0.0; _acc_n = 0
    level = lerpf(level, peak, 0.3)


func _send_buffer(flush: bool) -> void:
    while _buf.size() >= CHUNK or (flush and _buf.size() > 0):
        var n := mini(CHUNK, _buf.size())
        var bytes := PackedByteArray(); bytes.resize(n)
        for i in n:
            var s := _buf[i]
            var y := signf(s) * log(1.0 + MU * absf(s)) / log(1.0 + MU)
            bytes[i] = clampi(int(round((y + 1.0) * 127.5)), 0, 255)
        _buf = _buf.slice(n)
        if multiplayer.multiplayer_peer and Net.players.size() > 1:
            voice_data.rpc(bytes)
        if loopback:
            _play(Net.me(), bytes)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func voice_data(bytes: PackedByteArray) -> void:
    var from := multiplayer.get_remote_sender_id()
    if from == 0 or bytes.size() > 4000:
        return
    speaking[from] = Time.get_ticks_msec() * 0.001
    if hear_others:
        _play(from, bytes)


func _play(from: int, bytes: PackedByteArray) -> void:
    var p: Node = _voices.get(from)
    if p == null or not is_instance_valid(p):
        var gen := AudioStreamGenerator.new(); gen.mix_rate = RATE; gen.buffer_length = 0.7
        var av: Node3D = world.avatars.get(from) if world else null
        if av and from != Net.me():
            var p3 := AudioStreamPlayer3D.new(); p3.stream = gen; p3.bus = "Voice"
            p3.unit_size = 14.0; p3.max_db = 4.0; p3.volume_db = 4.0; p3.position.y = 1.6
            p3.attenuation_filter_cutoff_hz = 20500.0
            av.add_child(p3); p = p3
        else:
            var p2 := AudioStreamPlayer.new(); p2.stream = gen; p2.bus = "Voice"; add_child(p2); p = p2
        _voices[from] = p
        p.play()
    var pb := p.get_stream_playback() as AudioStreamGeneratorPlayback
    if pb == null:
        return
    if pb.get_frames_available() < bytes.size():
        return          # too far behind: drop this piece rather than lag
    if pb.get_frames_available() > int(RATE * 0.66):
        # they just started talking: keep 0.18 s in hand so uneven packets (over the internet) don't crackle
        var lead := PackedVector2Array(); lead.resize(int(RATE * 0.18))
        pb.push_buffer(lead)
    var out := PackedVector2Array(); out.resize(bytes.size())
    for i in bytes.size():
        var s := _decode[bytes[i]]
        out[i] = Vector2(s, s)
    pb.push_buffer(out)


func talkers() -> Array:
    var now := Time.get_ticks_msec() * 0.001
    var out := []
    for id in speaking:
        if now - speaking[id] < 0.35 and Net.players.has(id):
            out.append(Net.players[id].name)
    return out


func _update_ui() -> void:
    var lines := []
    if talking:
        var bars := int(clampf(level * 14.0, 0.0, 10.0))
        lines.append("● Mic on (V to mute)  " + "|".repeat(bars) + ("   (testing: you hear yourself)" if loopback else ""))
    for n in talkers():
        lines.append("» " + n + " is talking")
    _ui.text = "\n".join(lines)
    _ui.add_theme_color_override("font_color", Color("#ff8f7a") if talking else Color("#bff0b0"))
    # light up the name tag of whoever is talking
    if world:
        var now := Time.get_ticks_msec() * 0.001
        for id in world.avatars:
            var av: Node = world.avatars[id]
            if av.has_method("set_talking"):
                av.set_talking(now - speaking.get(id, -9.0) < 0.35)
