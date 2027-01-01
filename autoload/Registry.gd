extends Node
## Immutable master database holding every static definition for Riftbound: Omni-Extraction.

const MAP_HALF: float = 760.0
const MAX_BOSS_HAZARDS: int = 28
const GRID_SIZE: float = 4.0
const MAX_SUPPORT_HOPS: int = 3
const STABILITY_BY_HOP: Array[int] = [100, 75, 50, 25, 0]
const ANCHOR_GROUND_Y: float = 0.15
const ZIP_MAX_DIST: float = 85.0
const GENERATOR_LINK_RADIUS: float = 18.0
const RELAY_LINK_RADIUS: float = 24.0
const OVERCLOCK_BONUS_MULT: float = 1.35

const RARITIES: Dictionary = {
	"Common": {"color": "#cbd5e1", "rank": 1, "base_durability": 120},
	"Uncommon": {"color": "#4ade80", "rank": 2, "base_durability": 150},
	"Rare": {"color": "#38bdf8", "rank": 3, "base_durability": 185},
	"Epic": {"color": "#c084fc", "rank": 4, "base_durability": 225},
	"Legendary": {"color": "#fbbf24", "rank": 5, "base_durability": 280},
	"Rift-Mythic": {"color": "#fb7185", "rank": 6, "base_durability": 360},
}

const ELEMENTS: Dictionary = {
	"Kinetic": {"color": "#e2e8f0"},
	"Fire": {"color": "#f97316"},
	"Ice": {"color": "#38bdf8"},
	"Shock": {"color": "#facc15"},
	"Acid": {"color": "#84cc16"},
	"Void": {"color": "#a855f7"},
}

const ELEMENTAL_REACTIONS: Array[Dictionary] = [
	{"a": "Fire", "b": "Ice", "name": "THERMAL SHATTER", "mult": 2.2, "color": "#fbbf24"},
	{"a": "Shock", "b": "Ice", "name": "SUPERCONDUCT", "mult": 2.0, "color": "#38bdf8"},
	{"a": "Acid", "b": "Fire", "name": "TOXIC BLAST", "mult": 2.3, "color": "#a3e635"},
	{"a": "Void", "b": "Kinetic", "name": "IMPLOSION", "mult": 2.1, "color": "#c084fc"},
	{"a": "Ice", "b": "Kinetic", "name": "CRISP SHATTER", "mult": 1.9, "color": "#7dd3fc"},
	{"a": "Shock", "b": "Acid", "name": "CHAIN OVERLOAD", "mult": 2.15, "color": "#facc15"},
]

const DIFFICULTIES: Dictionary = {
	"Standard": {"hp_mult": 0.72, "dmg_mult": 0.52, "loot_mult": 1.25, "color": "#4ade80"},
	"Veteran": {"hp_mult": 1.05, "dmg_mult": 0.85, "loot_mult": 1.60, "color": "#38bdf8"},
	"Nightmare": {"hp_mult": 1.50, "dmg_mult": 1.25, "loot_mult": 2.20, "color": "#c084fc"},
	"Chaos": {"hp_mult": 2.00, "dmg_mult": 1.65, "loot_mult": 3.00, "color": "#fb7185"},
}

const MUTATORS: Dictionary = {
	"Low Gravity": {"desc": "0.5x gravity", "loot_mult": 1.15, "gravity_mult": 0.5},
	"Double Loot": {"desc": "2x resource & drop yields", "loot_mult": 1.50, "yield_mult": 2.0},
	"Blood Moon": {"desc": "Crimson sky & +40% foes", "loot_mult": 1.40, "enemy_mult": 1.4},
	"Infinite Swarm": {"desc": "Continuous wave reinforcements", "loot_mult": 1.45},
	"Blade Mastery": {"desc": "+120% melee DMG bonus", "loot_mult": 1.35, "melee_mult": 2.2},
	"Overcharge": {"desc": "+30% weapon velocity & DMG", "loot_mult": 1.25, "dmg_mult": 1.3},
	"Fast Collapse": {"desc": "Storm shrinks 35% faster", "loot_mult": 1.35, "storm_mult": 1.35},
}

const WEATHER_STATES: Dictionary = {
	"Clear": {"fog_color": "#7aa4c4", "fog_density": 0.0014, "ambient": "#8cb2d1", "hazard_dps": 0.0},
	"Acid Rain": {"shot_audibility": 0.9, "fog_color": "#4d6b38", "fog_density": 0.0038, "ambient": "#769952", "hazard_dps": 4.0},
	"Sandstorm": {"shot_audibility": 0.8, "fog_color": "#c29248", "fog_density": 0.0055, "ambient": "#d4a65a", "hazard_dps": 3.0},
	"Blizzard": {"shot_audibility": 0.8, "fog_color": "#9ec5e6", "fog_density": 0.0052, "ambient": "#b8d9f5", "hazard_dps": 4.5},
	"Magnetic Surge": {"fog_color": "#4f46e5", "fog_density": 0.0035, "ambient": "#7c72ff", "hazard_dps": 3.5},
	"Meteor Shower": {"fog_color": "#7c2d12", "fog_density": 0.0032, "ambient": "#b45309", "hazard_dps": 5.5},
	"Blood Moon": {"fog_color": "#6b1525", "fog_density": 0.0040, "ambient": "#9f1239", "hazard_dps": 2.5},
}

const EXTRACTION_TYPES: Dictionary = {
	"Perimeter": {"label": "Perimeter Exfil", "hold": 12.0, "wave_interval": 16.0, "bonus": 0.0, "requires_key": false},
	"Powered": {"label": "Powered Transit Exfil", "hold": 15.0, "wave_interval": 11.0, "bonus": 0.25, "requires_key": false},
	"Skiff": {"label": "Paid Sky-Skiff Exfil", "hold": 10.0, "wave_interval": 12.0, "bonus": 0.20, "requires_key": false},
	"Loud": {"label": "Loud Flare Exfil", "hold": 32.0, "wave_interval": 7.5, "bonus": 0.50, "requires_key": false},
	"Stealth": {"label": "Side Tunnel", "hold": 18.0, "wave_interval": 11.0, "bonus": 0.15, "requires_key": false},
	"Rift": {"label": "Rift Portal Exfil", "hold": 24.0, "wave_interval": 7.0, "bonus": 0.80, "requires_key": true},
}

const EXTRACTION_METHODS: Array[String] = [
	"Helipad Flare", "Subterranean Subway", "Portal Beacon",
	"Grapple Skyhook", "Water Sub", "Train Car",
]

const BIOMES: Array[Dictionary] = [
	{
		"id": "shattered_metropolis", "name": "Shattered Metropolis", "subtitle": "Ruined Towers & Subway Vaults",
		"ground_color": "#3d4654", "accent_color": "#38bdf8", "sky_color": "#26344a", "weather": "Clear",
		"boss": {
			"id": "mecha_colossus", "name": "Mecha-Colossus", "title": "SECTOR 01 SIEGE TITAN",
			"element": "Fire", "primary": "#38bdf8", "secondary": "#f59e0b", "hp": 1800.0,
			"attacks": ["mortar_salvo", "shoulder_burst"],
			"trophy": {"id": "trophy_colossus", "name": "Colossus Core Plating", "value": 920, "perk": "+6% Max Shield", "stat": "shield_pct", "amount": 0.06},
		},
	},
	{
		"id": "neon_undercity", "name": "Neon Undercity", "subtitle": "Cyber Alleys & Server Farms",
		"ground_color": "#1e2236", "accent_color": "#22d3ee", "sky_color": "#14162b", "weather": "Magnetic Surge",
		"boss": {
			"id": "neon_leviathan", "name": "Neon Leviathan", "title": "CYBER-GRID SERPENT",
			"element": "Shock", "primary": "#22d3ee", "secondary": "#f43f5e", "hp": 2050.0,
			"attacks": ["cyber_laser_sweep", "emp_pulse_ring"],
			"trophy": {"id": "trophy_leviathan", "name": "Leviathan Optic Matrix", "value": 980, "perk": "+4% Crit Bonus", "stat": "crit_pct", "amount": 0.04},
		},
	},
	{
		"id": "verdant_canopy", "name": "Verdant Canopy", "subtitle": "Jungle Ruins & Ancient Temples",
		"ground_color": "#2a4731", "accent_color": "#4ade80", "sky_color": "#284d3b", "weather": "Clear",
		"boss": {
			"id": "ancient_stone_golem", "name": "Ancient Stone Golem", "title": "TEMPLE SENTINEL",
			"element": "Acid", "primary": "#4ade80", "secondary": "#a3e635", "hp": 2250.0,
			"attacks": ["boulder_slam", "thorn_volley"],
			"trophy": {"id": "trophy_golem", "name": "Golem Heartstone", "value": 1020, "perk": "+8% Loot Value", "stat": "loot_pct", "amount": 0.08},
		},
	},
	{
		"id": "sunken_coral_atoll", "name": "Sunken Coral Atoll", "subtitle": "Island Chains & Sunken Wrecks",
		"ground_color": "#25575a", "accent_color": "#2dd4bf", "sky_color": "#1d5b73", "weather": "Clear",
		"boss": {
			"id": "kraken_sub_mech", "name": "Kraken Sub-Mech", "title": "ABYSSAL DREADNOUGHT",
			"element": "Ice", "primary": "#2dd4bf", "secondary": "#38bdf8", "hp": 2400.0,
			"attacks": ["hydro_geysers", "homing_torpedoes"],
			"trophy": {"id": "trophy_kraken", "name": "Kraken Pressure Valve", "value": 1060, "perk": "+5% Move Speed", "stat": "speed_pct", "amount": 0.05},
		},
	},
	{
		"id": "cinder_spire_caldera", "name": "Cinder Spire Caldera", "subtitle": "Volcanic Basalt & Lava Rivers",
		"ground_color": "#3d2522", "accent_color": "#fb923c", "sky_color": "#4a1c14", "weather": "Meteor Shower",
		"boss": {
			"id": "magma_drake", "name": "Magma Drake", "title": "CALDERA WYRM",
			"element": "Fire", "primary": "#fb923c", "secondary": "#ef4444", "hp": 2650.0,
			"attacks": ["lava_meteors", "flame_breath_cone"],
			"trophy": {"id": "trophy_drake", "name": "Drake Ember Horn", "value": 1120, "perk": "+5% Weapon DMG", "stat": "dmg_pct", "amount": 0.05},
		},
	},
	{
		"id": "glacier_drift_station", "name": "Glacier Drift Station", "subtitle": "Arctic Labs & Aurora Skies",
		"ground_color": "#94b5cc", "accent_color": "#7dd3fc", "sky_color": "#3b6587", "weather": "Blizzard",
		"boss": {
			"id": "frost_titan", "name": "Frost Titan", "title": "CRYO MONOLITH",
			"element": "Ice", "primary": "#7dd3fc", "secondary": "#e0f2fe", "hp": 2800.0,
			"attacks": ["cryo_spike_ring", "blizzard_spiral"],
			"trophy": {"id": "trophy_titan", "name": "Titan Frost Core", "value": 1160, "perk": "+6% Max Shield", "stat": "shield_pct", "amount": 0.06},
		},
	},
	{
		"id": "rustbelt_badlands", "name": "Rustbelt Badlands", "subtitle": "Canyon Highways & Oil Rigs",
		"ground_color": "#6e4631", "accent_color": "#f59e0b", "sky_color": "#5e3b24", "weather": "Sandstorm",
		"boss": {
			"id": "war_rig_convoy", "name": "War Rig Convoy", "title": "CANYON JUGGERNAUT",
			"element": "Fire", "primary": "#f59e0b", "secondary": "#ef4444", "hp": 3000.0,
			"attacks": ["ramming_charge", "flak_shrapnel"],
			"trophy": {"id": "trophy_convoy", "name": "Convoy Supercharger", "value": 1200, "perk": "+5% Move Speed", "stat": "speed_pct", "amount": 0.05},
		},
	},
	{
		"id": "gilded_sand_sea", "name": "Gilded Sand Sea", "subtitle": "Buried Pyramids & Oasis Towns",
		"ground_color": "#b59153", "accent_color": "#fbbf24", "sky_color": "#8c6930", "weather": "Sandstorm",
		"boss": {
			"id": "pharaoh_automaton", "name": "Pharaoh Automaton", "title": "SOLAR SOVEREIGN",
			"element": "Fire", "primary": "#fbbf24", "secondary": "#fef08a", "hp": 3250.0,
			"attacks": ["solar_beams", "sandstorm_blind"],
			"trophy": {"id": "trophy_pharaoh", "name": "Pharaoh Solar Crown", "value": 1260, "perk": "+10% Extract XP", "stat": "xp_pct", "amount": 0.10},
		},
	},
	{
		"id": "astral_monolith", "name": "Astral Monolith", "subtitle": "Low-Grav Plateau & Starships",
		"ground_color": "#2f2447", "accent_color": "#a78bfa", "sky_color": "#1c1233", "weather": "Magnetic Surge",
		"boss": {
			"id": "astral_seraph", "name": "Astral Seraph", "title": "VOID-LIGHT ARBITER",
			"element": "Void", "primary": "#a78bfa", "secondary": "#ec4899", "hp": 3500.0,
			"attacks": ["gravity_vortex", "starfall_volley"],
			"trophy": {"id": "trophy_seraph", "name": "Seraph Halo Shard", "value": 1320, "perk": "+6% Crit Bonus", "stat": "crit_pct", "amount": 0.06},
		},
	},
	{
		"id": "whispering_mire", "name": "Whispering Mire", "subtitle": "Toxic Swamps & Stilt Ruins",
		"ground_color": "#2b3b24", "accent_color": "#84cc16", "sky_color": "#1f2e1d", "weather": "Acid Rain",
		"boss": {
			"id": "spore_matriarch", "name": "Spore Matriarch", "title": "TOXIC BROODLORD",
			"element": "Acid", "primary": "#84cc16", "secondary": "#a3e635", "hp": 3700.0,
			"attacks": ["toxic_spore_pools", "stalker_summon"],
			"trophy": {"id": "trophy_matriarch", "name": "Matriarch Spore Sac", "value": 1360, "perk": "+8% Loot Value", "stat": "loot_pct", "amount": 0.08},
		},
	},
	{
		"id": "clockwork_citadel", "name": "Clockwork Citadel", "subtitle": "Brass Gears & Airship Docks",
		"ground_color": "#54422c", "accent_color": "#fbbf24", "sky_color": "#45331f", "weather": "Clear",
		"boss": {
			"id": "clockwork_dreadnought", "name": "Clockwork Dreadnought", "title": "BRASS AUTOMATON LORD",
			"element": "Kinetic", "primary": "#fbbf24", "secondary": "#fb923c", "hp": 4000.0,
			"attacks": ["saw_gear_wave", "steam_vent_blast"],
			"trophy": {"id": "trophy_dreadnought", "name": "Dreadnought Mainspring", "value": 1450, "perk": "+5% Weapon DMG", "stat": "dmg_pct", "amount": 0.05},
		},
	},
	{
		"id": "zero_rift", "name": "The Zero-Rift", "subtitle": "Collapsing Endgame Mashup",
		"ground_color": "#261233", "accent_color": "#e879f9", "sky_color": "#170921", "weather": "Blood Moon",
		"boss": {
			"id": "zero_rift_sovereign", "name": "Zero-Rift Sovereign", "title": "ENDGAME SINGULARITY APEX",
			"element": "Void", "primary": "#e879f9", "secondary": "#f43f5e", "hp": 5400.0,
			"attacks": [
				"rift_sky_pulse", "starfall_volley", "mortar_salvo", "cyber_laser_sweep",
				"boulder_slam", "hydro_geysers", "lava_meteors", "cryo_spike_ring",
				"solar_beams", "gravity_vortex", "saw_gear_wave",
			],
			"trophy": {"id": "trophy_sovereign", "name": "Sovereign Rift Crown", "value": 2200, "perk": "+15% Loot & +15% XP", "stat": "loot_xp_pct", "amount": 0.15},
		},
	},
]

