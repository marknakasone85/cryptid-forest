extends SceneTree
## Turns the meshes sculpt.py wrote into art/monsters/*.res for the game. Run by bake.sh:
##   godot --headless --path . --script tools/monsters/pack.gd -- <folder of .bin files>


func _init() -> void:
	var from: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute("res://art/monsters")
	var total := 0
	for f in DirAccess.get_files_at(from):
		if f.ends_with(".png"):   # kept as a finished texture, so nobody has to import it
			var im := Image.load_from_file(from.path_join(f))
			im.generate_mipmaps()
			var tx := "res://art/monsters/%s.res" % f.get_basename()
			ResourceSaver.save(ImageTexture.create_from_image(im), tx, ResourceSaver.FLAG_COMPRESS)
			total += FileAccess.get_file_as_bytes(tx).size()
			print("%s %d KB" % [f.get_basename(), FileAccess.get_file_as_bytes(tx).size() / 1024])
			continue
		if not f.ends_with(".bin"):
			continue
		var b := FileAccess.get_file_as_bytes(from.path_join(f))
		var nv := b.decode_s32(0)
		var nt := b.decode_s32(4)
		var at := 8
		var fl := b.slice(at, at + nv * 12 * 4).to_float32_array()
		var p := PackedVector3Array()
		var n := PackedVector3Array()
		var c := PackedColorArray()
		var uv := PackedVector2Array()
		for i in range(nv):
			p.append(Vector3(fl[i * 3], fl[i * 3 + 1], fl[i * 3 + 2]))
			var q := nv * 3 + i * 3
			n.append(Vector3(fl[q], fl[q + 1], fl[q + 2]))
			q = nv * 6 + i * 4
			c.append(Color(fl[q], fl[q + 1], fl[q + 2], fl[q + 3]))
			q = nv * 10 + i * 2
			uv.append(Vector2(fl[q], fl[q + 1]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = p
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = b.slice(at + nv * 48, at + nv * 48 + nt * 12).to_int32_array()
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		var out := "res://art/monsters/%s.res" % f.get_basename()
		ResourceSaver.save(m, out, ResourceSaver.FLAG_COMPRESS)
		var sz := FileAccess.get_file_as_bytes(out).size()
		total += sz
		print("%-16s %5d tris %5d corners %4d KB" % [f.get_basename(), nt, nv, sz / 1024])
	print("total %d KB" % (total / 1024))
	quit()
