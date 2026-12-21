extends Node
## Sounds are synthesised at start-up (no audio files needed): gunshots, footsteps,
## chests, hits, and looping surf, wind and fire. play() and play_at() pool their players.

const RATE := 22050
var sounds := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _rng := RandomNumberGenerator.new()

## Pre-made creature sounds (made by tools/make_sfx.py): big-cat roars and each giant's
## footsteps, attacks, roar, hurt grunt and death.
const SFX_DIR := "res://assets/sfx/"
const GIANTS := ["stone", "storm", "fire", "ice", "ghost", "river", "dragon"]
const GIANT_PARTS := ["step", "attack", "roar", "hurt", "death"]
## Which volume slider each sound follows.
const WEAPON_SOUNDS := ["pistol", "knife", "axe", "hit", "empty", "sword"]
const CREATURE_SOUNDS := ["growl", "howl", "roar", "bleat", "slam", "stone_roar", "kill", "wing", "fire_breath", "rattle"]
const AMBIENT_SOUNDS := ["castle_drone", "whisper", "thunder", "chains"]
const STEP_SOUNDS := ["step", "stroke"]


func _ready() -> void:
    _rng.seed = 7
    sounds["pistol"] = _shot(0.42, 150.0, 7000.0, 0.9)
    sounds["knife"] = _whoosh(0.18, 2600.0)
    sounds["axe"] = _whoosh(0.32, 700.0)
    sounds["hit"] = _thud(0.12, 220.0, 0.7)
    sounds["kill"] = _thud(0.35, 120.0, 0.9)
    sounds["step"] = _noise_burst(0.12, 500.0, 0.35)
    sounds["chest"] = _creak(0.6)
    sounds["click"] = _noise_burst(0.04, 3000.0, 0.4)
    sounds["empty"] = _noise_burst(0.05, 2400.0, 0.5)
    sounds["gate"] = _rumble(1.6)
    sounds["chime"] = _chime(1.4)
    sounds["hurt"] = _thud(0.2, 160.0, 0.8)
    sounds["surf"] = _loop_noise(8.0, 380.0, 0.32, 0.75)   # slow waves rather than a steady hiss
    sounds["wind"] = _loop_noise(5.0, 280.0, 0.35, 0.09)
    sounds["fire"] = _crackle(3.0)
    sounds["growl"] = _growl(0.9, 85.0, 0.8)
    sounds["howl"] = _howl(2.2)
    sounds["splash"] = _noise_burst(0.7, 1800.0, 0.8)
    sounds["stroke"] = _noise_burst(0.35, 1200.0, 0.45)
    sounds["roar"] = _growl(1.6, 70.0, 1.0)
    sounds["bleat"] = _growl(0.45, 320.0, 0.35)
    sounds["slam"] = _rumble(0.9)
    sounds["stone_roar"] = _growl(2.0, 48.0, 1.0)
    sounds["eat"] = _noise_burst(0.25, 1400.0, 0.45)
    sounds["gulp"] = _thud(0.18, 300.0, 0.5)
    sounds["pickup"] = _chime(0.35)
    for n in ["roar_lion", "roar_tiger", "snarl_lion", "snarl_tiger", "wing", "fire_breath", "sword", "rattle", "castle_drone", "whisper", "thunder", "chains"]:
        _load(n)
    if sounds.has("castle_drone"):
        var dr: AudioStreamWAV = sounds["castle_drone"]
        dr.loop_mode = AudioStreamWAV.LOOP_FORWARD; dr.loop_begin = 0; dr.loop_end = int(dr.get_length() * dr.mix_rate) - 1
    for who in GIANTS:
        for what in GIANT_PARTS:
            _load("g_%s_%s" % [who, what])
    for i in 10:
        var p := AudioStreamPlayer.new(); add_child(p); _pool.append(p)
    for i in 24:
        var p3 := AudioStreamPlayer3D.new(); p3.unit_size = 6.0; p3.max_distance = 70.0; add_child(p3); _pool3d.append(p3)


