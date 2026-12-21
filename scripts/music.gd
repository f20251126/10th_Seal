extends Node
## Calm piano music. Like in sandbox games, a piece plays, then the island goes quiet for a while
## before the next one, so the music never becomes tiring.

const TRACKS := ["res://assets/music/music_1.ogg", "res://assets/music/music_2.ogg", "res://assets/music/music_3.ogg", "res://assets/music/music_4.ogg"]

var player := AudioStreamPlayer.new()
var _order: Array = []
var _wait := 1.5


func _ready() -> void:
    Settings.bus_index("Music")
    player.bus = "Music"
    add_child(player)
    player.finished.connect(func(): _wait = randf_range(20.0, 50.0))
    Settings.changed.connect(_apply)
    _apply()


func _apply() -> void:
    player.volume_db = 0.0
    if not Settings.music_on and player.playing:
        player.stop()
        _wait = 2.0


func _process(delta: float) -> void:
    if not Settings.music_on or player.playing:
        return
    _wait -= delta
    if _wait <= 0.0:
        next()


func next() -> void:
    if _order.is_empty():
        _order = TRACKS.duplicate(); _order.shuffle()
    player.stream = load(_order.pop_back())
    player.play()
