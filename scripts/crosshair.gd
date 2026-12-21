extends Control
## A proper crosshair: four lines with a gap and a centre dot. It opens up while moving or
## shooting, and flashes red with an X-shaped hit marker when a shot lands.

var spread := 0.0          # extra gap in pixels, eases back to 0
var hit := 0.0             # hit marker strength, fades out
var color := Color(1, 1, 1, 0.92)


func _ready() -> void:
    set_anchors_preset(Control.PRESET_CENTER)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    offset_left = -40; offset_top = -40; offset_right = 40; offset_bottom = 40


func kick(amount: float) -> void:
    spread = minf(spread + amount, 22.0)


func mark_hit() -> void:
    hit = 1.0


func _process(delta: float) -> void:
    spread = move_toward(spread, 0.0, delta * 40.0)
    hit = move_toward(hit, 0.0, delta * 3.0)
    queue_redraw()


func _draw() -> void:
    var c := size * 0.5
    var gap := 6.0 + spread
    var len := 11.0
    var col := color.lerp(Color("#ff4a3a"), hit)
    var shadow := Color(0, 0, 0, 0.55)
    for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
        draw_line(c + d * gap, c + d * (gap + len), shadow, 4.0)
        draw_line(c + d * gap, c + d * (gap + len), col, 2.0)
    draw_circle(c, 2.6, shadow)
    draw_circle(c, 1.6, col)
    if hit > 0.0:
        var a := Color(1, 0.3, 0.25, hit)
        for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
            draw_line(c + d.normalized() * 9.0, c + d.normalized() * 17.0, a, 3.0)
