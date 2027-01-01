extends Node
## The people in the story say their lines out loud (art/voices.bin, recorded by tools/voices_make.py with a computer
## voice). Everything said is still written on the screen, and a line without a recording is only written.
## Settings.voices turns it off.

var pack: SoundPack
var _talk: AudioStreamPlayer
var _tw: Tween
var _duck := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # (alone, the game stands still while you talk to someone)
	pack = SoundPack.new("res://art/voices.bin")
	if AudioServer.get_bus_index("Voices") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Voices")
		AudioServer.set_bus_send(i, "Master")
	_talk = AudioStreamPlayer.new()
	_talk.bus = "Voices"
	add_child(_talk)


## The music steps back a little while someone talks.
func _process(delta: float) -> void:
	var want := -7.0 if _talk.playing else 0.0
	if _duck == want:
		return
	_duck = move_toward(_duck, want, delta * 20.0)
	var mb := AudioServer.get_bus_index("Music")
	if mb >= 0:
		AudioServer.set_bus_volume_db(mb, Settings.music_db() + _duck)


static func line_name(who: String, text: String) -> String:
	return (who + "|" + text).sha1_text().substr(0, 12)


## Someone in a conversation says `text`. How many seconds it takes (0: no recording, or voices are off).
func talk(who: String, text: String) -> float:
	return say(line_name(who, text))


## One of the named lines in voices_make.py (EXTRA), from nowhere in particular.
func say(name: String, db := 0.0) -> float:
	hush()
	if not Settings.voices or not pack.index.has(name):
		return 0.0
	_talk.stream = pack.stream(name)
	_talk.volume_db = db
	_talk.play()
	return pack.seconds(name)


## The same, out there at `pos`.
func say_at(name: String, pos: Vector3, db := 0.0, max_dist := 80.0) -> bool:
	if not Settings.voices:
		return false
	return Sfx.place(pack.stream(name), pos, db, 1.0, max_dist) != null


## Seconds left of what's being said.
func left() -> float:
	return maxf(0.0, _talk.stream.get_length() - _talk.get_playback_position()) if _talk.playing and _talk.stream else 0.0


func hush() -> void:
	_talk.stop()