const CITADEL_NPCS: Array[Dictionary] = [
	{"id": "vex", "name": "Vex", "role": "Armorer", "desc": "Crafts ammo & repairs gear.", "station": "anvil_reforger", "color": "#f97316", "pos": Vector3(-14, 0, -8)},
	{"id": "kora", "name": "Kora", "role": "Chef", "desc": "Cooks buff meals passively.", "station": "campfire", "color": "#fbbf24", "pos": Vector3(14, 0, -8)},
	{"id": "mirel", "name": "Mirel", "role": "Alchemist", "desc": "Brews medkits & serums.", "station": "brewing_lab", "color": "#4ade80", "pos": Vector3(-16, 0, 6)},
	{"id": "tark", "name": "Tark", "role": "Mechanic", "desc": "Upgrades hover-skiffs & turrets.", "station": "contraption_garage", "color": "#38bdf8", "pos": Vector3(18, 0, 10)},
	{"id": "sora", "name": "Sora", "role": "Botanist", "desc": "Grows herbs in hydroponics.", "station": "hydroponics", "color": "#84cc16", "pos": Vector3(-18, 0, 16)},
	{"id": "jett", "name": "Jett", "role": "Scout", "desc": "Reveals hidden vault coordinates on tactical map.", "station": "hub_command", "color": "#22d3ee", "pos": Vector3(8, 0, -16)},
	{"id": "nyx", "name": "Nyx", "role": "Merchant", "desc": "Discounts mystery crates.", "station": "hub_command", "color": "#c084fc", "pos": Vector3(-8, 0, -16)},
	{"id": "orin", "name": "Orin", "role": "Lorekeeper", "desc": "Decodes Rift relic bonuses.", "station": "arcane_table", "color": "#a855f7", "pos": Vector3(16, 0, -18)},
]

const BACKPACK_TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Scout Pack", "slots": 12, "cost": 0, "mats": {}},
	{"level": 2, "name": "Trail Pack", "slots": 20, "cost": 420, "mats": {"Iron": 6, "Copper": 4}},
	{"level": 3, "name": "Exo-Hauler", "slots": 30, "cost": 960, "mats": {"Titanium": 4, "Cobalt": 4}},
	{"level": 4, "name": "Void Vault Pack", "slots": 44, "cost": 1850, "mats": {"Mithril": 3, "Aether Shard": 2}},
]

const SAFE_POCKET_TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Alpha Pouch", "slots": 2, "cost": 0, "mats": {}},
	{"level": 2, "name": "Beta Alpha Case", "slots": 4, "cost": 650, "mats": {"Silicon": 4, "Gold": 2}},
	{"level": 3, "name": "Gamma Lockbox", "slots": 6, "cost": 1450, "mats": {"Cobalt": 3, "Obsidian": 2}},
]

const STASH_TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Citadel Locker", "slots": 80, "cost": 0, "mats": {}},
	{"level": 2, "name": "Reinforced Bay", "slots": 140, "cost": 480, "mats": {"Iron": 8, "Wood": 10}},
	{"level": 3, "name": "Armored Vault", "slots": 220, "cost": 1120, "mats": {"Titanium": 5, "Silicon": 6}},
	{"level": 4, "name": "Chrono Archive", "slots": 340, "cost": 2150, "mats": {"Mithril": 4, "Aether Shard": 2}},
]

const QUEUE_SPEED_TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Standard", "speed_mult": 1.0, "cost": 0, "mats": {}},
	{"level": 2, "name": "Overclocked", "speed_mult": 1.35, "cost": 520, "mats": {"Copper": 6, "Silicon": 4}},
	{"level": 3, "name": "Servo Lines", "speed_mult": 1.75, "cost": 1180, "mats": {"Titanium": 4, "Cobalt": 4}},
	{"level": 4, "name": "Chrono-Forge", "speed_mult": 2.35, "cost": 2240, "mats": {"Rift Core": 1, "Mithril": 3}},
]

const HYDROPONICS_TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Dual Planters", "yield_per_raid": 2, "cost": 0, "mats": {}},
	{"level": 2, "name": "Quad Rack", "yield_per_raid": 4, "cost": 440, "mats": {"Wood": 8, "Copper": 4}},
	{"level": 3, "name": "Bio-Terrace", "yield_per_raid": 7, "cost": 980, "mats": {"Iron": 6, "Quartz": 4}},
	{"level": 4, "name": "Solar Greenhouse", "yield_per_raid": 11, "cost": 1780, "mats": {"Titanium": 4, "Aether Shard": 1}},
]

const WEAPONS: Dictionary = {
	"ar_vanguard": {"id": "ar_vanguard", "name": "Vanguard Pulse AR", "class": "Rifle", "rarity": "Common", "element": "Kinetic", "dmg": 30.0, "rof": 9.0, "mag": 36, "reload": 1.05, "range": 95.0, "spread": 0.014, "cost": 0, "pellets": 1},
	"tool_chrono": {"id": "tool_chrono", "name": "Chrono Multitool", "class": "Melee", "rarity": "Uncommon", "element": "Kinetic", "dmg": 46.0, "rof": 3.1, "mag": 0, "reload": 0.0, "range": 6.2, "spread": 0.0, "cost": 0, "harvest_tier": 3, "is_melee": true},
	"pistol_volt": {"id": "pistol_volt", "name": "Volt Sidearm", "class": "Pistol", "rarity": "Uncommon", "element": "Shock", "dmg": 36.0, "rof": 5.8, "mag": 18, "reload": 0.85, "range": 75.0, "spread": 0.016, "cost": 220, "pellets": 1},
	"smg_viper": {"id": "smg_viper", "name": "Viper Acid SMG", "class": "SMG", "rarity": "Rare", "element": "Acid", "dmg": 21.0, "rof": 14.0, "mag": 44, "reload": 1.05, "range": 65.0, "spread": 0.024, "cost": 480, "pellets": 1},
	"sg_breach": {"id": "sg_breach", "name": "Thermal Breacher", "class": "Shotgun", "rarity": "Rare", "element": "Fire", "dmg": 17.0, "rof": 1.65, "mag": 8, "reload": 1.45, "range": 40.0, "spread": 0.065, "cost": 620, "pellets": 7, "craftable": true},
	"dmr_glacier": {"id": "dmr_glacier", "name": "Glacier DMR", "class": "DMR", "rarity": "Epic", "element": "Ice", "dmg": 54.0, "rof": 3.1, "mag": 14, "reload": 1.45, "range": 120.0, "spread": 0.008, "cost": 920, "pellets": 1, "craftable": true},
	"sniper_void": {"id": "sniper_void", "name": "Null Vector Rail", "class": "Sniper", "rarity": "Legendary", "element": "Void", "dmg": 128.0, "rof": 0.95, "mag": 6, "reload": 1.9, "range": 165.0, "spread": 0.003, "cost": 1650, "pellets": 1, "craftable": true},
	"lmg_titan": {"id": "lmg_titan", "name": "Titan Shredder LMG", "class": "LMG", "rarity": "Epic", "element": "Fire", "dmg": 24.0, "rof": 10.5, "mag": 80, "reload": 2.3, "range": 95.0, "spread": 0.026, "cost": 1250, "pellets": 1},
	"energy_rift": {"id": "energy_rift", "name": "Aether Arc Cannon", "class": "Energy", "rarity": "Rift-Mythic", "element": "Shock", "dmg": 88.0, "rof": 2.6, "mag": 18, "reload": 1.6, "range": 130.0, "spread": 0.009, "cost": 2800, "pellets": 1, "innate": "Chain Lightning", "craftable": true},
	"launch_nova": {"id": "launch_nova", "name": "Solaris Launcher", "class": "Launcher", "rarity": "Legendary", "element": "Fire", "dmg": 145.0, "rof": 0.85, "mag": 4, "reload": 2.1, "range": 110.0, "spread": 0.015, "cost": 2100, "pellets": 1, "innate": "Explosive Rounds", "special": "rocket"},
	"bow_cryo": {"id": "bow_cryo", "name": "Frostwind Bow", "class": "Bow", "rarity": "Rare", "element": "Ice", "dmg": 76.0, "rof": 1.6, "mag": 12, "reload": 0.9, "range": 115.0, "spread": 0.006, "cost": 720, "pellets": 1},
	"melee_katana": {"id": "melee_katana", "name": "Rift Edge Blade", "class": "Melee", "rarity": "Legendary", "element": "Void", "dmg": 95.0, "rof": 3.6, "mag": 0, "reload": 0.0, "range": 6.8, "spread": 0.0, "cost": 1800, "harvest_tier": 6, "is_melee": true, "innate": "Vampiric"},
	"melee_rift_katana": {"id": "melee_rift_katana", "name": "Rift Katana", "class": "Melee", "rarity": "Rift-Mythic", "element": "Void", "dmg": 112.0, "rof": 4.4, "mag": 0, "reload": 0.0, "range": 7.4, "spread": 0.0, "cost": 2400, "harvest_tier": 6, "is_melee": true, "innate": "Vampiric", "special": "lunge_arc"},
	"melee_seismic_hammer": {"id": "melee_seismic_hammer", "name": "Seismic War Hammer", "class": "Melee", "rarity": "Epic", "element": "Kinetic", "dmg": 138.0, "rof": 1.35, "mag": 0, "reload": 0.0, "range": 7.8, "spread": 0.0, "cost": 1150, "harvest_tier": 5, "is_melee": true, "special": "ground_slam"},
	"melee_cryo_saw": {"id": "melee_cryo_saw", "name": "Cryo Chain Saw", "class": "Melee", "rarity": "Epic", "element": "Ice", "dmg": 24.0, "rof": 12.0, "mag": 0, "reload": 0.0, "range": 6.0, "spread": 0.0, "cost": 1100, "harvest_tier": 5, "is_melee": true, "innate": "Frostbite", "special": "cryo_shred"},
	"smg_twin_pulse": {"id": "smg_twin_pulse", "name": "Twin Pulse SMGs", "class": "SMG", "rarity": "Epic", "element": "Shock", "dmg": 18.0, "rof": 18.0, "mag": 64, "reload": 1.3, "range": 68.0, "spread": 0.028, "cost": 1050, "pellets": 1, "special": "akimbo"},
	"pistol_ricochet": {"id": "pistol_ricochet", "name": "Ricochet Revolver", "class": "Pistol", "rarity": "Rare", "element": "Kinetic", "dmg": 64.0, "rof": 2.8, "mag": 6, "reload": 1.15, "range": 96.0, "spread": 0.010, "cost": 680, "pellets": 1, "special": "ricochet"},
	"sg_flak_burst": {"id": "sg_flak_burst", "name": "Flak Burst Shotgun", "class": "Shotgun", "rarity": "Epic", "element": "Fire", "dmg": 22.0, "rof": 1.5, "mag": 6, "reload": 1.65, "range": 52.0, "spread": 0.055, "cost": 1180, "pellets": 5, "special": "flak_bounce"},
	"ar_gravity_carbine": {"id": "ar_gravity_carbine", "name": "Gravity Carbine", "class": "Rifle", "rarity": "Legendary", "element": "Void", "dmg": 34.0, "rof": 7.4, "mag": 32, "reload": 1.25, "range": 105.0, "spread": 0.012, "cost": 1750, "pellets": 1, "special": "gravity_pull"},
	"sniper_void_lance": {"id": "sniper_void_lance", "name": "Void Lance Sniper", "class": "Sniper", "rarity": "Rift-Mythic", "element": "Void", "dmg": 162.0, "rof": 0.85, "mag": 5, "reload": 2.0, "range": 210.0, "spread": 0.001, "cost": 2950, "pellets": 1, "innate": "Overcharge", "special": "pierce_beam"},
	"launch_swarm_pod": {"id": "launch_swarm_pod", "name": "Swarm Rocket Pod", "class": "Launcher", "rarity": "Rift-Mythic", "element": "Fire", "dmg": 64.0, "rof": 1.0, "mag": 9, "reload": 2.2, "range": 120.0, "spread": 0.03, "cost": 2650, "pellets": 3, "special": "homing_swarm"},
	"melee_plasma_whip": {"id": "melee_plasma_whip", "name": "Plasma Whip Blade", "class": "Melee", "rarity": "Legendary", "element": "Shock", "dmg": 72.0, "rof": 2.9, "mag": 0, "reload": 0.0, "range": 11.5, "spread": 0.0, "cost": 1620, "harvest_tier": 5, "is_melee": true, "innate": "Chain Lightning", "special": "whip_slash"},
	"energy_solar_beam": {"id": "energy_solar_beam", "name": "Solar Beam Rifle", "class": "Energy", "rarity": "Legendary", "element": "Fire", "dmg": 19.0, "rof": 15.0, "mag": 60, "reload": 1.8, "range": 115.0, "spread": 0.004, "cost": 2250, "pellets": 1, "special": "ramping_beam"},
	"bow_chrono_xbow": {"id": "bow_chrono_xbow", "name": "Chrono Crossbow", "class": "Bow", "rarity": "Legendary", "element": "Shock", "dmg": 92.0, "rof": 1.75, "mag": 8, "reload": 1.1, "range": 135.0, "spread": 0.005, "cost": 1580, "pellets": 1, "special": "sticky_detonate"},
}

