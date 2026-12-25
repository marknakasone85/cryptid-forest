extends SceneTree
## Turns what bake.py wrote into art/people/*.res for the game. Run by bake.sh:
##   godot --headless --path . --script tools/people/pack.gd -- <folder>

const SHAPES := ["blink", "open", "smile", "brows"]


func _init() -> void:
	var from: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute("res://art/people")
	var total := 0
	for f in DirAccess.get_files_at(from):
		var made: Array = []
		if f.ends_with(".pic"):
			made = [_picture(from.path_join(f), f.get_basename())]
		elif f.ends_with(".who"):
			made = _person(from, f.get_basename())
		for out: String in made:
			total += FileAccess.get_file_as_bytes(out).size()
	print("total %d KB" % (total / 1024))
	quit()


func _picture(path: String, name: String) -> String:
	var b := FileAccess.get_file_as_bytes(path)
	var im := Image.create_from_data(b.decode_s32(0), b.decode_s32(4), false, Image.FORMAT_RGBA8, b.slice(8))
	if name.left(3) in ["sk_", "sh_", "wn_", "hat"]:   # (nothing see-through in these)
		im.convert(Image.FORMAT_RGB8)
	im.generate_mipmaps()
	var tx := PortableCompressedTexture2D.new()
	tx.keep_compressed_buffer = true
	tx.create_from_image(im, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, name.begins_with("wn_"), 0.72 if not name.begins_with("sk_") else 0.84)
	var out := "res://art/people/%s.res" % name
	ResourceSaver.save(tx, out)
	return out


## Rounded to `step` (a fifteenth of a millimetre for places): nobody can see it, and it packs far smaller.
func _v3(b: PackedByteArray, at: int, n: int, step: float = 1.0 / 16384.0) -> PackedVector3Array:
	var fl := b.slice(at, at + n * 12).to_float32_array()
	var out := PackedVector3Array()
	out.resize(n)
	for i in range(n):
		out[i] = Vector3(roundf(fl[i * 3] / step) * step, roundf(fl[i * 3 + 1] / step) * step, roundf(fl[i * 3 + 2] / step) * step)
	return out


func _colors(fl: PackedFloat32Array) -> PackedColorArray:
	var out := PackedColorArray()
	for i in range(fl.size() / 4):
		out.append(Color(fl[i * 4], fl[i * 4 + 1], fl[i * 4 + 2], fl[i * 4 + 3]))
	return out


func _person(from: String, name: String) -> Array:
	var b := FileAccess.get_file_as_bytes(from.path_join(name + ".who"))
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from.path_join(name + ".json")))
	var meshes := {"body": ArrayMesh.new(), "face": ArrayMesh.new(), "eyes": ArrayMesh.new()}
	(meshes["face"] as ArrayMesh).blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE   # (only what moves is kept: nearly all noughts, so it packs small)
	for s: String in SHAPES:
		(meshes["face"] as ArrayMesh).add_blend_shape(s)
	var tex := {}
	var cuts := {"body": [], "face": [], "eyes": []}
	var at := 0
	while at < b.size():
		var hl := b.decode_s32(at)
		var h: Dictionary = JSON.parse_string(b.slice(at + 4, at + 4 + hl).get_string_from_utf8())
		at += 4 + hl
		var nv := int(h["corners"])
		var nt := int(h["tris"])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _v3(b, at, nv)
		at += nv * 12
		arr[Mesh.ARRAY_NORMAL] = _v3(b, at, nv, 1.0 / 128.0)
		at += nv * 12
		var fu := b.slice(at, at + nv * 8).to_float32_array()
		var uv := PackedVector2Array()
		for i in range(nv):
			uv.append(Vector2(roundf(fu[i * 2] * 8192.0) / 8192.0, roundf(fu[i * 2 + 1] * 8192.0) / 8192.0))
		arr[Mesh.ARRAY_TEX_UV] = uv
		at += nv * 8
		var bones := b.slice(at, at + nv * 16).to_int32_array()
		at += nv * 16
		var weights := b.slice(at, at + nv * 16).to_float32_array()
		for i in range(weights.size()):
			weights[i] = roundf(weights[i] * 256.0) / 256.0
		at += nv * 16
		arr[Mesh.ARRAY_INDEX] = b.slice(at, at + nt * 12).to_int32_array()
		at += nt * 12
		if bool(h.get("col", false)):
			arr[Mesh.ARRAY_COLOR] = _colors(b.slice(at, at + nv * 16).to_float32_array())
			at += nv * 16
		var kind := "eyes" if str(h["name"]).begins_with("eye") else ("face" if int(h["shapes"]) > 0 else "body")
		if kind != "eyes":
			arr[Mesh.ARRAY_BONES] = bones
			arr[Mesh.ARRAY_WEIGHTS] = weights
		var shapes: Array[Array] = []
		for s in range(int(h["shapes"])):
			var sa := []
			sa.resize(Mesh.ARRAY_MAX)
			var to := _v3(b, at, nv)
			var from_v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in range(nv):
				to[i] -= from_v[i]
			sa[Mesh.ARRAY_VERTEX] = to
			var none := PackedVector3Array()
			none.resize(nv)
			sa[Mesh.ARRAY_NORMAL] = none
			shapes.append(sa)
			at += nv * 12
		if bool(h.get("cut", false)):
			(cuts[kind] as Array).append([b.slice(at, at + nv * 4), b.slice(at + nv * 4, at + nv * 8)])
			at += nv * 8
		if bool(h["tang"]):
			var st := SurfaceTool.new()
			st.create_from_arrays(arr)
			st.generate_tangents()
			arr = st.commit_to_arrays()
		var m: ArrayMesh = meshes[kind]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shapes, {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if kind == "eyes" else 0)   # (the packed kind can't bend with joints)
		m.surface_set_name(m.get_surface_count() - 1, str(h["name"]))
		tex[h["name"]] = h["tex"]
	info["tex"] = tex
	(meshes["body"] as ArrayMesh).set_meta("info", info)
	(meshes["body"] as ArrayMesh).set_meta("cut", cuts["body"])
	(meshes["face"] as ArrayMesh).set_meta("cut", cuts["face"])
	var out: Array = []
	for k: String in meshes:
		var p := "res://art/people/%s_%s.res" % [name, k]
		ResourceSaver.save(meshes[k], p, ResourceSaver.FLAG_COMPRESS)
		out.append(p)
	return out
