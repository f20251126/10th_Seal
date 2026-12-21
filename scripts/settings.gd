extends Node
## Player preferences and the control map, saved to user://settings.cfg.

signal changed

var volume := 0.8
var muted := false
var weapons_volume := 1.0
var creatures_volume := 1.0
var steps_volume := 1.0
var effects_volume := 1.0
var sensitivity := 1.0
var invert_y := false
var quality := "low" if OS.has_feature("mobile") else "high"   # "high" or "low"
var fov := 75.0
var fullscreen := true
var music_on := true
var music_volume := 0.8
var ambience_volume := 0.45
var voice_volume := 1.0

const FILE := "user://settings.cfg"

const KEYS := {
    "move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
    "jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "interact": [KEY_E], "menu": [KEY_ESCAPE], "mute": [KEY_K], "map": [KEY_M], "skill": [KEY_R],
    "slot_1": [KEY_1], "slot_2": [KEY_2], "slot_3": [KEY_3], "slot_4": [KEY_4], "slot_5": [KEY_5], "slot_6": [KEY_6], "slot_7": [KEY_7], "slot_8": [KEY_8], "bandage": [KEY_H], "flare": [KEY_X], "crew_stats": [KEY_TAB], "eat": [KEY_F], "drink": [KEY_G], "music": [KEY_N], "backpack": [KEY_B, KEY_I], "smoke": [KEY_C], "unstuck": [KEY_U], "chat": [KEY_ENTER, KEY_Y], "dive": [KEY_CTRL, KEY_Q], "torch": [KEY_T, KEY_L], "voice": [KEY_V], "next_weapon": [KEY_PERIOD], "command": [KEY_SLASH],
}


func _ready() -> void:
    for action in KEYS:
        if not InputMap.has_action(action):
            InputMap.add_action(action)
        for key in KEYS[action]:
            var ev := InputEventKey.new()
            ev.physical_keycode = key
            InputMap.action_add_event(action, ev)
    for action in ["fire", "aim"]:
        if not InputMap.has_action(action):
            InputMap.add_action(action)
    var lmb := InputEventMouseButton.new(); lmb.button_index = MOUSE_BUTTON_LEFT
    InputMap.action_add_event("fire", lmb)
    var rmb := InputEventMouseButton.new(); rmb.button_index = MOUSE_BUTTON_RIGHT
    InputMap.action_add_event("aim", rmb)
    load_settings()
    apply()


func load_settings() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(FILE) != OK:
        return
    volume = cfg.get_value("audio", "volume", volume)
    muted = cfg.get_value("audio", "muted", muted)
    sensitivity = cfg.get_value("input", "sensitivity", sensitivity)
    invert_y = cfg.get_value("input", "invert_y", invert_y)
    quality = cfg.get_value("video", "quality", "low" if OS.has_feature("mobile") else quality)
    fov = cfg.get_value("video", "fov", fov)
    fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
    music_on = cfg.get_value("audio", "music_on", music_on)
    music_volume = cfg.get_value("audio", "music_volume2", music_volume)
    ambience_volume = cfg.get_value("audio", "ambience_volume", ambience_volume)
    voice_volume = cfg.get_value("audio", "voice_volume", voice_volume)
    weapons_volume = cfg.get_value("audio", "weapons_volume", weapons_volume)
    creatures_volume = cfg.get_value("audio", "creatures_volume", creatures_volume)
    steps_volume = cfg.get_value("audio", "steps_volume", steps_volume)
    effects_volume = cfg.get_value("audio", "effects_volume", effects_volume)


func save() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("audio", "volume", volume)
    cfg.set_value("audio", "muted", muted)
    cfg.set_value("input", "sensitivity", sensitivity)
    cfg.set_value("input", "invert_y", invert_y)
    cfg.set_value("video", "quality", quality)
    cfg.set_value("video", "fov", fov)
    cfg.set_value("video", "fullscreen", fullscreen)
    cfg.set_value("audio", "music_on", music_on)
    cfg.set_value("audio", "music_volume2", music_volume)
    cfg.set_value("audio", "ambience_volume", ambience_volume)
    cfg.set_value("audio", "voice_volume", voice_volume)
    cfg.set_value("audio", "weapons_volume", weapons_volume)
    cfg.set_value("audio", "creatures_volume", creatures_volume)
    cfg.set_value("audio", "steps_volume", steps_volume)
    cfg.set_value("audio", "effects_volume", effects_volume)
    cfg.save(FILE)


func apply() -> void:
    var bus := AudioServer.get_bus_index("Master")
    AudioServer.set_bus_mute(bus, muted)
    AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.001)))
    AudioServer.set_bus_volume_db(bus_index("Music"), linear_to_db(maxf(music_volume, 0.001)))
    AudioServer.set_bus_volume_db(bus_index("Ambience"), linear_to_db(maxf(ambience_volume, 0.001)))
    AudioServer.set_bus_volume_db(bus_index("Voice"), linear_to_db(maxf(voice_volume * 1.5, 0.001)))
    apply_volumes()
    if not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
    changed.emit()
    save()


## Weapons, creatures, your footsteps and everything else each have a slider too.
func apply_volumes() -> void:
    for pair in [["Weapons", weapons_volume], ["Creatures", creatures_volume], ["Footsteps", steps_volume], ["Effects", effects_volume]]:
        AudioServer.set_bus_volume_db(bus_index(pair[0]), linear_to_db(maxf(float(pair[1]), 0.001)))


## Music and ambience (surf, wind, fire) get their own volume controls; both feed the master volume.
func bus_index(name: String) -> int:
    var i := AudioServer.get_bus_index(name)
    if i == -1:
        AudioServer.add_bus()
        i = AudioServer.bus_count - 1
        AudioServer.set_bus_name(i, name)
        AudioServer.set_bus_send(i, "Master")
    return i


## Phones and tablets get on-screen touch controls (also forced with --touch for testing).
func is_touch() -> bool:
    return OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")


func toggle_mute() -> void:
    muted = not muted
    apply()
