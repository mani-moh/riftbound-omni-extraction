class_name HqAssetKit
extends RefCounted
## High-Quality Procedural 3D Asset & PBR Material Generator for Riftbound: Omni-Extraction.
## Provides cached SurfaceTool/ArrayMesh generators:
##   - Beveled/chamfered sci-fi panels & blocks (with optional inset louver vents)
##   - Lathe/revolved profiles (thruster nozzles, fluted barrels, pillars, flasks, portal rings, helmets)
##   - Lofted/tapered armor & limb segments (cuirasses, pauldrons, limbs, blades, ergonomic grips, sculpted clouds)
## Plus fast PackedByteArray procedural PBR texture bundles (Albedo, Normal, Roughness, Metallic, Emission)
## and specialized shaders (holographic reticle, glowing visor, soft volumetric-feel cloud banks).

const HOLO_RETICLE_SHADER: Shader = preload("res://shaders/holo_reticle.gdshader")
const VISOR_GLOW_SHADER: Shader = preload("res://shaders/visor_glow.gdshader")
const CLOUD_BANK_SHADER: Shader = preload("res://shaders/cloud_bank.gdshader")

static var _mesh_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


# =============================================================================
# 1. GEOMETRY HELPERS (guaranteed outward CW winding for Godot 4)
# =============================================================================

static func _emit_tri(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3,
	n0: Vector3, n1: Vector3, n2: Vector3,
	u0: Vector2, u1: Vector2, u2: Vector2,
	outward_hint: Vector3
) -> void:
	# Godot front-face normal is (p2 - p0).cross(p1 - p0)
	var geo_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if geo_n.dot(outward_hint) < 0.0:
		st.set_normal(n0); st.set_uv(u0); st.add_vertex(p0)
		st.set_normal(n2); st.set_uv(u2); st.add_vertex(p2)
		st.set_normal(n1); st.set_uv(u1); st.add_vertex(p1)
	else:
		st.set_normal(n0); st.set_uv(u0); st.add_vertex(p0)
		st.set_normal(n1); st.set_uv(u1); st.add_vertex(p1)
		st.set_normal(n2); st.set_uv(u2); st.add_vertex(p2)


static func _emit_quad_flat(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	outward_hint: Vector3,
	uv_scale: float = 1.0
) -> void:
	var n: Vector3 = outward_hint.normalized()
	var u_len: float = p0.distance_to(p1) * uv_scale
	var v_len: float = p0.distance_to(p3) * uv_scale
	var u0: Vector2 = Vector2(0.0, 0.0)
	var u1: Vector2 = Vector2(u_len, 0.0)
	var u2: Vector2 = Vector2(u_len, v_len)
	var u3: Vector2 = Vector2(0.0, v_len)
	_emit_tri(st, p0, p1, p2, n, n, n, u0, u1, u2, n)
	_emit_tri(st, p0, p2, p3, n, n, n, u0, u2, u3, n)


# =============================================================================
# 2. BEVELED / CHAMFERED SCI-FI PANELS & BLOCKS
# =============================================================================

