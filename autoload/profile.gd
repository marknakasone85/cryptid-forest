extends Node
## The local player's character: name, level, XP, skills, money, inventory and gear.
## Saved on this computer so the character carries over between sessions.

signal changed
signal leveled_up(level: int, unlocks: Array)

var player_name := ""
var level := 1
var xp := 0
var skills := {}
var money := GameData.START_MONEY
var items := {}
var weapons: Array = []          # owned weapon ids
var slots: Array = ["knife", "", "", ""]
var mags := {}                   # rounds loaded in each owned gun
var armor := "canvas"
var armors: Array = ["canvas"]
var torch_burn := 0.0
var helmet_on := false          # wearing the scope helmet (N)
var days_survived_best := 0
var kills := {}
var _path := "user://profile.json"
var came_along := false   # Cryptid Forest 2: this character was brought over from Cryptid Forest just now


func _ready() -> void:
	var pid := Settings.arg("profile")
	if pid != "":
		_path = "user://profile_%s.json" % pid.validate_filename()
	elif Settings.part2 and not OS.has_feature("part2"):
		_path = "user://profile_p2.json"   # (--part2 in the editor shares Part 1's folder: keep off its character)
	if Settings.part2 and pid == "" and not FileAccess.file_exists(_path):
		_bring_part1_character()
	load_profile()
	if Settings.has_arg("name"):
		player_name = Settings.arg("name")
	if player_name.strip_edges() == "":
		player_name = _random_name()
	if Settings.has_arg("rich"):
		money = 5000


