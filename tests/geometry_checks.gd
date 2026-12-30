extends RefCounted


func run(expect: Callable) -> void:
	_frames(expect)
	_inclines(expect)
	_shells(expect)
	_catalog(expect)


func _shapes(body: Node3D) -> Array[CollisionShape3D]:
	var result: Array[CollisionShape3D] = []
	for child: Node in body.get_children():
		if child is CollisionShape3D:
			result.append(child)
	return result


func _blocks(body: Node3D, point: Vector3) -> bool:
	for collider: CollisionShape3D in _shapes(body):
		var box := collider.shape as BoxShape3D
		if box and AABB(-box.size * 0.5, box.size).has_point(collider.transform.affine_inverse() * point):
			return true
	return false


# Probe actual rendered triangles, not the rectangular bounds of a mesh batch.
func _intersects(body: Node3D, start: Vector3, end: Vector3) -> bool:
	for child: Node in body.get_children():
		if child is MeshInstance3D:
			var vertices: PackedVector3Array = child.mesh.get_faces()
			for i: int in range(0, vertices.size(), 3):
				if Geometry3D.segment_intersects_triangle(start, end, child.transform * vertices[i], child.transform * vertices[i+1], child.transform * vertices[i+2]) != null:
					return true
	return false


func _frames(expect: Callable) -> void:
	for kind: String in ["window", "doorway"]:
		var body := ArchitecturalKit.build_piece_node({"type":kind})
		var window := kind == "window"
		expect.call(_shapes(body).size() == (4 if window else 3), kind + " uses separate header, jambs and optional sill")
		for x: float in [-1.34, 0.0, 1.34]:
			var p := Vector3(x, 0.06, 0)
			expect.call(not _blocks(body, p), kind + " leaves firing aperture clear at x=" + str(x))
			expect.call(not _intersects(body, p + Vector3.BACK, p + Vector3.FORWARD), kind + " visible aperture at x=" + str(x))
		expect.call(_blocks(body, Vector3.UP * 1.52), kind + " solid header")
		expect.call(_blocks(body, Vector3.LEFT * 1.87) and _blocks(body, Vector3.RIGHT * 1.87), kind + " solid jambs")
		expect.call(_blocks(body, Vector3.DOWN * 1.3) == window, kind + " sill matches traversal")
		expect.call(_intersects(body, Vector3(0,-1.3,1), Vector3(0,-1.3,-1)) == window, kind + " sill visible only where solid")
		if not window:
			for side: float in [-1.0, 1.0]:
				expect.call(not _blocks(body, Vector3(side*1.59, 1.39, 0)), "sliding door corner clears the jamb")
		body.free()
	for kind: String in ["manual_door", "blast_door"]:
		var body := ArchitecturalKit.build_piece_node({"type":kind})
		var col := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		expect.call(col != null and _shapes(body).size() == 1, kind + " has a single switchable collider")
		expect.call(_blocks(body, Vector3.ZERO) and _blocks(body, Vector3(1.58,-1.48,0)), kind + " blocks full doorway when closed")
		body.free()


func _inclines(expect: Callable) -> void:
	for kind: String in ["stairs", "ramp", "steps"]:
		var body := ArchitecturalKit.build_piece_node({"type":kind, "rot":90})
		var height := 0.5 if kind == "steps" else 3.2
		var run := 1.2 if kind == "steps" else 4.0
		var cols := _shapes(body)
		var slope := cols[0].shape as ConvexPolygonShape3D
		expect.call(cols.size() == 1 and slope != null, kind + " uses one smooth walk surface without step-up blockers")
		if slope:
			var corners := 0
			var clear := true
			for p: Vector3 in slope.points:
				var local := cols[0].transform * p
				var world := body.transform * local
				var target := (0.5 - local.z/run) * height
				clear = clear and world.y <= target + 0.001 and world.y >= maxf(0, target - 0.25) - 0.001
				if is_equal_approx(absf(local.z), run*0.5) and is_equal_approx(absf(local.x),2.0) and is_equal_approx(world.y, target):
					corners += 1
					clear = clear and is_equal_approx(world.x, local.z)
			expect.call(corners == 4, kind + " full-width toe at ground and top flush at landing")
			expect.call(clear, kind + " local -Z rotates uphill to -X; underside stays clear")
		var levels := {}
		var panel := body.get_node("panel") as MeshInstance3D
		var faces := panel.mesh.get_faces()
		for i: int in range(0, faces.size(), 3):
			var n := (faces[i+2] - faces[i]).cross(faces[i+1] - faces[i]).normalized()
			if n.y > 0.999:
				levels[snappedf(faces[i].y, 0.001)] = true
		var expected := 16 if kind == "stairs" else (3 if kind == "steps" else 0)
		expect.call(levels.size() == expected, kind + " visible tread count " + str(expected))
		body.free()


