# Renders a contact sheet of animation poses: godot -s res://tools/view_anims.gd -- <res> <out.png> "Anim:t,Anim:t,..." [yaw]
extends SceneTree
func _init():
	var args := OS.get_cmdline_user_args()
	var scene: PackedScene = load(args[0])
	var root := Node3D.new(); get_root().add_child(root)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.72, 0.78, 0.74)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.55, 0.55, 0.55); root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 35, 0); root.add_child(sun)
	var poses: PackedStringArray = args[2].split(",")
	var yaw := deg_to_rad(float(args[3]) if args.size() > 3 else 35.0)
	var spacing := 0.0
	var insts := []
	for i in poses.size():
		var inst: Node3D = scene.instantiate(); root.add_child(inst); insts.append(inst)
	await process_frame
	var aabb := AABB(); var first := true
	for m in insts[0].find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.get_aabb(); aabb = b if first else aabb.merge(b); first = false
	spacing = maxf(aabb.size.x, aabb.size.z) * 1.25
	for i in poses.size():
		var inst: Node3D = insts[i]
		inst.position.x = (i - (poses.size() - 1) * 0.5) * spacing
		var kv := poses[i].split(":")
		var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
		ap.play(kv[0]); ap.seek(float(kv[1]), true); ap.pause()
	var cam := Camera3D.new(); root.add_child(cam)
	var c := aabb.get_center(); var r := maxf(aabb.size.length(), spacing * poses.size() * 0.55) * 0.95
	cam.position = c + Vector3(sin(yaw) * r, r * 0.35, cos(yaw) * r); cam.look_at(c); cam.far = r * 10
	for i in 6: await process_frame
	get_root().get_texture().get_image().save_png(args[1])
	quit()
