class_name WorldDetails
extends RefCounted
## Spawns procedural resource nodes, salvage props, vaults, lore terminals, fishing basins,
## jump pads, explosive barrels, and 3 extraction beacons snapped cleanly to 3D terrain height.


const BOSS_SANCTUM_XZ := SectorLayout.ARENA
const VAULT_XZS := SectorLayout.VAULTS


static func get_threat_tier(pos: Vector3) -> int:
	var p2: Vector2 = Vector2(pos.x, pos.z)
	if p2.distance_to(BOSS_SANCTUM_XZ) <= 34.0:
		return 3
	for vx: Vector2 in VAULT_XZS:
		if p2.distance_to(vx) <= 24.0:
			return 3
	for vx2: Vector2 in VAULT_XZS:
		if p2.distance_to(vx2) <= 44.0:
			return 2
	if p2.distance_to(BOSS_SANCTUM_XZ) <= 56.0:
		return 2
	var dist_origin: float = p2.length()
	if dist_origin >= 42.0 and dist_origin <= 98.0:
		return 2
	return 1


static func get_threat_zone_info(tier: int) -> Dictionary:
	match clampi(tier, 1, 3):
		3:
			return {"tier": 3, "label": "RED ZONE · EXTREME RISK", "short": "TIER 3 · RED CORE", "color": "#fb7185"}
		2:
			return {"tier": 2, "label": "AMBER ZONE · HIGH LOOT", "short": "TIER 2 · AMBER", "color": "#fbbf24"}
		_:
			return {"tier": 1, "label": "GREEN ZONE · LOW RISK", "short": "TIER 1 · GREEN", "color": "#4ade80"}


static func _snap(x: float, z: float) -> Vector3:
	return Vector3(x, BiomeKits.get_terrain_height(x, z), z)