func _load(n: String) -> void:
    var path := SFX_DIR + n + ".wav"
    if ResourceLoader.exists(path):
        sounds[n] = load(path)


func bus_for(name: String) -> String:
    if name in WEAPON_SOUNDS: return "Weapons"
    if name in STEP_SOUNDS: return "Footsteps"
    if name in AMBIENT_SOUNDS: return "Ambience"
    if name in CREATURE_SOUNDS or name.begins_with("g_") or name.begins_with("roar_") or name.begins_with("snarl_"): return "Creatures"
    return "Effects"


func play(name: String, volume_db := 0.0, pitch := 1.0) -> void:
    if not sounds.has(name): return
    for p in _pool:
        if not p.playing:
            p.stream = sounds[name]; p.volume_db = volume_db; p.pitch_scale = pitch * _rng.randf_range(0.96, 1.04); p.bus = bus_for(name); p.play(); return


## size: how far the sound carries (giants carry much further than a footstep).
func play_at(name: String, where: Vector3, volume_db := 0.0, pitch := 1.0, size := -1.0) -> void:
    if not sounds.has(name): return
    if size <= 0.0:
        size = 16.0 if name.begins_with("g_") else (11.0 if name.begins_with("roar_") or name.begins_with("snarl_") else 6.0)
    for p in _pool3d:
        if not p.playing:
            p.stream = sounds[name]; p.global_position = where; p.volume_db = volume_db; p.pitch_scale = pitch * _rng.randf_range(0.95, 1.05)
            p.unit_size = size; p.max_distance = maxf(70.0, size * 9.0); p.bus = bus_for(name); p.play(); return
    # every voice busy: a giant's roar takes over the quietest-sounding older one
    if name.begins_with("g_") or name.begins_with("roar_"):
        var p0 := _pool3d[_rng.randi() % _pool3d.size()]
        p0.stop(); p0.stream = sounds[name]; p0.global_position = where; p0.volume_db = volume_db; p0.pitch_scale = pitch
        p0.unit_size = size; p0.max_distance = maxf(70.0, size * 9.0); p0.bus = bus_for(name); p0.play()


## A looping ambient source attached to a node (surf, wind, fire).
func ambient(name: String, parent: Node3D, volume_db := -6.0, size := 12.0) -> AudioStreamPlayer3D:
    var p := AudioStreamPlayer3D.new()
    p.stream = sounds[name]; p.volume_db = volume_db; p.unit_size = size; p.max_distance = size * 6.0; p.autoplay = true
    p.bus = "Ambience"
    Settings.bus_index("Ambience")
    parent.add_child(p)
    return p


# ---------------------------------------------------------------- generators
func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
    var data := PackedByteArray(); data.resize(samples.size() * 2)
    for i in samples.size():
        data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
    var w := AudioStreamWAV.new()
    w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.stereo = false; w.data = data
    if loop:
        w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = samples.size()
    return w


