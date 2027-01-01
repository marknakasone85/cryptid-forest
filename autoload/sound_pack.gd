class_name SoundPack
extends RefCounted
## Many recordings in one file (made by tools/pack.py): art/sounds.bin (Sfx) and art/voices.bin (Voices).
## "bear/roar_1", "bear/roar_2"... are takes of "bear/roar".

var index := {}    # name -> [start, length, seconds]
var takes := {}    # "bear/roar" -> ["bear/roar_1", ...]
var _bytes := PackedByteArray()
var _start := 0
var _made := {}
var _last := {}


func _init(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_warning("no recordings: " + path)
		return
	_bytes = FileAccess.get_file_as_bytes(path)
	if _bytes.size() < 8 or _bytes.slice(0, 4).get_string_from_ascii() != "CFS1":
		push_warning("not a sound pack: " + path)
		return
	var n := _bytes.decode_u32(4)
	var d = JSON.parse_string(_bytes.slice(8, 8 + n).get_string_from_utf8())
	if not d is Dictionary:
		return
	index = d
	_start = 8 + n
	for name: String in index:
		var cut := name.rfind("_")
		var base := name.substr(0, cut) if cut > 0 and name.substr(cut + 1).is_valid_int() else name
		if not takes.has(base):
			takes[base] = []
		(takes[base] as Array).append(name)


func has(base: String) -> bool:
	return takes.has(base)


## One of its takes, and not the same one twice in a row.
func pick(base: String) -> AudioStream:
	var all: Array = takes.get(base, [])
	if all.is_empty():
		return null
	var name: String = all[0]
	if all.size() > 1:
		var i := randi() % all.size()
		if all[i] == str(_last.get(base, "")):
			i = (i + 1) % all.size()
		name = all[i]
		_last[base] = name
	return stream(name)


func stream(name: String) -> AudioStream:
	if not index.has(name):
		return null
	if not _made.has(name):
		var q: Array = index[name]
		_made[name] = AudioStreamOggVorbis.load_from_buffer(_bytes.slice(_start + int(q[0]), _start + int(q[0]) + int(q[1])))
	return _made[name]


func seconds(name: String) -> float:
	return float((index[name] as Array)[2]) if index.has(name) else 0.0


func make_all() -> void:
	for name: String in index:
		stream(name)
