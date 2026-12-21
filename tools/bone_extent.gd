extends SceneTree
func _init():
    var root := Node3D.new(); get_root().add_child(root)
    for path in OS.get_cmdline_user_args():
        var inst: Node3D = (load(path) as PackedScene).instantiate(); root.add_child(inst)
        await process_frame
        var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
        var lo := Vector3(1e9, 1e9, 1e9); var hi := -lo
        for b in sk.get_bone_count():
            var p: Vector3 = (sk.global_transform * sk.get_bone_global_pose(b)).origin
            lo = lo.min(p); hi = hi.max(p)
        var head := -1
        for b in sk.get_bone_count():
            if sk.get_bone_name(b).to_lower().contains("head"): head = b
        var hp: Vector3 = (sk.global_transform * sk.get_bone_global_pose(head)).origin if head >= 0 else Vector3.ZERO
        print(path.get_file(), " bones lo=", lo.snapped(Vector3.ONE*0.01), " hi=", hi.snapped(Vector3.ONE*0.01), " head=", hp.snapped(Vector3.ONE*0.01))
        inst.queue_free()
    quit()
