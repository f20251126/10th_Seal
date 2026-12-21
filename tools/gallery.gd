extends SceneTree
## Renders a grid of models to a PNG, to check how they look. godot --path . --script tools/gallery.gd -- out.png path1 path2 ...

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var paths := args.slice(1)
	var root := Node3D.new(); get_root().add_child(root)
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.35, 0.38, 0.45)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.6, 0.6, 0.65); e.ambient_light_energy = 0.8; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, -30, 0); sun.light_energy = 1.3; root.add_child(sun)
	var cols := 6
	for i in paths.size():
		var p: String = paths[i]
		var part := ""
		if p.contains("#"): part = p.get_slice("#", 1); p = p.get_slice("#", 0)
		var sc: PackedScene = load(p)
		if sc == null: continue
		var inst: Node3D = sc.instantiate()
		if part != "":
			for c in inst.get_children():
				if c.name != part and c is Node3D: c.queue_free(); inst.remove_child(c)
		var holder := Node3D.new(); holder.add_child(inst); root.add_child(holder)
		var aabb := AABB(); var first := true
		for m in inst.find_children("*", "MeshInstance3D", true, false):
			var t := Transform3D.IDENTITY; var cur: Node = m
			while cur and cur != inst:
				if cur is Node3D: t = (cur as Node3D).transform * t
				cur = cur.get_parent()
			var b: AABB = t * m.get_aabb(); aabb = b if first else aabb.merge(b); first = false
		var s := 2.0 / maxf(aabb.size.y, maxf(aabb.size.x, aabb.size.z))
		inst.scale = Vector3.ONE * s
		inst.position = -Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z) * s
		holder.position = Vector3((i % cols) * 3.0, 0, -(i / cols) * 3.2)
		var aps := inst.find_children("*", "AnimationPlayer", true, false)
		if aps.size():
			var ap: AnimationPlayer = aps[0]; var l := ap.get_animation_list()
			if l.size(): ap.play(l[min(l.size() - 1, 2)])
		var lab := Label3D.new(); lab.text = p.get_file().get_basename() + (":" + part if part != "" else ""); lab.font_size = 22; lab.position = Vector3(0, -0.25, 0.8); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; holder.add_child(lab)
	var rows := int(ceil(paths.size() / float(cols)))
	await process_frame
	var cam := Camera3D.new(); root.add_child(cam); cam.current = true
	cam.position = Vector3((cols - 1) * 1.5, 4.0 + rows * 1.2, 4.5 + rows * 0.6); cam.look_at(Vector3((cols - 1) * 1.5, 0.8, -(rows - 1) * 1.6))
	cam.fov = 60
	await create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