const ATTACHMENTS: Dictionary = {
	"holo_sight": {"id": "holo_sight", "name": "Holo Sight", "slot": "Optic", "spread_mult": 0.78, "range_add": 12.0, "cost": 180},
	"thermal_3x": {"id": "thermal_3x", "name": "Thermal 3x", "slot": "Optic", "dmg_mult": 1.08, "rof_mult": 0.96, "spread_mult": 0.62, "range_add": 26.0, "cost": 360},
	"rifled_long": {"id": "rifled_long", "name": "Rifled Long", "slot": "Barrel", "dmg_mult": 1.15, "rof_mult": 0.94, "spread_mult": 0.70, "range_add": 24.0, "cost": 320},
	"pulse_comp": {"id": "pulse_comp", "name": "Pulse Comp", "slot": "Barrel", "dmg_mult": 1.05, "rof_mult": 1.14, "spread_mult": 0.80, "range_add": 8.0, "cost": 300},
	"ext_drum": {"id": "ext_drum", "name": "Ext Drum", "slot": "Mag", "mag_add": 14, "spread_mult": 1.04, "cost": 260},
	"chrono_mag": {"id": "chrono_mag", "name": "Chrono Mag", "slot": "Mag", "dmg_mult": 1.05, "rof_mult": 1.12, "mag_add": 6, "spread_mult": 0.96, "cost": 420},
	"incendiary": {"id": "incendiary", "name": "Incendiary", "slot": "Ammo", "element": "Fire", "dmg_mult": 1.12, "cost": 340},
	"cryo_rounds": {"id": "cryo_rounds", "name": "Cryo Rounds", "slot": "Ammo", "element": "Ice", "dmg_mult": 1.06, "spread_mult": 0.92, "cost": 340},
	"emp_shock": {"id": "emp_shock", "name": "EMP Shock", "slot": "Ammo", "element": "Shock", "dmg_mult": 1.10, "cost": 360},
	"void_ap": {"id": "void_ap", "name": "Void AP", "slot": "Ammo", "element": "Void", "dmg_mult": 1.24, "rof_mult": 0.95, "mag_add": -2, "spread_mult": 0.85, "range_add": 10.0, "cost": 540},
}

const ABILITIES: Dictionary = {
	# Movement (6)
	"phase_blink": {"id": "phase_blink", "name": "Phase Blink", "slot": "Movement", "cd": 4.5, "element": "Void", "cost": 0, "energy_cost": 20, "tags": ["movement"], "effect": "phase_blink", "desc": "Blink forward 14m through space."},
	"tether_surge": {"id": "tether_surge", "name": "Tether Surge", "slot": "Movement", "cd": 5.5, "element": "Kinetic", "cost": 300, "energy_cost": 25, "tags": ["movement", "speed"], "effect": "tether_surge", "desc": "Grapple surge forward with speed boost."},
	"rocket_hover": {"id": "rocket_hover", "name": "Rocket Hover", "slot": "Movement", "cd": 6.0, "element": "Fire", "cost": 450, "energy_cost": 30, "tags": ["movement", "aerial"], "effect": "rocket_hover", "desc": "Vertical thruster launch and hover."},
	"chrono_rewind": {"id": "chrono_rewind", "name": "Chrono-Rewind", "slot": "Movement", "cd": 11.0, "element": "Ice", "cost": 850, "energy_cost": 35, "tags": ["movement", "recovery"], "effect": "chrono_rewind", "desc": "Rewind position and restore recent HP."},
	"wall_dash": {"id": "wall_dash", "name": "Wall Dash", "slot": "Movement", "cd": 3.6, "element": "Kinetic", "cost": 380, "energy_cost": 18, "tags": ["movement", "impact"], "effect": "wall_dash", "desc": "High-impulse horizontal dash."},
	"shadow_step": {"id": "shadow_step", "name": "Shadow Step", "slot": "Movement", "cd": 7.5, "element": "Void", "cost": 720, "energy_cost": 30, "tags": ["movement", "target", "crit"], "effect": "shadow_step", "desc": "Warp 22m behind aimed enemy with crit buff."},
	# Tactical (11)
	"void_vortex": {"id": "void_vortex", "name": "Void Vortex", "slot": "Tactical", "cd": 8.0, "element": "Void", "cost": 0, "energy_cost": 25, "tags": ["area", "pull"], "effect": "void_vortex", "desc": "Pull nearby foes into a Void singularity."},
	"aegis_dome": {"id": "aegis_dome", "name": "Aegis Dome", "slot": "Tactical", "cd": 12.0, "element": "Ice", "cost": 350, "energy_cost": 30, "tags": ["shield", "defense"], "effect": "aegis_dome", "desc": "Deploy protective dome restoring shields."},
	"flame_wave": {"id": "flame_wave", "name": "Flame Wave", "slot": "Tactical", "cd": 6.5, "element": "Fire", "cost": 400, "energy_cost": 22, "tags": ["area", "prime_fire"], "effect": "flame_wave", "desc": "Sweeping cone of fire priming foes."},
	"arc_overload": {"id": "arc_overload", "name": "Arc Overload", "slot": "Tactical", "cd": 7.0, "element": "Shock", "cost": 500, "energy_cost": 26, "tags": ["chain", "stun"], "effect": "arc_overload", "desc": "Chain lightning burst around player."},
	"acid_barrage": {"id": "acid_barrage", "name": "Acid Barrage", "slot": "Tactical", "cd": 7.5, "element": "Acid", "cost": 420, "energy_cost": 26, "tags": ["area", "strip_shield"], "effect": "acid_barrage", "desc": "Corrosive volley stripping armor."},
	"kinetic_lift": {"id": "kinetic_lift", "name": "Kinetic Lift", "slot": "Tactical", "cd": 7.0, "element": "Void", "cost": 580, "energy_cost": 24, "tags": ["target", "control"], "effect": "kinetic_lift", "desc": "Levitate & hurl enemy or explosive barrel."},
	"elemental_parry": {"id": "elemental_parry", "name": "Elemental Parry", "slot": "Tactical", "cd": 5.0, "element": "Shock", "cost": 520, "energy_cost": 18, "tags": ["defense", "reflect"], "effect": "elemental_parry", "desc": "0.55s reflect guard for 3x crit & stagger."},
	"bullet_time": {"id": "bullet_time", "name": "Bullet-Time", "slot": "Tactical", "cd": 13.0, "element": "Ice", "cost": 780, "energy_cost": 35, "tags": ["slow", "defense"], "effect": "bullet_time", "desc": "Slow enemy/projectile speed to 30% for 4s."},
	"holo_decoy": {"id": "holo_decoy", "name": "Holo Decoy", "slot": "Tactical", "cd": 11.0, "element": "Shock", "cost": 480, "energy_cost": 28, "tags": ["summon", "noise"], "effect": "holo_decoy", "desc": "Taunts foes for 6s then detonates."},
	"micro_missiles": {"id": "micro_missiles", "name": "Micro-Missiles", "slot": "Tactical", "cd": 8.5, "element": "Fire", "cost": 650, "energy_cost": 32, "tags": ["projectile", "area"], "effect": "micro_missiles", "desc": "Launch 6 homing micro-rockets."},
	"cryo_wall": {"id": "cryo_wall", "name": "Cryo Wall", "slot": "Tactical", "cd": 9.5, "element": "Ice", "cost": 540, "energy_cost": 30, "tags": ["barrier", "slow"], "effect": "cryo_wall", "desc": "Raise ice barrier blocking bolts & slowing foes."},
	# Utility (7)
	"recon_pulse": {"id": "recon_pulse", "name": "Recon Pulse", "slot": "Utility", "cd": 9.0, "element": "Shock", "cost": 0, "energy_cost": 18, "tags": ["scan", "intel"], "effect": "recon_pulse", "desc": "Scan nearby foes, vaults, and loot."},
	"pocket_turret": {"id": "pocket_turret", "name": "Pocket Turret", "slot": "Utility", "cd": 14.0, "element": "Kinetic", "cost": 500, "energy_cost": 30, "tags": ["summon", "defense"], "effect": "pocket_turret", "desc": "Deploy temporary sentry turret."},
	"emp_blast": {"id": "emp_blast", "name": "EMP Blast", "slot": "Utility", "cd": 10.0, "element": "Shock", "cost": 450, "energy_cost": 28, "tags": ["area", "stun", "strip_shield"], "effect": "emp_blast", "desc": "Shatter shields and stun nearby foes."},
	"cloak_field": {"id": "cloak_field", "name": "Cloak Field", "slot": "Utility", "cd": 13.0, "element": "Void", "cost": 600, "energy_cost": 30, "tags": ["stealth", "crit"], "effect": "cloak_field", "desc": "Temporary invisibility and stealth crit."},
	"loot_magnet": {"id": "loot_magnet", "name": "Loot Magnet", "slot": "Utility", "cd": 10.0, "element": "Shock", "cost": 420, "energy_cost": 22, "tags": ["scan", "loot"], "effect": "loot_magnet", "desc": "Pull loot within 36m & ping nearest vault."},
	"portable_pad": {"id": "portable_pad", "name": "Portable Pad", "slot": "Utility", "cd": 8.5, "element": "Kinetic", "cost": 390, "energy_cost": 20, "tags": ["movement", "summon"], "effect": "portable_pad", "desc": "Deploy high-impulse jump pad."},
	"hack_pulse": {"id": "hack_pulse", "name": "Hack Pulse", "slot": "Utility", "cd": 16.0, "element": "Shock", "cost": 750, "energy_cost": 34, "tags": ["control", "faction"], "effect": "hack_pulse", "desc": "Disable automata & convert 1 friendly for 12s."},
	# Ultimate (7)
	"orbital_rail": {"id": "orbital_rail", "name": "Orbital Rail", "slot": "Ultimate", "cd": 22.0, "element": "Shock", "cost": 0, "energy_cost": 45, "tags": ["area", "target", "impact"], "effect": "orbital_rail", "desc": "Call down orbital railgun strike."},
	"supernova": {"id": "supernova", "name": "Supernova", "slot": "Ultimate", "cd": 24.0, "element": "Fire", "cost": 700, "energy_cost": 50, "tags": ["area", "prime_fire"], "effect": "supernova", "desc": "Massive solar shockwave around player."},
	"time_stop": {"id": "time_stop", "name": "Time-Stop", "slot": "Ultimate", "cd": 26.0, "element": "Ice", "cost": 900, "energy_cost": 50, "tags": ["area", "slow", "stun"], "effect": "time_stop", "desc": "Freeze all nearby foes for 5s."},
	"berserk_fury": {"id": "berserk_fury", "name": "Berserk Fury", "slot": "Ultimate", "cd": 22.0, "element": "Kinetic", "cost": 800, "energy_cost": 45, "tags": ["damage", "lifesteal"], "effect": "berserk_fury", "desc": "Infinite mag, lifesteal, and turbo RoF."},
	"heavy_mech_drop": {"id": "heavy_mech_drop", "name": "Heavy Mech Drop", "slot": "Ultimate", "cd": 34.0, "element": "Fire", "cost": 1100, "energy_cost": 60, "tags": ["summon", "vehicle"], "effect": "heavy_mech_drop", "desc": "Pilot armored 3D walker for 22s with miniguns + rockets."},
	"phantom_overdrive": {"id": "phantom_overdrive", "name": "Phantom Overdrive", "slot": "Ultimate", "cd": 26.0, "element": "Void", "cost": 950, "energy_cost": 48, "tags": ["movement", "damage", "invulnerable"], "effect": "phantom_overdrive", "desc": "6s lunging void slashes + invulnerability."},
	"gravity_well": {"id": "gravity_well", "name": "Gravity Well", "slot": "Ultimate", "cd": 28.0, "element": "Void", "cost": 1050, "energy_cost": 55, "tags": ["area", "pull", "damage"], "effect": "gravity_well", "desc": "Black hole pull & catastrophic implosion."},
}

