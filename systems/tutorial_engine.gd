extends RefCounted
## Stable lesson definitions and observational triggers for the first Riftbound journey.

const STEPS: Array[Dictionary]=[
	{"id":"citadel_interact","title":"Find your way around the Citadel","body":"Open a station or the command desk. Interact prompts name what each station does.","trigger":"station_opened","guide":"citadel"},
	{"id":"prepare_kit","title":"Prepare for an expedition","body":"Check your weapons and pack medical supplies in the Deploy tab. Your starter equipment stays protected.","trigger":"inventory_changed","guide":"loadout"},
	{"id":"choose_deploy","title":"Enter the sector","body":"Your Standard expedition is ready. Search, collect what you can carry and watch the storm timer.","trigger":"raid_started","guide":"deployment"},
	{"id":"survey_cache","title":"Search and collect","body":"Use Interact at a cache, or gather a nearby resource. Check its label and source before taking it.","trigger":"field_discovery","guide":"loot"},
	{"id":"track_extraction","title":"Complete an extraction","body":"Open the tactical map, choose an available route and follow its status, requirements and hold timer.","trigger":"raid_extracted","guide":"extraction"},
	{"id":"return_and_craft","title":"Put the haul to work","body":"Back in the Citadel, open a workstation and inspect its bill. Pin a useful project if you need materials.","trigger":"station_produced","guide":"manufacturing"},
]
const GUIDEBOOK: Array[Dictionary]=[
	{"id":"citadel","title":"Citadel and stations","body":"Use the command hub to deploy, manage your loadout, review upgrades and open Settings & Save. World stations open their matching workshop or service."},
	{"id":"loadout","title":"Inventory and preparation","body":"Inventory moves owned items between stash, backpack, safe pocket, tactical rig and equipped slots. The Deploy tab shows packed supplies, weight, risk and the exact bills for optional services."},
	{"id":"deployment","title":"Deployment and risk","body":"Choose a biome and an available difficulty in the Deploy tab. Standard is available at the start. Higher risks and mutators have progression gates and show their effects before departure."},
	{"id":"loot","title":"Searching and materials","body":"Search a container or gather from a resource node. Source and tier rules can restrict tools and drones. If a full pouch cannot accept a yield, leave its source intact and make room before retrying."},
	{"id":"extraction","title":"Routes and extraction","body":"Open the tactical map to inspect route requirements, distance, storm arrival and hold time. Follow the live status and stay within the route boundary until the hold completes."},
	{"id":"manufacturing","title":"Manufacturing","body":"Workstations show their recipes and material bills. Pin a recipe to the objective tracker; active projects reserve their required storage. Failed work does not spend materials."},
	{"id":"contracts","title":"Factions and contracts","body":"Choose and pin an available sponsor job in Market & Contracts. Field progress is recorded in the debrief; only successfully settled extraction banks raid progress and rewards."},
	{"id":"armor","title":"Armor and damage","body":"Armor protects its covered region, absorbs wear after shields, and keeps condition on the individual owned gear copy. Inspect, repair and compare the equipped pieces in the armory."},
	{"id":"crew","title":"Crew and Citadel goals","body":"Crew duties are commissioned in Crew & Endgame and apply to their home services. Existing charter bonuses remain separate. The Hub shows each duty bill and current estate goal."},
]


static func definition(step_id: String) -> Dictionary:
	for row: Dictionary in STEPS:
		if str(row.id)==step_id: return row.duplicate(true)
	return {}


static func definitions() -> Array[Dictionary]:
	return STEPS.duplicate(true)


static func guide_entries(query: String="") -> Array[Dictionary]:
	var needle:=query.strip_edges().to_lower()
	var result: Array[Dictionary]=[]
	for row: Dictionary in GUIDEBOOK:
		if needle.is_empty() or (str(row.title)+" "+str(row.body)).to_lower().contains(needle): result.append(row.duplicate(true))
	return result


static func normalize_state(value: Variant) -> Dictionary:
	var state: Dictionary={"status":"not_started","step_id":"citadel_interact","completed_steps":[],"eligible":false}
	if not (value is Dictionary): return state
	var source: Dictionary=value
	state.eligible=bool(source.get("eligible",false))
	var status: String=str(source.get("status","not_started"))
	if not ["not_started","active","paused","skipped","complete"].has(status): status="not_started"
	state.status=status
	var current: String=str(source.get("step_id","citadel_interact"))
	if not current.is_empty() and current.length()<=96: state.step_id=current
	var seen: Array[String]=[]
	if source.get("completed_steps") is Array:
		for item: Variant in source.completed_steps:
			var id: String=str(item)
			if not id.is_empty() and id.length()<=96 and not seen.has(id) and seen.size()<256: seen.append(id)
	state.completed_steps=seen
	return state
