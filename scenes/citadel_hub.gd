class_name CitadelHubKit
extends RefCounted
const PresentationCatalog=preload("res://systems/presentation_catalog.gd")
## Builds the multi-tiered sci-fi sky-sanctuary Home Citadel:
## - Layered metallic deck plates with recessed trim, glowing energy conduits, and central medallion
## - Overhead structural gantry arches, perimeter stanchions with holographic energy railings
## - Distant floating sky-spires, orbital satellites, high-altitude sky halo, and multi-layered cloud banks
## - Centerpiece Sector Deployment Portal with stepped dais, angled pylons, triple rotating rings, vortex shader, and floor light projection
## - 12 intricate multi-part crafting stations with animated elements, Hydroponics pods, Target Range, Trophy Gallery
## - 8 articulated Citadel NPCs with sculpted helmets, pauldrons, belts, boots, role-specific gear, and idle animations.


const StationEffects = preload("res://scenes/station_effects.gd")
const STATION_MOUNTS := {
	"workbench": Vector3(0, 2.34, -0.25), "blast_furnace": Vector3(0, 1.55, 1.0),
	"anvil_reforger": Vector3(-0.51, 1.34, 0), "brewing_lab": Vector3(0, 1.04, 0.48),
	"arcane_table": Vector3(0, 1.14, 0.83), "loom_tailor": Vector3(0, 2.6, 0),
	"electronics_bench": Vector3(0, 1.32, 0.37), "campfire": Vector3(0, 1.38, 0),
}