const COMPANIONS: Dictionary = {
	"none": {"id": "none", "name": "None", "cost": 0, "desc": "Deploy solo.", "color": "#94a3b8"},
	"robo_dog": {"id": "robo_dog", "name": "Robo-Dog", "cost": 0, "desc": "Fires pulse bolts at hostiles.", "color": "#38bdf8", "dmg": 18.0, "range": 26.0, "support_health": 100.0},
	"mini_drone": {"id": "mini_drone", "name": "Mini-Drone", "cost": 450, "desc": "Auto-shields & pings threats.", "color": "#22d3ee", "dmg": 12.0, "range": 30.0, "shield_regen": 6.0, "support_health": 70.0},
	"crystal_fox": {"id": "crystal_fox", "name": "Crystal Fox", "cost": 650, "desc": "Boosts loot luck & elemental arcs.", "color": "#c084fc", "dmg": 22.0, "range": 24.0, "loot_bonus": 0.12, "support_health": 80.0},
	"hover_cat": {"id": "hover_cat", "name": "Hover-Cat", "cost": 550, "desc": "Fast energy claws.", "color": "#fbbf24", "dmg": 26.0, "range": 14.0, "support_health": 80.0},
	"wolf": {"id": "wolf", "name": "Wolf", "cost": 500, "desc": "Fierce melee companion.", "color": "#f97316", "dmg": 32.0, "range": 10.0, "support_health": 110.0},
}

const SKILL_TRACKS: Array[String] = ["Combat", "Survival", "Crafting", "Engineering", "Tech", "Exploration"]
const ENEMY_FACTIONS: Array[String] = ["Raiders", "Automata", "Wildlife", "Cultists", "Syndicate", "Boss"]

const ENEMY_ARCHETYPES: Dictionary = {
	"grunt": {"hp": 95.0, "shield": 0.0, "armor": 0.05, "dmg": 12.0, "speed": 5.4, "detect": 34.0, "range": 24.0, "color": "#ef4444", "xp": 28},
	"rusher": {"hp": 75.0, "shield": 0.0, "dmg": 18.0, "speed": 8.4, "detect": 38.0, "range": 3.2, "color": "#f97316", "xp": 32},
	"sniper": {"hp": 80.0, "shield": 30.0, "armor": 0.18, "dmg": 26.0, "speed": 4.2, "detect": 52.0, "range": 48.0, "color": "#a855f7", "xp": 42},
	"drone": {"hp": 70.0, "shield": 45.0, "armor": 0.12, "dmg": 14.0, "speed": 7.2, "detect": 40.0, "range": 28.0, "color": "#22d3ee", "xp": 36},
	"hound": {"hp": 65.0, "shield": 0.0, "dmg": 16.0, "speed": 9.2, "detect": 36.0, "range": 2.6, "color": "#84cc16", "xp": 30},
	"cultist": {"hp": 110.0, "shield": 50.0, "armor": 0.15, "dmg": 20.0, "speed": 5.0, "detect": 40.0, "range": 30.0, "color": "#ec4899", "xp": 48},
	"assassin": {"hp": 100.0, "shield": 40.0, "armor": 0.10, "dmg": 28.0, "speed": 9.5, "detect": 42.0, "range": 4.0, "color": "#f43f5e", "xp": 56},
	"boss": {"hp": 1800.0, "shield": 450.0, "armor": 0.35, "dmg": 34.0, "speed": 5.8, "detect": 75.0, "range": 42.0, "color": "#fbbf24", "xp": 350},
}

const MATERIALS: Dictionary = {
	"Wood": {"tier": 1, "rarity": "Common", "value": 15, "color": "#a16207"},
	"Stone": {"tier": 1, "rarity": "Common", "value": 20, "color": "#94a3b8"},
	"Coal": {"tier": 1, "rarity": "Common", "value": 28, "color": "#334155"},
	"Copper": {"tier": 2, "rarity": "Uncommon", "value": 40, "color": "#d97706"},
	"Iron": {"tier": 2, "rarity": "Uncommon", "value": 55, "color": "#cbd5e1"},
	"Sulfur": {"tier": 2, "rarity": "Uncommon", "value": 65, "color": "#eab308"},
	"Silicon": {"tier": 3, "rarity": "Rare", "value": 75, "color": "#38bdf8"},
	"Quartz": {"tier": 3, "rarity": "Rare", "value": 90, "color": "#e0f2fe"},
	"Gold": {"tier": 3, "rarity": "Rare", "value": 95, "color": "#facc15"},
	"Cobalt": {"tier": 4, "rarity": "Epic", "value": 120, "color": "#2563eb"},
	"Obsidian": {"tier": 4, "rarity": "Epic", "value": 130, "color": "#581c87"},
	"Titanium": {"tier": 4, "rarity": "Epic", "value": 150, "color": "#94a3b8"},
	"Uranium": {"tier": 5, "rarity": "Legendary", "value": 185, "color": "#84cc16"},
	"Mithril": {"tier": 5, "rarity": "Legendary", "value": 240, "color": "#67e8f9"},
	"Aether Shard": {"tier": 6, "rarity": "Rift-Mythic", "value": 320, "color": "#c084fc"},
	"Rift Core": {"tier": 6, "rarity": "Rift-Mythic", "value": 480, "color": "#fb7185"},
}

const MULTITOOLS: Array[Dictionary] = [
	{"tier": 1, "id": "tool_t1", "name": "Timber Hatchet-Pick", "rarity": "Common", "max_tier": 2, "yield_mult": 1.0, "speed_mult": 1.0, "dmg_mult": 1.0, "cost": 0, "mats": {}},
	{"tier": 2, "id": "tool_t2", "name": "Stone-Edge Extractor", "rarity": "Uncommon", "max_tier": 3, "yield_mult": 1.05, "speed_mult": 1.15, "dmg_mult": 1.22, "cost": 180, "mats": {"Wood": 4, "Stone": 6}},
	{"tier": 3, "id": "tool_t3", "name": "Forged Iron Multitool", "rarity": "Rare", "max_tier": 4, "yield_mult": 1.10, "speed_mult": 1.32, "dmg_mult": 1.48, "cost": 420, "mats": {"Iron": 6, "Copper": 4}},
	{"tier": 4, "id": "tool_t4", "name": "Titanium Bore-Pick", "rarity": "Epic", "max_tier": 5, "yield_mult": 1.25, "speed_mult": 1.50, "dmg_mult": 1.75, "cost": 880, "mats": {"Titanium": 5, "Cobalt": 4}},
	{"tier": 5, "id": "tool_t5", "name": "Plasma Cutter-Drill", "rarity": "Legendary", "max_tier": 6, "yield_mult": 1.45, "speed_mult": 1.75, "dmg_mult": 2.10, "cost": 1650, "mats": {"Uranium": 3, "Mithril": 3}},
	{"tier": 6, "id": "tool_t6", "name": "Chrono-Mythic Omni-Tool", "rarity": "Rift-Mythic", "max_tier": 6, "yield_mult": 1.75, "speed_mult": 2.05, "dmg_mult": 2.50, "cost": 2900, "mats": {"Aether Shard": 3, "Rift Core": 1}},
]

const SALVAGE_ARCHETYPES: Array[Dictionary] = [
	{"id": "supply_crate", "name": "Supply Shipping Crate", "hp": 60.0, "drops": ["Iron", "Copper", "Wood"], "color": "#d97706"},
	{"id": "derelict_frame", "name": "Derelict Salvage Frame", "hp": 85.0, "drops": ["Iron", "Titanium", "Silicon"], "color": "#64748b"},
	{"id": "cable_conduit", "name": "Cable Conduit Box", "hp": 55.0, "drops": ["Copper", "Silicon", "Gold"], "color": "#0284c7"},
	{"id": "fossil_mound", "name": "Ancient Fossil Mound", "hp": 70.0, "drops": ["Stone", "Coal", "Sulfur"], "color": "#a8a29e"},
	{"id": "timber_stack", "name": "Reinforced Timber Stack", "hp": 50.0, "drops": ["Wood", "Coal", "Iron"], "color": "#854d0e"},
	{"id": "crystal_geode", "name": "Fractured Crystal Geode", "hp": 110.0, "drops": ["Quartz", "Cobalt", "Aether Shard"], "color": "#a855f7"},
]

const SHAPED_RECIPES_2X2: Array[Dictionary] = [
	{"id":"field_splint","name":"Field Splint","grid":2,"pattern":["Wood","Iron","","Wood"],"output":"Field Splint","qty":1,"rarity":"Common","value":55},
	{"id": "field_medkit", "name": "Field Medkit", "grid": 2, "pattern": ["Wood", "Coal", "Copper", ""], "output": "Field Medkit", "qty": 1, "rarity": "Common", "value": 85},
	{"id": "nano_shield_cell", "name": "Nano-Shield Cell", "grid": 2, "pattern": ["Copper", "Silicon", "", ""], "output": "Nano-Shield Cell", "qty": 1, "rarity": "Uncommon", "value": 110},
	{"id": "reinforced_plank", "name": "Reinforced Timber Plank", "grid": 2, "pattern": ["Wood", "Wood", "Iron", ""], "output": "Reinforced Timber Plank", "qty": 2, "rarity": "Common", "value": 60},
	{"id": "flare_beacon", "name": "Flare Beacon", "grid": 2, "pattern": ["Sulfur", "Coal", "Copper", ""], "output": "Flare Beacon", "qty": 1, "rarity": "Uncommon", "value": 95},
	{"id": "light_pylon_kit", "name": "Light Pylon Kit", "grid": 2, "pattern": ["Quartz", "Copper", "Iron", ""], "output": "Light Pylon Kit", "qty": 1, "rarity": "Uncommon", "value": 105},
	{"id": "bandage_roll", "name": "Bandage Roll", "grid": 2, "pattern": ["Wood", "Wood", "", ""], "output": "Bandage Roll", "qty": 2, "rarity": "Common", "value": 40},
	{"id": "scrap_ammo_pack", "name": "Scrap Ammo Pack", "grid": 2, "pattern": ["Iron", "Sulfur", "Iron", "Sulfur"], "output": "Scrap Ammo Pack", "qty": 1, "rarity": "Common", "value": 75},
	{"id": "quick_lockpick", "name": "Quick Lockpick Pin", "grid": 2, "pattern": ["Iron", "Copper", "", ""], "output": "Quick Lockpick Pin", "qty": 1, "rarity": "Uncommon", "value": 90},
]

