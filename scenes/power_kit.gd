class_name PowerKit
extends RefCounted
## Renders animated glowing 3D energy power conduit beams & node orbs between generators, relays, and consumers.


static func rebuild_conduits(container: Node3D, links: Array) -> void:
	for c: Node in container.get_children():
		c.queue_free()
	var beam_mat: ShaderMaterial = ArchitecturalKit.make_energy_mat(
		Color("#06b6d4"),
		Color("#67e8f9"),
		6.0,
		1.4,
		0.72,
		1.85
	)
	var orb_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#67e8f9"), 0.15, 0.2, Color("#22d3ee"), 1.6)
	for link: Variant in links:
		if not (link is Dictionary):
			continue
		var a: Vector3 = link.get("from", Vector3.ZERO) + Vector3(0.0, 1.8, 0.0)
		var b: Vector3 = link.get("to", Vector3.ZERO) + Vector3(0.0, 1.8, 0.0)
		var dist: float = a.distance_to(b)
		if dist < 0.2:
			continue
		var mi: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.065
		cm.bottom_radius = 0.065
		cm.height = dist
		cm.radial_segments = 8
		mi.mesh = cm
		mi.material_override = beam_mat
		var mid: Vector3 = (a + b) * 0.5
		var dir: Vector3 = (b - a) / dist
		var basis: Basis = Basis.looking_at(dir, Vector3.UP) if absf(dir.y) < 0.99 else Basis.IDENTITY
		# CylinderMesh is Y-aligned, rotate +90 around X so its axis aligns with -Z
		mi.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), mid)
		container.add_child(mi)

		for pt: Vector3 in [a, b]:
			var orb: MeshInstance3D = MeshInstance3D.new()
			var sm: SphereMesh = SphereMesh.new()
			sm.radius = 0.14
			sm.height = 0.28
			orb.mesh = sm
			orb.position = pt
			orb.material_override = orb_mat
			container.add_child(orb)


static func rebuild_ziplines(container: Node3D, pieces: Dictionary) -> Array[Dictionary]:
	for c: Node in container.get_children():
		c.queue_free()
	var anchors: Array[Vector3] = []
	for pid: int in pieces.keys():
		var p: Dictionary = pieces[pid]
		if str(p.get("type", "")) == "zip_anchor":
			anchors.append((p["pos"] as Vector3) + Vector3(0.0, 2.2, 0.0))

	var links: Array[Dictionary] = []
	var cable_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("metal", Color("#e2e8f0"), 0.25, 0.78, Color("#38bdf8"), 0.65)
	var pulley_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#fbbf24"), 0.18, 0.35, Color("#f59e0b"), 1.35)

	for i: int in range(anchors.size()):
		for j: int in range(i + 1, anchors.size()):
			var a: Vector3 = anchors[i]
			var b: Vector3 = anchors[j]
			if not BuildingEngine.can_link_zipline(a, b):
				continue
			links.append({"from": a, "to": b})
			var dist: float = a.distance_to(b)
			var mid: Vector3 = (a + b) * 0.5
			var dir: Vector3 = (b - a) / dist
			var basis: Basis = Basis.looking_at(dir, Vector3.UP) if absf(dir.y) < 0.99 else Basis.IDENTITY
			var cable: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 0.05
			cm.height = dist
			cm.radial_segments = 8
			cable.mesh = cm
			cable.material_override = cable_mat
			cable.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), mid)
			container.add_child(cable)

			for pt: Vector3 in [a, b]:
				var cap: MeshInstance3D = MeshInstance3D.new()
				var sm: SphereMesh = SphereMesh.new()
				sm.radius = 0.16
				sm.height = 0.32
				cap.mesh = sm
				cap.position = pt
				cap.material_override = pulley_mat
				container.add_child(cap)
	return links
