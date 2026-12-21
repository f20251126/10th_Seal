extends SceneTree
## Prints the most common vertex heights of a model (its floors and decks), in model units.
func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var model: Node3D = (load(args[0]) as PackedScene).instantiate()
    root.add_child(model)
    await process_frame
    var hist := {}
    for m in model.find_children("*", "MeshInstance3D", true, false):
        var mi := m as MeshInstance3D
        var xf := mi.global_transform
        for s in mi.mesh.get_surface_count():
            var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
            for v in verts:
                var y := snappedf((xf * v).y, 0.05)
                hist[y] = hist.get(y, 0) + 1
    var keys := hist.keys(); keys.sort_custom(func(a, b): return hist[a] > hist[b])
    for k in keys.slice(0, 10): print("y=", k, " count ", hist[k])
    quit()