const SHAPED_RECIPES_3X3: Array[Dictionary] = [
	{"id": "steel_alloy_plate", "name": "Steel Alloy Plate", "grid": 3, "pattern": ["Iron", "Coal", "Iron", "", "Iron", "", "", "", ""], "output": "Steel Alloy Plate", "qty": 1, "rarity": "Rare", "value": 210},
	{"id": "titanium_chassis", "name": "Titanium Chassis", "grid": 3, "pattern": ["Titanium", "Iron", "Titanium", "Iron", "", "Iron", "Titanium", "Iron", "Titanium"], "output": "Titanium Chassis", "qty": 1, "rarity": "Epic", "value": 480},
	{"id": "optical_scope_core", "name": "Optical Scope Core", "grid": 3, "pattern": ["", "Quartz", "", "Silicon Wafer", "Conductive Gold Wire", "", "", "Quartz", ""], "output": "Optical Scope Core", "qty": 1, "rarity": "Rare", "value": 340},
	{"id": "plasma_capacitor", "name": "Plasma Capacitor", "grid": 3, "pattern": ["Copper", "Silicon", "Copper", "Cobalt", "Gold", "Cobalt", "Copper", "Silicon", "Copper"], "output": "Plasma Capacitor", "qty": 1, "rarity": "Epic", "value": 520},
	{"id": "heavy_shield_battery", "name": "Heavy Shield Battery", "grid": 3, "pattern": ["Silicon", "Cobalt", "Silicon", "Copper", "Quartz", "Copper", "Silicon", "Cobalt", "Silicon"], "output": "Heavy Shield Battery", "qty": 1, "rarity": "Epic", "value": 440},
	{"id": "tactical_turret_kit", "name": "Tactical Turret Kit", "grid": 3, "pattern": ["Iron", "Silicon", "Iron", "Copper", "Titanium", "Copper", "Iron", "Iron", "Iron"], "output": "Tactical Turret Kit", "qty": 1, "rarity": "Epic", "value": 490},
	{"id": "cryo_grenade_pack", "name": "Cryo Grenade Pack", "grid": 3, "pattern": ["", "Quartz", "", "Iron", "Cobalt", "Iron", "", "Quartz", ""], "output": "Cryo Grenade Pack", "qty": 2, "rarity": "Rare", "value": 290},
	{"id": "emp_core", "name": "EMP Core", "grid": 3, "pattern": ["Copper", "Gold", "Copper", "Silicon", "Uranium", "Silicon", "Copper", "Gold", "Copper"], "output": "EMP Core", "qty": 1, "rarity": "Legendary", "value": 640},
	{"id": "void_stabilizer", "name": "Void Stabilizer", "grid": 3, "pattern": ["Obsidian", "Aether Shard", "Obsidian", "Mithril", "Quartz", "Mithril", "Obsidian", "Aether Shard", "Obsidian"], "output": "Void Stabilizer", "qty": 1, "rarity": "Rift-Mythic", "value": 980},
	{"id": "mythic_relic_case", "name": "Mythic Relic Case", "grid": 3, "pattern": ["Mithril", "Rift Core", "Mithril", "Titanium", "Aether Shard", "Titanium", "Mithril", "Titanium", "Mithril"], "output": "Mythic Relic Case", "qty": 1, "rarity": "Rift-Mythic", "value": 1450},
]

const STATION_WEAPON_RECIPES: Array[Dictionary] = [
	{"weapon_id": "sg_breach", "station": "workbench", "mats": {"Forged Iron Bar": 2, "Sulfur": 2, "Copper Ingot": 1}, "cost": 200},
	{"weapon_id": "dmr_glacier", "station": "anvil_reforger", "mats": {"Cobalt-Titanium Plate": 1, "Optical Scope Core": 1}, "cost": 350},
	{"weapon_id": "sniper_void", "station": "anvil_reforger", "mats": {"Void Stabilizer": 1, "Mithril-Aether Bar": 1, "Silicon Wafer": 1}, "cost": 600},
	{"weapon_id": "energy_rift", "station": "arcane_table", "mats": {"Plasma Capacitor": 1, "Stabilized Rift Ingot": 1, "Mythic Relic Case": 1}, "cost": 900},
]

const FURNACE_FUELS: Dictionary = {
	"Timber Fuel": {"mat": "Wood", "burn_time": 15.0, "speed": 1.0, "high_temp": false},
	"Coal Coke": {"mat": "Coal", "burn_time": 35.0, "speed": 1.25, "high_temp": false},
	"Sulfur Charge": {"mat": "Sulfur", "burn_time": 45.0, "speed": 1.55, "high_temp": false},
	"Uranium Cell": {"mat": "Uranium", "burn_time": 90.0, "speed": 2.25, "high_temp": true},
	"Rift Core Fuel": {"mat": "Rift Core", "burn_time": 90.0, "speed": 2.25, "high_temp": true},
}

const SMELT_RECIPES: Array[Dictionary] = [
	{"id": "copper_ingot", "name": "Copper Ingot", "inputs": {"Copper": 2}, "time": 6.0, "high_temp": false, "value": 95, "rarity": "Uncommon"},
	{"id": "forged_iron_bar", "name": "Forged Iron Bar", "inputs": {"Iron": 2}, "time": 7.0, "high_temp": false, "value": 125, "rarity": "Uncommon"},
	{"id": "tempered_steel_alloy", "name": "Tempered Steel Alloy", "inputs": {"Iron": 2, "Coal": 1}, "time": 9.0, "high_temp": false, "value": 180, "rarity": "Rare"},
	{"id": "conductive_gold_wire", "name": "Conductive Gold Wire", "inputs": {"Gold": 1, "Copper": 2}, "time": 9.0, "high_temp": false, "value": 210, "rarity": "Rare"},
	{"id": "silicon_wafer", "name": "Silicon Wafer", "inputs": {"Silicon": 2, "Quartz": 1}, "time": 10.0, "high_temp": false, "value": 250, "rarity": "Rare"},
	{"id": "volcanic_obsidian_glass", "name": "Volcanic Obsidian Glass", "inputs": {"Obsidian": 2}, "time": 11.0, "high_temp": false, "value": 300, "rarity": "Epic"},
	{"id": "cobalt_titanium_plate", "name": "Cobalt-Titanium Plate", "inputs": {"Cobalt": 2, "Titanium": 2}, "time": 13.0, "high_temp": false, "value": 420, "rarity": "Epic"},
	{"id": "enriched_uranium_rod", "name": "Enriched Uranium Rod", "inputs": {"Uranium": 2, "Iron": 2}, "time": 24.0, "high_temp": true, "value": 540, "rarity": "Legendary"},
	{"id": "mithril_aether_bar", "name": "Mithril-Aether Bar", "inputs": {"Mithril": 2, "Aether Shard": 1}, "time": 18.0, "high_temp": true, "value": 720, "rarity": "Legendary"},
	{"id": "stabilized_rift_ingot", "name": "Stabilized Rift Ingot", "inputs": {"Rift Core": 1, "Mithril": 2, "Aether Shard": 1}, "time": 22.0, "high_temp": true, "value": 1150, "rarity": "Rift-Mythic"},
]

const TEMPER_TIERS: Array[Dictionary] = [
	{"from": 0, "to": 1, "cost": 180, "primary": {"Tempered Steel Alloy": 1}},
	{"from": 1, "to": 2, "cost": 340, "primary": {"Conductive Gold Wire": 2}},
	{"from": 2, "to": 3, "cost": 620, "primary": {"Cobalt-Titanium Plate": 2}},
	{"from": 3, "to": 4, "cost": 1050, "primary": {"Mithril-Aether Bar": 2}},
	{"from": 4, "to": 5, "cost": 1680, "primary": {"Stabilized Rift Ingot": 1, "Mithril-Aether Bar": 1}},
]

const POTIONS: Array[Dictionary] = [
	{"id": "antidote_vial", "name": "Antidote Vial", "duration": 35.0, "brew_time": 8.0, "mats": {"Wood": 2, "Sulfur": 1}, "effect": "acid_immune", "desc": "Cleanses Acid/Spore DoTs + Acid Immunity.", "color": "#84cc16"},
	{"id": "thermal_tonic", "name": "Thermal Tonic", "duration": 45.0, "brew_time": 10.0, "mats": {"Coal": 2, "Quartz": 1}, "effect": "thermal_resist", "desc": "65% Cold/Lava/Storm DMG reduction (0.35x env DMG).", "color": "#38bdf8"},
	{"id": "night_vision_brew", "name": "Night-Vision Brew", "duration": 50.0, "brew_time": 11.0, "mats": {"Quartz": 2, "Silicon": 1}, "effect": "night_vision", "desc": "Emerald tactical vision brightening dark/fog zones.", "color": "#4ade80"},
	{"id": "kinetic_speed_serum", "name": "Kinetic Speed Serum", "duration": 30.0, "brew_time": 10.0, "mats": {"Sulfur": 2, "Copper": 1}, "effect": "speed_boost", "desc": "+38% move/sprint speed & +60% stamina regen.", "color": "#facc15"},
	{"id": "phantom_stealth_elixir", "name": "Phantom Stealth Elixir", "duration": 30.0, "brew_time": 14.0, "mats": {"Obsidian": 1, "Quartz": 2}, "effect": "stealth", "desc": "-55% enemy detection radius + silent footsteps.", "color": "#a855f7"},
	{"id": "astral_low_grav_flask", "name": "Astral Low-Grav Flask", "duration": 35.0, "brew_time": 15.0, "mats": {"Cobalt": 1, "Quartz": 2}, "effect": "low_grav", "desc": "-45% gravity + 1.32x jump & glide height.", "color": "#c084fc"},
	{"id": "berserker_overdrive_stim", "name": "Berserker Overdrive Stim", "duration": 25.0, "brew_time": 16.0, "mats": {"Uranium": 1, "Sulfur": 2}, "effect": "dmg_boost", "desc": "+32% weapon DMG & 20% faster reload.", "color": "#ef4444"},
	{"id": "chrono_shield_elixir", "name": "Chrono Shield Elixir", "duration": 20.0, "brew_time": 14.0, "mats": {"Titanium": 1, "Silicon": 2}, "effect": "shield_regen", "desc": "Instant +80 Shield & +14/s shield regen.", "color": "#22d3ee"},
]

const INFUSIONS: Dictionary = {
	"Vampiric": {"values": [0.08, 0.12, 0.16], "desc": "Lifesteal on hit (8% / 12% / 16%)"},
	"Chain Lightning": {"values": [1, 2, 3], "arc_mults": [0.45, 0.55, 0.65], "desc": "1 / 2 / 3 jumps at 45% / 55% / 65% arc DMG"},
	"Frostbite": {"values": [0.25, 0.40, 0.55], "desc": "25% / 40% / 55% slow + Cryo prime"},
	"Explosive Rounds": {"radii": [4.5, 6.5, 8.5], "values": [0.45, 0.60, 0.75], "desc": "4.5m / 6.5m / 8.5m splash at 45% / 60% / 75% DMG"},
	"Auto-Smelt": {"values": [1, 2, 3], "desc": "+1 / +2 / +3 bonus smelted yield on harvest"},
	"Featherfall": {"values": [0.20, 0.35, 0.50], "desc": "20% / 35% / 50% glide buoyancy & soft landing"},
	"Swiftness": {"values": [0.06, 0.12, 0.18], "desc": "+6% / +12% / +18% move speed while held"},
	"Magnet": {"values": [3.0, 6.0, 10.0], "desc": "Hold this weapon to extend the Loot Magnet ability by 3 / 6 / 10 m."},
	"Unbreaking": {"values": [0.60, 0.75, 0.88], "desc": "-60% / -75% / -88% durability wear"},
	"Overcharge": {"values": [0.10, 0.18, 0.28], "desc": "+10% / +18% / +28% crit & elemental reaction DMG"},
	"Soulbound": {"values": [0.05, 0.10, 0.15], "desc": "Protected on death + 5% / 10% / 15% XP"},
}

const ARMOR_SETS: Dictionary = {
	"scavenger": {
		"id": "scavenger", "name": "Scavenger Weave", "rarity": "Common", "color": "#a8a29e",
		"hp": 15.0, "shield": 10.0, "bag_slots": 2, "kinetic_resist": 0.0, "hazard_resist": 0.0, "speed_bonus": 0.0, "detect_mult": 1.0,
		"effects":{"harvest_speed_bonus":0.10},
		"set_name": "Scavenger Instinct",
		"piece_cost": 120, "piece_mats": {"Wood": 3, "Iron": 2},
	},
	"vanguard": {
		"id": "vanguard", "name": "Vanguard Composite", "rarity": "Uncommon", "color": "#38bdf8",
		"hp": 35.0, "shield": 30.0, "bag_slots": 2, "kinetic_resist": 0.12, "hazard_resist": 0.05, "speed_bonus": 0.0, "detect_mult": 1.0,
		"effects":{"reload_mult":0.85,"regen_mult":1.15},
		"set_name": "Vanguard Cadence",
		"piece_cost": 280, "piece_mats": {"Steel Alloy Plate":1,"Copper Ingot":1},
	},
	"hazmat": {
		"id": "hazmat", "name": "Cryo-Thermal Hazmat", "rarity": "Rare", "color": "#facc15",
		"hp": 45.0, "shield": 40.0, "bag_slots": 3, "kinetic_resist": 0.10, "hazard_resist": 0.35, "speed_bonus": 0.0, "detect_mult": 1.0,
		"effects":{"storm_mult":0.60},
		"set_name": "Sealed Containment",
		"piece_cost": 520, "piece_mats": {"Silicon": 3, "Quartz": 3, "Cobalt": 2},
	},
	"shadow": {
		"id": "shadow", "name": "Shadow-Weave Recon", "rarity": "Epic", "color": "#a855f7",
		"hp": 40.0, "shield": 55.0, "bag_slots": 3, "kinetic_resist": 0.14, "hazard_resist": 0.15, "speed_bonus": 0.12, "detect_mult": 0.80,
		"effects":{"crit_bonus":0.25,"backstab_mult":1.25},
		"set_name": "Phantom Execution",
		"piece_cost": 840, "loom_tier":2, "piece_mats":{"Volcanic Obsidian Glass":1,"Cobalt-Titanium Plate":1},
	},
	"chrono_aegis": {
		"id": "chrono_aegis", "name": "Chrono-Aegis Mythic", "rarity": "Rift-Mythic", "color": "#fb7185",
		"hp": 75.0, "shield": 85.0, "bag_slots": 6, "kinetic_resist": 0.25, "hazard_resist": 0.30, "speed_bonus": 0.10, "detect_mult": 0.90,
		"effects":{"cd_mult":0.82,"extract_bonus":0.15},
		"set_name": "Chrono Sovereignty",
		"piece_cost": 1500, "loom_tier":3, "piece_mats":{"Mithril-Aether Bar":1,"Heavy Shield Battery":1},
	},
}

