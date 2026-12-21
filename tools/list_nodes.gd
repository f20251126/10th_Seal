extends SceneTree
func _init():
    var args := OS.get_cmdline_user_args()
    for path in args:
        var inst: Node = (load(path) as PackedScene).instantiate()
        var lines := []
        for m in inst.find_children("*", "MeshInstance3D", true, false):
            lines.append("%s surf=%d aabb=%s" % [m.get_path(), m.mesh.get_surface_count(), str(m.get_aabb().size.snapped(Vector3.ONE*0.01))])
        print(path, " meshes=", lines.size()); for l in lines.slice(0, 8): print("   ", l)
        inst.free()
    quit()
