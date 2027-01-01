extends SceneTree
## Writes THIRD_PARTY_LICENSES.txt: what other people's work is in the games, and its licence texts, from the engine itself.
##   godot --headless -s tools/licences.gd -- THIRD_PARTY_LICENSES.txt


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var v := Engine.get_version_info()
	var o: PackedStringArray = []
	var bar := "=".repeat(78)
	o.append("Survive Cryptid Forest, Part 1 and Part 2: other people's work in these games\n")
	o.append("The games themselves are under the MIT licence in LICENSE.txt (LICENSE in the source).\n")
	o.append(bar + "\nTHE PEOPLE: MakeHuman (CC0 1.0, public domain)\n" + bar)
	o.append("The people's bodies, skins, eyes, hair and clothes are made by our own scripts from the MakeHuman project's\nfree data, released under CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/\nhttp://www.makehumancommunity.org/\n")
	o.append(bar + "\nTHE VOICES: Kokoro (Apache 2.0)\n" + bar)
	o.append("No actor said these lines: a computer did, with Kokoro-82M by hexgrad (Apache License 2.0,\nhttps://huggingface.co/hexgrad/Kokoro-82M) by way of kokoro-onnx (MIT). Nobody's real voice is imitated. Only the\nrecordings are in the games, not the voice maker.\n")
	o.append(bar + "\nTHE RECORDED SOUNDS (public domain and CC0 1.0)\n" + bar)
	o.append(FileAccess.get_file_as_string("res://CREDITS.md").get_slice("<!-- sounds -->", 1).strip_edges().replace("**", "") + "\n")
	o.append(bar + "\nTHE ENGINE: Godot Engine %d.%d.%d\n" % [v["major"], v["minor"], v["patch"]] + bar)
	o.append("These games use Godot Engine, available under the following licence:\n")
	o.append(Engine.get_license_text().strip_edges() + "\n")
	o.append(bar + "\nTHE PARTS INSIDE GODOT ENGINE: who made them, and under which licence\n" + bar)
	for c: Dictionary in Engine.get_copyright_info():
		o.append("- %s" % c["name"])
		for p: Dictionary in c["parts"]:
			for w in p["copyright"]:
				o.append("    (c) %s" % w)
			o.append("    License: %s" % p["license"])
		o.append("")
	o.append(bar + "\nTHE LICENCE TEXTS\n" + bar)
	var l := Engine.get_license_info()
	for k in l:
		o.append("--- %s ---\n%s\n" % [k, str(l[k]).strip_edges()])
	var f := FileAccess.open(a[0], FileAccess.WRITE)
	f.store_string("\n".join(o))
	f.close()
	print("%s: %d parts, %d licences" % [a[0], Engine.get_copyright_info().size(), l.size()])
	quit()