var armor_catalog := ArmorCatalog.new()

func _init() -> void:
	for id in ARMOR_SETS:
		var error := armor_catalog.register_family(ARMOR_SETS[id])
		if error != "": push_error(error)

const PROVISIONS := ["Rift Greens", "Sun Cap", "River Fillet", "Wild Meat", "Lotus Leaf", "Spring Water", "Aether Berry"]
const MEALS: Array[Dictionary] = [
	{"id":"rift_stew","name":"Rift Stew","hp":55.0,"shield":55.0,"buff":"shield_regen","duration":65.0,"mats":{"Rift Greens":1,"Sun Cap":1,"Wood":1},"desc":"+55 health and shield • shield recovery 65s"},
	{"id":"frost_guard_broth","name":"Frost-Guard Broth","hp":20.0,"shield":70.0,"buff":"thermal_resist","duration":95.0,"mats":{"River Fillet":1,"Spring Water":1,"Wood":1},"desc":"+20 health, +70 shield • thermal resistance 95s"},
	{"id":"overdrive_espresso","name":"Overdrive Espresso","hp":30.0,"shield":0.0,"buff":"speed_boost","duration":60.0,"mats":{"Sun Cap":1,"Spring Water":1,"Wood":1},"desc":"+30 health • speed boost 60s"},
	{"id":"stealth_lotus_tea","name":"Stealth Lotus Tea","hp":45.0,"shield":20.0,"buff":"stealth","duration":65.0,"mats":{"Lotus Leaf":1,"Spring Water":1,"Wood":1},"desc":"+45 health, +20 shield • stealth 65s"},
	{"id":"magma_chili","name":"Magma Chili","hp":40.0,"shield":0.0,"buff":"dmg_boost","duration":55.0,"mats":{"Wild Meat":1,"Rift Greens":1,"Coal":1},"desc":"+40 health • damage boost 55s"},
	{"id":"mythic_chrono_feast","name":"Mythic Chrono Feast","hp":999.0,"shield":999.0,"buff":"low_grav","duration":100.0,"mats":{"Wild Meat":1,"River Fillet":1,"Aether Berry":2,"Coal":1},"desc":"Full health and shield • low gravity 100s"},
]

const COLLECTOR_DRONES: Dictionary = {
	"mk1_quarry": {
		"id": "mk1_quarry", "name": "MK-I Quarry Micro-Drone", "battery": 60.0, "radius": 36.0, "max_tier": 3,
		"salvage": false, "vacuum": false, "auto_smelt": false, "vault_ping": 0.0,
		"cost": 220, "mats": {"Copper": 3, "Iron": 3, "Silicon": 2}, "color": "#38bdf8",
	},
	"mk2_salvage": {
		"id": "mk2_salvage", "name": "MK-II Salvage Scavenger Drone", "battery": 75.0, "radius": 42.0, "max_tier": 4,
		"salvage": true, "vacuum": true, "auto_smelt": false, "vault_ping": 0.0,
		"cost": 380, "mats": {"Iron": 4, "Cobalt": 2, "Silicon Wafer": 1, "Conductive Gold Wire": 1}, "color": "#c084fc",
	},
	"mk3_chrono": {
		"id": "mk3_chrono", "name": "MK-III Chrono-Swarm Harvester", "battery": 90.0, "radius": 48.0, "max_tier": 6,
		"salvage": true, "vacuum": true, "auto_smelt": true, "vault_ping": 6.5,
		"cost": 680, "mats": {"Titanium": 2, "Aether Shard": 1, "Cobalt-Titanium Plate": 1, "Silicon Wafer": 2}, "color": "#fb7185",
	},
}

const TECH_GADGETS: Array[Dictionary] = [
	{"id": "vault_bypass_keycard", "name": "Vault Bypass Keycard", "desc": "Instant Chrono-Hack success.", "cost": 180, "mats": {"Silicon": 2, "Gold": 1}},
	{"id": "tactical_signal_flare", "name": "Tactical Signal Flare", "desc": "Calls down emergency Golden Airdrop crate.", "cost": 240, "mats": {"Sulfur": 2, "Copper": 2, "Iron": 2}},
	{"id": "portable_emp_mine", "name": "Portable EMP Mine", "desc": "Deployable EMP shock mine.", "cost": 160, "mats": {"Copper": 2, "Silicon": 1, "Cobalt": 1}},
]

const FISH_CATCHES: Array[Dictionary] = [
	{"id": "common_scrap", "name": "Common Scrap", "weight": 38, "value": 50, "mat": "Iron", "rarity": "Common", "trophy": ""},
	{"id": "rare_rift_bass", "name": "Rare Rift-Bass", "weight": 30, "value": 135, "mat": "Cobalt", "rarity": "Rare", "trophy": ""},
	{"id": "epic_sunken_crate", "name": "Epic Sunken Weapon Crate", "weight": 18, "value": 280, "mat": "Titanium", "rarity": "Epic", "trophy": "Relic Trophy"},
	{"id": "legendary_koi", "name": "Legendary Bioluminescent Koi", "weight": 10, "value": 460, "mat": "Mithril", "rarity": "Legendary", "trophy": "Koi Trophy"},
	{"id": "mythic_leviathan_scale", "name": "Rift-Mythic Leviathan Scale", "weight": 4, "value": 820, "mat": "Aether Shard", "rarity": "Rift-Mythic", "trophy": "Scale Trophy"},
]

const BUILD_THEMES: Array[Dictionary] = [
	{"id": "Timber", "tier": 1, "hp_mult": 1.0, "resist": 0.0, "self_repair": 0.0, "reflect": 0.0, "color": "#8b5a2b", "mats": {}},
	{"id": "Sandstone", "tier": 2, "hp_mult": 1.35, "resist": 0.10, "self_repair": 0.0, "reflect": 0.0, "color": "#d4a96a", "mats": {"Stone": 2, "Quartz": 1}},
	{"id": "Concrete", "tier": 3, "hp_mult": 1.80, "resist": 0.18, "self_repair": 0.0, "reflect": 0.0, "color": "#94a3b8", "mats": {"Stone": 3, "Iron": 2}},
	{"id": "Clockwork", "tier": 4, "hp_mult": 2.25, "resist": 0.22, "self_repair": 2.0, "reflect": 0.0, "color": "#d97706", "mats": {"Copper": 3, "Iron": 2, "Gold": 1}},
	{"id": "Neon", "tier": 5, "hp_mult": 2.75, "resist": 0.28, "self_repair": 0.0, "reflect": 0.0, "color": "#22d3ee", "mats": {"Silicon": 2, "Cobalt": 2}},
	{"id": "Obsidian", "tier": 6, "hp_mult": 3.50, "resist": 0.38, "self_repair": 0.0, "reflect": 0.0, "color": "#3b1d5a", "mats": {"Obsidian": 2, "Titanium": 2}},
	{"id": "Crystal", "tier": 7, "hp_mult": 4.50, "resist": 0.45, "self_repair": 0.0, "reflect": 0.15, "color": "#e879f9", "mats": {"Quartz": 3, "Mithril": 2, "Aether Shard": 1}},
]

