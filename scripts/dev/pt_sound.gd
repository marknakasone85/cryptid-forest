extends RefCounted
## --pt-sound (with --playthrough): the recordings (art/sounds.bin, art/voices.bin).
## Every line in the story has a voice, everything the animals and monsters do makes a noise, and the loops go round.
## --pt-sound-wav=FOLDER also writes the made-up sounds there, to compare how loud they are.

const EVENTS := ["attack", "shriek", "howl", "roar", "growl", "hiss", "cackle", "chitter", "call", "change", "rear", "bolt", "hurt", "burnscream", "chant", "peek"]

var pt
var game
var me


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	game._t_spawn = 99999.0
	await pt._clear_creatures()
	pt.godmode = true
	_lines()
	await _talking()
	await _creatures()
	await _trees()
	_loops()
	_steps()
	if Settings.has_arg("pt-sound-wav"):
		for key: String in Sfx.streams:
			(Sfx.streams[key] as AudioStreamWAV).save_to_wav("%s/%s.wav" % [Settings.arg("pt-sound-wav"), key])


func _lines() -> void:
	var n := 0
	var missing := []
	for id: String in Story.NODES:
		var node: Dictionary = Story.NODES[id]
		var texts: Array = [node.get("text", ""), node.get("text_easy", "")]
		texts.append_array(Story.RUMORS.get(id, []))
		for t: String in texts:
			if RegEx.create_from_string("\\([^)]*\\)").sub(t, "", true).strip_edges() == "":
				continue   # (nothing said out loud)
			n += 1
			if Voices.pack.seconds(Voices.line_name(str(node["speaker"]), t)) < 0.3:
				missing.append("%s: %s" % [id, t.left(40)])
	pt._check(missing.is_empty() and n > 150, "every line in the story has a voice (%d lines, without one: %s)" % [n, str(missing.slice(0, 6))])
	var extra := ["tail", "earl_whistle", "earl_hank", "danny_hello", "wade_phone1", "wade_phone2", "wade_phone3", "witch_0", "witch_1"]
	for i in 7:
		extra.append("tree_%d" % i)
	pt._check(extra.all(func(k: String) -> bool: return Voices.pack.seconds(k) > 0.3), "and so do the voices in the trees, the phone, Earl's shouts and the Tailypo")


func _talking() -> void:
	game.hud.open_dialogue("mae")
	await pt._wait(0.3)
	var long: float = Voices.left()
	pt._check(long > 0.5 and game.hud.dlg_text.text != "", "Mae talks, and her words are on the screen (%.1f s)" % long)
	game.hud._advance()
	pt._check(Voices.left() > 0.2, "skipping to the end of the text doesn't cut her off")
	game.hud.close_all()
	pt._check(Voices.left() == 0.0, "walking off does")
	Settings.voices = false
	game.hud.open_dialogue("mae")
	await pt._wait(0.1)
	pt._check(Voices.left() == 0.0 and game.hud.dlg_text.text != "", "Voices off: only the words")
	game.hud.close_all()
	Settings.voices = true


func _creatures() -> void:
	Sfx.listening = true
	var kinds: Array = GameData.CREATURES.keys()
	var quiet := []
	var own := 0
	for kind: String in kinds:
		var c: Creature = game.spawn_creature(kind, me.global_position + Vector3(12, 0, 0))
		if c == null:
			continue
		await pt._wait(0.05)
		for ev: String in EVENTS:
			Sfx.heard.clear()
			c.voice_cd = 0.0
			game._cev(c.cid, ev, Vector3.FORWARD if ev == "hurt" else ([0, 1.5] if ev == "peek" else 0))
			for k: String in Sfx.heard:
				if Sfx.heard[k] == "NOTHING":
					quiet.append("%s %s" % [kind, k])
				elif str(Sfx.heard[k]).begins_with(kind + "/"):
					own += 1
		pt._check(true, "%s: %s" % [kind, ", ".join(Sfx.real.takes.keys().filter(func(k: String) -> bool: return k.begins_with(kind + "/")))])
		await pt._clear_creatures()
	pt._check(quiet.is_empty(), "nothing they do is silent by mistake (%s)" % str(quiet))
	pt._check(own > 100, "most of it is their own recordings (%d)" % own)
	pt._check(Sfx.who == "", "and nobody else gets their voice")
	Sfx.listening = false


func _trees() -> void:
	var n := _players()
	game._whisper(me.global_position + Vector3(0, 0, 20), 2, 0)
	pt._check(_players() >= n + 2, "the trees whisper out loud")
	await pt._wait(0.1)


func _players() -> int:
	return pt.get_tree().current_scene.get_children().filter(func(x: Node) -> bool: return x is AudioStreamPlayer3D).size()


func _loops() -> void:
	for key: String in ["crickets", "frogs", "river", "wind", "rain", "rain_roof"]:
		var s := Sfx._looped(key)
		pt._check(s is AudioStreamOggVorbis and (s as AudioStreamOggVorbis).loop and s.get_length() > 2.0, "%s goes round and round (%.1f s)" % [key, s.get_length() if s else 0.0])


func _steps() -> void:
	for g: String in ["step_grass", "step_wood", "step_stone", "step_gravel", "step_mud", "door_open", "door_close", "owl", "nightbird", "raven", "bird"]:
		pt._check(Sfx.find(g) is AudioStreamOggVorbis, "%s is a recording" % g)
