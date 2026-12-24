extends Node
## --show=bear --pt-show: the robot goes through the home screen's "Monsters & dangerous animals": every page, some
## of the kill scenes, Blood off, back to the menu, and a normal game afterwards. Nothing of yours may change.

const GUIDE := preload("res://scripts/data/monster_guide.gd")
var show
var ok := 0
var bad: Array = []


func _check(good: bool, what: String) -> void:
	if good:
		ok += 1
	else:
		bad.append(what)
	print("PT %s %s" % ["PASS" if good else "FAIL", what])


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _file(p: String) -> String:
	return FileAccess.get_md5(p) if FileAccess.file_exists(p) else "none"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var game = show.game
	var me: Player = game.local_player
	await _wait(1.0)
	var money: int = Profile.money
	var weapons := str(Profile.weapons)
	var prof := _file(Profile._path)
	var camp := _file(Net.campaign_path)
	Engine.time_scale = 3.0
	var lost: Array = []
	for i in range(GUIDE.LIST.size()):
		var kind := str(GUIDE.LIST[i]["kind"])
		show.pick(i)
		for k in range(40):   # (a busy computer takes a moment)
			await _wait(0.1)
			if show.beast != null and k >= 5:
				break
		if show.beast == null or not is_instance_valid(show.beast) or show.beast.type != kind or not show._cam.current \
				or show._name.text != str(GUIDE.LIST[i]["name"]) or show._facts.text.length() < 200:
			lost.append("%s: beast %s, camera %s, name '%s', %d letters" % [kind, str(show.beast), show._cam.current, show._name.text, show._facts.text.length()])
			continue
		if kind == "witch" and (not show._facts.text.contains("Only silver") or show._facts.text.contains(GUIDE.ANY) or not show.beast._crone):
			lost.append("the witch's page")
		elif kind != "witch" and not show._facts.text.contains(GUIDE.ANY):
			lost.append(kind + " (weapons)")
		if not Sfx.streams.has(str(GUIDE.LIST[i]["snd"])):
			lost.append(kind + " (no sound '%s')" % GUIDE.LIST[i]["snd"])
	_check(lost.is_empty(), "all %d pages: the monster is there, with its facts (%s)" % [GUIDE.LIST.size(), str(lost)])
	var none: Array = []
	for c in GameData.CREATURES:
		if float(GameData.CREATURES[c].get("damage", 0.0)) > 0.0 and float(GameData.CREATURES[c]["height"]) >= 0.5 and GUIDE.entry(str(c)).is_empty():
			none.append(c)
	_check(none.is_empty(), "everything that can kill you has a page %s" % str(none))
	# how they get you
	var wrong: Array = []
	for kind: String in ["bear", "bigfoot", "mothman", "witch", "dwarf", "grey"]:
		var r := await _watch(kind)
		if r != "":
			wrong.append("%s: %s" % [kind, r])
	_check(wrong.is_empty(), "Watch plays the kill and brings you back to the page %s" % str(wrong))
	var was := Settings.blood
	Settings.blood = false
	var r2 := await _watch("dwarf")
	_check(r2 == "" and _torn == 0, "with Blood off nothing comes off there either (%d) %s" % [_torn, r2])
	Settings.blood = was
	Engine.time_scale = 1.0
	_check(_file(Profile._path) == prof and _file(Net.campaign_path) == camp, "your saves weren't written")
	show.leave()
	await _wait(1.5)
	var sc := get_tree().current_scene
	_check(sc != null and sc.name.to_lower().contains("menu") or (sc != null and sc.has_method("show_screen")), "Back goes back to the home screen")
	_check(not Profile.frozen and Profile.money == money and str(Profile.weapons) == weapons, "your money and weapons are as they were ($%d)" % Profile.money)
	_check(not Net.is_online() and not bool(Net.campaign.get("show", false)), "and the monsters' valley is gone")
	# and a normal game right after it
	Net.host_game(true)
	await _wait(0.3)
	Net.start_game()
	for i in range(240):
		await _wait(0.5)
		var g = get_tree().current_scene
		if g and g.get("started"):
			break
	await _wait(1.0)
	var g2 = get_tree().current_scene
	_check(g2 != null and g2.get("started") == true and g2.hud.visible and g2.find_children("*", "", false, false).filter(func(n): return n.get_script() == load("res://scripts/game/monster_show.gd")).is_empty(),
		"a normal game starts as usual afterwards")
	print("PT RESULT %d/%d passed" % [ok, ok + bad.size()])
	get_tree().quit()


var _torn := 0


func _watch(kind: String) -> String:
	for i in range(GUIDE.LIST.size()):
		if str(GUIDE.LIST[i]["kind"]) == kind:
			show.pick(i)
	await _wait(0.6)
	var me: Player = show.game.local_player
	show.watch()
	var saw := false
	_torn = 0
	for i in range(400):
		await _wait(0.05)
		var d = show.game.death_scenes.get(me.peer_id)
		if is_instance_valid(d) and not d.ended:
			saw = true
			_torn = d.torn
		if saw and not show.busy:
			break
	for k in range(40):
		await _wait(0.1)
		if show.beast != null and k >= 5:
			break
	if not saw:
		return "no scene"
	if show.busy or not show._root.visible or not show._cam.current or not is_instance_valid(show.beast) or show.beast.type != kind or me.downed:
		return "didn't come back (busy %s, page %s, camera %s, downed %s)" % [show.busy, show._root.visible, show._cam.current, me.downed]
	return ""