func _shells(expect: Callable) -> void:
	var triangle := ArchitecturalKit.build_piece_node({"type":"triangle_foundation"})
	var hull := _shapes(triangle)[0].shape as ConvexPolygonShape3D
	expect.call(hull != null and hull.points.size() == 6, "triangle foundation has a triangular prism collider")
	if hull:
		for y: float in [-0.25, 0.25]:
			expect.call(hull.points.has(Vector3(-2,y,-2)) and hull.points.has(Vector3(-2,y,2)) and hull.points.has(Vector3(2,y,2)), "triangle corners match placement footprint")
	expect.call(not _intersects(triangle, Vector3(1,1,-1), Vector3(1,-1,-1)), "triangle missing half visible")
	expect.call(_intersects(triangle, Vector3(-1,1,1), Vector3(-1,-1,1)), "triangle occupied half visible")
	triangle.free()
	for kind: String in ["sloped_roof", "roof_corner"]:
		var roof := ArchitecturalKit.build_piece_node({"type":kind})
		expect.call(_shapes(roof).size() == (2 if kind == "roof_corner" else 1), kind + " collision follows each pitch")
		expect.call(not _intersects(roof, Vector3(-1.6,0,-1.5), Vector3(-1.6,-2,-1.5)), kind + " clearance below ridge")
		roof.free()
	var dome := ArchitecturalKit.build_piece_node({"type":"glass_dome"})
	expect.call(_shapes(dome)[0].shape is ConcavePolygonShape3D, "dome shell instead of solid bounding box")
	expect.call(not _intersects(dome, Vector3.ZERO, Vector3.DOWN*3), "no opaque disc below dome")
	dome.free()


func _catalog(expect: Callable) -> void:
	var tint := StandardMaterial3D.new()
	var pos := Vector3(-2.5, 4, 12.1)
	for kind: String in Registry.BUILD_PIECES:
		var spec: Dictionary = Registry.BUILD_PIECES[kind]
		if spec.cat == "Vehicle":
			continue
		var rec := {"id":123, "type":kind, "theme":"Crystal", "pos":pos, "rot":270, "powered":true}
		var body := ArchitecturalKit.build_piece_node(rec)
		var ghost := ArchitecturalKit.build_preview(rec, tint)
		var expected := Transform3D(Basis(Vector3.UP, PI*1.5), pos + Vector3.UP * spec.size.y * 0.5)
		expect.call(body.transform.is_equal_approx(expected) and ghost.transform.is_equal_approx(expected), kind + " pivot and orientation match preview")
		expect.call(body.get_meta("piece_id") == 123 and body.get_meta("piece_type") == kind and not _shapes(body).is_empty(), kind + " targetable piece")
		var valid := not ghost is CollisionObject3D and _shapes(ghost).is_empty()
		var draws := 0
		var bounds := AABB()
		for child: Node in body.get_children():
			if child is MeshInstance3D:
				draws += 1
				var copy := ghost.get_node_or_null(NodePath(child.name)) as MeshInstance3D
				valid = valid and copy != null and copy.mesh == child.mesh and copy.material_override == tint and copy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				valid = valid and child.material_override != null and child.material_override != tint
				bounds = bounds.merge(child.transform * child.get_aabb())
		expect.call(valid and ghost.get_child_count() == draws, kind + " shared geometry, collision-free ghost with dedicated tint")
		expect.call(draws >= 2 and draws <= 5 and bounds.has_volume(), kind + " bounded multi-finish draw budget")
		var envelope := AABB(-spec.size * 0.5, spec.size).grow(0.055)
		expect.call(envelope.encloses(bounds), kind + " visible parts fit socket within trim allowance")
		if spec.cat == "Storage":
			expect.call(body.has_meta("display_anchor"), kind + " has a mounting point")
		if kind in ["ceiling_light", "wall_light"]:
			var lamp := body.get_node("lamp") as MeshInstance3D
			rec.powered = false
			var dark := ArchitecturalKit.build_piece_node(rec)
			var dim := dark.get_node("lamp") as MeshInstance3D
			expect.call(lamp.material_override.emission_enabled and not dim.material_override.emission_enabled, kind + " power controls diffuser without changing other lights")
			dark.free()
		ghost.free()
		body.free()
