extends Node

var weapons: Dictionary = {}
var weapon_order: Array = []
var upgrades: Dictionary = {}
var upgrade_order: Array = []
var enemies: Dictionary = {}
var mutators: Dictionary = {}
var mutator_order: Array = []
var nodes: Dictionary = {}
var node_order: Array = []
var stages: Array = []
var gear: Dictionary = {}
var gear_order: Array = []
## Six biomes of ten stages each; kinds marked "boss" in enemies.json.
var biomes: Array = []
var boss_kinds: Dictionary = {}
var kind_order: Array = []
## Element sets for passives (2 and 3 of a kind).
var sets: Array = []
## Gear sets (2 and 3 pieces).
var gear_sets: Array = []
## Heroes, in screen order (the knight first).
var heroes: Dictionary = {}
## Modes (data/modes.json): mode list, weekly trials, trial tiers, endless settings.
var modes: Dictionary = {}
## Meta (data/meta.json): feats, days-played rewards, daily quests, shrine, codex lore.
var meta: Dictionary = {}
var hero_order: Array = []

## Equip slots in screen order. Relics only drop from bosses.
const GEAR_SLOTS: Array = ["helm", "plate", "charm", "ring", "amulet", "relic"]
const FORGE_SLOTS: Array = ["helm", "plate", "charm", "ring", "amulet"]

const TIER_NAMES: PackedStringArray = ["", "Ash", "Ember", "Kindling", "Cinder", "Pyre", "Inferno", "Relic"]
const TIER_HEX: PackedStringArray = ["", "9aa0a6", "3ddc84", "4aa8ff", "b46cff", "ff8a3d", "ff4d4d", "f5c542"]

func _ready() -> void:
	var w = _load("res://data/weapons.json")
	for item in w.get("weapons", []):
		weapons[item.id] = item
		weapon_order.append(item.id)
	var u = _load("res://data/upgrades.json")
	for item in u.get("upgrades", []):
		upgrades[item.id] = item
		upgrade_order.append(item.id)
	enemies = _load("res://data/enemies.json")
	var m = _load("res://data/mutators.json")
	for item in m.get("mutators", []):
		mutators[item.id] = item
		mutator_order.append(item.id)
	var t = _load("res://data/tree.json")
	for item in t.get("nodes", []):
		nodes[item.id] = item
		node_order.append(item.id)
	var s = _load("res://data/stages.json")
	for item in s.get("stages", []):
		stages.append(item)
	var g = _load("res://data/gear.json")
	for item in g.get("sets", []):
		gear_sets.append(item)
	for item in g.get("pieces", []):
		gear[str(item.id)] = item
		gear_order.append(str(item.id))
	modes = _load("res://data/modes.json")
	meta = _load("res://data/meta.json")
	var hz = _load("res://data/heroes.json")
	for item in hz.get("heroes", []):
		heroes[str(item.id)] = item
		hero_order.append(str(item.id))
	var es = _load("res://data/sets.json")
	for item in es.get("sets", []):
		sets.append(item)
	var b = _load("res://data/biomes.json")
	for item in b.get("biomes", []):
		biomes.append(item)
	for k in enemies.get("kinds", {}).keys():
		kind_order.append(str(k))
		if bool(enemies.kinds[k].get("boss", false)):
			boss_kinds[str(k)] = true

func _load(path: String) -> Dictionary:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Missing data %s" % path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Bad JSON %s" % path)
		return {}
	return parsed

func upgrade(id: String) -> Dictionary:
	return upgrades.get(id, {})

func node(id: String) -> Dictionary:
	return nodes.get(id, {})

func weapon(id: String) -> Dictionary:
	return weapons.get(id, {})

func mutator(id: String) -> Dictionary:
	return mutators.get(id, {})

func kind(id: String) -> Dictionary:
	return enemies.get("kinds", {}).get(id, {})

## First campaign stage whose boss is this kind (0 if none).
func boss_stage(kind: String) -> int:
	for st in stages:
		if str(st.get("boss", "")) == kind:
			return int(st.get("id", 0))
	return 0

func is_boss(id: String) -> bool:
	return boss_kinds.has(id)

func affix(id: String) -> Dictionary:
	return enemies.get("affixes", {}).get(id, {})

func affix_ids() -> Array:
	return enemies.get("affixes", {}).keys()

func biome(id: String) -> Dictionary:
	for b in biomes:
		if str(b.get("id", "")) == id:
			return b
	return biomes[0] if biomes.size() else {}

func biome_for_stage(n: int) -> Dictionary:
	var st: Dictionary = stage(n)
	if st.has("biome"):
		return biome(str(st.biome))
	for b in biomes:
		if n >= int(b.get("first", 0)) and n <= int(b.get("last", 0)):
			return b
	return biomes[0] if biomes.size() else {}

func stage_count() -> int:
	return stages.size()

func stage(n: int) -> Dictionary:
	if n < 1 or n > stages.size():
		return {}
	var item = stages[n - 1]
	if typeof(item) != TYPE_DICTIONARY:
		return {}
	return item

func gear_item(id: String) -> Dictionary:
	return gear.get(id, {})

func gear_of_tier(tier: int) -> Array:
	var out: Array = []
	for id in gear_order:
		# Boss relics are unique drops, never rolled by stages or the forge.
		if int(gear[id].get("tier", 0)) == tier and not bool(gear[id].get("unique", false)):
			out.append(id)
	return out

func gear_of_slot_tier(slot: String, tier: int) -> Array:
	var out: Array = []
	for id in gear_order:
		var item: Dictionary = gear[id]
		if str(item.get("slot", "")) == slot and int(item.get("tier", 0)) == tier and not bool(item.get("unique", false)):
			out.append(id)
	return out

func tier_name(tier: int) -> String:
	var t = clampi(tier, 1, 7)
	return TIER_NAMES[t]

func tier_color(tier: int) -> Color:
	var t = clampi(tier, 1, 7)
	return Color(TIER_HEX[t])

func slot_count(slot: String) -> int:
	var n = 0
	for id in gear_order:
		if str(gear[id].get("slot", "")) == slot:
			n += 1
	return n

func element_set(element: String) -> Dictionary:
	for e in sets:
		if str(e.get("element", "")) == element:
			return e
	return {}

func gear_set(id: String) -> Dictionary:
	for e in gear_sets:
		if str(e.get("id", "")) == id:
			return e
	return {}

func hero(id: String) -> Dictionary:
	return heroes.get(id, {})