static func make_beveled_box(size: Vector3, bevel: float = -1.0, inset_vents: bool = false) -> ArrayMesh:
	var sx: float = maxf(0.004, size.x)
	var sy: float = maxf(0.004, size.y)
	var sz: float = maxf(0.004, size.z)
	var min_dim: float = minf(sx, minf(sy, sz))
	var b: float = clampf(min_dim * 0.14 if bevel < 0.0 else bevel, 0.001, min_dim * 0.34)
	var key: String = "bbox_%d_%d_%d_%d_%d" % [
		int(round(sx * 200.0)), int(round(sy * 200.0)), int(round(sz * 200.0)),
		int(round(b * 400.0)), 1 if inset_vents else 0
	]
	if _mesh_cache.has(key):
		return _mesh_cache[key]

	var hx: float = sx * 0.5
	var hy: float = sy * 0.5
	var hz: float = sz * 0.5
	var ix: float = maxf(0.0005, hx - b)
	var iy: float = maxf(0.0005, hy - b)
	var iz: float = maxf(0.0005, hz - b)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 6 main flat faces (inset by bevel b)
	# +Y top
	_emit_quad_flat(st, Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector3(-ix, hy, iz), Vector3.UP)
	# -Y bottom
	_emit_quad_flat(st, Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(ix, -hy, -iz), Vector3(-ix, -hy, -iz), Vector3.DOWN)
	# +Z front
	_emit_quad_flat(st, Vector3(-ix, iy, hz), Vector3(ix, iy, hz), Vector3(ix, -iy, hz), Vector3(-ix, -iy, hz), Vector3.BACK)
	# -Z back
	_emit_quad_flat(st, Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), Vector3(-ix, -iy, -hz), Vector3(ix, -iy, -hz), Vector3.FORWARD)
	# +X right
	_emit_quad_flat(st, Vector3(hx, iy, iz), Vector3(hx, iy, -iz), Vector3(hx, -iy, -iz), Vector3(hx, -iy, iz), Vector3.RIGHT)
	# -X left
	_emit_quad_flat(st, Vector3(-hx, iy, -iz), Vector3(-hx, iy, iz), Vector3(-hx, -iy, iz), Vector3(-hx, -iy, -iz), Vector3.LEFT)

	# 12 chamfered edge strips
	# Top 4 edges
	_emit_quad_flat(st, Vector3(-ix, hy, iz), Vector3(ix, hy, iz), Vector3(ix, iy, hz), Vector3(-ix, iy, hz), Vector3(0.0, 1.0, 1.0))
	_emit_quad_flat(st, Vector3(ix, hy, -iz), Vector3(-ix, hy, -iz), Vector3(-ix, iy, -hz), Vector3(ix, iy, -hz), Vector3(0.0, 1.0, -1.0))
	_emit_quad_flat(st, Vector3(ix, hy, iz), Vector3(ix, hy, -iz), Vector3(hx, iy, -iz), Vector3(hx, iy, iz), Vector3(1.0, 1.0, 0.0))
	_emit_quad_flat(st, Vector3(-ix, hy, -iz), Vector3(-ix, hy, iz), Vector3(-hx, iy, iz), Vector3(-hx, iy, -iz), Vector3(-1.0, 1.0, 0.0))

	# Bottom 4 edges
	_emit_quad_flat(st, Vector3(-ix, -iy, hz), Vector3(ix, -iy, hz), Vector3(ix, -hy, iz), Vector3(-ix, -hy, iz), Vector3(0.0, -1.0, 1.0))
	_emit_quad_flat(st, Vector3(ix, -iy, -hz), Vector3(-ix, -iy, -hz), Vector3(-ix, -hy, -iz), Vector3(ix, -hy, -iz), Vector3(0.0, -1.0, -1.0))
	_emit_quad_flat(st, Vector3(hx, -iy, iz), Vector3(hx, -iy, -iz), Vector3(ix, -hy, -iz), Vector3(ix, -hy, iz), Vector3(1.0, -1.0, 0.0))
	_emit_quad_flat(st, Vector3(-hx, -iy, -iz), Vector3(-hx, -iy, iz), Vector3(-ix, -hy, iz), Vector3(-ix, -hy, -iz), Vector3(-1.0, -1.0, 0.0))

	# 4 Vertical corner edges
	_emit_quad_flat(st, Vector3(ix, iy, hz), Vector3(hx, iy, iz), Vector3(hx, -iy, iz), Vector3(ix, -iy, hz), Vector3(1.0, 0.0, 1.0))
	_emit_quad_flat(st, Vector3(hx, iy, -iz), Vector3(ix, iy, -hz), Vector3(ix, -iy, -hz), Vector3(hx, -iy, -iz), Vector3(1.0, 0.0, -1.0))
	_emit_quad_flat(st, Vector3(-ix, iy, -hz), Vector3(-hx, iy, -iz), Vector3(-hx, -iy, -iz), Vector3(-ix, -iy, -hz), Vector3(-1.0, 0.0, -1.0))
	_emit_quad_flat(st, Vector3(-hx, iy, iz), Vector3(-ix, iy, hz), Vector3(-ix, -iy, hz), Vector3(-hx, -iy, iz), Vector3(-1.0, 0.0, 1.0))

	# 8 Corner bevel triangles
	for sxs: float in [-1.0, 1.0]:
		for sys: float in [-1.0, 1.0]:
			for szs: float in [-1.0, 1.0]:
				var cn: Vector3 = Vector3(sxs, sys, szs).normalized()
				var px: Vector3 = Vector3(sxs * hx, sys * iy, szs * iz)
				var py: Vector3 = Vector3(sxs * ix, sys * hy, szs * iz)
				var pz: Vector3 = Vector3(sxs * ix, sys * iy, szs * hz)
				_emit_tri(st, px, py, pz, cn, cn, cn, Vector2(0, 0), Vector2(0.15, 0), Vector2(0, 0.15), cn)

	# Optional sculpted side louver ribs / vent ridges for sci-fi receivers & machinery
	if inset_vents and sz > 0.08 and sy > 0.03:
		var vent_count: int = clampi(int(round(sz / maxf(0.06, sy * 0.75))), 2, 5)
		var rib_depth: float = minf(b * 0.65, sx * 0.06)
		var rib_h: float = iy * 0.55
		var span: float = iz * 1.45
		for vi: int in range(vent_count):
			var frac: float = (float(vi) + 0.5) / float(vent_count) - 0.5
			var zc: float = frac * span
			var zw: float = (span / float(vent_count)) * 0.28
			for side: float in [-1.0, 1.0]:
				var x_in: float = side * hx
				var x_out: float = side * (hx + rib_depth)
				var n_side: Vector3 = Vector3(side, 0.0, 0.0)
				_emit_quad_flat(
					st,
					Vector3(x_out, rib_h, zc - zw),
					Vector3(x_out, rib_h, zc + zw),
					Vector3(x_out, -rib_h, zc + zw),
					Vector3(x_out, -rib_h, zc - zw),
					n_side
				)
				_emit_quad_flat(
					st,
					Vector3(x_in, rib_h, zc - zw),
					Vector3(x_in, rib_h, zc + zw),
					Vector3(x_out, rib_h, zc + zw),
					Vector3(x_out, rib_h, zc - zw),
					Vector3.UP
				)
				_emit_quad_flat(
					st,
					Vector3(x_out, -rib_h, zc - zw),
					Vector3(x_out, -rib_h, zc + zw),
					Vector3(x_in, -rib_h, zc + zw),
					Vector3(x_in, -rib_h, zc - zw),
					Vector3.DOWN
				)

	st.index()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


# =============================================================================
# 3. LATHE / REVOLVED PROFILES (Nozzles, Barrels, Pillars, Flasks, Rings, Helmets)
# =============================================================================

static func make_lathe_mesh(profile: PackedVector2Array, segs: int = 16, smooth: bool = true, close_caps: bool = true) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_pts: int = profile.size()
	if n_pts < 2 or segs < 3:
		return st.commit()

	# Precompute vertical profile normals
	var prof_n: Array[Vector2] = []
	prof_n.resize(n_pts)
	for i: int in range(n_pts):
		var p_prev: Vector2 = profile[maxi(0, i - 1)]
		var p_next: Vector2 = profile[mini(n_pts - 1, i + 1)]
		var d: Vector2 = p_next - p_prev
		# Outward normal in (r, y) plane: (dy, -dr)
		var rn: Vector2 = Vector2(d.y, -d.x)
		if rn.length_squared() < 1e-6:
			rn = Vector2(1.0, 0.0)
		prof_n[i] = rn.normalized()

	for i: int in range(n_pts - 1):
		var r0: float = profile[i].x
		var y0: float = profile[i].y
		var r1: float = profile[i + 1].x
		var y1: float = profile[i + 1].y
		var v0: float = float(i) / float(n_pts - 1)
		var v1: float = float(i + 1) / float(n_pts - 1)
		var seg_d: Vector2 = profile[i + 1] - profile[i]
		var flat_rn: Vector2 = Vector2(seg_d.y, -seg_d.x).normalized()

		for s: int in range(segs):
			var a0: float = float(s) * TAU / float(segs)
			var a1: float = float(s + 1) * TAU / float(segs)
			var u0: float = float(s) / float(segs)
			var u1: float = float(s + 1) / float(segs)
			var c0: float = cos(a0); var s0: float = sin(a0)
			var c1: float = cos(a1); var s1: float = sin(a1)

			var p00: Vector3 = Vector3(c0 * r0, y0, s0 * r0)
			var p10: Vector3 = Vector3(c1 * r0, y0, s1 * r0)
			var p11: Vector3 = Vector3(c1 * r1, y1, s1 * r1)
			var p01: Vector3 = Vector3(c0 * r1, y1, s0 * r1)

			var mid_a: float = (a0 + a1) * 0.5
			var out_hint: Vector3 = Vector3(cos(mid_a) * flat_rn.x, flat_rn.y, sin(mid_a) * flat_rn.x).normalized()
			if out_hint.length_squared() < 0.01:
				out_hint = Vector3(cos(mid_a), 0.0, sin(mid_a))

			var n00: Vector3 = Vector3(c0 * prof_n[i].x, prof_n[i].y, s0 * prof_n[i].x).normalized() if smooth else out_hint
			var n10: Vector3 = Vector3(c1 * prof_n[i].x, prof_n[i].y, s1 * prof_n[i].x).normalized() if smooth else out_hint
			var n11: Vector3 = Vector3(c1 * prof_n[i + 1].x, prof_n[i + 1].y, s1 * prof_n[i + 1].x).normalized() if smooth else out_hint
			var n01: Vector3 = Vector3(c0 * prof_n[i + 1].x, prof_n[i + 1].y, s0 * prof_n[i + 1].x).normalized() if smooth else out_hint

			if r0 > 0.0002:
				_emit_tri(st, p00, p10, p11, n00, n10, n11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), out_hint)
			if r1 > 0.0002:
				_emit_tri(st, p00, p11, p01, n00, n11, n01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), out_hint)

	if close_caps:
		# Bottom cap
		var rb: float = profile[0].x
		var yb: float = profile[0].y
		if rb > 0.0005:
			var cb: Vector3 = Vector3(0.0, yb, 0.0)
			for s: int in range(segs):
				var a0: float = float(s) * TAU / float(segs)
				var a1: float = float(s + 1) * TAU / float(segs)
				var p0: Vector3 = Vector3(cos(a0) * rb, yb, sin(a0) * rb)
				var p1: Vector3 = Vector3(cos(a1) * rb, yb, sin(a1) * rb)
				_emit_tri(st, cb, p0, p1, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5), Vector3.DOWN)
		# Top cap
		var rt: float = profile[n_pts - 1].x
		var yt: float = profile[n_pts - 1].y
		if rt > 0.0005:
			var ct: Vector3 = Vector3(0.0, yt, 0.0)
			for s: int in range(segs):
				var a0: float = float(s) * TAU / float(segs)
				var a1: float = float(s + 1) * TAU / float(segs)
				var p0: Vector3 = Vector3(cos(a0) * rt, yt, sin(a0) * rt)
				var p1: Vector3 = Vector3(cos(a1) * rt, yt, sin(a1) * rt)
				_emit_tri(st, ct, p1, p0, Vector3.UP, Vector3.UP, Vector3.UP, Vector2(0.5, 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5), Vector3.UP)

	st.index()
	return st.commit()


