extends RefCounted
## Meshes built from code for shapes the primitive meshes cannot give: lofted
## hulls, wings, toothed gears and bent tubes. No UVs: materials on these use
## triplanar mapping.


## Adds a triangle whose front faces the side `hint` points to.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
	if (b - a).cross(c - a).dot(hint) < 0.0:
		var t := b
		b = c
		c = t
	# a, b, c now run counter-clockwise seen from the hint side; Godot's front
	# faces run clockwise.
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	_tri(st, a, b, c, hint)
	_tri(st, a, c, d, hint)


static func _centre(ring: PackedVector3Array) -> Vector3:
	var s := Vector3.ZERO
	for p in ring:
		s += p
	return s / float(ring.size())


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()


## A closed surface through a row of rings (each a closed loop with the same
## number of points). Ends are capped unless a ring has shrunk to a point.
static func skin(rings: Array, smooth: bool = true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if smooth else -1)
	var n: int = rings[0].size()
	for i in rings.size() - 1:
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		var mid := (_centre(r0) + _centre(r1)) * 0.5
		for j in n:
			var k := (j + 1) % n
			var hint := (r0[j] + r0[k] + r1[j] + r1[k]) * 0.25 - mid
			_quad(st, r0[j], r0[k], r1[k], r1[j], hint)
	st.set_smooth_group(-1)
	for e in 2:
		var ring: PackedVector3Array = rings[0] if e == 0 else rings[rings.size() - 1]
		var other: PackedVector3Array = rings[1] if e == 0 else rings[rings.size() - 2]
		var c := _centre(ring)
		var out := c - _centre(other)
		for j in n:
			_tri(st, c, ring[j], ring[(j + 1) % n], out)
	return _finish(st)


## One cross-section ring: a rounded box (superellipse) of half-width `w` and
## half-height `h` at depth `z`. power 2 is an ellipse; higher is boxier.
static func ring(w: float, h: float, y: float, z: float, n: int = 24, power: float = 2.6) -> PackedVector3Array:
	var out := PackedVector3Array()
	var e := 2.0 / power
	for j in n:
		var a := TAU * float(j) / float(n)
		var c := cos(a)
		var s := sin(a)
		out.append(Vector3(signf(c) * pow(absf(c), e) * w, y + signf(s) * pow(absf(s), e) * h, z))
	return out


## Interpolates a hull profile at depth z. `sections` are [z, w, h, y] rows in
## rising z; the result is [w, h, y].
static func profile_at(sections: Array, z: float) -> Array:
	var last: int = sections.size() - 1
	if z <= float(sections[0][0]):
		return [sections[0][1], sections[0][2], sections[0][3]]
	for i in last:
		var a: Array = sections[i]
		var b: Array = sections[i + 1]
		if z <= float(b[0]):
			var t: float = (z - float(a[0])) / (float(b[0]) - float(a[0]))
			var p: Array = sections[maxi(i - 1, 0)]
			var q: Array = sections[mini(i + 2, last)]
			var out: Array = []
			for k in range(1, 4):
				out.append(cubic_interpolate(float(a[k]), float(b[k]), float(p[k]), float(q[k]), t))
			return out
	return [sections[last][1], sections[last][2], sections[last][3]]


## A smooth hull through the profile `sections` ([z, w, h, y] rows).
static func loft(sections: Array, steps: int = 6, n: int = 24, power: float = 2.6) -> ArrayMesh:
	var rings: Array = []
	var last: int = sections.size() - 1
	for i in last:
		for s in steps:
			var z: float = lerpf(float(sections[i][0]), float(sections[i + 1][0]), float(s) / float(steps))
			var p := profile_at(sections, z)
			rings.append(ring(maxf(p[0], 0.001), maxf(p[1], 0.001), p[2], z, n, power))
	var e: Array = sections[last]
	rings.append(ring(maxf(e[1], 0.001), maxf(e[2], 0.001), e[3], e[0], n, power))
	return skin(rings)