func _lowpass(x: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
    var a := 1.0 - exp(-TAU * cutoff / RATE); var y := 0.0
    for i in x.size():
        y += a * (x[i] - y); x[i] = y
    return x


func _shot(dur: float, thump: float, crack: float, gain: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    var lp := 0.0; var a := 1.0 - exp(-TAU * 1600.0 / RATE)
    for i in n:
        var t := float(i) / RATE
        var noise := _rng.randf_range(-1, 1)
        lp += a * (noise - lp)
        var crack_part := noise * exp(-t * 90.0) * 0.7
        var body := lp * exp(-t * 9.0) * 1.4
        var f := thump * exp(-t * 6.0) + 40.0
        var boom := sin(TAU * f * t) * exp(-t * 14.0) * 0.9
        var echo := 0.0
        if t > 0.11: echo = lp * exp(-(t - 0.11) * 7.0) * 0.35
        s[i] = tanh((crack_part + body + boom + echo) * 1.6) * gain
    return _wav(s)


func _whoosh(dur: float, f: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    for i in n:
        var t := float(i) / dur / RATE
        s[i] = _rng.randf_range(-1, 1) * sin(PI * t) * 0.5
    return _wav(_lowpass(s, f))


func _thud(dur: float, f: float, gain: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    for i in n:
        var t := float(i) / RATE
        s[i] = (sin(TAU * f * exp(-t * 8.0) * t) * 0.8 + _rng.randf_range(-1, 1) * 0.25) * exp(-t * 16.0) * gain
    return _wav(s)


func _noise_burst(dur: float, f: float, gain: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    for i in n:
        s[i] = _rng.randf_range(-1, 1) * exp(-float(i) / RATE * 30.0) * gain
    return _wav(_lowpass(s, f))


func _creak(dur: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n); var ph := 0.0
    for i in n:
        var t := float(i) / RATE
        ph += TAU * (180.0 + 90.0 * sin(t * 9.0)) / RATE
        s[i] = (sin(ph) * 0.3 + _rng.randf_range(-1, 1) * 0.08) * sin(PI * t / dur)
    return _wav(s)


func _rumble(dur: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    for i in n:
        var t := float(i) / RATE
        s[i] = (_rng.randf_range(-1, 1) * 0.8 + sin(TAU * 45.0 * t) * 0.5) * sin(PI * t / dur)
    return _wav(_lowpass(s, 260.0))


func _chime(dur: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    for i in n:
        var t := float(i) / RATE
        s[i] = (sin(TAU * 880.0 * t) * 0.4 + sin(TAU * 1320.0 * t) * 0.25 + sin(TAU * 1760.0 * t) * 0.12) * exp(-t * 2.5)
    return _wav(s)


func _loop_noise(dur: float, f: float, gain: float, swell: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    for i in n:
        s[i] = _rng.randf_range(-1, 1)
    s = _lowpass(s, f)
    for i in n:
        var t := float(i) / n
        s[i] *= gain * (1.0 - swell + swell * sin(TAU * t) * 0.5 + swell * 0.5) * 2.0
    return _wav(s, true)


func _crackle(dur: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n)
    var base := _lowpass(_noise_arr(n), 900.0)
    for i in n:
        s[i] = base[i] * 0.25
    for k in 40:
        var at := _rng.randi_range(0, n - 400)
        for j in 300:
            s[at + j] += _rng.randf_range(-1, 1) * exp(-float(j) / 40.0) * 0.6
    return _wav(s, true)


## A wolf howl: a breathy tone that slides up, holds and falls away.
func _howl(dur: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n); var ph := 0.0
    for i in n:
        var t := float(i) / RATE
        var u := t / dur
        var f := 330.0 + 260.0 * sin(PI * clampf(u * 1.4, 0.0, 1.0)) - 120.0 * maxf(0.0, u - 0.7) / 0.3
        ph += TAU * f * (1.0 + 0.01 * sin(t * 30.0)) / RATE
        var env := smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.7, 1.0, u))
        s[i] = (sin(ph) * 0.6 + sin(ph * 2.0) * 0.15 + _rng.randf_range(-1, 1) * 0.08) * env * 0.7
    return _wav(_lowpass(s, 2400.0))


## Animal voices: a pitch-wobbling buzz through a low-pass, swelling and fading.
func _growl(dur: float, f: float, gain: float) -> AudioStreamWAV:
    var n := int(dur * RATE); var s := PackedFloat32Array(); s.resize(n); var ph := 0.0
    for i in n:
        var t := float(i) / RATE
        var env := sin(PI * pow(t / dur, 0.6)) * (0.75 + 0.25 * sin(t * 37.0))
        ph += TAU * f * (1.0 + 0.25 * sin(t * 5.5) + 0.12 * _rng.randf_range(-1, 1)) / RATE
        var saw := fmod(ph / TAU, 1.0) * 2.0 - 1.0
        s[i] = (saw * 0.7 + _rng.randf_range(-1, 1) * 0.35) * env * gain
    return _wav(_lowpass(s, f * 7.0))


func _noise_arr(n: int) -> PackedFloat32Array:
    var a := PackedFloat32Array(); a.resize(n)
    for i in n: a[i] = _rng.randf_range(-1, 1)
    return a