static func make_barrel_mesh(length: float, radius: float, segs: int = 12) -> ArrayMesh:
	var key: String = "barrel_%d_%d_%d" % [int(round(length * 200.0)), int(round(radius * 500.0)), segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hl: float = length * 0.5
	var prof: PackedVector2Array = PackedVector2Array([
		Vector2(radius * 1.18, -hl),
		Vector2(radius * 1.24, -hl + length * 0.14),
		Vector2(radius * 1.0, -hl + length * 0.18),
		Vector2(radius * 0.94, -hl + length * 0.42),
		Vector2(radius * 1.12, -hl + length * 0.46),
		Vector2(radius * 1.12, -hl + length * 0.52),
		Vector2(radius * 0.88, -hl + length * 0.56),
		Vector2(radius * 0.85, hl - length * 0.16),
		Vector2(radius * 1.16, hl - length * 0.12),
		Vector2(radius * 1.18, hl - length * 0.03),
		Vector2(radius * 0.92, hl),
	])
	var mesh: ArrayMesh = make_lathe_mesh(prof, segs, true, true)
	_mesh_cache[key] = mesh
	return mesh


static func make_nozzle_mesh(radius: float, height: float, segs: int = 16) -> ArrayMesh:
	var key: String = "nozzle_%d_%d_%d" % [int(round(radius * 100.0)), int(round(height * 100.0)), segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hh: float = height * 0.5
	var prof: PackedVector2Array = PackedVector2Array([
		Vector2(radius * 1.08, -hh),
		Vector2(radius * 0.92, -hh + height * 0.25),
		Vector2(radius * 0.68, -hh + height * 0.55),
		Vector2(radius * 0.56, -hh + height * 0.72),
		Vector2(radius * 0.78, -hh + height * 0.86),
		Vector2(radius * 0.82, hh),
	])
	var mesh: ArrayMesh = make_lathe_mesh(prof, segs, true, true)
	_mesh_cache[key] = mesh
	return mesh


static func make_pillar_mesh(radius: float, height: float, segs: int = 12) -> ArrayMesh:
	var key: String = "pillar_%d_%d_%d" % [int(round(radius * 100.0)), int(round(height * 50.0)), segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hh: float = height * 0.5
	var prof: PackedVector2Array = PackedVector2Array([
		Vector2(radius * 1.24, -hh),
		Vector2(radius * 1.24, -hh + height * 0.08),
		Vector2(radius * 1.06, -hh + height * 0.13),
		Vector2(radius * 0.92, -hh + height * 0.20),
		Vector2(radius * 0.84, 0.0),
		Vector2(radius * 0.92, hh - height * 0.20),
		Vector2(radius * 1.08, hh - height * 0.12),
		Vector2(radius * 1.22, hh - height * 0.06),
		Vector2(radius * 1.18, hh),
	])
	var mesh: ArrayMesh = make_lathe_mesh(prof, segs, false, true)
	_mesh_cache[key] = mesh
	return mesh


static func make_flask_mesh(radius: float, height: float, segs: int = 14) -> ArrayMesh:
	var key: String = "flask_%d_%d_%d" % [int(round(radius * 200.0)), int(round(height * 200.0)), segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hh: float = height * 0.5
	var prof: PackedVector2Array = PackedVector2Array([
		Vector2(radius * 0.72, -hh),
		Vector2(radius * 1.0, -hh + height * 0.16),
		Vector2(radius * 0.96, -hh + height * 0.36),
		Vector2(radius * 0.54, -hh + height * 0.58),
		Vector2(radius * 0.34, -hh + height * 0.72),
		Vector2(radius * 0.34, hh - height * 0.08),
		Vector2(radius * 0.48, hh),
	])
	var mesh: ArrayMesh = make_lathe_mesh(prof, segs, true, true)
	_mesh_cache[key] = mesh
	return mesh


static func make_portal_ring_mesh(inner_r: float, outer_r: float, thickness: float = -1.0, segs: int = 28) -> ArrayMesh:
	var th: float = (outer_r - inner_r) * 1.15 if thickness < 0.0 else thickness
	var key: String = "pring_%d_%d_%d_%d" % [int(round(inner_r * 50.0)), int(round(outer_r * 50.0)), int(round(th * 50.0)), segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid_r: float = (inner_r + outer_r) * 0.5
	var half_w: float = maxf(0.01, (outer_r - inner_r) * 0.5)
	var half_t: float = maxf(0.01, th * 0.5)
	var bev_w: float = half_w * 0.45
	var bev_t: float = half_t * 0.45

	# Chamfered octagonal cross-section (r_offset, y_offset)
	var cross: PackedVector2Array = PackedVector2Array([
		Vector2(half_w, half_t - bev_t),
		Vector2(half_w - bev_w, half_t),
		Vector2(-half_w + bev_w, half_t),
		Vector2(-half_w, half_t - bev_t),
		Vector2(-half_w, -half_t + bev_t),
		Vector2(-half_w + bev_w, -half_t),
		Vector2(half_w - bev_w, -half_t),
		Vector2(half_w, -half_t + bev_t),
	])
	var cn: int = cross.size()
	for s: int in range(segs):
		var a0: float = float(s) * TAU / float(segs)
		var a1: float = float(s + 1) * TAU / float(segs)
		var c0: float = cos(a0); var s0: float = sin(a0)
		var c1: float = cos(a1); var s1: float = sin(a1)
		var ca: float = cos((a0 + a1) * 0.5); var sa: float = sin((a0 + a1) * 0.5)
		for ci: int in range(cn):
			var p_a: Vector2 = cross[ci]
			var p_b: Vector2 = cross[(ci + 1) % cn]
			var ra: float = mid_r + p_a.x
			var rb: float = mid_r + p_b.x
			var v00: Vector3 = Vector3(c0 * ra, p_a.y, s0 * ra)
			var v10: Vector3 = Vector3(c1 * ra, p_a.y, s1 * ra)
			var v11: Vector3 = Vector3(c1 * rb, p_b.y, s1 * rb)
			var v01: Vector3 = Vector3(c0 * rb, p_b.y, s0 * rb)
			var edge_2d: Vector2 = p_b - p_a
			var out_2d: Vector2 = Vector2(edge_2d.y, -edge_2d.x).normalized()
			var hint: Vector3 = Vector3(ca * out_2d.x, out_2d.y, sa * out_2d.x).normalized()
			_emit_quad_flat(st, v00, v10, v11, v01, hint)

	st.index()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


# =============================================================================
# 4. LOFTED / TAPERED ARMOR, LIMB, BLADE, GRIP & CLOUD GENERATORS
# =============================================================================

static func make_lofted_segment(sections: Array[Dictionary], segs: int = 10, smooth: bool = true) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_sec: int = sections.size()
	if n_sec < 2 or segs < 3:
		return st.commit()

	var rings: Array[Array] = []
	for i: int in range(n_sec):
		var sec: Dictionary = sections[i]
		var y: float = float(sec.get("y", 0.0))
		var rx: float = float(sec.get("rx", 0.2))
		var rz: float = float(sec.get("rz", rx))
		var z_off: float = float(sec.get("z_off", 0.0))
		var pinch: float = float(sec.get("pinch", 0.0))
		var ring: Array[Vector3] = []
		for s: int in range(segs):
			var a: float = float(s) * TAU / float(segs)
			var ca: float = cos(a)
			var sa: float = sin(a)
			# Optional front-ridge angular facet pinch for sci-fi armor silhouette
			var ridge: float = 1.0 + pinch * maxf(0.0, sa) * 0.25
			ring.append(Vector3(ca * rx, y, sa * rz * ridge + z_off))
		rings.append(ring)

	for i: int in range(n_sec - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var v0: float = float(i) / float(n_sec - 1)
		var v1: float = float(i + 1) / float(n_sec - 1)
		var c0_y: float = float(sections[i].get("y", 0.0))
		var c1_y: float = float(sections[i + 1].get("y", 0.0))
		var z0: float = float(sections[i].get("z_off", 0.0))
		var z1: float = float(sections[i + 1].get("z_off", 0.0))

		for s: int in range(segs):
			var sn: int = (s + 1) % segs
			var p00: Vector3 = r0[s]
			var p10: Vector3 = r0[sn]
			var p11: Vector3 = r1[sn]
			var p01: Vector3 = r1[s]
			var center_mid: Vector3 = Vector3(0.0, (c0_y + c1_y) * 0.5, (z0 + z1) * 0.5)
			var quad_mid: Vector3 = (p00 + p10 + p11 + p01) * 0.25
			var out_hint: Vector3 = (quad_mid - center_mid).normalized()
			if out_hint.length_squared() < 0.01:
				out_hint = Vector3.FORWARD

			var n00: Vector3 = (p00 - Vector3(0.0, c0_y, z0)).normalized() if smooth else out_hint
			var n10: Vector3 = (p10 - Vector3(0.0, c0_y, z0)).normalized() if smooth else out_hint
			var n11: Vector3 = (p11 - Vector3(0.0, c1_y, z1)).normalized() if smooth else out_hint
			var n01: Vector3 = (p01 - Vector3(0.0, c1_y, z1)).normalized() if smooth else out_hint
			var u0: float = float(s) / float(segs)
			var u1: float = float(s + 1) / float(segs)

			_emit_tri(st, p00, p10, p11, n00, n10, n11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), out_hint)
			_emit_tri(st, p00, p11, p01, n00, n11, n01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), out_hint)

	# Close bottom & top caps
	var bot_c: Vector3 = Vector3(0.0, float(sections[0].get("y", 0.0)), float(sections[0].get("z_off", 0.0)))
	var top_c: Vector3 = Vector3(0.0, float(sections[n_sec - 1].get("y", 0.0)), float(sections[n_sec - 1].get("z_off", 0.0)))
	for s: int in range(segs):
		var sn: int = (s + 1) % segs
		_emit_tri(st, bot_c, rings[0][s], rings[0][sn], Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0), Vector3.DOWN)
		_emit_tri(st, top_c, rings[n_sec - 1][sn], rings[n_sec - 1][s], Vector3.UP, Vector3.UP, Vector3.UP, Vector2(0.5, 0.5), Vector2(1, 0), Vector2(0, 0), Vector3.UP)

	st.index()
	return st.commit()


static func make_armor_limb(length: float, top_r: float, mid_r: float, bot_r: float, segs: int = 10) -> ArrayMesh:
	var key: String = "limb_%d_%d_%d_%d_%d" % [
		int(round(length * 100.0)), int(round(top_r * 200.0)),
		int(round(mid_r * 200.0)), int(round(bot_r * 200.0)), segs
	]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hl: float = length * 0.5
	var secs: Array[Dictionary] = [
		{"y": -hl, "rx": bot_r * 0.88, "rz": bot_r * 0.95, "z_off": 0.0, "pinch": 0.2},
		{"y": -hl * 0.65, "rx": bot_r * 1.12, "rz": bot_r * 1.18, "z_off": bot_r * 0.12, "pinch": 0.6},
		{"y": 0.0, "rx": mid_r, "rz": mid_r * 1.08, "z_off": mid_r * 0.08, "pinch": 0.7},
		{"y": hl * 0.65, "rx": top_r * 1.06, "rz": top_r * 1.12, "z_off": 0.0, "pinch": 0.4},
		{"y": hl, "rx": top_r * 0.9, "rz": top_r * 0.92, "z_off": 0.0, "pinch": 0.1},
	]
	var mesh: ArrayMesh = make_lofted_segment(secs, segs, false)
	_mesh_cache[key] = mesh
	return mesh


static func make_torso_cuirass(size: Vector3) -> ArrayMesh:
	var key: String = "cuirass_%d_%d_%d" % [int(round(size.x * 100.0)), int(round(size.y * 100.0)), int(round(size.z * 100.0))]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var secs: Array[Dictionary] = [
		{"y": -hy, "rx": hx * 0.72, "rz": hz * 0.78, "z_off": 0.0, "pinch": 0.2},
		{"y": -hy * 0.35, "rx": hx * 0.84, "rz": hz * 0.88, "z_off": hz * 0.05, "pinch": 0.45},
		{"y": hy * 0.30, "rx": hx * 1.08, "rz": hz * 1.06, "z_off": hz * 0.08, "pinch": 0.65},
		{"y": hy * 0.82, "rx": hx * 0.96, "rz": hz * 0.92, "z_off": 0.0, "pinch": 0.3},
		{"y": hy, "rx": hx * 0.62, "rz": hz * 0.65, "z_off": 0.0, "pinch": 0.1},
	]
	var mesh: ArrayMesh = make_lofted_segment(secs, 8, false)
	_mesh_cache[key] = mesh
	return mesh


static func make_pauldron_mesh(size: Vector3) -> ArrayMesh:
	var key: String = "pauldron_%d_%d_%d" % [int(round(size.x * 100.0)), int(round(size.y * 100.0)), int(round(size.z * 100.0))]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var secs: Array[Dictionary] = [
		{"y": -hy, "rx": hx * 1.12, "rz": hz * 1.08, "z_off": 0.0, "pinch": 0.35},
		{"y": -hy * 0.15, "rx": hx * 1.02, "rz": hz * 1.04, "z_off": 0.0, "pinch": 0.4},
		{"y": hy * 0.55, "rx": hx * 0.82, "rz": hz * 0.86, "z_off": 0.0, "pinch": 0.25},
		{"y": hy, "rx": hx * 0.44, "rz": hz * 0.52, "z_off": 0.0, "pinch": 0.1},
	]
	var mesh: ArrayMesh = make_lofted_segment(secs, 8, false)
	_mesh_cache[key] = mesh
	return mesh


static func make_helmet_mesh(radius: float = 0.22) -> ArrayMesh:
	var key: String = "helmet_%d" % int(round(radius * 200.0))
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var secs: Array[Dictionary] = [
		{"y": -radius * 0.88, "rx": radius * 0.68, "rz": radius * 0.76, "z_off": radius * 0.12, "pinch": 0.55},
		{"y": -radius * 0.32, "rx": radius * 0.92, "rz": radius * 1.02, "z_off": radius * 0.08, "pinch": 0.5},
		{"y": radius * 0.22, "rx": radius * 1.0, "rz": radius * 1.08, "z_off": 0.0, "pinch": 0.35},
		{"y": radius * 0.72, "rx": radius * 0.82, "rz": radius * 0.90, "z_off": -radius * 0.04, "pinch": 0.2},
		{"y": radius * 0.98, "rx": radius * 0.34, "rz": radius * 0.44, "z_off": -radius * 0.06, "pinch": 0.1},
	]
	var mesh: ArrayMesh = make_lofted_segment(secs, 12, true)
	_mesh_cache[key] = mesh
	return mesh


static func make_grip_mesh(size: Vector3) -> ArrayMesh:
	var key: String = "grip_%d_%d_%d" % [int(round(size.x * 300.0)), int(round(size.y * 300.0)), int(round(size.z * 300.0))]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var secs: Array[Dictionary] = [
		{"y": -hy, "rx": hx * 1.15, "rz": hz * 1.18, "z_off": hz * 0.08, "pinch": 0.2},
		{"y": -hy * 0.5, "rx": hx * 0.92, "rz": hz * 0.95, "z_off": 0.0, "pinch": 0.35},
		{"y": 0.0, "rx": hx * 1.02, "rz": hz * 1.08, "z_off": -hz * 0.06, "pinch": 0.4},
		{"y": hy * 0.6, "rx": hx * 0.88, "rz": hz * 0.92, "z_off": 0.0, "pinch": 0.25},
		{"y": hy, "rx": hx * 1.05, "rz": hz * 1.10, "z_off": 0.0, "pinch": 0.1},
	]
	var mesh: ArrayMesh = make_lofted_segment(secs, 8, true)
	_mesh_cache[key] = mesh
	return mesh


static func make_blade_mesh(length: float, width: float, thickness: float) -> ArrayMesh:
	var key: String = "blade_%d_%d_%d" % [int(round(length * 200.0)), int(round(width * 300.0)), int(round(thickness * 400.0))]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var hl: float = length * 0.5
	var hw: float = width * 0.5
	var ht: float = thickness * 0.5
	var secs: Array[Dictionary] = [
		{"y": -hl, "rx": ht, "rz": hw, "z_off": 0.0, "pinch": 0.8},
		{"y": 0.0, "rx": ht * 0.95, "rz": hw * 0.92, "z_off": 0.0, "pinch": 0.9},
		{"y": hl * 0.72, "rx": ht * 0.75, "rz": hw * 0.72, "z_off": -hw * 0.12, "pinch": 1.0},
		{"y": hl, "rx": ht * 0.12, "rz": hw * 0.10, "z_off": -hw * 0.35, "pinch": 1.0},
	]
	var mesh: ArrayMesh = make_lofted_segment(secs, 4, false)
	_mesh_cache[key] = mesh
	return mesh


static func make_sculpted_cloud_mesh(variant_id: int, base_radius: float = 12.0) -> ArrayMesh:
	var key: String = "cloud_%d_%d" % [variant_id % 4, int(round(base_radius * 10.0))]
	if _mesh_cache.has(key):
		return _mesh_cache[key]

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lat_steps: int = 10
	var lon_steps: int = 18
	var phase_a: float = float(variant_id % 4) * 1.45
	var phase_b: float = float((variant_id * 3) % 7) * 0.92

	# Multi-lobe organic cloud displacement on a flattened ellipsoid
	var grid: Array[Array] = []
	for la: int in range(lat_steps + 1):
		var v: float = float(la) / float(lat_steps)
		var theta: float = v * PI # 0 = top pole, PI = bottom pole
		var sin_t: float = sin(theta)
		var cos_t: float = cos(theta)
		var row: Array[Vector3] = []
		for lo: int in range(lon_steps + 1):
			var u: float = float(lo) / float(lon_steps)
			var phi: float = u * TAU
			var dir: Vector3 = Vector3(sin_t * cos(phi), cos_t, sin_t * sin(phi))
			# Flatten bottom, stretch horizontally, billow top into organic lobes
			var lobe1: float = 0.24 * sin(dir.x * 2.8 + phase_a) * cos(dir.z * 2.4 + phase_b)
			var lobe2: float = 0.14 * sin(dir.x * 5.2 - dir.z * 4.1 + phase_b)
			var top_puff: float = maxf(0.0, dir.y) * (0.28 + 0.18 * sin(phi * 3.0 + phase_a))
			var disp: float = 1.0 + lobe1 + lobe2 + top_puff
			var px: float = dir.x * base_radius * 1.65 * disp
			var pz: float = dir.z * base_radius * 1.05 * disp
			var py: float = dir.y * base_radius * (0.58 if dir.y >= 0.0 else 0.24) * disp
			row.append(Vector3(px, py, pz))
		grid.append(row)

	for la: int in range(lat_steps):
		for lo: int in range(lon_steps):
			var p00: Vector3 = grid[la][lo]
			var p10: Vector3 = grid[la][lo + 1]
			var p11: Vector3 = grid[la + 1][lo + 1]
			var p01: Vector3 = grid[la + 1][lo]
			var mid: Vector3 = (p00 + p10 + p11 + p01) * 0.25
			var out_hint: Vector3 = mid.normalized()
			var n00: Vector3 = p00.normalized()
			var n10: Vector3 = p10.normalized()
			var n11: Vector3 = p11.normalized()
			var n01: Vector3 = p01.normalized()
			var u0: float = float(lo) / float(lon_steps)
			var u1: float = float(lo + 1) / float(lon_steps)
			var v0: float = float(la) / float(lat_steps)
			var v1: float = float(la + 1) / float(lat_steps)
			if la > 0:
				_emit_tri(st, p00, p10, p11, n00, n10, n11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), out_hint)
			if la < lat_steps - 1:
				_emit_tri(st, p00, p11, p01, n00, n11, n01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), out_hint)

	st.index()
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


# =============================================================================
# 5. LAYERED PROCEDURAL PBR TEXTURE GENERATORS (Albedo, Normal, Roughness, Metal, Emission)
# =============================================================================

static func _hash2d(x: int, y: int) -> float:
	var h: int = (x * 73856093 ^ y * 19349663 ^ ((x + y) * 83492791)) & 0xFFFF
	return float(h) / 65535.0


static func get_pbr_bundle(preset: String) -> Dictionary:
	if _tex_cache.has(preset):
		return _tex_cache[preset]

	var sz: int = 192 if preset in ["hull_panel", "deck_plate", "circuit_vein"] else 128
	var count: int = sz * sz
	var alb_bytes: PackedByteArray = PackedByteArray()
	var rgh_bytes: PackedByteArray = PackedByteArray()
	var met_bytes: PackedByteArray = PackedByteArray()
	var em_bytes: PackedByteArray = PackedByteArray()
	var hgt: PackedFloat32Array = PackedFloat32Array()
	alb_bytes.resize(count * 4)
	rgh_bytes.resize(count * 4)
	met_bytes.resize(count * 4)
	hgt.resize(count)

	var has_emission: bool = (preset == "circuit_vein")
	if has_emission:
		em_bytes.resize(count * 4)

	var rough_base: float = 0.42
	var metal_base: float = 0.45
	var normal_strength: float = 2.6

	match preset:
		"deck_plate":
			rough_base = 0.36; metal_base = 0.54; normal_strength = 3.4
		"hull_panel":
			rough_base = 0.28; metal_base = 0.62; normal_strength = 2.6
		"brushed_metal":
			rough_base = 0.24; metal_base = 0.78; normal_strength = 1.8
		"carbon_weave":
			rough_base = 0.30; metal_base = 0.42; normal_strength = 3.2
		"circuit_vein":
			rough_base = 0.26; metal_base = 0.68; normal_strength = 2.8
		"biome_rock":
			rough_base = 0.88; metal_base = 0.08; normal_strength = 3.6
		"biome_bark":
			rough_base = 0.80; metal_base = 0.04; normal_strength = 3.5
		"biome_sand":
			rough_base = 0.84; metal_base = 0.04; normal_strength = 2.4
		"biome_ice":
			rough_base = 0.22; metal_base = 0.16; normal_strength = 2.8
		_:
			rough_base = 0.76; metal_base = 0.10; normal_strength = 2.4

	for y: int in range(sz):
		var fy: float = float(y) / float(sz)
		for x: int in range(sz):
			var fx: float = float(x) / float(sz)
			var idx: int = y * sz + x
			var bidx: int = idx * 4
			var rnd: float = _hash2d(x, y) - 0.5

			var a_val: float = 0.92
			var r_val: float = 0.78
			var m_val: float = 0.85
			var z_val: float = 0.50
			var e_val: float = 0.0

			match preset:
				"deck_plate":
					var half_s: int = sz / 2
					var lx: int = x % half_s
					var ly: int = y % half_s
					var tx: int = x / half_s
					var ty: int = y / half_s
					var pvar: float = 0.95 if ((tx + ty) % 2 == 0) else 1.04
					var edge_d: int = mini(mini(lx, half_s - 1 - lx), mini(ly, half_s - 1 - ly))
					var seam: float = 1.0 if edge_d <= 2 else 0.0
					var bevel: float = (1.0 - float(edge_d - 2) / 4.0) if (edge_d > 2 and edge_d <= 6) else 0.0
					# Tread diamond pattern inside deck tile
					var tread: float = 0.0
					if edge_d > 10 and edge_d < half_s - 10:
						var dx_t: int = (lx + ly) % 16
						var dy_t: int = (lx - ly + sz) % 16
						if dx_t < 3 and dy_t < 6:
							tread = 0.42
					# Corner bolts
					var rivet: float = 0.0
					for rx: int in [10, half_s - 11]:
						for ry: int in [10, half_s - 11]:
							var d2: float = float((lx - rx) * (lx - rx) + (ly - ry) * (ly - ry))
							if d2 <= 9.0:
								rivet = 1.0
					var grime: float = 0.08 * (1.0 - clampf(float(edge_d) / 14.0, 0.0, 1.0))
					a_val = clampf(pvar * (0.93 + rnd * 0.04) - seam * 0.34 - grime + bevel * 0.07 + tread * 0.05 - rivet * 0.14, 0.42, 1.0)
					r_val = clampf(0.72 + seam * 0.28 + grime * 1.4 - bevel * 0.14 - tread * 0.10 + rnd * 0.06, 0.45, 1.0)
					m_val = clampf(0.92 - seam * 0.55 - grime * 1.2 + bevel * 0.08, 0.2, 1.0)
					z_val = 0.50 - seam * 0.44 + bevel * 0.10 + tread * 0.14 + rivet * 0.18 + rnd * 0.02

				"hull_panel":
					var h_band: int = sz / 3
					var w_band: int = sz / 2
					var ly: int = y % h_band
					var lx: int = x % w_band
					var pvar: float = 0.96 if ((y / h_band) % 2 == 0) else 1.04
					var seam: float = 0.0
					var bevel: float = 0.0
					if ly <= 1 or ly >= h_band - 2:
						seam = 0.92
					elif ly <= 3 or ly >= h_band - 4:
						bevel = 0.72
					if lx <= 1 and ly > 4 and ly < h_band - 5:
						seam = maxf(seam, 0.78)
					elif lx <= 3 and ly > 4 and ly < h_band - 5:
						bevel = maxf(bevel, 0.5)
					# Micro rivets along top/bottom seam edges
					var rivet: float = 0.0
					if (ly == 6 or ly == h_band - 7) and (lx % 18 == 9):
						rivet = 0.85
					var brushed: float = sin(fx * TAU * 8.0 + float(y % 5) * 0.4) * 0.018
					var grime: float = 0.06 * exp(-float(mini(ly, h_band - 1 - ly)) * 0.22)
					a_val = clampf(pvar * (0.94 + brushed + rnd * 0.03) - seam * 0.30 - grime + bevel * 0.08 - rivet * 0.12, 0.46, 1.0)
					r_val = clampf(0.68 + seam * 0.30 + grime * 1.6 - bevel * 0.14 + rnd * 0.05, 0.42, 1.0)
					m_val = clampf(0.95 - seam * 0.50 - grime * 1.4, 0.25, 1.0)
					z_val = 0.50 - seam * 0.38 + bevel * 0.09 + rivet * 0.14 + brushed * 0.6

				"brushed_metal":
					var streak: float = sin(fy * TAU * 24.0 + rnd * 0.6) * 0.035 + sin(fy * TAU * 64.0) * 0.02
					var micro_s: float = sin(fx * TAU * 3.0 + fy * TAU * 12.0) * 0.015
					a_val = clampf(0.92 + streak + micro_s + rnd * 0.025, 0.68, 1.0)
					r_val = clampf(0.62 - streak * 2.2 + rnd * 0.06, 0.38, 0.92)
					m_val = clampf(0.96 - absf(rnd) * 0.08, 0.78, 1.0)
					z_val = 0.50 + streak * 1.4 + rnd * 0.02

				"carbon_weave":
					var cell: int = 8
					var cx: int = x % cell
					var cy: int = y % cell
					var diag: int = ((x / cell) + (y / cell)) % 2
					var weave: float = sin((float(cx) / float(cell)) * PI) if diag == 0 else sin((float(cy) / float(cell)) * PI)
					var shade: float = 0.76 + weave * 0.24
					a_val = clampf(shade + rnd * 0.025, 0.62, 1.0)
					r_val = clampf(0.84 - weave * 0.34 + rnd * 0.04, 0.40, 0.95)
					m_val = clampf(0.55 + weave * 0.35, 0.35, 0.95)
					z_val = 0.35 + weave * 0.32

				"circuit_vein":
					# Tech grid with glowing energy traces & solder nodes
					var gstep: int = 24
					var gx: int = x % gstep
					var gy: int = y % gstep
					var trace_h: bool = (gy == 4 or gy == 5) and ((x / gstep) % 2 == 0 or gx < 14)
					var trace_v: bool = (gx == 12 or gx == 13) and ((y / gstep) % 2 == 1 or gy < 16)
					var diag_t: bool = abs((gx - gy)) <= 1 and gx > 14 and gy > 14
					var node_d: float = float((gx - 12) * (gx - 12) + (gy - 5) * (gy - 5))
					var is_node: bool = node_d <= 9.0
					var is_trace: bool = trace_h or trace_v or diag_t or is_node
					e_val = 1.0 if is_node else (0.78 if is_trace else 0.0)
					a_val = clampf((0.98 if is_trace else 0.72) + rnd * 0.03, 0.55, 1.0)
					r_val = 0.32 if is_trace else clampf(0.76 + rnd * 0.06, 0.60, 0.92)
					m_val = 0.95 if is_trace else 0.65
					z_val = 0.68 if is_node else (0.60 if is_trace else 0.46 + rnd * 0.02)

				"biome_rock":
					var strata: float = sin(fy * TAU * 4.0 + sin(fx * TAU * 2.0) * 1.6) * 0.18
					var crag: float = sin(fx * TAU * 6.0 + fy * TAU * 5.0) * cos(fx * TAU * 4.0 - fy * TAU * 7.0) * 0.16
					var crack: float = 1.0 if absf(strata + crag) < 0.028 else 0.0
					a_val = clampf(0.84 + strata * 0.45 + crag * 0.4 - crack * 0.32 + rnd * 0.07, 0.42, 1.0)
					r_val = clampf(0.86 + crack * 0.12 - crag * 0.18 + rnd * 0.06, 0.62, 1.0)
					m_val = 0.12
					z_val = 0.50 + strata * 0.65 + crag * 0.75 - crack * 0.35 + rnd * 0.05

				"biome_bark":
					var furrow: float = sin(fx * TAU * 9.0 + sin(fy * TAU * 2.0) * 1.2) * 0.22
					var fiber: float = sin(fx * TAU * 22.0 + fy * TAU * 3.0) * 0.09
					a_val = clampf(0.82 + furrow * 0.55 + fiber * 0.35 + rnd * 0.06, 0.45, 1.0)
					r_val = clampf(0.88 - furrow * 0.16 + rnd * 0.05, 0.65, 1.0)
					m_val = 0.04
					z_val = 0.50 + furrow * 0.85 + fiber * 0.45 + rnd * 0.04

				"biome_sand":
					var ripple: float = sin(fy * TAU * 7.0 + sin(fx * TAU * 2.0) * 0.85) * 0.16
					var ripple2: float = sin(fy * TAU * 14.0 - fx * TAU * 2.0) * 0.05
					a_val = clampf(0.90 + ripple * 0.32 + ripple2 * 0.2 + rnd * 0.05, 0.68, 1.0)
					r_val = clampf(0.85 - ripple * 0.12 + rnd * 0.08, 0.62, 1.0)
					m_val = 0.05
					z_val = 0.50 + ripple * 0.75 + ripple2 * 0.35 + rnd * 0.03

				"biome_ice":
					var facet: float = sin(fx * TAU * 3.0 + fy * TAU * 2.0) * cos(fx * TAU * 2.0 - fy * TAU * 4.0)
					var vein: float = 1.0 if absf(sin(fx * TAU * 5.0 + fy * TAU * 5.0 + facet * 2.2)) < 0.055 else 0.0
					a_val = clampf(0.90 + facet * 0.08 + vein * 0.10 + rnd * 0.02, 0.76, 1.0)
					r_val = clampf(0.38 + vein * 0.45 - facet * 0.12, 0.16, 0.92)
					m_val = 0.18
					z_val = 0.50 + facet * 0.24 - vein * 0.28 + rnd * 0.02

				_:
					var g1: float = sin(fx * TAU * 4.0) * cos(fy * TAU * 4.0) * 0.08
					a_val = clampf(0.88 + g1 + rnd * 0.06, 0.65, 1.0)
					r_val = clampf(0.84 + rnd * 0.08, 0.65, 1.0)
					m_val = 0.12
					z_val = 0.50 + g1 * 0.6 + rnd * 0.04

			hgt[idx] = z_val
			var ab: int = clampi(int(a_val * 255.0), 0, 255)
			var rb: int = clampi(int(r_val * 255.0), 0, 255)
			var mb: int = clampi(int(m_val * 255.0), 0, 255)
			alb_bytes[bidx] = ab; alb_bytes[bidx + 1] = ab; alb_bytes[bidx + 2] = ab; alb_bytes[bidx + 3] = 255
			rgh_bytes[bidx] = rb; rgh_bytes[bidx + 1] = rb; rgh_bytes[bidx + 2] = rb; rgh_bytes[bidx + 3] = 255
			met_bytes[bidx] = mb; met_bytes[bidx + 1] = mb; met_bytes[bidx + 2] = mb; met_bytes[bidx + 3] = 255
			if has_emission:
				var eb: int = clampi(int(e_val * 255.0), 0, 255)
				em_bytes[bidx] = eb; em_bytes[bidx + 1] = eb; em_bytes[bidx + 2] = eb; em_bytes[bidx + 3] = 255

	# Tangent-space normal map from height buffer
	var nrm_bytes: PackedByteArray = PackedByteArray()
	nrm_bytes.resize(count * 4)
	for y: int in range(sz):
		var ym: int = (y - 1 + sz) % sz
		var yp: int = (y + 1) % sz
		var row_off: int = y * sz
		var ym_off: int = ym * sz
		var yp_off: int = yp * sz
		for x: int in range(sz):
			var xm: int = (x - 1 + sz) % sz
			var xp: int = (x + 1) % sz
			var dx: float = (hgt[row_off + xp] - hgt[row_off + xm]) * normal_strength
			var dy: float = (hgt[yp_off + x] - hgt[ym_off + x]) * normal_strength
			var n: Vector3 = Vector3(-dx, -dy, 1.0).normalized()
			var bidx: int = (row_off + x) * 4
			nrm_bytes[bidx] = clampi(int((n.x * 0.5 + 0.5) * 255.0), 0, 255)
			nrm_bytes[bidx + 1] = clampi(int((n.y * 0.5 + 0.5) * 255.0), 0, 255)
			nrm_bytes[bidx + 2] = clampi(int((n.z * 0.5 + 0.5) * 255.0), 0, 255)
			nrm_bytes[bidx + 3] = 255

	var alb_img: Image = Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, alb_bytes)
	var rgh_img: Image = Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, rgh_bytes)
	var met_img: Image = Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, met_bytes)
	var nrm_img: Image = Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, nrm_bytes)
	alb_img.generate_mipmaps()
	rgh_img.generate_mipmaps()
	met_img.generate_mipmaps()
	nrm_img.generate_mipmaps()

	var bundle: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb_img),
		"roughness": ImageTexture.create_from_image(rgh_img),
		"metallic": ImageTexture.create_from_image(met_img),
		"normal": ImageTexture.create_from_image(nrm_img),
		"rough": rough_base,
		"metal": metal_base,
	}
	if has_emission:
		var em_img: Image = Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, em_bytes)
		em_img.generate_mipmaps()
		bundle["emission"] = ImageTexture.create_from_image(em_img)

	_tex_cache[preset] = bundle
	return bundle