## Half-thickness of the wing section at chord position u (0 = leading edge).
static func airfoil(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 2.1 * sqrt(u) * pow(1.0 - u, 0.9)


## A tapered wing with an aerofoil section. The root's leading edge is at the
## origin; the span runs along X (towards `side`), the chord along +Z.
## `tip_back` is how far the tip's leading edge sits behind the root's.
static func wing(side: float, span: float, root_chord: float, tip_chord: float, tip_back: float,
		ratio: float = 0.07, stations: int = 8, m: int = 9) -> ArrayMesh:
	var rings: Array = []
	for i in stations + 2:
		var s: float = minf(1.0, float(i) / float(stations))
		var chord: float = lerpf(root_chord, tip_chord, s)
		var le: float = tip_back * s
		var x: float = span * s
		if i == stations + 1:
			# Rounded tip.
			x = span + tip_chord * 0.12
			le += chord * 0.2
			chord *= 0.55
		var r := PackedVector3Array()
		for k in m + 1:
			var u := 0.5 - 0.5 * cos(PI * float(k) / float(m))
			r.append(Vector3(x * side, ratio * chord * airfoil(u), le + u * chord))
		for k in range(m - 1, 0, -1):
			var u := 0.5 - 0.5 * cos(PI * float(k) / float(m))
			r.append(Vector3(x * side, -ratio * chord * airfoil(u) * 0.7, le + u * chord))
		rings.append(r)
	return skin(rings)


## The toothed rim of a spur gear lying flat (axis Y), with one tooth pointing
## along +X. Pitch radius is module * teeth / 2. Hub and spokes are separate.
static func gear(teeth: int, module: float, thick: float, rim: float) -> ArrayMesh:
	var pitch_r := module * float(teeth) * 0.5
	var out_r := pitch_r + module
	var root_r := pitch_r - 1.25 * module
	var in_r := root_r - rim
	var step := TAU / float(teeth)
	var angles := PackedFloat32Array()
	var radii := PackedFloat32Array()
	for k in teeth:
		for pair: Array in [[out_r, -0.16], [out_r, 0.16], [root_r, 0.3], [root_r, 0.7]]:
			radii.append(pair[0])
			angles.append((float(k) + float(pair[1])) * step)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n := angles.size()
	var up := Vector3(0, thick * 0.5, 0)
	for i in n:
		var j := (i + 1) % n
		var d0 := Vector3(cos(angles[i]), 0, sin(angles[i]))
		var d1 := Vector3(cos(angles[j]), 0, sin(angles[j]))
		var o0 := d0 * radii[i]
		var o1 := d1 * radii[j]
		var i0 := d0 * in_r
		var i1 := d1 * in_r
		var radial := d0 + d1
		_quad(st, o0 + up, o1 + up, i1 + up, i0 + up, Vector3.UP)
		_quad(st, o0 - up, o1 - up, i1 - up, i0 - up, Vector3.DOWN)
		_quad(st, o0 + up, o1 + up, o1 - up, o0 - up, radial)
		_quad(st, i0 + up, i1 + up, i1 - up, i0 - up, -radial)
	return _finish(st)


## Inner radius of the rim made by gear() with the same numbers.
static func gear_inner(teeth: int, module: float, rim: float) -> float:
	return module * float(teeth) * 0.5 - 1.25 * module - rim


## A round tube bent smoothly through `points`.
static func tube(points: PackedVector3Array, radius: float, n: int = 10, steps: int = 6) -> ArrayMesh:
	var path := PackedVector3Array()
	var last := points.size() - 1
	for i in last:
		for s in steps:
			var t := float(s) / float(steps)
			path.append(points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], t))
	path.append(points[last])
	var rings: Array = []
	var side := Vector3.UP
	for i in path.size():
		var fwd: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if absf(fwd.dot(side)) > 0.95:
			side = Vector3.RIGHT
		# Carry the same sideways direction along the path, so the tube does
		# not twist.
		var u := (side - fwd * side.dot(fwd)).normalized()
		var v := fwd.cross(u).normalized()
		side = u
		var r := PackedVector3Array()
		for k in n:
			var a := TAU * float(k) / float(n)
			r.append(path[i] + (u * cos(a) + v * sin(a)) * radius)
		rings.append(r)
	return skin(rings)