const BUILD_PIECES: Dictionary = {
	# Structure (10)
	"foundation": {"name": "Foundation", "cat": "Structure", "hp": 240.0, "size": Vector3(4, 0.5, 4), "mats": {"Wood": 2}, "ground_anchor": true},
	"wall": {"name": "Wall", "cat": "Structure", "hp": 200.0, "size": Vector3(4, 3.2, 0.35), "mats": {"Wood": 2}},
	"half_wall": {"name": "Half Wall", "cat": "Structure", "hp": 140.0, "size": Vector3(4, 1.6, 0.35), "mats": {"Wood": 1}},
	"window": {"name": "Window Wall", "cat": "Structure", "hp": 160.0, "size": Vector3(4, 3.2, 0.35), "mats": {"Wood": 2}},
	"doorway": {"name": "Doorway", "cat": "Structure", "hp": 170.0, "size": Vector3(4, 3.2, 0.35), "mats": {"Wood": 2}},
	"ramp": {"name": "Ramp", "cat": "Structure", "hp": 190.0, "size": Vector3(4, 3.2, 4), "mats": {"Wood": 2}},
	"roof": {"name": "Roof", "cat": "Structure", "hp": 180.0, "size": Vector3(4, 0.35, 4), "mats": {"Wood": 2}},
	"pillar": {"name": "Pillar", "cat": "Structure", "hp": 260.0, "size": Vector3(0.6, 3.2, 0.6), "mats": {"Stone": 1}, "ground_anchor": true},
	"glass_dome": {"name": "Glass Dome", "cat": "Structure", "hp": 220.0, "size": Vector3(4, 2.2, 4), "mats": {"Quartz": 2}},
	"fence": {"name": "Perimeter Fence", "cat": "Structure", "hp": 120.0, "size": Vector3(4, 1.4, 0.25), "mats": {"Wood": 1}},
	# Access (5)
	"stairs": {"name": "Stairs", "cat": "Access", "hp": 180.0, "size": Vector3(4, 3.2, 4), "mats": {"Wood": 2}},
	"catwalk": {"name": "Catwalk", "cat": "Access", "hp": 150.0, "size": Vector3(4, 0.25, 2), "mats": {"Iron": 1}},
	"blast_door": {"name": "Blast Door", "cat": "Access", "hp": 320.0, "size": Vector3(3.2, 3.0, 0.4), "mats": {"Iron": 2}, "power_draw": 5.0},
	"ladder": {"name": "Ladder", "cat": "Access", "hp": 120.0, "size": Vector3(1.0, 3.2, 0.25), "mats": {"Wood": 1}},
	"zip_anchor": {"name": "Zipline Anchor", "cat": "Access", "hp": 160.0, "size": Vector3(0.8, 2.4, 0.8), "mats": {"Iron": 2, "Copper": 1}},
	# Defense (7)
	"turret": {"name": "Auto Turret", "cat": "Defense", "hp": 220.0, "size": Vector3(1.4, 1.6, 1.4), "mats": {"Iron": 3, "Copper": 2}, "power_draw": 15.0, "deck_mountable": true},
	"cryo_turret": {"name": "Cryo Turret", "cat": "Defense", "hp": 240.0, "size": Vector3(1.4, 1.7, 1.4), "mats": {"Iron": 3, "Quartz": 2}, "power_draw": 20.0, "deck_mountable": true},
	"shield_gen": {"name": "Shield Generator", "cat": "Defense", "hp": 260.0, "size": Vector3(1.8, 2.0, 1.8), "mats": {"Silicon": 2, "Copper": 2}, "power_draw": 20.0, "deck_mountable": true},
	"healing_beacon": {"name": "Healing Beacon", "cat": "Defense", "hp": 200.0, "size": Vector3(1.2, 2.0, 1.2), "mats": {"Copper": 2, "Quartz": 1}, "power_draw": 15.0, "deck_mountable": true},
	"teleporter": {"name": "Warp Teleporter", "cat": "Defense", "hp": 240.0, "size": Vector3(2.2, 0.4, 2.2), "mats": {"Silicon": 2, "Cobalt": 2}, "power_draw": 15.0},
	"laser_tripwire": {"name": "Laser Tripwire", "cat": "Defense", "hp": 110.0, "size": Vector3(3.6, 0.6, 0.4), "mats": {"Copper": 1, "Silicon": 1}, "power_draw": 10.0},
	"power_relay": {"name": "Power Relay", "cat": "Defense", "hp": 180.0, "size": Vector3(0.9, 2.8, 0.9), "mats": {"Copper": 2, "Iron": 1}, "is_relay": true},
	# Station (11)
	"workbench": {"name": "Tactical Workbench", "cat": "Station", "hp": 220.0, "size": Vector3(2.4, 1.2, 1.4), "mats": {"Wood": 4, "Iron": 2}, "station": "workbench", "deck_mountable": true},
	"campfire": {"name": "Campfire & Kitchen", "cat": "Station", "hp": 150.0, "size": Vector3(1.6, 0.8, 1.6), "mats": {"Wood": 3, "Stone": 3}, "station": "campfire"},
	"solar_panel": {"name": "Solar Panel", "cat": "Station", "hp": 180.0, "size": Vector3(2.8, 1.6, 2.0), "mats": {"Silicon": 2, "Copper": 2}, "power_gen": 30.0, "deck_mountable": true},
	"rift_generator": {"name": "Rift Generator", "cat": "Station", "hp": 320.0, "size": Vector3(2.4, 2.6, 2.4), "mats": {"Cobalt": 2, "Titanium": 2, "Quartz": 2}, "power_gen": 85.0},
	"loot_crate_storage": {"name": "Storage Locker", "cat": "Station", "hp": 240.0, "size": Vector3(1.8, 1.4, 1.2), "mats": {"Iron": 3, "Wood": 2}, "station": "inventory", "deck_mountable": true},
	"blast_furnace": {"name": "Blast Furnace", "cat": "Station", "hp": 280.0, "size": Vector3(2.2, 2.2, 2.0), "mats": {"Stone": 5, "Iron": 3}, "station": "blast_furnace", "power_draw": 12.0},
	"anvil_reforger": {"name": "Anvil Reforger", "cat": "Station", "hp": 300.0, "size": Vector3(1.8, 1.2, 1.2), "mats": {"Iron": 5}, "station": "anvil_reforger"},
	"brewing_lab": {"name": "Brewing Lab", "cat": "Station", "hp": 180.0, "size": Vector3(2.0, 1.6, 1.2), "mats": {"Quartz": 3, "Copper": 2}, "station": "brewing_lab", "power_draw": 8.0},
	"arcane_table": {"name": "Arcane Infusion Table", "cat": "Station", "hp": 240.0, "size": Vector3(2.0, 1.3, 1.6), "mats": {"Obsidian": 2, "Quartz": 3}, "station": "arcane_table"},
	"loom_tailor": {"name": "Loom & Rig Tailor", "cat": "Station", "hp": 200.0, "size": Vector3(2.2, 1.8, 1.2), "mats": {"Wood": 4, "Iron": 2}, "station": "loom_tailor"},
	"electronics_bench": {"name": "Electronics Bench", "cat": "Station", "hp": 210.0, "size": Vector3(2.2, 1.4, 1.2), "mats": {"Copper": 3, "Silicon": 2}, "station": "electronics_bench", "power_draw":10.0},
	# Modular architecture, electrical infrastructure and estate furnishings
	"floor": {"name": "Deck Floor", "cat": "Structure", "hp": 200.0, "size": Vector3(4,0.25,4), "mats": {"Wood": 2}},
	"quarter_floor": {"name": "Quarter Floor", "cat": "Structure", "hp": 130.0, "size": Vector3(2,0.25,2), "mats": {"Wood": 1}},
	"triangle_foundation": {"name": "Triangular Foundation", "cat": "Structure", "hp": 210.0, "size": Vector3(4,0.5,4), "mats": {"Wood": 2}, "ground_anchor":true},
	"beam": {"name": "Support Beam", "cat": "Structure", "hp": 270.0, "size": Vector3(4,0.28,0.28), "mats": {"Reinforced Timber Plank": 1}},
	"roof_corner": {"name": "Roof Corner", "cat": "Structure", "hp": 180.0, "size": Vector3(4,1.6,4), "mats": {"Wood": 2}},
	"sloped_roof": {"name": "Sloped Roof", "cat": "Structure", "hp": 180.0, "size": Vector3(4,1.6,4), "mats": {"Wood": 2}},
	"partition": {"name": "Interior Partition", "cat": "Structure", "hp": 110.0, "size": Vector3(4,3.2,0.15), "mats": {"Wood": 1}},
	"manual_door": {"name": "Manual Door", "cat": "Access", "hp": 190.0, "size": Vector3(3.2,3,0.35), "mats": {"Wood": 2}},
	"railing": {"name": "Safety Railing", "cat": "Access", "hp": 110.0, "size": Vector3(4,1.1,0.18), "mats": {"Iron": 1}},
	"steps": {"name": "Foundation Steps", "cat": "Access", "hp": 150.0, "size": Vector3(4,0.5,1.2), "mats": {"Wood": 1}},
	"battery_bank": {"name": "Battery Bank", "cat": "Power", "hp": 230.0, "size": Vector3(1.6,1.6,1.2), "mats": {"Heavy Shield Battery": 1, "Copper Ingot": 2}, "capacity":600.0,"max_rate":30.0},
	"emergency_reserve": {"name": "Emergency Reserve", "cat": "Power", "hp": 220.0, "size": Vector3(1.2,1,1), "mats": {"Plasma Capacitor": 1, "Iron": 2}, "capacity":240.0,"max_rate":20.0},
	"power_switch": {"name": "Circuit Switch", "cat": "Power", "hp": 150.0, "size": Vector3(0.6,1.2,0.6), "mats": {"Iron": 1, "Copper": 1}, "is_relay":true},
	"power_junction": {"name": "Power Junction", "cat": "Power", "hp": 160.0, "size": Vector3(0.6,1.2,0.6), "mats": {"Copper Ingot": 1, "Iron": 1}, "is_relay":true},
	"power_monitor": {"name": "Power Monitor", "cat": "Power", "hp": 130.0, "size": Vector3(0.6,1.2,0.6), "mats": {"Silicon Wafer": 1, "Copper": 1}},
	"wall_light": {"name": "Wall Light", "cat": "Decor", "hp": 60.0, "size": Vector3(1,0.35,0.16), "mats": {"Copper": 1, "Quartz": 1}, "power_draw":2.0},
	"ceiling_light": {"name": "Ceiling Light", "cat": "Decor", "hp": 60.0, "size": Vector3(1,0.18,1), "mats": {"Copper": 1, "Quartz": 1}, "power_draw":2.0},
	"desk": {"name": "Survey Desk", "cat": "Decor", "hp": 120.0, "size": Vector3(1.8,0.88,0.8), "mats": {"Wood": 2, "Iron": 1}},
	"chair": {"name": "Pilot Chair", "cat": "Decor", "hp": 80.0, "size": Vector3(0.65,1.05,0.65), "mats": {"Wood": 1}},
	"bench": {"name": "Crew Bench", "cat": "Decor", "hp": 100.0, "size": Vector3(2,0.48,0.65), "mats": {"Wood": 2}},
	"cabinet": {"name": "Specimen Cabinet", "cat": "Decor", "hp": 140.0, "size": Vector3(1.2,1.85,0.6), "mats": {"Wood": 2, "Quartz": 1}},
	"shelf": {"name": "Industrial Shelving", "cat": "Decor", "hp": 150.0, "size": Vector3(1.8,2,0.6), "mats": {"Iron": 2}},
	"rug": {"name": "Sanctuary Rug", "cat": "Decor", "hp": 45.0, "size": Vector3(3,0.025,2), "mats": {"Wood": 1, "Rift Greens": 1}},
	"holo_sign": {"name": "Holographic Sign", "cat": "Decor", "hp": 70.0, "size": Vector3(1.6,1.5,0.3), "mats": {"Silicon": 1, "Quartz": 1}},
	"planter": {"name": "Hydroponic Planter", "cat": "Decor", "hp": 130.0, "size": Vector3(1.6,1.2,0.9), "mats": {"Rift Greens": 2, "Wood": 2, "Copper": 1}, "power_draw":4.0},
	"weapon_rack": {"name": "Weapon Rack", "cat": "Storage", "hp": 140.0, "size": Vector3(2.2,1.7,0.5), "mats": {"Iron": 2, "Wood": 2}},
	"armor_stand": {"name": "Armor Mannequin", "cat": "Storage", "hp": 140.0, "size": Vector3(1.2,2,0.8), "mats": {"Iron": 2, "Wood": 2}},
	"trophy_shelf": {"name": "Trophy Shelf", "cat": "Storage", "hp": 125.0, "size": Vector3(1.6,1.6,0.6), "mats": {"Wood": 2, "Quartz": 1}},
	"relic_plinth": {"name": "Relic Pedestal", "cat": "Storage", "hp": 170.0, "size": Vector3(1.1,1.3,1.1), "mats": {"Volcanic Obsidian Glass": 1, "Stone": 2}},
	# Vehicle & Contraption Parts (12)
	"hover_skiff": {"name": "Hover-Skiff", "cat": "Vehicle", "hp": 280.0, "size": Vector3(2.4, 0.9, 3.6), "mats": {"Iron": 4, "Copper": 3, "Silicon": 2}},
	"dynamic_chassis": {"name": "Dynamic Chassis", "cat": "Vehicle", "hp": 260.0, "mass": 450.0, "size": Vector3(3.2, 0.45, 4.4), "mats": {"Iron": 4, "Wood": 2}},
	"power_wheel": {"name": "Power Wheel", "cat": "Vehicle", "hp": 180.0, "mass": 55.0, "drive_force": 2600.0, "max_speed": 22.0, "size": Vector3(0.8, 0.9, 0.9), "mats": {"Iron": 2, "Copper": 1}},
	"rocket_thruster": {"name": "Rocket Thruster", "cat": "Vehicle", "hp": 170.0, "mass": 65.0, "thrust": 4800.0, "power_draw": 14.0, "size": Vector3(0.8, 0.8, 1.4), "mats": {"Iron": 2, "Sulfur": 2}},
	"driver_seat": {"name": "Driver Seat", "cat": "Vehicle", "hp": 160.0, "mass": 40.0, "size": Vector3(1.0, 1.2, 1.1), "mats": {"Wood": 2, "Iron": 1}},
	"rift_battery": {"name": "Rift Battery", "cat": "Vehicle", "hp": 190.0, "mass": 80.0, "capacity": 100.0, "regen": 6.5, "size": Vector3(1.0, 0.8, 1.0), "mats": {"Copper": 2, "Silicon": 2}},
	"ram_bumper": {"name": "Ram Bumper", "cat": "Vehicle", "hp": 320.0, "mass": 75.0, "ram_mult": 2.2, "recoil_red": 0.65, "size": Vector3(3.0, 0.9, 0.8), "mats": {"Iron": 3, "Stone": 2}},
	"cargo_pod": {"name": "Cargo Pod", "cat": "Vehicle", "hp": 240.0, "mass": 90.0, "bag_bonus": 8, "size": Vector3(1.6, 1.2, 1.6), "mats": {"Iron": 2, "Wood": 2}},
	"lift_balloon": {"name": "Lift Balloon", "cat": "Vehicle", "hp": 210.0, "mass": 35.0, "lift": 3200.0, "size": Vector3(2.2, 2.6, 2.2), "mats": {"Wood": 2, "Quartz": 1}},
	"glider_wing": {"name": "Glider Wing", "cat": "Vehicle", "hp": 200.0, "mass": 45.0, "glide_lift": 1.4, "size": Vector3(3.6, 0.25, 1.4), "mats": {"Wood": 2, "Copper": 2}},
	"mining_drill": {"name": "Rotary Mining Drill", "cat": "Vehicle", "hp": 280.0, "mass": 85.0, "power_draw": 6.0, "size": Vector3(1.2, 1.2, 1.8), "mats": {"Iron": 3, "Titanium": 1}},
	"vehicle_turret": {"name": "Vehicle Pulse Turret", "cat": "Vehicle", "hp": 250.0, "mass": 75.0, "power_draw": 8.0, "size": Vector3(1.1, 1.1, 1.4), "mats": {"Iron": 2, "Silicon": 2}},
}

const OUTPOST_PREFABS: Array[Dictionary] = [
	{"id": "tactical_bunker", "name": "Tactical Bunker", "pieces": [
		{"type": "foundation", "offset": Vector3(0, 0, 0), "rot": 0},
		{"type": "wall", "offset": Vector3(0, 0.5, -2), "rot": 0},
		{"type": "wall", "offset": Vector3(-2, 0.5, 0), "rot": 90},
		{"type": "wall", "offset": Vector3(2, 0.5, 0), "rot": 90},
		{"type": "roof", "offset": Vector3(0, 3.7, 0), "rot": 0},
	]},
	{"id": "defense_nest", "name": "Defense Nest", "pieces": [
		{"type": "foundation", "offset": Vector3(0, 0, 0), "rot": 0},
		{"type": "solar_panel", "offset": Vector3(0, 0.5, -1), "rot": 0},
		{"type": "turret", "offset": Vector3(1, 0.5, 1), "rot": 0},
		{"type": "shield_gen", "offset": Vector3(-1, 0.5, 1), "rot": 0},
	]},
	{"id": "extractor_pad", "name": "Extractor Pad", "pieces": [
		{"type": "foundation", "offset": Vector3(0, 0, 0), "rot": 0},
		{"type": "foundation", "offset": Vector3(4, 0, 0), "rot": 0},
		{"type": "healing_beacon", "offset": Vector3(0, 0.5, 0), "rot": 0},
		{"type": "turret", "offset": Vector3(4, 0.5, 0), "rot": 0},
	]},
]