# =============================================================================
# 6. SPECIALIZED SHADER & PBR MATERIAL FACTORIES
# =============================================================================

static func make_hq_material(
	preset: String,
	color: Color,
	roughness_override: float = -1.0,
	metallic_override: float = -1.0,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0,
	uv_scale: float = 1.0
) -> StandardMaterial3D:
	var tex: Dictionary = get_pbr_bundle(preset)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex["albedo"]
	m.roughness = float(tex["rough"]) if roughness_override < 0.0 else roughness_override
	m.roughness_texture = tex["roughness"]
	m.metallic = float(tex["metal"]) if metallic_override < 0.0 else metallic_override
	if tex.has("metallic"):
		m.metallic_texture = tex["metallic"]
	m.normal_enabled = true
	m.normal_texture = tex["normal"]
	m.normal_scale = 0.92 if preset in ["deck_plate", "hull_panel", "carbon_weave", "circuit_vein"] else 0.78
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if color.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission_energy > 0.0 or tex.has("emission"):
		m.emission_enabled = true
		m.emission = emission if emission != Color.BLACK else color.lightened(0.3)
		m.emission_energy_multiplier = emission_energy if emission_energy > 0.0 else 1.25
		if tex.has("emission"):
			m.emission_texture = tex["emission"]
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	return m


