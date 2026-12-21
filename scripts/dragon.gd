extends RefCounted
## VRITRA, the drought dragon of the Giggling Castle: an original design built from simple shapes and
## animated in code. Obsidian scales with a dark crimson belly, molten seams that glow from inside,
## a crown of swept-back bone horns, armoured back plates, battle scars, a long bladed tail and huge
## tattered wings. About 11 m to the top of the head, 30 m from snout to tail tip, 28 m wingspan.

const NECK_PITCH := [0.35, 0.25, 0.15, 0.05, -0.05, -0.15, -0.2]
const NECK_STUN := [-0.18, -0.22, -0.2, -0.12, -0.04, 0.05, 0.1]


static func _m(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal
	return m


static func _glow(c: Color, e := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = e
	return m


static func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat
	mi.position = pos; mi.rotation = rot; mi.scale = scl; parent.add_child(mi)
	return mi


static func _cone(r0: float, r1: float, h: float, seg := 8) -> CylinderMesh:
	var c := CylinderMesh.new(); c.top_radius = r1; c.bottom_radius = r0; c.height = h; c.radial_segments = seg; c.rings = 1
	return c


static func _caps(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new(); c.radius = r; c.height = maxf(h, r * 2.0 + 0.01); c.radial_segments = 14; c.rings = 6
	return c


static func _sph(r: float) -> SphereMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0; s.radial_segments = 16; s.rings = 8
	return s


static func _prism(w: float, h: float, d: float) -> PrismMesh:
	var p := PrismMesh.new(); p.size = Vector3(w, h, d)
	return p


## A horn as a chain of cones curving back (and out), so it sweeps like a real horn.
static func _horn(parent: Node3D, mat: Material, at: Vector3, length: float, r: float, bend: Vector3, parts := 4) -> void:
	var node := Node3D.new(); node.position = at; parent.add_child(node)
	var seg := length / parts
	for i in parts:
		var k := 1.0 - float(i) / parts
		_mesh(node, _cone(r * k, r * (k - 1.0 / parts) + 0.01, seg, 7), mat, Vector3(0, seg * 0.5, 0))
		var nxt := Node3D.new(); nxt.position = Vector3(0, seg * 0.95, 0); nxt.rotation = bend; node.add_child(nxt)
		node = nxt


## The spine, tail tip to head: [position, half-width, half-height]. Bone j sits at joint j; joint HIP is the root.
const JOINTS := [
	[Vector3(0, 2.3, 24.5), 0.1, 0.1], [Vector3(0, 2.6, 22.0), 0.32, 0.3], [Vector3(0, 3.0, 19.4), 0.55, 0.5], [Vector3(0, 3.5, 16.8), 0.8, 0.75],
	[Vector3(0, 4.0, 14.2), 1.05, 1.0], [Vector3(0, 4.5, 11.6), 1.35, 1.3], [Vector3(0, 5.0, 9.0), 1.7, 1.65], [Vector3(0, 5.35, 6.5), 2.05, 1.95],
	[Vector3(0, 5.6, 4.0), 2.45, 2.2], [Vector3(0, 5.5, 1.0), 2.65, 2.45], [Vector3(0, 5.85, -2.0), 2.85, 2.7], [Vector3(0, 6.4, -4.6), 2.45, 2.5],
	[Vector3(0, 7.5, -6.4), 1.95, 1.95], [Vector3(0, 8.8, -7.7), 1.68, 1.68], [Vector3(0, 10.0, -8.8), 1.5, 1.5], [Vector3(0, 11.0, -10.0), 1.38, 1.38],
	[Vector3(0, 11.6, -11.3), 1.3, 1.3], [Vector3(0, 11.8, -12.5), 1.25, 1.25],
]
const HIP := 8
const HEAD := 17
const SHOULDER := 11


static func _ctrl(seg: int) -> int:
	return seg + 1 if seg + 1 <= HIP else seg


## A smooth skinned body lofted along the spine: every ring follows the bones on either side of it.
static func _body_mesh(mat: Material) -> ArrayMesh:
	var N := 18
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array(); var cols := PackedColorArray()
	var bones := PackedInt32Array(); var weights := PackedFloat32Array(); var idx := PackedInt32Array()
	var sub := 4
	var rings := 0
	var arc := 0.0
	var last_c := Vector3.ZERO
	for seg in JOINTS.size() - 1:
		for k in sub + (1 if seg == JOINTS.size() - 2 else 0):
			var tt := float(k) / sub
			var p0: Vector3 = JOINTS[maxi(seg - 1, 0)][0]; var p1: Vector3 = JOINTS[seg][0]; var p2: Vector3 = JOINTS[seg + 1][0]; var p3: Vector3 = JOINTS[mini(seg + 2, JOINTS.size() - 1)][0]
			var c := p1.cubic_interpolate(p2, p0, p3, tt)
			var tan := (p2 - p1).normalized().lerp((p3 - p2).normalized(), tt).normalized()
			var side := Vector3.RIGHT
			var up := side.cross(-tan).normalized()       # tan points toward the head (-z)
			up = (-tan).cross(side).normalized() if up.y < 0 else up
			var rx := lerpf(JOINTS[seg][1], JOINTS[seg + 1][1], smoothstep(0.0, 1.0, tt))
			var ry := lerpf(JOINTS[seg][2], JOINTS[seg + 1][2], smoothstep(0.0, 1.0, tt))
			if rings > 0: arc += c.distance_to(last_c)
			last_c = c
			# bone weights: the segment's bone, blended with the neighbour's near each joint
			var a := _ctrl(seg); var wa := 1.0; var b := a; var wb := 0.0
			if tt < 0.5 and seg > 0: wa = 0.5 + tt; b = _ctrl(seg - 1); wb = 0.5 - tt
			elif tt >= 0.5 and seg < JOINTS.size() - 2: wa = 1.5 - tt; b = _ctrl(seg + 1); wb = tt - 0.5
			if b == a: wa = 1.0; wb = 0.0
			for i in N:
				var ang := TAU * i / N
				var sy := sin(ang)
				var flat := 0.82 if sy < 0.0 else 1.0           # a flatter belly
				var off := side * cos(ang) * rx + up * sy * ry * flat
				verts.append(c + off)
				norms.append((side * cos(ang) / maxf(rx, 0.01) + up * sy / maxf(ry * flat, 0.01)).normalized())
				uvs.append(Vector2(float(i) / N * 5.0, arc / 1.6))
				var belly := 1.0 - smoothstep(-0.75, -0.3, sy)
				var ridge := smoothstep(0.75, 1.0, sy)
				cols.append(Color(0.24, 0.18, 0.17).lerp(Color(0.55, 0.2, 0.1), belly).darkened(ridge * 0.4))
				bones.append_array([a, b, 0, 0]); weights.append_array([wa, wb, 0.0, 0.0])
			rings += 1
	for r in rings - 1:
		for i in N:
			var a0 := r * N + i; var a1 := r * N + (i + 1) % N; var b0 := (r + 1) * N + i; var b1 := (r + 1) * N + (i + 1) % N
			idx.append_array([a0, b0, a1, a1, b0, b1])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = weights; arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); am.surface_set_material(0, mat)
	return am


## A rigid lofted shape along -Z (the head and jaw): [z, y, half-width, half-height, flat bottom].
static func _loft(rings: Array, mat: Material, N := 14) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for r in rings:
		var ring := []
		for i in N:
			var ang := TAU * i / N
			var sy := sin(ang)
			ring.append(Vector3(cos(ang) * r[2], r[1] + sy * r[3] * (r[4] if sy < 0 else 1.0), r[0]))
		pts.append(ring)
	for k in pts.size() - 1:
		for i in N:
			var a0: Vector3 = pts[k][i]; var a1: Vector3 = pts[k][(i + 1) % N]; var b0: Vector3 = pts[k + 1][i]; var b1: Vector3 = pts[k + 1][(i + 1) % N]
			for v in [a0, a1, b0, a1, b1, b0]: st.add_vertex(v)
	var tip: Vector3 = Vector3(0, rings[-1][1], rings[-1][0] - 0.25)
	for i in N:
		for v in [pts[-1][i], pts[-1][(i + 1) % N], tip]: st.add_vertex(v)
	st.generate_normals()
	var m := st.commit(); m.surface_set_material(0, mat)
	return m


static func _attach(skel: Skeleton3D, bone: int) -> Node3D:
	var att := BoneAttachment3D.new(); att.bone_idx = bone; skel.add_child(att)
	var n := Node3D.new(); att.add_child(n)
	return n


static func build() -> Node3D:
	var root := Node3D.new(); root.name = "Vritra"
	# scales: a cellular-noise normal map gives every surface overlapping scales
	var noise := FastNoiseLite.new(); noise.noise_type = FastNoiseLite.TYPE_CELLULAR; noise.frequency = 0.06
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var nt := NoiseTexture2D.new(); nt.width = 256; nt.height = 256; nt.seamless = true; nt.as_normal_map = true; nt.bump_strength = 10.0; nt.noise = noise
	var skin_mat := StandardMaterial3D.new(); skin_mat.vertex_color_use_as_albedo = true; skin_mat.roughness = 0.42; skin_mat.metallic = 0.3
	skin_mat.normal_enabled = true; skin_mat.normal_texture = nt; skin_mat.normal_scale = 1.0; skin_mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	skin_mat.rim_enabled = true; skin_mat.rim = 0.5; skin_mat.rim_tint = 0.6
	var scales := _m(Color(0.21, 0.16, 0.16), 0.42, 0.3); scales.normal_enabled = true; scales.normal_texture = nt; scales.rim_enabled = true; scales.rim = 0.5; scales.rim_tint = 0.6
	scales.uv1_triplanar = true; scales.uv1_scale = Vector3(0.8, 0.8, 0.8)
	var under := _m(Color(0.5, 0.18, 0.1), 0.55)
	var bone := _m(Color(0.84, 0.77, 0.63), 0.4)
	var plate := _m(Color(0.13, 0.1, 0.1), 0.35, 0.55); plate.rim_enabled = true; plate.rim = 0.4
	var magma := _glow(Color("#ff5a14"), 2.4)
	var eye := _glow(Color("#ffcc33"), 5.0)
	var membrane := _m(Color(0.36, 0.1, 0.07), 0.8); membrane.cull_mode = BaseMaterial3D.CULL_DISABLED; membrane.rim_enabled = true; membrane.rim = 0.3
	var vein := _glow(Color("#c2380e"), 1.0)
	var seam := _glow(Color("#ff4a10"), 1.2)
	root.set_meta("seam", seam)
	root.set_meta("magma", magma); root.set_meta("eye", eye)

	# skeleton along the spine
	var skel := Skeleton3D.new(); skel.name = "Spine"; root.add_child(skel); root.set_meta("skel", skel)
	for j in JOINTS.size(): skel.add_bone("b%d" % j)
	var skin := Skin.new()
	for j in JOINTS.size():
		var parent := (j + 1) if j < HIP else ((j - 1) if j > HIP else -1)
		if parent >= 0: skel.set_bone_parent(j, parent)
		var pos: Vector3 = JOINTS[j][0]
		var base_pos: Vector3 = JOINTS[parent][0] if parent >= 0 else Vector3.ZERO
		var local: Vector3 = pos - base_pos
		skel.set_bone_rest(j, Transform3D(Basis(), local))
		skin.add_bind(j, Transform3D(Basis(), pos).affine_inverse())
	skel.reset_bone_poses()
	var bodymi := MeshInstance3D.new(); bodymi.mesh = _body_mesh(skin_mat); bodymi.skin = skin; skel.add_child(bodymi); bodymi.skeleton = NodePath("..")
	root.set_meta("body", skel)

	# back blades along the spine, belly plates and the molten seams
	for j in range(1, HEAD):
		var att := _attach(skel, j)
		var ry: float = JOINTS[j][2]
		var h := clampf(ry * 1.15, 0.35, 2.6)
		var spike := _mesh(att, _cone(0.9 * h * 0.55, 0.0, h, 3), plate, Vector3(0, ry * 0.95 + h * 0.35, 0), Vector3(0.55, 0, 0), Vector3(0.22, 1.0, 1.0))
		if j >= 6 and j <= 11:      # molten seams between the belly plates
			_mesh(att, BoxMesh.new(), seam, Vector3(0, -ry * 0.79, 0), Vector3.ZERO, Vector3(JOINTS[j][1] * 0.85, 0.05, 0.07))
		if j >= 12:     # the fire glowing up its throat: a thin line under the neck
			_mesh(att, BoxMesh.new(), seam, Vector3(0, -ry * 0.92, -0.6), Vector3(0.15, 0, 0), Vector3(0.12, 0.05, 1.5))
	var flank := _attach(skel, 9)
	for i in 3:     # battle scars: claw marks raked across the flank
		_mesh(flank, BoxMesh.new(), vein, Vector3(2.55, 0.5 + i * 0.5, -0.4 + i * 0.35), Vector3(0, 0, -0.55), Vector3(0.06, 0.14, 3.0))

	# head: a long skull with a heavy brow, a lower jaw on a hinge
	var head := _attach(skel, HEAD); root.set_meta("head", head); head.scale = Vector3.ONE * 1.4
	head.get_parent().set_meta("head", true)
	var skull := MeshInstance3D.new()
	skull.mesh = _loft([[0.6, 0.15, 1.05, 1.0, 0.6], [-0.3, 0.25, 1.25, 1.05, 0.5], [-1.2, 0.2, 1.1, 0.9, 0.45], [-2.2, 0.0, 0.85, 0.66, 0.4],
		[-3.1, -0.12, 0.66, 0.52, 0.4], [-3.9, -0.2, 0.5, 0.42, 0.4], [-4.4, -0.22, 0.32, 0.3, 0.5]], scales)
	head.add_child(skull)
	for side in [-1.0, 1.0]:
		_mesh(head, BoxMesh.new(), plate, Vector3(side * 0.72, 0.95, -1.15), Vector3(0.28, side * 0.3, side * 0.32), Vector3(0.75, 0.3, 1.6))      # brow ridge
		_mesh(head, _sph(0.22), eye, Vector3(side * 0.86, 0.55, -1.45), Vector3.ZERO, Vector3(0.8, 0.9, 1.3))
		_mesh(head, _sph(0.07), _glow(Color("#1a0600"), 0.0), Vector3(side * 0.98, 0.55, -1.6), Vector3.ZERO, Vector3(0.6, 2.2, 0.6))       # slit pupil
		_horn(head, bone, Vector3(side * 0.7, 0.85, -0.1), 3.8, 0.4, Vector3(0.4, 0, side * -0.17), 5)
		_horn(head, bone, Vector3(side * 1.05, 0.35, 0.3), 1.8, 0.22, Vector3(0.5, 0, side * -0.35), 3)
		for k in 3:
			_mesh(head, _cone(0.15, 0.0, 0.75, 5), bone, Vector3(side * (1.1 - k * 0.06), -0.1 - k * 0.12, -0.3 + k * 0.5), Vector3(0, 0, side * -1.25))
		_mesh(head, _sph(0.1), magma, Vector3(side * 0.22, 0.1, -4.3))       # smouldering nostrils
		for k in 6:
			_mesh(head, _cone(0.09, 0.0, 0.45, 5), bone, Vector3(side * (0.58 - k * 0.05), -0.4 - k * 0.02, -1.5 - k * 0.45), Vector3(PI, 0, 0))
	for k in 5:     # a crown of small horns across the back of the skull
		_horn(head, bone, Vector3(-0.6 + k * 0.3, 0.95, 0.5), 1.0 - absf(k - 2) * 0.15, 0.11, Vector3(0.5, 0, 0), 2)
	var jaw := Node3D.new(); jaw.position = Vector3(0, -0.45, 0.2); head.add_child(jaw); root.set_meta("jaw", jaw)
	var jm := MeshInstance3D.new()
	jm.mesh = _loft([[0.2, 0.0, 0.95, 0.5, 0.9], [-1.0, -0.05, 0.85, 0.45, 0.9], [-2.2, -0.1, 0.68, 0.36, 0.9], [-3.4, -0.1, 0.5, 0.3, 0.9], [-4.0, -0.08, 0.34, 0.24, 0.9]], scales)
	jaw.add_child(jm)
	_mesh(jaw, BoxMesh.new(), magma, Vector3(0, 0.36, -1.9), Vector3.ZERO, Vector3(1.0, 0.05, 3.4))      # the furnace in its mouth
	for k in 6:
		for side in [-1.0, 1.0]:
			_mesh(jaw, _cone(0.08, 0.0, 0.42, 5), bone, Vector3(side * (0.55 - k * 0.05), 0.48, -0.9 - k * 0.48))
	for k in 2:
		_mesh(jaw, _cone(0.18, 0.0, 0.9, 5), bone, Vector3(-0.25 + k * 0.5, -0.45, -0.5), Vector3(0.7, 0, 0))     # chin spikes
	var mouth := Node3D.new(); mouth.position = Vector3(0, -0.3, -4.2); head.add_child(mouth); root.set_meta("mouth", mouth)
	var throat := OmniLight3D.new(); throat.light_color = Color("#ff7a2a"); throat.light_energy = 0.8; throat.omni_range = 7.0; mouth.add_child(throat)
	root.set_meta("throat", throat)

	# wings: arm, forearm, four long fingers and a torn membrane, from the shoulders
	var shoulders := _attach(skel, SHOULDER)
	var wings := []
	for side in [-1.0, 1.0]:
		var sh := Node3D.new(); sh.position = Vector3(side * 2.0, 1.6, 0.4); shoulders.add_child(sh)
		_mesh(sh, _sph(0.85), scales, Vector3.ZERO)
		_mesh(sh, _cone(0.55, 0.36, 5.8, 10), scales, Vector3(side * 2.9, 0, 0), Vector3(0, 0, PI / 2))
		var elbow := Node3D.new(); elbow.position = Vector3(side * 5.8, 0, 0); sh.add_child(elbow)
		_mesh(elbow, _sph(0.45), scales, Vector3.ZERO)
		_mesh(elbow, _cone(0.36, 0.24, 6.2, 10), scales, Vector3(side * 3.1, 0, 0), Vector3(0, 0, PI / 2))
		var hand := Node3D.new(); hand.position = Vector3(side * 6.2, 0, 0); elbow.add_child(hand)
		_mesh(hand, _cone(0.3, 0.0, 1.1, 6), bone, Vector3(side * 0.1, 0.5, -0.3), Vector3(-0.4, 0, side * -0.2))       # wing claw
		var tips := []
		var angles := [0.12, 0.5, 0.9, 1.3]
		var lengths := [8.5, 9.0, 8.0, 6.4]
		for k in 4:
			var a: float = angles[k]
			var dir := Vector3(side * cos(a), 0, sin(a))
			var L: float = lengths[k]
			var fm := _mesh(hand, _cone(0.2, 0.05, L, 6), scales, dir * L * 0.5)
			fm.look_at_from_position(dir * L * 0.5, dir * L, Vector3.UP)
			fm.rotate_object_local(Vector3.RIGHT, PI / 2)
			tips.append(dir * L)
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var prev_tip: Vector3 = tips[0]
		for k in range(1, tips.size()):
			var tip: Vector3 = tips[k]
			var mid: Vector3 = (prev_tip + tip) * 0.5 * (0.74 if k != 2 else 0.6)       # scalloped edge, one big tear
			for v in [Vector3.ZERO, prev_tip, mid, Vector3.ZERO, mid, tip]: st.add_vertex(v)
			prev_tip = tip
		st.generate_normals()
		var mem := MeshInstance3D.new(); mem.mesh = st.commit(); mem.material_override = membrane; hand.add_child(mem)
		var st2 := SurfaceTool.new(); st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var back_pt := Vector3(-side * 10.0, -1.4, 6.5)
		for v in [Vector3(-side * 6.2, 0, 0), Vector3.ZERO, tips[3], Vector3.ZERO, back_pt, tips[3], Vector3(-side * 6.2, 0, 0), back_pt, Vector3.ZERO]:
			st2.add_vertex(v)
		st2.generate_normals()
		var inner := MeshInstance3D.new(); inner.mesh = st2.commit(); inner.material_override = membrane; hand.add_child(inner)
		wings.append([sh, elbow, side, hand, inner])
	root.set_meta("wings", wings)

	# legs: muscular thighs, shins and clawed feet (front ones on the shoulders, back ones on the hips)
	var legs := []
	for spec in [[-1.0, SHOULDER, 0.6], [1.0, SHOULDER, 0.6], [-1.0, HIP, 0.4], [1.0, HIP, 0.4]]:
		var side: float = spec[0]
		var att := _attach(skel, spec[1])
		var top_y: float = JOINTS[spec[1]][0].y
		var hip := Node3D.new(); hip.position = Vector3(side * 1.75, -1.0, spec[2]); att.add_child(hip)
		_mesh(hip, _sph(1.2), scales, Vector3(side * 0.1, 0.3, 0), Vector3(0, 0, side * 0.2), Vector3(0.75, 1.5, 1.25))      # haunch, half inside the body
		_mesh(hip, _cone(1.05, 0.62, 2.9, 12), scales, Vector3(side * 0.15, -1.3, -0.25), Vector3(-0.2, 0, side * 0.06))
		var knee := Node3D.new(); knee.position = Vector3(side * 0.25, -2.7, -0.55); hip.add_child(knee)
		_mesh(knee, _sph(0.62), scales, Vector3.ZERO)
		_mesh(knee, _cone(0.66, 0.42, 2.4, 12), scales, Vector3(0, -1.15, 0.25), Vector3(0.22, 0, 0))
		_mesh(knee, _cone(0.25, 0.0, 0.9, 4), bone, Vector3(0, 0.1, 0.55), Vector3(1.9, 0, 0))      # knee spur
		var foot := Node3D.new(); foot.position = Vector3(0, -2.2, 0.5); knee.add_child(foot)
		_mesh(foot, _sph(0.5), scales, Vector3.ZERO)
		_mesh(foot, _sph(0.75), scales, Vector3(0, -0.2, -0.55), Vector3.ZERO, Vector3(1.0, 0.45, 1.35))
		for k in 3:
			_mesh(foot, _cone(0.17, 0.0, 0.8, 5), bone, Vector3(-0.38 + k * 0.38, -0.35, -1.3), Vector3(-PI / 2 - 0.35, 0, 0))
		foot.position.y = -(top_y - 1.0 - 2.7 - 0.5)
		legs.append([hip, knee, 0.0 if (spec[1] == SHOULDER) == (side < 0) else PI, foot])
	root.set_meta("legs", legs)

	# the bone blade at the tip of the tail
	var tipb := _attach(skel, 0)
	_mesh(tipb, _cone(0.7, 0.0, 2.6, 3), bone, Vector3(0, 0, 1.2), Vector3(PI / 2, 0, 0), Vector3(1.0, 1.0, 0.25))
	_mesh(tipb, _cone(0.5, 0.0, 1.8, 3), bone, Vector3(0, 0, 0.6), Vector3(PI / 2, 0, PI / 2), Vector3(1.0, 1.0, 0.25))
	root.set_meta("blend_fly", 0.0)
	return root


static func _bone(skel: Skeleton3D, j: int, e: Vector3) -> void:
	skel.set_bone_pose_rotation(j, Quaternion.from_euler(e))


## Pose the dragon. mode: idle, walk, run, attack, warn, eat (tail sweep), dead.
static func animate(root: Node3D, mode: String, t: float, delta: float, flying: bool, breath: bool, stunned: bool) -> void:
	if not root.has_meta("skel"): return
	var skel: Skeleton3D = root.get_meta("skel")
	var fly: float = lerpf(float(root.get_meta("blend_fly")), 1.0 if flying else 0.0, clampf(delta * 1.8, 0.0, 1.0))
	root.set_meta("blend_fly", fly)
	var walk := 1.0 if mode in ["walk", "run"] else 0.0
	var gait := t * (5.0 if mode == "run" else 3.4)
	var k := clampf(delta * 6.0, 0.0, 1.0)
	# the whole body: sways as it walks, bobs and pitches with its wingbeats, sags when stunned
	var bob := walk * absf(sin(gait)) * 0.18 - (1.4 if stunned else 0.0) + fly * sin(t * 3.1 + 1.2) * 0.5
	skel.position = skel.position.lerp(Vector3(0, bob, 0), k)
	_bone(skel, HIP, Vector3((-0.06 if stunned else 0.0) + fly * -0.05, 0, walk * sin(gait) * 0.03))
	var breathe := sin(t * 1.7) * 0.02
	_bone(skel, 9, Vector3(breathe, 0, 0)); _bone(skel, 10, Vector3(-breathe, 0, 0))
	_bone(skel, SHOULDER, Vector3(-0.1 if stunned else 0.0, 0, 0))
	# neck and head
	var neck_pitch := 0.0
	if stunned: neck_pitch = -0.27
	elif breath: neck_pitch = -0.12
	elif mode == "attack": neck_pitch = -0.2 * absf(sin(t * 6.0))
	elif mode == "warn": neck_pitch = 0.06
	var cur: float = float(root.get_meta("neck_pitch", 0.0))
	cur = lerpf(cur, neck_pitch, clampf(delta * 4.0, 0, 1)); root.set_meta("neck_pitch", cur)
	for j in range(12, HEAD):
		_bone(skel, j, Vector3(cur + sin(t * 1.3 - j * 0.5) * 0.03, sin(t * 0.7 - j * 0.4) * (0.02 if breath else 0.06), 0))
	var head_p := 0.35 if stunned else (0.1 if breath else (-0.15 if mode == "warn" else 0.0))
	_bone(skel, HEAD, Vector3(head_p, 0, 0))
	var jaw: Node3D = root.get_meta("jaw")
	var open := 0.06 + sin(t * 2.0) * 0.04
	if breath: open = 0.72
	elif mode == "attack": open = absf(sin(t * 7.0)) * 0.62
	elif mode == "warn": open = 0.6 + sin(t * 18.0) * 0.05
	elif stunned: open = 0.22
	jaw.rotation.x = lerpf(jaw.rotation.x, open, clampf(delta * 10.0, 0, 1))
	# the fire inside: brighter as it breathes, dim when stunned
	var magma: StandardMaterial3D = root.get_meta("magma")
	magma.emission_energy_multiplier = lerpf(magma.emission_energy_multiplier, (7.0 if breath else (0.7 if stunned else 2.4 + sin(t * 2.3) * 0.6)), clampf(delta * 4.0, 0, 1))
	var seam: StandardMaterial3D = root.get_meta("seam")
	seam.emission_energy_multiplier = lerpf(seam.emission_energy_multiplier, (4.0 if breath else (0.3 if stunned else 1.0 + sin(t * 2.3) * 0.3)), clampf(delta * 4.0, 0, 1))
	(root.get_meta("eye") as StandardMaterial3D).emission_energy_multiplier = 0.8 if stunned else 5.0
	(root.get_meta("throat") as OmniLight3D).light_energy = 5.0 if breath else 0.8
	# wings: folded along its back on the ground, beating in flight, mantled wide to roar
	var flap := sin(t * 3.1)
	for w in root.get_meta("wings"):
		var sh: Node3D = w[0]; var elbow: Node3D = w[1]; var side: float = w[2]
		var folded := Vector3(0.15, -side * 1.3, side * 0.35)
		var spread := Vector3(0.0, -side * 0.1, side * (0.12 + flap * 0.75))
		var mix: float = fly
		if mode == "warn" and not flying:
			spread = Vector3(0.0, -side * 0.3, side * (0.45 + sin(t * 2.0) * 0.08)); mix = 0.9
		sh.rotation = folded.lerp(spread, mix)
		elbow.rotation = Vector3(0, side * lerpf(2.55, -0.08 - maxf(0.0, -flap) * 0.35, mix), 0)
		(w[3] as Node3D).rotation = Vector3(0, side * lerpf(-2.3, 0.0, mix), lerpf(side * 0.15, 0.0, mix))       # fingers fold back along the arm
		(w[4] as Node3D).visible = mix > 0.55
	# legs stride on the ground, tuck up in flight
	for l in root.get_meta("legs"):
		var hip: Node3D = l[0]; var knee: Node3D = l[1]; var ph: float = l[2]
		var swing := sin(gait + ph) * 0.4 * walk
		hip.rotation.x = lerpf(swing + (0.25 if stunned else 0.0), 1.0, fly)
		knee.rotation.x = lerpf(maxf(0.0, -sin(gait + ph)) * 0.5 * walk - (0.4 if stunned else 0.0), -1.4, fly)
	# tail: a slow lash, streaming straight in flight, a great sweep for the tail attack
	var lash := 0.06 if mode != "eat" else 0.3
	var speed := 1.4 if mode != "eat" else 6.0
	for j in range(1, HIP):
		var i := HIP - j
		_bone(skel, j, Vector3((0.03 if i < 3 else -0.02) * (1.0 - fly), sin(t * speed - i * 0.45) * lash * (1.0 + i * 0.1) * (1.0 - fly * 0.6), 0))
