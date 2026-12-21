extends SceneTree
## Renders a model from three-quarter view and prints its size.
## godot --path . -s res://tools/view_model.gd -- <path.glb> <out.png> [yaw_deg] [pitch_deg]

func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var doc := GLTFDocument.new(); var st := GLTFState.new()
    if doc.append_from_file(args[0], st) != OK:
        print("load failed"); quit(); return
    var model: Node3D = doc.generate_scene(st)
    var w := Node3D.new(); root.add_child(w); w.add_child(model)
    var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.55, 0.65, 0.75)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.7, 0.7, 0.7); e.ambient_light_energy = 0.6; env.environment = e; w.add_child(env)
    var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); w.add_child(sun)
    await process_frame
    var box := AABB(); var first := true
    for m in model.find_children("*", "MeshInstance3D", true, false):
        var mi := m as MeshInstance3D
        var b := mi.global_transform * mi.get_aabb()
        box = b if first else box.merge(b); first = false
    print("AABB position ", box.position, " size ", box.size)
    var yaw := deg_to_rad(float(args[2]) if args.size() > 2 else 35.0)
    var pitch := deg_to_rad(float(args[3]) if args.size() > 3 else 25.0)
    var c := box.get_center(); var r := box.size.length() * 0.75
    var cam := Camera3D.new(); w.add_child(cam); cam.far = r * 10.0; cam.near = r * 0.002
    cam.position = c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * r
    cam.look_at(c); cam.current = true
    for i in 8: await process_frame
    root.get_texture().get_image().save_png(args[1])
    print("saved")
    quit()