static func build_citadel(parent: Node3D) -> Array[Dictionary]:
	var interactables: Array[Dictionary] = []
	var anim: Dictionary = {
		"spin_z": [],     # Array[Dictionary] {node, speed}
		"spin_y": [],     # Array[Dictionary] {node, speed}
		"spin_x": [],     # Array[Dictionary] {node, speed}
		"bob": [],        # Array[Dictionary] {node, base_y, amp, freq, phase}
		"pulse_scale": [],# Array[Dictionary] {node, amp, freq, phase}
		"npcs": [],       # Array[Dictionary] {torso, head, base_y, phase}
		"orbit": [],      # Array[Dictionary] {node, radius, y, speed, angle}
		"time": 0.0,
	}

	# Crisp high-contrast sci-fi PBR materials (calibrated for WebGL2 GL Compatibility)
	var deck_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("deck_plate", Color("#566f8f"), 0.38, 0.46, Color.BLACK, 0.0, 0.14)
	var hull_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#738aa6"), 0.32, 0.56, Color.BLACK, 0.0, 0.35)
	var dark_trim: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#33445c"), 0.38, 0.58, Color.BLACK, 0.0, 0.45)
	var light_metal: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#b8cbe0"), 0.28, 0.52, Color.BLACK, 0.0, 0.5)
	var brass_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#d9a441"), 0.28, 0.72, Color("#f59e0b"), 0.12, 0.5)
	var stone_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("concrete", Color("#506075"), 0.78, 0.1, Color.BLACK, 0.0, 0.22)
	var glow_cyan: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#38bdf8"), 0.14, 0.2, Color("#38bdf8"), 1.65)
	var glow_violet: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#a855f7"), 0.14, 0.2, Color("#c084fc"), 1.75)
	var glow_amber: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#fbbf24"), 0.14, 0.2, Color("#fbbf24"), 1.6)
	var energy_portal: ShaderMaterial = ArchitecturalKit.make_energy_mat(Color("#6d28d9"), Color("#38bdf8"), 7.5, 0.85, 0.82, 1.95, 1.0)
	var energy_rail: ShaderMaterial = ArchitecturalKit.make_energy_mat(Color("#0ea5e9"), Color("#bae6fd"), 6.0, 0.4, 0.36, 1.35, 0.0)
	var energy_floor_proj: ShaderMaterial = ArchitecturalKit.make_energy_mat(Color("#4f46e5"), Color("#38bdf8"), 5.0, 0.5, 0.44, 1.5, 0.75)

	# =========================================================================
	# 1. MULTI-TIERED FLOATING SANCTUARY DECK & UNDER-HULL
	# =========================================================================
	var deck: StaticBody3D = StaticBody3D.new()
	deck.name = "CitadelMainDeck"
	_add_cyl(deck, 44.2, 42.5, 1.6, Vector3(0.0, -0.8, 0.0), deck_mat, 40)
	_add_cyl(deck, 44.8, 43.8, 0.55, Vector3(0.0, -0.25, 0.0), dark_trim, 40)
	_add_cyl(deck, 41.2, 33.5, 3.2, Vector3(0.0, -3.2, 0.0), hull_mat, 28)
	_add_cyl(deck, 29.0, 13.5, 5.8, Vector3(0.0, -7.6, 0.0), stone_mat, 20)
	# Under-island anti-grav thruster ring & core
	_add_cyl(deck, 9.5, 6.2, 1.8, Vector3(0.0, -11.0, 0.0), glow_cyan, 20)
	_add_torus(deck, 14.0, 15.2, Vector3(0.0, -7.2, 0.0), glow_cyan)

	var deck_cs: CollisionShape3D = CollisionShape3D.new()
	var deck_shape: CylinderShape3D = CylinderShape3D.new()
	deck_shape.radius = 44.5
	deck_shape.height = 4.0
	deck_cs.shape = deck_shape
	deck_cs.position = Vector3(0.0, -2.0, 0.0)
	deck.add_child(deck_cs)
	parent.add_child(deck)

	# Layered deck architectural rings & recessed trim
	_add_cyl(parent, 22.8, 23.2, 0.12, Vector3(0.0, 0.03, 0.0), dark_trim, 36)
	_add_cyl(parent, 21.8, 22.0, 0.14, Vector3(0.0, 0.04, 0.0), deck_mat, 36)
	_add_torus(parent, 22.25, 22.55, Vector3(0.0, 0.12, 0.0), glow_cyan)
	_add_torus(parent, 34.5, 35.1, Vector3(0.0, 0.08, 0.0), dark_trim)

	# Central Sanctuary Medallion (multi-tier inlaid platform)
	_add_cyl(parent, 9.2, 9.8, 0.22, Vector3(0.0, 0.08, 0.0), dark_trim, 24)
	_add_cyl(parent, 8.2, 8.5, 0.26, Vector3(0.0, 0.11, 0.0), hull_mat, 24)
	_add_cyl(parent, 5.4, 5.7, 0.30, Vector3(0.0, 0.13, 0.0), light_metal, 16)
	_add_torus(parent, 8.55, 8.95, Vector3(0.0, 0.22, 0.0), glow_cyan)
	_add_torus(parent, 5.55, 5.82, Vector3(0.0, 0.28, 0.0), brass_mat)

	# 8 Radial Glowing Energy Conduit Walkways (cardinal wide + diagonal accent)
	for w_idx: int in range(8):
		var w_ang: float = float(w_idx) * 45.0
		var is_cardinal: bool = (w_idx % 2 == 0)
		var walk: Node3D = Node3D.new()
		walk.rotation_degrees.y = w_ang
		var ww: float = 4.2 if is_cardinal else 2.2
		var wl: float = 31.0 if is_cardinal else 32.0
		_add_box(walk, Vector3(ww, 0.12, wl), Vector3(0.0, 0.04, -25.0), dark_trim)
		_add_box(walk, Vector3(ww - 0.8, 0.15, wl - 0.6), Vector3(0.0, 0.06, -25.0), hull_mat)
		_add_box(walk, Vector3(0.18, 0.18, wl - 1.2), Vector3(-ww * 0.44, 0.08, -25.0), glow_cyan)
		_add_box(walk, Vector3(0.18, 0.18, wl - 1.2), Vector3(ww * 0.44, 0.08, -25.0), glow_cyan)
		# Recessed chevron cross-ribs along cardinal avenues
		if is_cardinal:
			for step_i: int in range(5):
				var sz: float = -12.5 - float(step_i) * 5.2
				_add_box(walk, Vector3(ww * 0.62, 0.17, 0.35), Vector3(0.0, 0.08, sz), light_metal)
				_add_box(walk, Vector3(0.28, 0.42, 0.28), Vector3(-ww * 0.56, 0.21, sz), dark_trim)
				_add_box(walk, Vector3(0.28, 0.42, 0.28), Vector3(ww * 0.56, 0.21, sz), dark_trim)
				_add_box(walk, Vector3(0.16, 0.14, 0.16), Vector3(-ww * 0.56, 0.46, sz), glow_cyan)
				_add_box(walk, Vector3(0.16, 0.14, 0.16), Vector3(ww * 0.56, 0.46, sz), glow_cyan)
		parent.add_child(walk)

	# =========================================================================
	# 2. PERIMETER STANCHIONS & HOLOGRAPHIC ENERGY RAILINGS
	# =========================================================================
	_add_torus(parent, 42.5, 43.3, Vector3(0.0, 0.24, 0.0), dark_trim)
	_add_torus(parent, 42.75, 43.05, Vector3(0.0, 1.32, 0.0), light_metal)
	_add_torus(parent, 42.82, 42.98, Vector3(0.0, 0.72, 0.0), brass_mat)

	var post_count: int = 32
	for b_i: int in range(post_count):
		var ang: float = float(b_i) * (TAU / float(post_count))
		var bx: float = cos(ang) * 42.9
		var bz: float = sin(ang) * 42.9
		var post: Node3D = Node3D.new()
		post.position = Vector3(bx, 0.0, bz)
		post.rotation.y = -ang + PI * 0.5
		_add_box(post, Vector3(0.46, 0.36, 0.55), Vector3(0.0, 0.18, 0.0), dark_trim)
		_add_box(post, Vector3(0.24, 1.38, 0.28), Vector3(0.0, 0.85, 0.0), hull_mat, Vector3(-8.0, 0.0, 0.0))
		_add_box(post, Vector3(0.32, 0.16, 0.34), Vector3(0.0, 1.56, -0.09), light_metal)
		if b_i % 2 == 0:
			_add_box(post, Vector3(0.22, 0.22, 0.22), Vector3(0.0, 1.72, -0.09), glow_cyan)
		# Holographic barrier pane spanning to next stanchion
		var next_ang: float = float(b_i + 1) * (TAU / float(post_count))
		var mid_ang: float = (ang + next_ang) * 0.5
		var seg_len: float = 2.0 * 42.9 * sin(PI / float(post_count)) - 0.35
		var pane: MeshInstance3D = _add_box(parent, Vector3(seg_len, 0.92, 0.05), Vector3(cos(mid_ang) * 42.9, 0.84, sin(mid_ang) * 42.9), energy_rail)
		pane.rotation.y = -mid_ang + PI * 0.5
		parent.add_child(post)

	# =========================================================================
	# 3. OVERHEAD STRUCTURAL GANTRY ARCHES (4 sweeping diagonal sky-ribs)
	# =========================================================================
	for arch_deg: float in [45.0, 135.0, 225.0, 315.0]:
		var arch: Node3D = Node3D.new()
		arch.rotation_degrees.y = arch_deg
		# Outer anchored pier at r = 41.0 curving inward & upward
		_add_box(arch, Vector3(2.8, 2.4, 3.8), Vector3(0.0, 1.2, -40.5), dark_trim)
		_add_box(arch, Vector3(1.8, 12.5, 2.2), Vector3(0.0, 7.6, -38.8), hull_mat, Vector3(16.0, 0.0, 0.0))
		_add_box(arch, Vector3(0.45, 11.8, 2.35), Vector3(0.0, 7.6, -38.8), glow_cyan, Vector3(16.0, 0.0, 0.0))
		# Upper sweeping cantilevers arching toward center sky
		_add_box(arch, Vector3(1.5, 13.0, 1.8), Vector3(0.0, 16.5, -31.8), hull_mat, Vector3(52.0, 0.0, 0.0))
		_add_box(arch, Vector3(0.38, 12.0, 1.92), Vector3(0.0, 16.5, -31.8), glow_cyan, Vector3(52.0, 0.0, 0.0))
		# Tip beacon & holo banner hanging down
		_add_box(arch, Vector3(2.4, 1.1, 2.4), Vector3(0.0, 20.6, -26.5), light_metal)
		_add_box(arch, Vector3(0.8, 0.8, 0.8), Vector3(0.0, 21.5, -26.5), glow_amber)
		_add_box(arch, Vector3(2.1, 4.4, 0.08), Vector3(0.0, 17.8, -26.5), energy_rail)
		parent.add_child(arch)

	# =========================================================================
	# 4. DISTANT FLOATING SKY-SPIRES, ORBITAL SATELLITES & HIGH SKY HALO
	# =========================================================================
	var spire_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#5d7596"), 0.42, 0.48, Color.BLACK, 0.0, 0.12)
	var spire_rock: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("rock", Color("#3b4d66"), 0.82, 0.15, Color.BLACK, 0.0, 0.15)
	var spire_specs: Array[Array] = [
		[Vector3(-42.0, 10.0, -118.0), 1.35],
		[Vector3(46.0, 14.0, -124.0), 1.5],
		[Vector3(0.0, 26.0, -168.0), 2.0],
		[Vector3(-115.0, 8.0, -48.0), 1.3],
		[Vector3(118.0, 12.0, -35.0), 1.45],
		[Vector3(-105.0, 4.0, 72.0), 1.2],
		[Vector3(108.0, 10.0, 86.0), 1.3],
		[Vector3(-18.0, 18.0, 142.0), 1.6],
	]
	for si: int in range(spire_specs.size()):
		var sp_pos: Vector3 = spire_specs[si][0]
		var sc: float = float(spire_specs[si][1])
		var spire: Node3D = Node3D.new()
		spire.position = sp_pos
		spire.scale = Vector3(sc, sc, sc)
		# Floating rocky underside + tiered sci-fi citadel tower + glowing crystal anchor
		_add_cyl(spire, 6.5, 1.2, 12.0, Vector3(0.0, -6.0, 0.0), spire_rock, 7)
		_add_cyl(spire, 7.6, 6.8, 2.0, Vector3(0.0, 1.0, 0.0), dark_trim, 8)
		_add_cyl(spire, 3.2, 5.2, 14.0, Vector3(0.0, 9.0, 0.0), spire_mat, 8)
		_add_cyl(spire, 0.45, 2.4, 10.0, Vector3(0.0, 21.0, 0.0), light_metal, 6)
		_add_torus(spire, 5.2, 5.8, Vector3(0.0, 6.5, 0.0), glow_cyan)
		_add_cyl(spire, 2.0, 0.5, 3.5, Vector3(0.0, -13.2, 0.0), glow_cyan, 6)
		parent.add_child(spire)
		anim["bob"].append({"node": spire, "base_y": sp_pos.y, "amp": 1.1, "freq": 0.45 + float(si) * 0.07, "phase": float(si) * 1.1})

	# Grand tilted orbital ring arcing across the sky
	var sky_halo: MeshInstance3D = _add_torus(parent, 235.0, 239.0, Vector3(0.0, 52.0, -40.0), energy_rail)
	sky_halo.rotation_degrees = Vector3(18.0, 12.0, -14.0)

	# 4 Orbiting Relay Satellites
	for sat_i: int in range(4):
		var sat: Node3D = Node3D.new()
		_add_cyl(sat, 1.2, 1.2, 2.8, Vector3.ZERO, light_metal, 8)
		_add_box(sat, Vector3(9.5, 0.14, 2.2), Vector3.ZERO, dark_trim)
		_add_box(sat, Vector3(8.8, 0.18, 1.6), Vector3.ZERO, glow_cyan)
		_add_cyl(sat, 0.15, 0.4, 2.4, Vector3(0.0, 2.2, 0.0), brass_mat, 6)
		parent.add_child(sat)
		anim["orbit"].append({
			"node": sat,
			"radius": 78.0 + float(sat_i % 2) * 24.0,
			"y": 24.0 + float(sat_i) * 5.5,
			"speed": 0.065 if sat_i % 2 == 0 else -0.05,
			"angle": float(sat_i) * (TAU * 0.25) + 0.4,
		})

	# =========================================================================
	# 5. SOFT-EDGED MULTI-LOBED SCULPTED CLOUD BANKS (Shader Rim-Lit)
	# =========================================================================
	var cloud_mat: ShaderMaterial = HqAssetKit.make_cloud_material(
		Color("#fcfaff"),
		Color("#6b90ba"),
		Color("#ffe2b5"),
		0.88
	)
	for i: int in range(24):
		var ang: float = float(i) * (TAU / 24.0) + (0.11 if i % 2 == 0 else 0.0)
		var tier: int = i % 3
		var rad: float = 64.0 + float(tier) * 28.0 + float((i * 7) % 14)
		var cy: float = -18.0 + float(tier) * 9.0 + float(i % 4) * 2.0
		var c_scale: float = 0.95 + float(tier) * 0.24
		var cloud_mesh: ArrayMesh = HqAssetKit.make_sculpted_cloud_mesh(i, 10.5 * c_scale)
		var cluster: MeshInstance3D = HqAssetKit.add_mesh(
			parent,
			cloud_mesh,
			Vector3(cos(ang) * rad, cy, sin(ang) * rad),
			cloud_mat,
			Vector3(0.0, rad_to_deg(-ang), 0.0)
		)
		anim["orbit"].append({
			"node": cluster,
			"radius": rad,
			"y": cy,
			"speed": 0.007 + float(tier) * 0.0035,
			"angle": ang,
		})

	# =========================================================================
	# 6. CENTERPIECE SECTOR DEPLOYMENT PORTAL (North at 0, 0, -24)
	# =========================================================================
	var portal_pos: Vector3 = Vector3(0.0, 0.0, -24.0)
	var portal_node: Node3D = Node3D.new()
	portal_node.name = "SectorDeploymentPortal"
	portal_node.position = portal_pos

	# 3-Tier Stepped Octagonal Dais with Glowing Step Risers
	_add_cyl(portal_node, 7.6, 8.2, 0.32, Vector3(0.0, 0.16, 0.0), dark_trim, 8)
	_add_cyl(portal_node, 6.4, 6.9, 0.32, Vector3(0.0, 0.48, 0.0), hull_mat, 8)
	_add_cyl(portal_node, 5.2, 5.6, 0.28, Vector3(0.0, 0.78, 0.0), light_metal, 8)
	_add_torus(portal_node, 6.55, 6.72, Vector3(0.0, 0.34, 0.0), glow_cyan)
	_add_torus(portal_node, 5.35, 5.5, Vector3(0.0, 0.66, 0.0), glow_violet)

	# Glowing Floor Light Projection in front of Portal
	var floor_proj: MeshInstance3D = _add_cyl(portal_node, 5.6, 5.6, 0.04, Vector3(0.0, 0.07, 4.6), energy_floor_proj, 28)
	anim["spin_y"].append({"node": floor_proj, "speed": 0.28})

	# Twin Angled Chamfered Pylons with Inset Vents, Buttress Fins & Glowing Circuit Conduits
	var circuit_cyan: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("circuit_vein", Color("#38bdf8"), 0.18, 0.45, Color("#38bdf8"), 1.85, 0.5)
	for side: float in [-1.0, 1.0]:
		var px: float = side * 4.35
		# Armored pylon pedestal
		HqAssetKit.add_beveled_box(portal_node, Vector3(2.2, 1.4, 2.8), Vector3(px, 1.4, 0.0), dark_trim, Vector3.ZERO, -1.0, true)
		# Main inward-angled pylon spine with vents
		HqAssetKit.add_beveled_box(portal_node, Vector3(1.55, 8.4, 2.1), Vector3(px - side * 0.35, 5.6, 0.0), hull_mat, Vector3(0.0, 0.0, side * 7.0), -1.0, true)
		_add_box(portal_node, Vector3(1.72, 7.6, 1.1), Vector3(px - side * 0.35, 5.6, 0.0), light_metal, Vector3(0.0, 0.0, side * 7.0))
		# Vertical glowing energy conduits embedded in pylons
		_add_box(portal_node, Vector3(0.28, 7.2, 2.25), Vector3(px - side * 0.35, 5.6, 0.0), circuit_cyan, Vector3(0.0, 0.0, side * 7.0))
		_add_box(portal_node, Vector3(0.22, 6.2, 0.32), Vector3(px - side * 1.15, 5.4, 0.72), glow_violet, Vector3(0.0, 0.0, side * 7.0))
		# Outer diagonal stabilizing buttress fin
		_add_box(portal_node, Vector3(0.95, 5.8, 1.4), Vector3(px + side * 1.15, 3.3, -0.2), dark_trim, Vector3(0.0, 0.0, -side * 22.0))
		# Flanking holo-consoles on the dais steps
		_add_box(portal_node, Vector3(0.75, 1.15, 0.65), Vector3(side * 4.8, 1.0, 3.4), dark_trim, Vector3(0.0, -side * 22.0, 0.0))
		_add_box(portal_node, Vector3(0.68, 0.52, 0.06), Vector3(side * 4.8, 1.82, 3.35), energy_rail, Vector3(-16.0, -side * 22.0, 0.0))

	# Sculpted Arched Portal Crown + Apex Emitter Crystal
	HqAssetKit.add_beveled_box(portal_node, Vector3(9.4, 1.25, 2.3), Vector3(0.0, 9.7, 0.0), dark_trim, Vector3.ZERO, -1.0, true)
	_add_box(portal_node, Vector3(7.6, 0.65, 2.45), Vector3(0.0, 10.45, 0.0), light_metal)
	_add_box(portal_node, Vector3(8.2, 0.28, 2.42), Vector3(0.0, 9.2, 0.0), circuit_cyan)
	var apex_crystal: MeshInstance3D = _add_box(portal_node, Vector3(0.95, 1.35, 0.95), Vector3(0.0, 11.4, 0.0), glow_violet, Vector3(35.0, 45.0, 0.0))
	anim["spin_y"].append({"node": apex_crystal, "speed": 1.4})

	# Triple Counter-Rotating Concentric Beveled Energy Rings around the Vortex Core
	var ring_center: Vector3 = Vector3(0.0, 4.95, 0.0)
	var outer_ring_pivot: Node3D = Node3D.new()
	outer_ring_pivot.position = ring_center
	var or_mesh: MeshInstance3D = _add_torus(outer_ring_pivot, 3.48, 3.78, Vector3.ZERO, brass_mat)
	or_mesh.rotation_degrees.x = 90.0
	for notch: int in range(8):
		var na: float = float(notch) * (TAU / 8.0)
		_add_box(outer_ring_pivot, Vector3(0.42, 0.65, 0.42), Vector3(cos(na) * 3.65, sin(na) * 3.65, 0.0), light_metal, Vector3(0.0, 0.0, rad_to_deg(na)))
	portal_node.add_child(outer_ring_pivot)
	anim["spin_z"].append({"node": outer_ring_pivot, "speed": 0.35})

	var mid_ring_pivot: Node3D = Node3D.new()
	mid_ring_pivot.position = ring_center
	var mr_mesh: MeshInstance3D = _add_torus(mid_ring_pivot, 3.08, 3.34, Vector3.ZERO, glow_cyan)
	mr_mesh.rotation_degrees.x = 90.0
	portal_node.add_child(mid_ring_pivot)
	anim["spin_z"].append({"node": mid_ring_pivot, "speed": -0.68})

	var inner_ring_pivot: Node3D = Node3D.new()
	inner_ring_pivot.position = ring_center
	var ir_mesh: MeshInstance3D = _add_torus(inner_ring_pivot, 2.74, 2.94, Vector3.ZERO, glow_violet)
	ir_mesh.rotation_degrees.x = 90.0
	portal_node.add_child(inner_ring_pivot)
	anim["spin_z"].append({"node": inner_ring_pivot, "speed": 1.15})

	# Animated Hex-Void Vortex Core
	var portal_core: MeshInstance3D = _add_cyl(portal_node, 2.82, 2.82, 0.14, ring_center, energy_portal, 32, Vector3(90.0, 0.0, 0.0))
	portal_core.name = "PortalVortexCore"

	# Dedicated Portal Accent OmniLight3D casting luminous violet-cyan glow onto the dais
	var portal_light: OmniLight3D = OmniLight3D.new()
	portal_light.position = Vector3(0.0, 4.8, 3.2)
	portal_light.light_color = Color("#7dd3fc")
	portal_light.light_energy = 1.75
	portal_light.omni_range = 26.0
	portal_light.shadow_enabled = false
	portal_node.add_child(portal_light)

	var portal_rim: OmniLight3D = OmniLight3D.new()
	portal_rim.position = Vector3(0.0, 6.2, -3.2)
	portal_rim.light_color = Color("#c084fc")
	portal_rim.light_energy = 1.15
	portal_rim.omni_range = 18.0
	portal_rim.shadow_enabled = false
	portal_node.add_child(portal_rim)

	parent.add_child(portal_node)
	interactables.append({"kind": "portal", "id": "hub_command", "label": "[E] Sector Deployment Portal (K)", "pos": portal_pos + Vector3(0, 1.5, 0), "range": 6.2})

	# =========================================================================
	# 7. INTRICATE MULTI-PART 3D CRAFTING STATIONS
	# =========================================================================
	var station_defs: Array[Dictionary] = [
		{"id": "workbench", "label": "[E] Tactical Workbench", "pos": Vector3(-12, 0, -10), "col": "#38bdf8"},
		{"id": "blast_furnace", "label": "[E] Blast Furnace", "pos": Vector3(-16, 0, -4), "col": "#f97316"},
		{"id": "anvil_reforger", "label": "[E] Anvil Reforger", "pos": Vector3(-16, 0, 2), "col": "#f59e0b"},
		{"id": "brewing_lab", "label": "[E] Brewing Lab", "pos": Vector3(-14, 0, 8), "col": "#4ade80"},
		{"id": "arcane_table", "label": "[E] Arcane Infusion Table", "pos": Vector3(14, 0, -14), "col": "#a855f7"},
		{"id": "loom_tailor", "label": "[E] Loom & Rig Tailor", "pos": Vector3(16, 0, -6), "col": "#ec4899"},
		{"id": "electronics_bench", "label": "[E] Electronics Bench", "pos": Vector3(16, 0, 2), "col": "#22d3ee"},
		{"id": "campfire", "label": "[E] Campfire & Kitchen", "pos": Vector3(12, 0, -10), "col": "#fbbf24"},
		{"id": "inventory", "label": "[E] Stash Terminal (Tab)", "pos": Vector3(-6, 0, -14), "col": "#60a5fa"},
		{"id": "contraption_garage", "label": "[E] Contraption Garage Pad", "pos": Vector3(20, 0, 12), "col": "#38bdf8"},
		{"id": "blueprint_library", "label": "[E] Blueprint Terminal (P)", "pos": Vector3(10, 0, 14), "col": "#c084fc"},
		{"id": "fishing_pond", "label": "[E] Citadel Koi Basin (Fish)", "pos": Vector3(-8, 0, 22), "col": "#2dd4bf"},
	]
	for st: Dictionary in station_defs:
		var spos: Vector3 = st["pos"]
		var sid: String = str(st["id"])
		var col: Color = Color.html(str(st["col"]))
		_build_sculpted_station(parent, sid, spos, col, hull_mat, dark_trim, light_metal, brass_mat, anim)
		interactables.append({"kind": "station", "id": sid, "label": str(st["label"]), "pos": spos + Vector3(0, 1.0, 0), "range": 4.2})

	# =========================================================================
	# 8. HYDROPONICS GREENHOUSE BAY (visually upgrades across Lv 1-4)
	# =========================================================================
	var hydro_count: int = clampi(GameState.hydroponics_level * 2, 2, 8)
	var hydro_glass: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("snow", Color(0.65, 0.98, 0.9, 0.34), 0.08, 0.1, Color("#4ade80"), 0.25)
	hydro_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var plant_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("snow", Color("#22c55e"), 0.62, 0.05, Color("#4ade80"), 0.45)
	var uv_bar_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", Color("#a3e635"), 0.15, 0.1, Color("#84cc16"), 1.65)
	for h: int in range(hydro_count):
		var hx: float = -22.0 + float(h % 2) * 3.4
		var hz: float = 12.0 + float(h / 2) * 2.8
		var pod: Node3D = Node3D.new()
		pod.position = Vector3(hx, 0.0, hz)
		_add_box(pod, Vector3(2.4, 0.62, 1.6), Vector3(0.0, 0.31, 0.0), dark_trim)
		_add_box(pod, Vector3(2.2, 0.18, 1.4), Vector3(0.0, 0.68, 0.0), hull_mat)
		# Multi-tuft glowing foliage inside planter
		for leaf_i: int in range(3):
			_add_cyl(pod, 0.32, 0.16, 0.48, Vector3(float(leaf_i - 1) * 0.58, 0.96, 0.0), plant_mat, 6)
		# Translucent domed glass canopy + metal arch ribs + UV grow light bar
		_add_box(pod, Vector3(2.1, 0.88, 1.35), Vector3(0.0, 1.18, 0.0), hydro_glass)
		for rx: float in [-0.95, 0.0, 0.95]:
			_add_box(pod, Vector3(0.08, 0.94, 1.42), Vector3(rx, 1.2, 0.0), light_metal)
		_add_box(pod, Vector3(1.9, 0.08, 0.14), Vector3(0.0, 1.68, 0.0), uv_bar_mat)
		parent.add_child(pod)

	# =========================================================================
	# 9. TARGET RANGE DUMMIES (East-South wing)
	# =========================================================================
	var dummy_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", Color("#dc2626"), 0.38, 0.55, Color("#ef4444"), 0.35)
	for d: int in range(4):
		var dpos: Vector3 = Vector3(26.0, 1.0, -4.0 + float(d) * 3.2)
		var dummy: StaticBody3D = StaticBody3D.new()
		dummy.name = "TargetDummy_%d" % d
		dummy.position = dpos
		dummy.add_to_group("target_dummy")
		var training_target := TrainingTarget.new()
		training_target.configure(500.0, 100.0)
		dummy.set_meta("training_target", training_target)
		_add_cyl(dummy, 0.55, 0.68, 0.18, Vector3(0.0, -0.92, 0.0), dark_trim, 10)
		_add_cyl(dummy, 0.11, 0.16, 0.95, Vector3(0.0, -0.45, 0.0), light_metal, 8)
		_add_box(dummy, Vector3(0.86, 0.92, 0.34), Vector3(0.0, 0.28, 0.0), dummy_mat)
		_add_box(dummy, Vector3(0.42, 0.42, 0.38), Vector3(0.0, 0.32, 0.0), glow_amber)
		_add_box(dummy, Vector3(0.24, 0.22, 0.32), Vector3(-0.52, 0.58, 0.0), dark_trim)
		_add_box(dummy, Vector3(0.24, 0.22, 0.32), Vector3(0.52, 0.58, 0.0), dark_trim)
		_add_cyl(dummy, 0.22, 0.24, 0.42, Vector3(0.0, 0.98, 0.0), glow_amber, 10)
		var dcs: CollisionShape3D = CollisionShape3D.new()
		var dsh: BoxShape3D = BoxShape3D.new()
		dsh.size = Vector3(1.05, 2.0, 0.55)
		dcs.shape = dsh
		dummy.add_child(dcs)
		parent.add_child(dummy)

	# =========================================================================
	# 10. TROPHY GALLERY (Sculpted Pedestals + Rotating Boss Trophies)
	# =========================================================================
	for ti: int in range(Registry.BIOMES.size()):
		var b: Dictionary = Registry.BIOMES[ti]
		var trophy: Dictionary = b["boss"]["trophy"]
		var earned: bool = GameState.earned_trophies.has(str(trophy["id"]))
		var tx: float = -11.0 + float(ti) * 2.0
		var tpos: Vector3 = Vector3(tx, 0.0, 28.0)
		_add_cyl(parent, 0.65, 0.82, 0.22, tpos + Vector3(0.0, 0.11, 0.0), dark_trim, 8)
		_add_cyl(parent, 0.46, 0.56, 0.92, tpos + Vector3(0.0, 0.68, 0.0), hull_mat, 8)
		_add_cyl(parent, 0.6, 0.5, 0.14, tpos + Vector3(0.0, 1.18, 0.0), brass_mat if earned else dark_trim, 8)
		var tcol: Color = Color.html(str(b["boss"]["primary"])) if earned else Color("#475569")
		var tmat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", tcol, 0.2, 0.45, tcol, 1.45 if earned else 0.05)
		var tmesh: MeshInstance3D = _add_box(parent, Vector3(0.52, 0.52, 0.52), tpos + Vector3(0.0, 1.62, 0.0), tmat, Vector3(35.0, 45.0, 0.0))
		if earned:
			anim["spin_y"].append({"node": tmesh, "speed": 1.1})
			anim["bob"].append({"node": tmesh, "base_y": 1.62, "amp": 0.09, "freq": 2.2, "phase": float(ti) * 0.6})

	# =========================================================================
	# 11. 8 DETAILED ARTICULATED CITADEL NPCs (with Role Gear & Idle Anim)
	# =========================================================================
	for n_idx: int in range(Registry.CITADEL_NPCS.size()):
		var npc: Dictionary = Registry.CITADEL_NPCS[n_idx]
		var npos: Vector3 = npc["pos"]
		var ncol: Color = Color.html(str(npc["color"]))
		var nid: String = str(npc["id"])
		_build_articulated_npc(parent, nid, npos, ncol, hull_mat, dark_trim, light_metal, brass_mat, anim, n_idx)
		interactables.append({
			"kind": "npc",
			"id": str(npc["station"]),
			"npc_name": "%s (%s)" % [str(npc["name"]), str(npc["role"])],
			"npc_desc": str(npc["desc"]),
			"label": "[E] %s (%s) — %s" % [str(npc["name"]), str(npc["role"]), str(npc["desc"])],
			"pos": npos + Vector3(0, 1.2, 0),
			"range": 3.8,
		})

	parent.set_meta("citadel_anim", anim)
	return interactables