## Cryptid Forest 2's first start: copy the character (name, level, skills, money, guns, gear) from Cryptid
## Forest's own save folder, next to this one. Part 1's file is only read, never changed.
func _bring_part1_character() -> void:
	var own := OS.get_user_data_dir()
	var p1 := own.get_base_dir().path_join("Cryptid Forest").path_join("profile.json")
	if own.get_file() == "Cryptid Forest" or not FileAccess.file_exists(p1):
		return
	var f := FileAccess.open(p1, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	if typeof(JSON.parse_string(text)) != TYPE_DICTIONARY:
		return
	var w := FileAccess.open(_path, FileAccess.WRITE)
	if w:
		w.store_string(text)
		w.close()
		came_along = true


func _random_name() -> String:
	var first := ["Ada", "Beau", "Cora", "Dell", "Eli", "Faye", "Gus", "Hattie", "Jody", "Lyle", "Nell", "Wade"]
	return first[randi() % first.size()]


func reset_character() -> void:
	level = 1
	xp = 0
	skills = {}
	money = GameData.START_MONEY
	items = GameData.START_ITEMS.duplicate()
	weapons = GameData.START_WEAPONS.duplicate()
	slots = ["knife", "", "", ""]
	mags = {}
	armor = "canvas"
	armors = ["canvas"]
	torch_burn = 0.0
	helmet_on = false
	kills = {}


func load_profile() -> void:
	reset_character()
	var data: Dictionary = Settings.read_safely(_path)
	if data.is_empty():
		return
	player_name = str(data.get("name", ""))
	level = int(data.get("level", 1))
	xp = int(data.get("xp", 0))
	money = int(data.get("money", GameData.START_MONEY))
	days_survived_best = int(data.get("days_best", 0))
	torch_burn = float(data.get("torch_burn", 0.0))
	helmet_on = bool(data.get("helmet_on", false))
	skills = {}
	for k in data.get("skills", {}):
		if GameData.SKILLS.has(k):
			skills[k] = int(data["skills"][k])
	items = {}
	for k in data.get("items", {}):
		if GameData.ITEMS.has(k):
			items[k] = int(data["items"][k])
	weapons = []
	for w in data.get("weapons", GameData.START_WEAPONS):
		if GameData.WEAPONS.has(w) and not weapons.has(w):
			weapons.append(str(w))
	if not weapons.has("knife"):
		weapons.insert(0, "knife")
	slots = ["", "", "", ""]
	var saved_slots: Array = data.get("slots", [])
	for i in range(mini(4, saved_slots.size())):
		if weapons.has(saved_slots[i]):
			slots[i] = str(saved_slots[i])
	if not slots.has("knife"):
		var free := slots.find("")
		slots[free if free >= 0 else 0] = "knife"
	mags = {}
	for k in data.get("mags", {}):
		mags[k] = int(data["mags"][k])
	armors = []
	for a in data.get("armors", ["canvas"]):
		if GameData.ARMORS.has(a):
			armors.append(str(a))
	if armors.is_empty():
		armors = ["canvas"]
	armor = str(data.get("armor", "canvas"))
	if not armors.has(armor):
		armor = armors[0]
	kills = data.get("kills", {})


var frozen := false   # the home screen's monster guide is open: nothing that happens there is kept


func save_profile() -> void:
	if frozen:
		return
	var data := {
		"name": player_name, "level": level, "xp": xp, "skills": skills, "money": money,
		"items": items, "weapons": weapons, "slots": slots, "mags": mags, "armor": armor,
		"armors": armors, "days_best": days_survived_best, "torch_burn": torch_burn, "kills": kills, "helmet_on": helmet_on,
	}
	Settings.write_safely(_path, JSON.stringify(data, "\t"))


# ------------------------------------------------------------ skills & XP
func skill_rank(id: String) -> int:
	return int(skills.get(id, 0))


func skill_points() -> int:
	var spent := 0
	for k in skills:
		spent += int(skills[k])
	return level - spent


func add_skill(id: String) -> bool:
	var info: Dictionary = GameData.SKILLS[id]
	if skill_points() <= 0 or skill_rank(id) >= int(info["max"]):
		return false
	skills[id] = skill_rank(id) + 1
	save_profile()
	changed.emit()
	return true


func reset_skills() -> void:
	skills = {}
	save_profile()
	changed.emit()


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= GameData.xp_for_level(level):
		xp -= GameData.xp_for_level(level)
		level += 1
		var unlocks: Array = []
		for a in GameData.ARMOR_ORDER:
			if int(GameData.ARMORS[a]["level"]) == level:
				unlocks.append(GameData.ARMORS[a]["name"])
		leveled_up.emit(level, unlocks)
	save_profile()
	changed.emit()


# ------------------------------------------------------------ inventory
func count(item: String) -> int:
	return int(items.get(item, 0))


func add_item(item: String, n: int = 1) -> void:
	items[item] = count(item) + n
	if items[item] <= 0:
		items.erase(item)
	changed.emit()


func take_item(item: String, n: int = 1) -> bool:
	if count(item) < n:
		return false
	add_item(item, -n)
	return true


func has_all(needs: Dictionary) -> bool:
	for k in needs:
		if count(k) < int(needs[k]):
			return false
	return true


func give_weapon(id: String) -> void:
	if not weapons.has(id):
		weapons.append(id)
	if not slots.has(id):
		for i in range(4):
			if slots[i] == "":
				slots[i] = id
				break
	if GameData.WEAPONS[id].has("mag"):
		# a gun you just got comes loaded, so the first click shoots (kids never think to press R first)
		mags[id] = int(mags[id]) if mags.has(id) else int(GameData.WEAPONS[id]["mag"])
	if id == "torch":
		torch_burn = float(GameData.WEAPONS["torch"]["burn"]) * (1.0 + 0.25 * skill_rank("firekeeper"))
	changed.emit()


func remove_weapon(id: String) -> void:
	weapons.erase(id)
	for i in range(4):
		if slots[i] == id:
			slots[i] = ""
	changed.emit()


func set_slot(i: int, id: String) -> void:
	var prev := str(slots[i])
	var from := slots.find(id)
	for j in range(4):
		if slots[j] == id:
			slots[j] = ""
	slots[i] = id
	# the knife always stays on a key: swap it to where the new weapon came from, or any free key
	if prev == "knife" and id != "knife":
		var to := from if from >= 0 and from != i else slots.find("")
		if to < 0:
			slots[i] = "knife"   # nowhere to put the knife: leave things as they were
			if from >= 0:
				slots[from] = id
		else:
			slots[to] = "knife"
	changed.emit()


func clear_slot(i: int) -> void:
	if i >= 0 and i < 4 and slots[i] != "knife":
		slots[i] = ""
		changed.emit()


func give_armor(id: String) -> void:
	if not armors.has(id):
		armors.append(id)
	armor = id
	changed.emit()


func summary() -> Dictionary:
	return {"name": player_name, "level": level, "armor": armor, "skills": skills.duplicate(),
		"weapon": slots[0], "helmet": helmet_on and count("scope_helmet") > 0}


# ------------------------------------------------------------ Cryptid Forest 2's skills (Caver, Engineer)
## How much faster you fix and build things (the Engineer skill): divide a repair's time by this.
## 1.0 with no ranks, 1.75 at rank 3. The story's "fix the boat / lay the planks / fix the rails" use it
## (an objective with "engineer": true does it by itself; Player._scan).
func engineer_speed() -> float:
	return 1.0 + GameData.ENGINEER_SPEED * skill_rank("engineer")


## A repair that takes `secs` for someone without the Engineer skill, for you.
func engineer_time(secs: float) -> float:
	return secs / engineer_speed()