const STARTER_BLUEPRINTS: Array[Dictionary] = [
	{"id": "bp_bunker", "name": "Powered Extraction Bunker", "category": "Structure", "pieces": [
		{"type": "foundation", "offset": Vector3(0, 0, 0), "rot": 0},
		{"type": "wall", "offset": Vector3(0, 0.5, -2), "rot": 0},
		{"type": "doorway", "offset": Vector3(0, 0.5, 2), "rot": 0},
		{"type": "blast_door", "offset": Vector3(0, 0.5, 2), "rot": 0},
		{"type": "solar_panel", "offset": Vector3(4, 0, 0), "rot": 0},
		{"type": "shield_gen", "offset": Vector3(0, 0.5, 0), "rot": 0},
	]},
	{"id": "bp_killbox", "name": "Cryo-Killbox Outpost", "category": "Structure", "pieces": [
		{"type": "foundation", "offset": Vector3(0, 0, 0), "rot": 0},
		{"type": "rift_generator", "offset": Vector3(4, 0, 0), "rot": 0},
		{"type": "cryo_turret", "offset": Vector3(-1, 0.5, 1), "rot": 0},
		{"type": "turret", "offset": Vector3(1, 0.5, 1), "rot": 0},
		{"type": "laser_tripwire", "offset": Vector3(0, 0.5, -1), "rot": 0},
	]},
	{"id": "bp_sniper_tower", "name": "Zipline Sniper Tower", "category": "Structure", "pieces": [
		{"type": "foundation", "offset": Vector3(0, 0, 0), "rot": 0},
		{"type": "pillar", "offset": Vector3(-1.6, 0.5, -1.6), "rot": 0},
		{"type": "pillar", "offset": Vector3(1.6, 0.5, -1.6), "rot": 0},
		{"type": "roof", "offset": Vector3(0, 3.7, 0), "rot": 0},
		{"type": "zip_anchor", "offset": Vector3(0, 4.05, 1.2), "rot": 0},
	]},
	{"id": "bp_scout_buggy", "name": "Rift Scout Buggy", "category": "Vehicle", "is_vehicle": true, "pieces": [
		{"type": "dynamic_chassis", "offset": Vector3(0, 0.6, 0), "rot": 0},
		{"type": "driver_seat", "offset": Vector3(0, 1.1, 0), "rot": 0},
		{"type": "rift_battery", "offset": Vector3(0, 1.0, -1.4), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, -1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, -1.5), "rot": 0},
		{"type": "rocket_thruster", "offset": Vector3(0, 0.9, -2.3), "rot": 0},
	]},
	{"id": "bp_ram_rig", "name": "Armored Ram Rig", "category": "Vehicle", "is_vehicle": true, "pieces": [
		{"type": "dynamic_chassis", "offset": Vector3(0, 0.6, 0), "rot": 0},
		{"type": "driver_seat", "offset": Vector3(0, 1.1, -0.3), "rot": 0},
		{"type": "ram_bumper", "offset": Vector3(0, 0.8, 2.5), "rot": 0},
		{"type": "rift_battery", "offset": Vector3(0, 1.0, -1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, -1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, -1.5), "rot": 0},
		{"type": "rocket_thruster", "offset": Vector3(-0.8, 0.9, -2.3), "rot": 0},
		{"type": "rocket_thruster", "offset": Vector3(0.8, 0.9, -2.3), "rot": 0},
	]},
	{"id": "bp_hauler", "name": "Mobile Extraction Hauler", "category": "Vehicle", "is_vehicle": true, "pieces": [
		{"type": "dynamic_chassis", "offset": Vector3(0, 0.6, 0), "rot": 0},
		{"type": "driver_seat", "offset": Vector3(0, 1.1, 1.2), "rot": 0},
		{"type": "cargo_pod", "offset": Vector3(0, 1.2, -0.8), "rot": 0},
		{"type": "rift_battery", "offset": Vector3(-1.0, 1.0, -1.8), "rot": 0},
		{"type": "solar_panel", "offset": Vector3(0, 2.0, -0.8), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, -1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, -1.5), "rot": 0},
	]},
	{"id": "bp_sky_skiff", "name": "Rift Sky-Skiff", "category": "Vehicle", "is_vehicle": true, "pieces": [
		{"type": "dynamic_chassis", "offset": Vector3(0, 0.6, 0), "rot": 0},
		{"type": "driver_seat", "offset": Vector3(0, 1.1, 0.4), "rot": 0},
		{"type": "lift_balloon", "offset": Vector3(0, 2.8, 0), "rot": 0},
		{"type": "glider_wing", "offset": Vector3(-2.4, 0.8, 0), "rot": 0},
		{"type": "glider_wing", "offset": Vector3(2.4, 0.8, 0), "rot": 0},
		{"type": "rift_battery", "offset": Vector3(0, 1.0, -1.4), "rot": 0},
		{"type": "rocket_thruster", "offset": Vector3(0, 0.9, -2.3), "rot": 0},
	]},
	{"id": "bp_sky_barge", "name": "Citadel Sky-Barge", "category": "Vehicle", "is_vehicle": true, "pieces": [
		{"type": "dynamic_chassis", "offset": Vector3(0, 0.6, 0), "rot": 0},
		{"type": "driver_seat", "offset": Vector3(0, 1.1, 1.2), "rot": 0},
		{"type": "lift_balloon", "offset": Vector3(-1.4, 2.8, -0.5), "rot": 0},
		{"type": "lift_balloon", "offset": Vector3(1.4, 2.8, -0.5), "rot": 0},
		{"type": "cargo_pod", "offset": Vector3(0, 1.2, -0.6), "rot": 0},
		{"type": "shield_gen", "offset": Vector3(0, 1.2, -1.9), "rot": 0},
		{"type": "rift_battery", "offset": Vector3(-1.1, 1.0, 0.2), "rot": 0},
		{"type": "rocket_thruster", "offset": Vector3(0, 0.9, -2.4), "rot": 0},
	]},
	{"id": "bp_bore_cat", "name": "Bore-Cat Mining Rig", "category": "Vehicle", "is_vehicle": true, "pieces": [
		{"type": "dynamic_chassis", "offset": Vector3(0, 0.6, 0), "rot": 0},
		{"type": "driver_seat", "offset": Vector3(0, 1.1, 0), "rot": 0},
		{"type": "mining_drill", "offset": Vector3(0, 0.9, 2.6), "rot": 0},
		{"type": "cargo_pod", "offset": Vector3(0, 1.2, -1.2), "rot": 0},
		{"type": "rift_battery", "offset": Vector3(-1.0, 1.0, -1.2), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, 1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(-1.6, 0.45, -1.5), "rot": 0},
		{"type": "power_wheel", "offset": Vector3(1.6, 0.45, -1.5), "rot": 0},
	]},
	{"id": "bp_sky_gunship", "name": "Vanguard Sky-Gunship", "category": "Vehicle", "is_vehicle": true, "pieces": [
		{"type": "dynamic_chassis", "offset": Vector3(0, 0.6, 0), "rot": 0},
		{"type": "driver_seat", "offset": Vector3(0, 1.1, 0.4), "rot": 0},
		{"type": "lift_balloon", "offset": Vector3(0, 2.8, -0.4), "rot": 0},
		{"type": "glider_wing", "offset": Vector3(-2.4, 0.8, 0), "rot": 0},
		{"type": "glider_wing", "offset": Vector3(2.4, 0.8, 0), "rot": 0},
		{"type": "vehicle_turret", "offset": Vector3(-1.2, 1.1, 1.8), "rot": 0},
		{"type": "vehicle_turret", "offset": Vector3(1.2, 1.1, 1.8), "rot": 0},
		{"type": "rift_battery", "offset": Vector3(0, 1.0, -1.4), "rot": 0},
		{"type": "rocket_thruster", "offset": Vector3(-0.7, 0.9, -2.3), "rot": 0},
		{"type": "rocket_thruster", "offset": Vector3(0.7, 0.9, -2.3), "rot": 0},
	]},
]

const FACTIONS: Array[Dictionary] = [
	{"id": "vanguard", "name": "Vanguard", "color": "#38bdf8", "desc": "Frontline extraction strike corps."},
	{"id": "synth_guild", "name": "Synth-Guild", "color": "#22d3ee", "desc": "Cybernetics, drones & precision fabrication."},
	{"id": "wildkeepers", "name": "Wildkeepers", "color": "#4ade80", "desc": "Bio-harvesting & frontier ecology."},
	{"id": "black_market", "name": "Black Market", "color": "#f59e0b", "desc": "High-value contraband & vault heists."},
	{"id": "chrono_order", "name": "Chrono-Order", "color": "#c084fc", "desc": "Rift anomalies & mythic infusion scholars."},
]

const CONTRACTS: Array[Dictionary] = [
	{"id": "c_kill_6", "name": "Eliminate 6 Hostiles", "type": "kills", "target": 6, "faction": "vanguard", "credits": 240, "xp": 140, "rep": 60},
	{"id": "c_harvest_5", "name": "Harvest 5 Nodes", "type": "harvests", "target": 5, "faction": "wildkeepers", "credits": 200, "xp": 120, "rep": 55},
	{"id": "c_loot_400", "name": "Secure 400 Loot Value", "type": "loot_value", "target": 400, "faction": "black_market", "credits": 260, "xp": 150, "rep": 65},
	{"id": "c_vault_1", "name": "Hack 1 Vault", "type": "vaults", "target": 1, "faction": "black_market", "credits": 320, "xp": 180, "rep": 80, "requires": "c_loot_400"},
	{"id": "c_boss_1", "name": "Defeat Sector Apex Boss", "type": "bosses", "target": 1, "faction": "chrono_order", "credits": 580, "xp": 340, "rep": 140, "requires": "c_lore_1"},
	{"id": "c_build_3", "name": "Build 3 Modules", "type": "builds", "target": 3, "faction": "synth_guild", "credits": 210, "xp": 130, "rep": 60, "requires": "c_splint_1"},
	{"id": "c_deploy_4", "name": "Deploy 4 Modules", "type": "builds", "target": 4, "faction": "synth_guild", "credits": 260, "xp": 155, "rep": 70, "requires": "c_build_3"},
	{"id": "c_extract_1", "name": "Complete 1 Clean Extraction", "type": "extracts", "target": 1, "faction": "vanguard", "credits": 300, "xp": 180, "rep": 75},
	{"id": "c_kill_12", "name": "Eliminate 12 Hostiles", "type": "kills", "target": 12, "faction": "vanguard", "credits": 440, "xp": 260, "rep": 110, "requires": "c_kill_6"},
	{"id": "c_harvest_9", "name": "Harvest 9 Nodes", "type": "harvests", "target": 9, "faction": "wildkeepers", "credits": 360, "xp": 210, "rep": 95, "requires": "c_harvest_5"},
	{"id": "c_splint_1", "name": "Craft a Field Splint at home", "type": "splints", "faction": "synth_guild", "target": 1, "credits": 100, "xp": 60, "rep": 50},
	{"id": "c_lore_1", "name": "Decode a Rift Lore terminal", "type": "lore", "faction": "chrono_order", "target": 1, "credits": 100, "xp": 60, "rep": 50},
]

const DAILY_DEALS: Array[Dictionary] = [
	{"id": "deal_titanium", "name": "Titanium Bundle", "mat": "Titanium", "qty": 4, "cost": 260},
	{"id": "deal_cobalt", "name": "Cobalt Pack", "mat": "Cobalt", "qty": 4, "cost": 210},
	{"id": "deal_mithril", "name": "Mithril Cache", "mat": "Mithril", "qty": 2, "cost": 340},
	{"id": "deal_aether", "name": "Aether Shard", "mat": "Aether Shard", "qty": 2, "cost": 420},
]

const MYSTERY_CRATE_COST: int = 280
const GEAR_INSURANCE_COST: int = 150


func get_biome(biome_id: String) -> Dictionary:
	for b: Dictionary in BIOMES:
		if str(b.get("id", "")) == biome_id:
			return b
	return BIOMES[0]


func get_weapon(weapon_id: String) -> Dictionary:
	weapon_id = weapon_id.get_slice("~", 0)
	if WEAPONS.has(weapon_id):
		return WEAPONS[weapon_id]
	return WEAPONS["ar_vanguard"]


func get_rarity_color(rarity: String) -> Color:
	var info: Dictionary = RARITIES.get(rarity, RARITIES["Common"])
	return Color.html(str(info.get("color", "#cbd5e1")))


func get_element_color(element: String) -> Color:
	var info: Dictionary = ELEMENTS.get(element, ELEMENTS["Kinetic"])
	return Color.html(str(info.get("color", "#e2e8f0")))


func get_reaction(elem_a: String, elem_b: String) -> Dictionary:
	for r: Dictionary in ELEMENTAL_REACTIONS:
		var ra: String = str(r["a"])
		var rb: String = str(r["b"])
		if (ra == elem_a and rb == elem_b) or (ra == elem_b and rb == elem_a):
			return r
	return {}


func get_build_theme(theme_name: String) -> Dictionary:
	for t: Dictionary in BUILD_THEMES:
		if str(t["id"]) == theme_name:
			return t
	return BUILD_THEMES[0]


func get_next_build_theme(theme_name: String) -> Dictionary:
	for i: int in range(BUILD_THEMES.size() - 1):
		if str(BUILD_THEMES[i]["id"]) == theme_name:
			return BUILD_THEMES[i + 1]
	return {}


func get_item_value(item_name: String) -> int:
	if item_name.ends_with(" rounds"):
		return 1
	if MATERIALS.has(item_name):
		return int(MATERIALS[item_name]["value"])
	for r: Dictionary in SMELT_RECIPES:
		if str(r["name"]) == item_name:
			return int(r["value"])
	for r: Dictionary in SHAPED_RECIPES_2X2:
		if str(r["output"]) == item_name:
			return int(r["value"])
	for r: Dictionary in SHAPED_RECIPES_3X3:
		if str(r["output"]) == item_name:
			return int(r["value"])
	var lmeta: Dictionary = LootEngine.get_item_meta(item_name)
	if not lmeta.is_empty():
		return int(lmeta.get("base_value", 65))
	return 65


func get_item_rarity(item_name: String) -> String:
	if MATERIALS.has(item_name):
		return str(MATERIALS[item_name]["rarity"])
	for r: Dictionary in SMELT_RECIPES:
		if str(r["name"]) == item_name:
			return str(r["rarity"])
	for r: Dictionary in SHAPED_RECIPES_2X2:
		if str(r["output"]) == item_name:
			return str(r["rarity"])
	for r: Dictionary in SHAPED_RECIPES_3X3:
		if str(r["output"]) == item_name:
			return str(r["rarity"])
	var lmeta: Dictionary = LootEngine.get_item_meta(item_name)
	if not lmeta.is_empty():
		return str(lmeta.get("rarity", "Uncommon"))
	return "Uncommon"