static func tick_citadel_animations(parent: Node3D, delta: float) -> void:
	if not is_instance_valid(parent) or not parent.has_meta("citadel_anim"):
		return
	var anim: Dictionary = parent.get_meta("citadel_anim")
	var t: float = float(anim["time"]) + delta
	anim["time"] = t
	var motion_scale: float=PresentationCatalog.motion_multiplier(GameState.accessibility,"citadel")

	for item: Dictionary in anim["spin_z"]:
		var n: Variant = item["node"]
		if is_instance_valid(n):
			(n as Node3D).rotation.z += delta * float(item["speed"]) * motion_scale
	for item: Dictionary in anim["spin_y"]:
		var n: Variant = item["node"]
		if is_instance_valid(n):
			(n as Node3D).rotation.y += delta * float(item["speed"]) * motion_scale
	for item: Dictionary in anim["spin_x"]:
		var n: Variant = item["node"]
		if is_instance_valid(n):
			(n as Node3D).rotation.x += delta * float(item["speed"]) * motion_scale
	for item: Dictionary in anim["bob"]:
		var n: Variant = item["node"]
		if is_instance_valid(n):
			var nd: Node3D = n
			nd.position.y = float(item["base_y"]) + sin(t * float(item["freq"]) + float(item["phase"])) * float(item["amp"]) * motion_scale
	for item: Dictionary in anim["pulse_scale"]:
		var n: Variant = item["node"]
		if is_instance_valid(n):
			var s: float = 1.0 + sin(t * float(item["freq"]) + float(item["phase"])) * float(item["amp"]) * motion_scale
			(n as Node3D).scale = Vector3(s, s, s)
	for item: Dictionary in anim["npcs"]:
		var torso: Variant = item["torso"]
		var head: Variant = item["head"]
		var ph: float = float(item["phase"])
		if is_instance_valid(torso):
			(torso as Node3D).position.y = float(item["base_y"]) + sin(t * 2.1 + ph) * 0.025 * motion_scale
		if is_instance_valid(head):
			(head as Node3D).rotation.y = sin(t * 0.75 + ph) * 0.28 * motion_scale
	for item: Dictionary in anim["orbit"]:
		var n: Variant = item["node"]
		if is_instance_valid(n):
			var ang: float = float(item["angle"]) + delta * float(item["speed"]) * motion_scale
			item["angle"] = ang
			var rad: float = float(item["radius"])
			var nd: Node3D = n
			nd.position = Vector3(cos(ang) * rad, float(item["y"]), sin(ang) * rad)
			nd.rotation.y = -ang


