# Renders every creature at its in-game size: godot -s res://tools/zoo.gd -- out.png
extends SceneTree
func _init():
	var root := Node3D.new(); get_root().add_child(root)
	var env := WorldEnvironment.new(); var e := Environment.new(); var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new(); e.sky = sky
	e.background_mode = Environment.BG_SKY; e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.shadow_enabled = true; root.add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(80, 40); g.mesh = pm; var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#6f8a4a"); g.material_override = gm; root.add_child(g)
	var I = load("res://scripts/island.gd")
	var rows := [["guardian", "bear", "lion", "tiger", "wolf", "bandit", "gunner"], ["bull", "horse", "stag", "deer", "alpaca", "pig", "fox"]]
	var anims := {"guardian": "warn", "bear": "warn", "lion": "walk", "tiger": "run", "wolf": "idle", "bull": "eat", "horse": "walk", "stag": "idle", "deer": "eat", "alpaca": "idle", "pig": "idle", "fox": "walk"}
	for r in rows.size():
		var x := -15.0
		for sp_name in rows[r]:
			var sp: Dictionary = I.SPECIES[sp_name]
			var holder := Node3D.new(); root.add_child(holder)
			var w := 3.6 if sp_name in ["guardian", "bull", "horse"] else 2.6
			x += w * 0.5
			holder.position = Vector3(x, 0, -r * 5.0)
			holder.rotation.y = deg_to_rad(-60)
			x += w * 0.5 + 0.6
			if sp.model == "":
				var av := Avatar.new(); av.setup("Bandit" if sp_name == "bandit" else "Marksman", Color("#7a2f22") if sp_name == "bandit" else Color("#4b3a52"), true); av.held = "knife" if sp_name == "bandit" else "pistol"; holder.add_child(av)
				continue
			var inst: Node3D = (load(sp.model) as PackedScene).instantiate(); holder.add_child(inst)
			inst.scale = Vector3.ONE * (sp.head / maxf(head_height(inst), 0.01)); inst.rotation.y = PI
			if sp.model.ends_with(".gltf") or sp_name == "guardian":
				for m in inst.find_children("*", "MeshInstance3D", true, false):
					for k in m.mesh.get_surface_count():
						var mat = m.mesh.surface_get_material(k)
						if mat is StandardMaterial3D:
							var c: StandardMaterial3D = mat.duplicate(); c.vertex_color_use_as_albedo = true
							if sp_name == "guardian" and not c.emission_enabled: c.albedo_color = c.albedo_color.darkened(0.3)
							m.set_surface_override_material(k, c)
			var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
			var want: Dictionary = {"warn": ["Warn", "Idle_2", "Idle"], "walk": ["Walk"], "run": ["Run", "Gallop"], "idle": ["Idle"], "eat": ["Eating", "Idle"]}
			for wname in want[anims[sp_name]]:
				var found := ""
				for nm in ap.get_animation_list():
					if String(nm).get_slice("|", String(nm).get_slice_count("|") - 1) == wname: found = nm
				if found != "":
					ap.play(found); ap.seek(0.5, true); ap.pause(); break
	await process_frame
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 50
	cam.position = Vector3(-3.0, 5.5, 11.5); cam.look_at(Vector3(-3.0, 1.0, -2.5))
	for i in 8: await process_frame
	get_root().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()


func head_height(inst: Node3D) -> float:
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	var best := 0.0
	for b in sk.get_bone_count():
		var p: Vector3 = (sk.transform * sk.get_bone_global_rest(b)).origin
		var t: Node = sk.get_parent()
		while t and t != inst:
			if t is Node3D: p = (t as Node3D).transform * p
			t = t.get_parent()
		if sk.get_bone_name(b).to_lower().contains("head"): return p.y
		best = maxf(best, p.y)
	return best