static func make_visor_material(color: Color, emission_energy: float = 1.65) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = VISOR_GLOW_SHADER
	sm.set_shader_parameter("visor_color", color)
	sm.set_shader_parameter("core_color", color.darkened(0.78))
	sm.set_shader_parameter("emission_energy", emission_energy)
	sm.set_shader_parameter("fresnel_power", 2.35)
	return sm


static func make_holo_reticle_material(color: Color, emission_strength: float = 2.4, ring_radius: float = 0.24) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = HOLO_RETICLE_SHADER
	sm.set_shader_parameter("reticle_color", color)
	sm.set_shader_parameter("glass_tint", Color(color.r * 0.22, color.g * 0.32, color.b * 0.42, 0.22))
	sm.set_shader_parameter("emission_strength", emission_strength)
	sm.set_shader_parameter("ring_radius", ring_radius)
	return sm


static func make_cloud_material(top_col: Color, bottom_col: Color, rim_col: Color, alpha: float = 0.88) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = CLOUD_BANK_SHADER
	sm.set_shader_parameter("top_color", top_col)
	sm.set_shader_parameter("bottom_color", bottom_col)
	sm.set_shader_parameter("rim_color", rim_col)
	sm.set_shader_parameter("cloud_alpha", alpha)
	sm.set_shader_parameter("rim_strength", 0.58)
	return sm


# =============================================================================
# 7. CONVENIENCE SCENE NODE BUILDERS
# =============================================================================

static func add_mesh(p: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	p.add_child(mi)
	return mi


static func add_beveled_box(
	p: Node3D,
	sz: Vector3,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	bevel: float = -1.0,
	vents: bool = false
) -> MeshInstance3D:
	return add_mesh(p, make_beveled_box(sz, bevel, vents), pos, mat, rot_deg)