static func _build_sculpted_station(
	parent: Node3D,
	sid: String,
	pos: Vector3,
	col: Color,
	hull: Material,
	dark: Material,
	light_m: Material,
	brass: Material,
	anim: Dictionary
) -> void:
	var root: Node3D = Node3D.new()
	root.name = "Station_%s" % sid
	root.position = pos
	# Orient station cleanly to face toward the center medallion
	root.rotation.y = atan2(-pos.x, -pos.z)
	parent.add_child(root)
	if STATION_MOUNTS.has(sid):
		# Permanent facilities use the bare station key, not constructed machine ids.
		StationEffects.new().setup(root, sid, STATION_MOUNTS[sid])

	var accent: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("crystal", col, 0.16, 0.25, col, 1.55)
	var holo: ShaderMaterial = ArchitecturalKit.make_energy_mat(col, col.lightened(0.4), 7.0, 0.65, 0.65, 1.55, 0.0)
	var dark_stone: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("rock", Color("#394659"), 0.84, 0.12)
	var wood: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("timber", Color("#8c552b"), 0.75, 0.05)

	# Beveled metallic mounting pad under every station (except koi pond)
	if sid != "fishing_pond":
		_add_box(root, Vector3(2.85, 0.14, 2.05), Vector3(0.0, 0.07, 0.0), dark)
		_add_box(root, Vector3(2.92, 0.06, 2.12), Vector3(0.0, 0.03, 0.0), accent)

	match sid:
		"anvil_reforger":
			# Stepped forge plinth + sculpted horned anvil + heated ingot + quench barrel + hammer rack
			_add_box(root, Vector3(2.1, 0.36, 1.5), Vector3(0.0, 0.3, 0.0), dark_stone)
			_add_box(root, Vector3(0.68, 0.56, 0.58), Vector3(0.0, 0.74, 0.0), dark)
			_add_box(root, Vector3(1.48, 0.36, 0.66), Vector3(0.0, 1.16, 0.0), hull)
			_add_cyl(root, 0.05, 0.24, 0.78, Vector3(0.95, 1.2, 0.0), light_m, 8, Vector3(0.0, 0.0, 90.0))
			var ingot: MeshInstance3D = _add_box(root, Vector3(0.65, 0.12, 0.32), Vector3(-0.08, 1.4, 0.0), accent)
			anim["pulse_scale"].append({"node": ingot, "amp": 0.06, "freq": 3.4, "phase": 0.0})
			# Quenching barrel beside plinth
			_add_cyl(root, 0.36, 0.32, 0.78, Vector3(-1.12, 0.52, 0.32), wood, 10)
			_add_cyl(root, 0.31, 0.31, 0.06, Vector3(-1.12, 0.88, 0.32), ArchitecturalKit.make_pbr_mat("crystal", Color("#38bdf8"), 0.1, 0.2, Color("#38bdf8"), 0.8), 10)
			# Standing forge hammer
			_add_cyl(root, 0.035, 0.035, 0.88, Vector3(1.05, 0.6, 0.35), wood, 6, Vector3(0.0, 0.0, 16.0))
			_add_box(root, Vector3(0.28, 0.16, 0.16), Vector3(0.92, 1.02, 0.35), light_m, Vector3(0.0, 0.0, 16.0))

		"blast_furnace":
			# Armored octagonal smelter + pulsing molten firebox + grate bars + twin pipes + ribbed chimney
			_add_cyl(root, 1.15, 1.32, 1.85, Vector3(0.0, 1.05, -0.1), dark_stone, 8)
			_add_box(root, Vector3(1.6, 1.25, 0.36), Vector3(0.0, 0.92, 0.98), dark)
			var coals: MeshInstance3D = _add_box(root, Vector3(1.18, 0.78, 0.24), Vector3(0.0, 0.88, 1.08), accent)
			anim["pulse_scale"].append({"node": coals, "amp": 0.05, "freq": 4.2, "phase": 0.5})
			for gx: float in [-0.42, -0.14, 0.14, 0.42]:
				_add_box(root, Vector3(0.06, 0.82, 0.08), Vector3(gx, 0.88, 1.22), dark)
			# Ribbed smokestack & twin pressure pipes
			HqAssetKit.add_mesh(root, HqAssetKit.make_nozzle_mesh(0.76, 2.8, 14), Vector3(0.0, 3.1, -0.15), hull)
			for ry: float in [2.3, 3.0, 3.7]:
				_add_torus(root, 0.56, 0.68, Vector3(0.0, ry, -0.15), dark)
			_add_cyl(root, 0.36, 0.36, 0.26, Vector3(0.0, 4.55, -0.15), accent, 10)
			for sx: float in [-1.18, 1.18]:
				_add_cyl(root, 0.14, 0.14, 1.6, Vector3(sx, 1.2, 0.1), brass, 8)

		"brewing_lab":
			# Steel alchemy bench + 4 lathed glass distillation flasks + animated bubbling liquid cores + copper coils + holo formula
			_add_box(root, Vector3(2.4, 0.16, 1.35), Vector3(0.0, 0.96, 0.0), hull)
			for lx: float in [-1.05, 1.05]:
				for lz: float in [-0.55, 0.55]:
					_add_box(root, Vector3(0.14, 0.84, 0.14), Vector3(lx, 0.52, lz), dark)
			var glass: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("snow", Color(0.7, 1.0, 0.88, 0.42), 0.08, 0.15, col, 0.45)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var flask_m: ArrayMesh = HqAssetKit.make_flask_mesh(0.22, 0.60, 14)
			for fi: int in range(4):
				var fx: float = -0.82 + float(fi) * 0.55
				HqAssetKit.add_mesh(root, flask_m, Vector3(fx, 1.34, 0.1), glass)
				var liq: MeshInstance3D = _add_cyl(root, 0.15, 0.15, 0.22, Vector3(fx, 1.18, 0.1), accent, 10)
				anim["bob"].append({"node": liq, "base_y": 1.18, "amp": 0.035, "freq": 3.0 + float(fi) * 0.5, "phase": float(fi)})
			_add_cyl(root, 0.05, 0.05, 1.9, Vector3(0.0, 1.78, 0.1), brass, 8, Vector3(0.0, 0.0, 90.0))
			_add_box(root, Vector3(1.45, 0.72, 0.05), Vector3(0.0, 1.65, -0.42), holo, Vector3(-10.0, 0.0, 0.0))

		"arcane_table":
			# Hexagonal obsidian altar + brass inlay + 2 counter-rotating arcane rings + bobbing crystal + 4 corner pylons
			var obs: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("obsidian", Color("#2a194a"), 0.22, 0.48)
			_add_cyl(root, 0.98, 1.32, 1.02, Vector3(0.0, 0.62, 0.0), obs, 6)
			_add_torus(root, 0.96, 1.08, Vector3(0.0, 1.14, 0.0), brass)
			var r1: Node3D = Node3D.new()
			r1.position = Vector3(0.0, 1.92, 0.0)
			r1.rotation_degrees = Vector3(28.0, 0.0, 18.0)
			_add_torus(r1, 1.05, 1.18, Vector3.ZERO, accent)
			root.add_child(r1)
			anim["spin_y"].append({"node": r1, "speed": 1.1})
			var r2: Node3D = Node3D.new()
			r2.position = Vector3(0.0, 1.92, 0.0)
			r2.rotation_degrees = Vector3(-32.0, 45.0, -22.0)
			_add_torus(r2, 0.82, 0.92, Vector3.ZERO, ArchitecturalKit.make_pbr_mat("crystal", Color("#38bdf8"), 0.14, 0.2, Color("#38bdf8"), 1.65))
			root.add_child(r2)
			anim["spin_y"].append({"node": r2, "speed": -1.55})
			var crys: MeshInstance3D = _add_box(root, Vector3(0.42, 0.72, 0.42), Vector3(0.0, 1.92, 0.0), accent, Vector3(35.0, 45.0, 0.0))
			anim["spin_y"].append({"node": crys, "speed": 1.8})
			anim["bob"].append({"node": crys, "base_y": 1.92, "amp": 0.12, "freq": 2.4, "phase": 0.0})
			for c_i: int in range(4):
				var ca: float = float(c_i) * (TAU * 0.25) + PI * 0.25
				HqAssetKit.add_mesh(root, HqAssetKit.make_pillar_mesh(0.11, 0.95, 8), Vector3(cos(ca) * 1.15, 0.62, sin(ca) * 1.15), dark)
				_add_box(root, Vector3(0.14, 0.22, 0.14), Vector3(cos(ca) * 1.15, 1.22, sin(ca) * 1.15), accent)

		"campfire":
			# Stone hearth ring + crossed charred logs + layered flickering flame + wrought-iron tripod & hanging cauldron
			_add_torus(root, 0.88, 1.22, Vector3(0.0, 0.22, 0.0), dark_stone)
			_add_cyl(root, 0.11, 0.11, 1.25, Vector3(0.0, 0.26, 0.0), wood, 6, Vector3(0.0, 35.0, 90.0))
			_add_cyl(root, 0.11, 0.11, 1.25, Vector3(0.0, 0.26, 0.0), wood, 6, Vector3(0.0, -35.0, 90.0))
			var flame: MeshInstance3D = _add_cyl(root, 0.06, 0.44, 0.95, Vector3(0.0, 0.62, 0.0), accent, 7)
			anim["pulse_scale"].append({"node": flame, "amp": 0.14, "freq": 6.5, "phase": 0.2})
			# Tripod legs + hanging iron cauldron
			for ti: int in range(3):
				var ta: float = float(ti) * (TAU / 3.0)
				_add_cyl(root, 0.04, 0.05, 2.2, Vector3(cos(ta) * 0.72, 1.05, sin(ta) * 0.72), dark, 6, Vector3(sin(ta) * 20.0, 0.0, -cos(ta) * 20.0))
			_add_cyl(root, 0.36, 0.26, 0.46, Vector3(0.0, 1.12, 0.0), dark, 10)
			_add_cyl(root, 0.32, 0.32, 0.06, Vector3(0.0, 1.35, 0.0), ArchitecturalKit.make_pbr_mat("crystal", Color("#4ade80"), 0.15, 0.1, Color("#4ade80"), 1.3), 10)

		"fishing_pond":
			# Sculpted stone-rimmed basin + shimmering turquoise water + glowing lotus pads + lantern + orbiting koi
			_add_torus(root, 3.25, 3.85, Vector3(0.0, 0.36, 0.0), dark_stone)
			var water: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("snow", Color(0.14, 0.84, 0.92, 0.78), 0.08, 0.2, col, 0.55)
			water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_add_cyl(root, 3.35, 3.35, 0.18, Vector3(0.0, 0.24, 0.0), water, 24)
			for lp: Vector3 in [Vector3(1.2, 0.36, 0.6), Vector3(-1.4, 0.36, -0.8), Vector3(0.3, 0.36, -1.6)]:
				_add_cyl(root, 0.48, 0.48, 0.06, lp, ArchitecturalKit.make_pbr_mat("snow", Color("#22c55e"), 0.5, 0.05, Color("#4ade80"), 0.4), 10)
			# Orbiting glowing koi fish
			var koi: MeshInstance3D = _add_box(root, Vector3(0.16, 0.12, 0.46), Vector3(1.5, 0.28, 0.0), ArchitecturalKit.make_pbr_mat("crystal", Color("#fb923c"), 0.15, 0.1, Color("#fb923c"), 1.5))
			anim["orbit"].append({"node": koi, "radius": 1.65, "y": 0.28, "speed": 1.2, "angle": 0.0})
			# Stone lantern post at edge
			HqAssetKit.add_mesh(root, HqAssetKit.make_pillar_mesh(0.22, 1.45, 8), Vector3(-3.4, 0.72, 0.0), dark_stone)
			_add_box(root, Vector3(0.38, 0.38, 0.38), Vector3(-3.4, 1.62, 0.0), accent)

		"loom_tailor":
			# Heavy timber & brass loom frame + shimmering energy-weave tapestry + side thread spools + armor bust
			_add_box(root, Vector3(2.3, 0.24, 1.2), Vector3(0.0, 0.24, 0.0), wood)
			_add_box(root, Vector3(0.22, 2.35, 0.24), Vector3(-0.98, 1.38, 0.0), wood)
			_add_box(root, Vector3(0.22, 2.35, 0.24), Vector3(0.98, 1.38, 0.0), wood)
			_add_box(root, Vector3(2.35, 0.24, 0.28), Vector3(0.0, 2.48, 0.0), brass)
			_add_box(root, Vector3(1.65, 1.55, 0.06), Vector3(0.0, 1.46, 0.0), holo)
			for sp_y: float in [0.85, 1.35, 1.85]:
				_add_cyl(root, 0.14, 0.14, 0.24, Vector3(-1.24, sp_y, 0.0), accent, 8, Vector3(0.0, 0.0, 90.0))

		"workbench":
			# Heavy A-frame tactical workbench + tool pegboard + vise + illuminated drafting pad + articulated overhead lamp
			_add_box(root, Vector3(2.5, 0.18, 1.45), Vector3(0.0, 0.96, 0.0), hull)
			for lx: float in [-1.1, 1.1]:
				_add_box(root, Vector3(0.18, 0.88, 1.25), Vector3(lx, 0.52, 0.0), dark)
			_add_box(root, Vector3(2.35, 1.15, 0.1), Vector3(0.0, 1.62, -0.62), dark)
			_add_box(root, Vector3(1.85, 0.06, 0.92), Vector3(0.0, 1.07, 0.05), holo)
			# Hanging tools on pegboard
			for tx: float in [-0.7, -0.25, 0.25, 0.7]:
				_add_box(root, Vector3(0.12, 0.55, 0.08), Vector3(tx, 1.62, -0.52), light_m)
			# Overhead lamp hood
			_add_box(root, Vector3(2.2, 0.12, 0.35), Vector3(0.0, 2.28, -0.25), light_m)
			_add_box(root, Vector3(1.9, 0.06, 0.2), Vector3(0.0, 2.2, -0.25), accent)

		"blueprint_library":
			# Pedestal holo-projector emitting a rotating miniature wireframe building hologram
			HqAssetKit.add_mesh(root, HqAssetKit.make_pillar_mesh(0.92, 1.08, 8), Vector3(0.0, 0.65, 0.0), dark)
			_add_torus(root, 0.74, 0.86, Vector3(0.0, 1.2, 0.0), accent)
			var bp_holo: Node3D = Node3D.new()
			bp_holo.position = Vector3(0.0, 1.85, 0.0)
			_add_box(bp_holo, Vector3(0.75, 0.45, 0.75), Vector3(0.0, -0.1, 0.0), holo)
			_add_box(bp_holo, Vector3(0.45, 0.55, 0.45), Vector3(0.15, 0.35, 0.0), holo)
			_add_cyl(bp_holo, 0.08, 0.22, 0.65, Vector3(-0.22, 0.35, 0.12), accent, 6)
			root.add_child(bp_holo)
			anim["spin_y"].append({"node": bp_holo, "speed": 0.9})
			anim["bob"].append({"node": bp_holo, "base_y": 1.85, "amp": 0.08, "freq": 2.0, "phase": 1.0})

		"contraption_garage":
			# Octagonal illuminated vehicle gantry frame + diagnostic console
			_add_cyl(root, 2.6, 2.8, 0.16, Vector3(0.0, 0.16, 0.0), dark, 8)
			_add_torus(root, 2.45, 2.68, Vector3(0.0, 0.24, 0.0), accent)
			for gx: float in [-2.3, 2.3]:
				HqAssetKit.add_beveled_box(root, Vector3(0.32, 3.6, 0.38), Vector3(gx, 1.9, -1.2), hull, Vector3.ZERO, -1.0, true)
				_add_box(root, Vector3(0.36, 0.24, 0.42), Vector3(gx, 3.55, -1.2), brass)
			_add_box(root, Vector3(5.0, 0.36, 0.45), Vector3(0.0, 3.75, -1.2), dark)
			_add_box(root, Vector3(4.2, 0.14, 0.52), Vector3(0.0, 3.75, -1.2), accent)
			_add_box(root, Vector3(1.4, 0.78, 0.08), Vector3(0.0, 1.72, -1.1), holo)

		_:
			# Electronics Bench, Stash Terminal: sleek dual-screen holographic command kiosk
			HqAssetKit.add_beveled_box(root, Vector3(2.2, 1.05, 1.35), Vector3(0.0, 0.62, 0.0), hull, Vector3.ZERO, -1.0, true)
			_add_box(root, Vector3(2.35, 0.16, 1.45), Vector3(0.0, 1.18, 0.0), dark)
			_add_box(root, Vector3(1.85, 0.08, 0.95), Vector3(0.0, 1.28, 0.08), accent)
			# Twin angled floating holographic screens
			_add_box(root, Vector3(1.05, 0.72, 0.06), Vector3(-0.56, 1.82, -0.32), holo, Vector3(-12.0, 14.0, 0.0))
			_add_box(root, Vector3(1.05, 0.72, 0.06), Vector3(0.56, 1.82, -0.32), holo, Vector3(-12.0, -14.0, 0.0))
			# Floating security / data cube
			var cube: MeshInstance3D = _add_box(root, Vector3(0.28, 0.28, 0.28), Vector3(0.0, 2.38, -0.15), accent, Vector3(35.0, 45.0, 0.0))
			anim["spin_y"].append({"node": cube, "speed": 1.6})
			anim["bob"].append({"node": cube, "base_y": 2.38, "amp": 0.07, "freq": 2.5, "phase": pos.x})