static func populate_sector_details(parent: Node3D, biome: Dictionary) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = str(biome.get("id", "sector")).hash() + 991

	var resource_nodes: Array[Dictionary] = []
	var salvage_props: Array[Dictionary] = []
	var interactables: Array[Dictionary] = []
	var barrels: Array[Dictionary] = []

	var sites := SectorLayout.sites(biome.id)
	var occupied: Array[Vector2] = []
	var feature := SectorLayout.feature(biome.id)
	var mat_keys: Array[String] = HarvestingEngine.materials_for_biome(str(biome.get("id", "")))
	var metal_dark: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("metal", Color("#1e293b"), 0.4, 0.72)

	# 28 Harvestable Resource Nodes (faceted crystal/ore clusters snapped to terrain)
	for i: int in range(28):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(16.0, 160.0)
		var at := SectorLayout.relocate(Vector2.from_angle(ang)*dist,sites,occupied)
		var pos := _snap(at.x,at.y)
		var mat_name: String = mat_keys[i % mat_keys.size()]
		var source_info: Dictionary = HarvestingEngine.get_source_info(mat_name, str(biome.get("id", "")))
		var mcol: Color = Color.html(str(Registry.MATERIALS[mat_name]["color"]))
		var node: StaticBody3D = StaticBody3D.new()
		node.name = "ResNode_%d" % i
		node.add_to_group("resource_node")

		var preset: String = "crystal" if int(Registry.MATERIALS[mat_name].get("tier", 1)) >= 4 else "rock"
		var ore_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat(preset, mcol, 0.35, 0.38, mcol, 0.42)
		var mi: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.45
		cm.bottom_radius = 1.05
		cm.height = 1.75
		cm.radial_segments = 6
		mi.mesh = cm
		mi.material_override = ore_mat
		mi.position = Vector3(0.0, 0.85, 0.0)
		node.add_child(mi)

		# Secondary angled crystal shard
		var shard: MeshInstance3D = MeshInstance3D.new()
		var scm: CylinderMesh = CylinderMesh.new()
		scm.top_radius = 0.14
		scm.bottom_radius = 0.42
		scm.height = 1.25
		scm.radial_segments = 5
		shard.mesh = scm
		shard.position = Vector3(0.55, 0.65, 0.25)
		shard.rotation_degrees = Vector3(16.0, 20.0, -24.0)
		shard.material_override = ore_mat
		node.add_child(shard)

		var cs: CollisionShape3D = CollisionShape3D.new()
		var sh: BoxShape3D = BoxShape3D.new()
		sh.size = Vector3(1.8, 1.75, 1.8)
		cs.shape = sh
		cs.position = Vector3(0.0, 0.85, 0.0)
		node.add_child(cs)
		node.position = pos
		node.set_meta("node_idx", i)
		parent.add_child(node)
		resource_nodes.append({"id": i, "mat": mat_name, "source_tier": int(source_info.get("source_tier", 1)), "biome_id": str(biome.get("id", "")), "sources": source_info.get("sources", []), "hp": 80.0, "max_hp": 80.0, "pos": pos, "node": node, "alive": true})

	# 14 Destructible Salvage Props (all 6 archetypes)
	for i: int in range(14):
		var arch: Dictionary = Registry.SALVAGE_ARCHETYPES[i % Registry.SALVAGE_ARCHETYPES.size()]
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(18.0, 140.0)
		var at := SectorLayout.relocate(Vector2.from_angle(ang)*dist,sites,occupied)
		var pos := _snap(at.x,at.y)
		var scol: Color = Color.html(str(arch["color"]))
		var prop: StaticBody3D = StaticBody3D.new()
		prop.name = "Salvage_%d" % i
		prop.add_to_group("salvage_prop")
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(1.6, 1.3, 1.6)
		mi.mesh = bm
		var spreset: String = "timber" if str(arch["id"]) == "timber_stack" else ("crystal" if str(arch["id"]) == "crystal_geode" else "metal")
		mi.material_override = ArchitecturalKit.make_pbr_mat(spreset, scol, 0.55, 0.35, scol, 0.25 if spreset == "crystal" else 0.0)
		mi.position = Vector3(0.0, 0.65, 0.0)
		prop.add_child(mi)
		var band: MeshInstance3D = MeshInstance3D.new()
		var bbm: BoxMesh = BoxMesh.new()
		bbm.size = Vector3(1.68, 0.16, 1.68)
		band.mesh = bbm
		band.position = Vector3(0.0, 0.65, 0.0)
		band.material_override = metal_dark
		prop.add_child(band)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var sh: BoxShape3D = BoxShape3D.new()
		sh.size = Vector3(1.6, 1.3, 1.6)
		cs.shape = sh
		cs.position = Vector3(0.0, 0.65, 0.0)
		prop.add_child(cs)
		prop.position = pos
		prop.set_meta("salvage_idx", i)
		parent.add_child(prop)
		var salvage_info: Dictionary = SalvageEngine.get_source_info(str(arch["id"]))
		salvage_props.append({"id": i, "arch": str(arch["id"]), "source_tier": int(salvage_info.get("source_tier", 1)), "sources": salvage_info.get("sources", []), "biome_id": str(biome.get("id", "")), "hp": float(arch["hp"]), "max_hp": float(arch["hp"]), "pos": pos, "node": prop, "mesh": mi, "alive": true})

	# 10 Explosive Barrels
	var barrel_mat: StandardMaterial3D = ArchitecturalKit.make_pbr_mat("metal", Color("#dc2626"), 0.35, 0.6, Color("#f97316"), 0.45)
	for i: int in range(10):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(22.0, 110.0)
		var at := SectorLayout.relocate(Vector2.from_angle(ang)*dist,sites,occupied)
		var pos := _snap(at.x,at.y)
		var barrel: StaticBody3D = StaticBody3D.new()
		barrel.name = "Barrel_%d" % i
		barrel.add_to_group("explosive_barrel")
		var mi: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.42
		cm.bottom_radius = 0.42
		cm.height = 1.25
		mi.mesh = cm
		mi.material_override = barrel_mat
		mi.position = Vector3(0.0, 0.62, 0.0)
		barrel.add_child(mi)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var sh: CylinderShape3D = CylinderShape3D.new()
		sh.radius = 0.45
		sh.height = 1.25
		cs.shape = sh
		cs.position = Vector3(0.0, 0.62, 0.0)
		barrel.add_child(cs)
		barrel.position = pos
		barrel.set_meta("barrel_idx", i)
		parent.add_child(barrel)
		barrels.append({"id": i, "pos": pos, "node": barrel, "alive": true})

	# 4 Conditional Tarkov Extraction Points (Perimeter, Powered Transit, Paid Sky-Skiff, Loud Flare / Rift Portal)
	var beacon_specs: Array[Dictionary] = [
		{
			"id": "exfil_perimeter",
			"name": "PERIMETER EXFIL",
			"type": "Perimeter",
			"xz": SectorLayout.EXITS.Perimeter,
			"col": "#4ade80",
			"mult_text": "1.0x",
			"req_text": "Always Open · 12s Quiet Hold",
			"label": "[E] Extract: Perimeter Exfil (Always Open · 12s · 1.0x)",
		},
		{
			"id": "exfil_powered",
			"name": "POWERED TRANSIT EXFIL",
			"type": "Powered",
			"xz": SectorLayout.EXITS.Powered,
			"col": "#38bdf8",
			"mult_text": "1.25x",
			"req_text": "Place Solar/Rift Gen <24m OR Flip Breaker",
			"label": "[E] Extract: Powered Transit (15s · 1.25x · Needs Power)",
		},
		{
			"id": "exfil_skiff",
			"name": "PAID SKY-SKIFF EXFIL",
			"type": "Skiff",
			"xz": SectorLayout.EXITS.Skiff,
			"col": "#fbbf24",
			"mult_text": "1.20x",
			"req_text": "150 cr OR 1 Beacon Token · 10s Airlift",
			"label": "[E] Extract: Paid Sky-Skiff (150cr/Token · 10s · 1.20x)",
		},
		{
			"id": "exfil_siege",
			"name": "LOUD FLARE / RIFT PORTAL",
			"type": "Loud",
			"xz": SectorLayout.EXITS.Loud,
			"col": "#c084fc",
			"mult_text": "1.50x / 1.80x",
			"req_text": "32s Loud (1.5x) or 24s Rift w/ Vault/Boss (1.8x)",
			"label": "[E] Extract: Loud Flare (32s · 1.5x) / Rift Portal (24s · 1.8x)",
		},
	]
	for bspec: Dictionary in beacon_specs:
		var xz: Vector2 = bspec["xz"]
		var bpos: Vector3 = _snap(xz.x, xz.y)
		var bcol: Color = Color.html(str(bspec["col"]))
		var pad: MeshInstance3D = MeshInstance3D.new()
		var padm: CylinderMesh = CylinderMesh.new()
		padm.top_radius = 4.6
		padm.bottom_radius = 5.2
		padm.height = 0.35
		pad.mesh = padm
		pad.position = bpos + Vector3(0.0, 0.16, 0.0)
		pad.material_override = metal_dark
		parent.add_child(pad)

		var pillar: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.35
		cm.bottom_radius = 0.9
		cm.height = 24.0
		pillar.mesh = cm
		pillar.position = bpos + Vector3(0.0, 12.0, 0.0)
		pillar.material_override = ArchitecturalKit.make_energy_mat(bcol, bcol.lightened(0.35), 10.0, 1.1, 0.52, 1.7)
		parent.add_child(pillar)
		interactables.append({
			"kind": "extract",
			"id": str(bspec["id"]),
			"exfil_name": str(bspec["name"]),
			"beacon_type": str(bspec["type"]),
			"mult_text": str(bspec["mult_text"]),
			"req_text": str(bspec["req_text"]),
			"color_hex": str(bspec["col"]),
			"breaker_flipped": false,
			"label": str(bspec["label"]),
			"pos": bpos + Vector3(0, 1.2, 0),
			"range": 5.5,
		})

		# Spawn nearby Breaker Switch 14m from Powered Transit Exfil
		if str(bspec["type"]) == "Powered":
			var br_pos: Vector3 = _snap(SectorLayout.BREAKER.x,SectorLayout.BREAKER.y)
			var br_box: MeshInstance3D = MeshInstance3D.new()
			var bbm: BoxMesh = BoxMesh.new()
			bbm.size = Vector3(1.1, 1.9, 0.7)
			br_box.mesh = bbm
			br_box.position = br_pos + Vector3(0.0, 0.95, 0.0)
			br_box.material_override = ArchitecturalKit.make_pbr_mat("metal", Color("#0284c7"), 0.3, 0.75, Color("#38bdf8"), 0.85)
			parent.add_child(br_box)
			interactables.append({
				"kind": "extract_breaker",
				"id": "breaker_powered_transit",
				"target_extract_id": "exfil_powered",
				"label": "[E] Flip Transit Power Breaker (Loud Alarm!)",
				"pos": br_pos + Vector3(0.0, 1.1, 0.0),
				"range": 4.2,
				"used": false,
			})

	# 2 Locked Vaults (Tier 3 Red Core caches)
	for vi: int in range(VAULT_XZS.size()):
		var vp: Vector3 = _snap(VAULT_XZS[vi].x, VAULT_XZS[vi].y)
		var vm: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(3.4, 2.8, 3.4)
		vm.mesh = bm
		vm.position = vp + Vector3(0, 1.4, 0)
		vm.material_override = ArchitecturalKit.make_pbr_mat("metal", Color("#d97706"), 0.32, 0.82, Color("#fbbf24"), 0.45)
		parent.add_child(vm)
		interactables.append({
			"kind": "vault",
			"id": "vault_%d" % vi,
			"label": "[E] Chrono-Hack Vault (Tier 3)",
			"pos": vp + Vector3(0, 1.4, 0),
			"range": 4.8,
			"used": false,
			"threat_tier": 3,
		})

	# 10 Searchable Loot Containers (Supply Crates, Weapon Cases, Medical Boxes, Tech Lockers)
	var container_defs: Array[Dictionary] = [
		{"ckind": "supply_crate", "col": "#0284c7", "em": "#38bdf8", "sz": Vector3(1.5, 0.9, 1.05)},
		{"ckind": "weapon_case", "col": "#be123c", "em": "#fb7185", "sz": Vector3(1.85, 0.72, 0.85)},
		{"ckind": "medical_box", "col": "#15803d", "em": "#4ade80", "sz": Vector3(1.15, 0.78, 0.95)},
		{"ckind": "tech_locker", "col": "#7e22ce", "em": "#c084fc", "sz": Vector3(1.25, 1.65, 0.95)},
	]
	var luck_mult: float = 1.35 if GameState.has_mutator("Double Loot") else 1.0
	for ci: int in range(10):
		var cdef: Dictionary = container_defs[ci % container_defs.size()]
		var ckind: String = str(cdef["ckind"])
		var cdist: float = rng.randf_range(16.0, 92.0) if ci < 4 else rng.randf_range(44.0, 118.0)
		var cang: float = float(ci) * (TAU / 10.0) + rng.randf_range(-0.25, 0.25)
		var regional: bool = ci < 4 and ckind == feature.cache
		var at: Vector2 = SectorLayout.SUPPLY if ci == 0 else feature.xz if regional else SectorLayout.relocate(Vector2.from_angle(cang)*cdist,sites,occupied)
		var cp := _snap(at.x,at.y)
		var ctier: int = get_threat_tier(cp)
		var csz: Vector3 = cdef["sz"]
		var cm2: MeshInstance3D = MeshInstance3D.new()
		var bm2: BoxMesh = BoxMesh.new()
		bm2.size = csz
		cm2.mesh = bm2
		cm2.position = cp + Vector3(0, csz.y * 0.5, 0)
		cm2.material_override = ArchitecturalKit.make_pbr_mat("metal", Color.html(str(cdef["col"])), 0.34, 0.68, Color.html(str(cdef["em"])), 0.48)
		parent.add_child(cm2)
		var rolled_items: Array[Dictionary] = LootEngine.roll_container_loot(ckind, ctier, luck_mult)
		var ctitle: String = LootEngine.get_container_title(ckind)
		interactables.append({
			"kind": "crate",
			"regional":regional,
			"container_kind": ckind,
			"title": ctitle,
			"id": "%s_%d" % [ckind, ci],
			"label": "[E] Search %s (T%d)" % [ctitle, ctier],
			"pos": cp + Vector3(0, 0.7, 0),
			"range": 4.2,
			"used": false,
			"threat_tier": ctier,
			"loot_items": rolled_items,
			"node": cm2,
		})

	# Lore Terminal
	var lore_pos: Vector3 = _snap(SectorLayout.LORE.x,SectorLayout.LORE.y)
	var lm: MeshInstance3D = MeshInstance3D.new()
	var lbm: BoxMesh = BoxMesh.new()
	lbm.size = Vector3(1.0, 2.2, 0.55)
	lm.mesh = lbm
	lm.position = lore_pos + Vector3(0, 1.1, 0)
	lm.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#a855f7"), 0.25, 0.4, Color("#c084fc"), 1.05)
	parent.add_child(lm)
	interactables.append({"kind": "lore", "id": "lore_%s" % str(biome["id"]), "label": "[E] Decode Rift Lore Terminal", "pos": lore_pos + Vector3(0, 1.0, 0), "range": 4.0, "used": false})

	# Fishing Basin
	var fish_pos: Vector3 = _snap(SectorLayout.BASIN.x,SectorLayout.BASIN.y)
	var fm: MeshInstance3D = MeshInstance3D.new()
	var fpm: CylinderMesh = CylinderMesh.new()
	fpm.top_radius = 6.5
	fpm.bottom_radius = 6.5
	fpm.height = 0.14
	fm.mesh = fpm
	fm.position = fish_pos + Vector3(0, 0.08, 0)
	fm.material_override = ArchitecturalKit.make_pbr_mat("snow", Color("#0ea5e9"), 0.12, 0.22, Color("#38bdf8"), 0.45)
	parent.add_child(fm)
	interactables.append({"kind": "fish_spot", "id": "fish_basin", "label": "[E] Cast Fishing Line", "pos": fish_pos + Vector3(0, 0.5, 0), "range": 7.5})

	# Jump Pad
	var jp_pos: Vector3 = _snap(SectorLayout.JUMP.x,SectorLayout.JUMP.y)
	var jpm: MeshInstance3D = MeshInstance3D.new()
	var jcm: CylinderMesh = CylinderMesh.new()
	jcm.top_radius = 1.65
	jcm.bottom_radius = 1.9
	jcm.height = 0.32
	jpm.mesh = jcm
	jpm.position = jp_pos + Vector3(0, 0.16, 0)
	jpm.material_override = ArchitecturalKit.make_pbr_mat("crystal", Color("#4ade80"), 0.22, 0.35, Color("#4ade80"), 1.05)
	parent.add_child(jpm)
	interactables.append({"kind": "jump_pad", "id": "jp_0", "label": "[E] Activate Jump Pad", "pos": jp_pos + Vector3(0, 0.5, 0), "range": 3.2})

	return {
		"resource_nodes": resource_nodes,
		"salvage_props": salvage_props,
		"interactables": interactables,
		"barrels": barrels,
	}
