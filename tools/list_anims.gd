extends SceneTree
func _init():
    for path in OS.get_cmdline_user_args():
        var inst: Node3D = (load(path) as PackedScene).instantiate()
        var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0] if inst.find_children("*", "AnimationPlayer", true, false).size() else null
        var names = ap.get_animation_list() if ap else []
        var aabb := AABB(); var first := true
        for m in inst.find_children("*", "MeshInstance3D", true, false):
            var t := Transform3D.IDENTITY; var c: Node = m
            while c and c != inst:
                if c is Node3D: t = c.transform * t
                c = c.get_parent()
            var b: AABB = t * m.get_aabb(); aabb = b if first else aabb.merge(b); first = false
        print(path.get_file(), " size=", aabb.size.snapped(Vector3.ONE*0.01), " pos=", aabb.position.snapped(Vector3.ONE*0.01), " anims=", Array(names))
        inst.free()
    quit()