static func _build_articulated_npc(
	parent: Node3D,
	nid: String,
	pos: Vector3,
	col: Color,
	hull: Material,
	dark: Material,
	light_m: Material,
	brass: Material,
	anim: Dictionary,
	idx: int
) -> void:
	var npc_root: Node3D = Node3D.new()
	npc_root.name = "NPC_%s" % nid
	npc_root.position = pos
	# Face toward the center of the Citadel / player spawn
	npc_root.rotation.y = atan2(-pos.x, -pos.z)
	parent.add_child(npc_root)

	var suit: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("hull_panel", col, 0.34, 0.52, col, 0.16)
	var accent_glow: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("circuit_vein", col.lightened(0.38), 0.14, 0.32, col.lightened(0.38), 1.75)
	var visor_mat: ShaderMaterial = HqAssetKit.make_visor_material(col.lightened(0.42), 1.85)
	var carbon_dark: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("carbon_weave", Color("#253447"), 0.38, 0.45)

	# Illuminated standing pad ring under NPC
	_add_cyl(npc_root, 0.65, 0.72, 0.06, Vector3(0.0, 0.03, 0.0), dark, 12)
	_add_torus(npc_root, 0.62, 0.68, Vector3(0.0, 0.06, 0.0), accent_glow)

	# Articulated Boots, Tapered Armored Greaves & Thighs
	var shin_m: ArrayMesh = HqAssetKit.make_armor_limb(0.42, 0.095, 0.105, 0.11, 10)
	var thigh_m: ArrayMesh = HqAssetKit.make_armor_limb(0.36, 0.112, 0.102, 0.095, 10)
	for side: float in [-1.0, 1.0]:
		var lx: float = side * 0.16
		_add_box(npc_root, Vector3(0.22, 0.18, 0.32), Vector3(lx, 0.12, 0.04), carbon_dark)
		HqAssetKit.add_mesh(npc_root, shin_m, Vector3(lx, 0.38, 0.0), hull)
		_add_box(npc_root, Vector3(0.18, 0.24, 0.2), Vector3(lx, 0.38, 0.05), suit)
		HqAssetKit.add_mesh(npc_root, thigh_m, Vector3(lx, 0.72, 0.0), carbon_dark)

	# Utility Belt & Waist Plate
	_add_box(npc_root, Vector3(0.54, 0.16, 0.34), Vector3(0.0, 0.88, 0.0), carbon_dark)
	_add_box(npc_root, Vector3(0.16, 0.12, 0.38), Vector3(0.0, 0.88, 0.02), brass)

	# Animated Upper Body Pivot (breathing)
	var torso: Node3D = Node3D.new()
	torso.position = Vector3(0.0, 1.24, 0.0)
	npc_root.add_child(torso)

	# Sculpted Cuirass Chestplate + Collar Guard + Glowing Core + Vented Backpack
	HqAssetKit.add_mesh(torso, HqAssetKit.make_torso_cuirass(Vector3(0.60, 0.66, 0.36)), Vector3.ZERO, suit)
	_add_box(torso, Vector3(0.46, 0.36, 0.39), Vector3(0.0, 0.08, 0.02), light_m)
	_add_box(torso, Vector3(0.18, 0.14, 0.42), Vector3(0.0, 0.12, 0.03), accent_glow)
	_add_box(torso, Vector3(0.42, 0.14, 0.36), Vector3(0.0, 0.34, -0.02), carbon_dark)
	HqAssetKit.add_beveled_box(torso, Vector3(0.38, 0.46, 0.22), Vector3(0.0, 0.04, -0.24), carbon_dark, Vector3.ZERO, -1.0, true)

	# Sculpted Shoulder Pauldrons + Tapered Arms + Gauntlets
	var npc_pad: ArrayMesh = HqAssetKit.make_pauldron_mesh(Vector3(0.30, 0.25, 0.34))
	var npc_arm_u: ArrayMesh = HqAssetKit.make_armor_limb(0.32, 0.088, 0.082, 0.075, 8)
	var npc_arm_l: ArrayMesh = HqAssetKit.make_armor_limb(0.30, 0.082, 0.078, 0.070, 8)
	for side: float in [-1.0, 1.0]:
		HqAssetKit.add_mesh(torso, npc_pad, Vector3(side * 0.42, 0.22, 0.0), suit, Vector3(0.0, 0.0, -side * 18.0))
		_add_box(torso, Vector3(0.28, 0.07, 0.32), Vector3(side * 0.44, 0.30, 0.0), light_m, Vector3(0.0, 0.0, -side * 18.0))
		HqAssetKit.add_mesh(torso, npc_arm_u, Vector3(side * 0.42, -0.02, 0.02), carbon_dark)
		HqAssetKit.add_mesh(torso, npc_arm_l, Vector3(side * 0.42, -0.28, 0.08), hull, Vector3(-16.0, 0.0, 0.0))

	# Animated Sculpted Helmet Head + Visor Shader
	var head: Node3D = Node3D.new()
	head.position = Vector3(0.0, 0.56, 0.0)
	torso.add_child(head)
	HqAssetKit.add_mesh(head, HqAssetKit.make_helmet_mesh(0.22), Vector3.ZERO, light_m)
	# Helmet chin guard, brow crest, curved glowing visor, and ear comms
	_add_box(head, Vector3(0.30, 0.12, 0.24), Vector3(0.0, -0.12, 0.08), carbon_dark)
	_add_box(head, Vector3(0.075, 0.11, 0.34), Vector3(0.0, 0.20, 0.0), suit)
	_add_box(head, Vector3(0.34, 0.11, 0.16), Vector3(0.0, 0.03, 0.16), visor_mat)
	_add_cyl(head, 0.07, 0.07, 0.46, Vector3.ZERO, carbon_dark, 8, Vector3(0.0, 0.0, 90.0))

	# Role-Specific Gear
	match nid:
		"vex":
			# Armorer: Glowing forge hammer held in right hand
			_add_cyl(torso, 0.03, 0.03, 0.95, Vector3(0.46, -0.18, 0.25), dark, 6, Vector3(24.0, 0.0, 0.0))
			_add_box(torso, Vector3(0.24, 0.18, 0.32), Vector3(0.46, 0.22, 0.44), accent_glow)
		"kora":
			# Chef: Crisp front apron plate & glowing culinary canister
			_add_box(torso, Vector3(0.48, 0.62, 0.06), Vector3(0.0, -0.26, 0.2), light_m)
			_add_cyl(torso, 0.12, 0.12, 0.42, Vector3(-0.18, 0.08, -0.34), brass, 8)
		"mirel":
			# Alchemist: Twin lathed glowing green serum flasks on back
			var serum_m: ArrayMesh = HqAssetKit.make_flask_mesh(0.11, 0.56, 10)
			HqAssetKit.add_mesh(torso, serum_m, Vector3(-0.14, 0.1, -0.34), accent_glow)
			HqAssetKit.add_mesh(torso, serum_m, Vector3(0.14, 0.1, -0.34), accent_glow)
		"tark":
			# Mechanic: Shoulder utility lamp + plasma wrench
			_add_cyl(torso, 0.03, 0.03, 0.68, Vector3(0.46, -0.26, 0.22), brass, 6, Vector3(55.0, 0.0, 0.0))
			_add_box(torso, Vector3(0.16, 0.16, 0.16), Vector3(-0.36, 0.42, 0.08), accent_glow)
		"sora":
			# Botanist: Glowing botanical specimen pod on back
			HqAssetKit.add_mesh(torso, HqAssetKit.make_flask_mesh(0.18, 0.56, 12), Vector3(0.0, 0.12, -0.34), accent_glow)
		"jett":
			# Scout: Recon cloak & sniper optic monocle
			_add_box(torso, Vector3(0.62, 0.88, 0.06), Vector3(0.0, -0.18, -0.26), carbon_dark, Vector3(10.0, 0.0, 0.0))
			HqAssetKit.add_mesh(head, HqAssetKit.make_barrel_mesh(0.18, 0.045, 8), Vector3(0.1, 0.04, 0.24), accent_glow, Vector3(90.0, 0.0, 0.0))
		"nyx":
			# Merchant: Floating holographic datapad beside left hand
			var pad: MeshInstance3D = _add_box(torso, Vector3(0.32, 0.24, 0.04), Vector3(-0.52, -0.12, 0.34), accent_glow, Vector3(-18.0, 20.0, 0.0))
			anim["bob"].append({"node": pad, "base_y": -0.12, "amp": 0.05, "freq": 2.6, "phase": float(idx)})
		"orin":
			# Lorekeeper: Rotating beveled arcane halo behind head + staff
			var halo: MeshInstance3D = _add_torus(head, 0.32, 0.38, Vector3(0.0, 0.12, -0.14), accent_glow)
			halo.rotation_degrees.x = 78.0
			anim["spin_z"].append({"node": halo, "speed": 1.4})
			HqAssetKit.add_mesh(torso, HqAssetKit.make_pillar_mesh(0.038, 1.75, 8), Vector3(0.52, -0.05, 0.18), brass)
			_add_box(torso, Vector3(0.2, 0.2, 0.2), Vector3(0.52, 0.88, 0.18), accent_glow, Vector3(45.0, 45.0, 0.0))

	anim["npcs"].append({"torso": torso, "head": head, "base_y": 1.24, "phase": float(idx) * 0.9})


static func _add_box(p: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return HqAssetKit.add_beveled_box(p, sz, pos, mat, rot_deg)


static func _add_cyl(p: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, segs: int = 12, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	p.add_child(mi)
	return mi


static func _add_torus(p: Node3D, inner_r: float, outer_r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var segs: int = 36 if outer_r > 30.0 else 24
	return HqAssetKit.add_mesh(p, HqAssetKit.make_portal_ring_mesh(inner_r, outer_r, -1.0, segs), pos, mat)
