extends Node
## --death=KIND --death-sheet=/path.png [--death-at=8] [--death-friend]: that monster finishes you off, and
## the moments of it are saved as one contact sheet (for looking at the death scenes).

const AT := [0.12, 0.5, 0.75, 1.2, 1.75, 2.2, 2.65, 3.1, 3.45, 4.1]

var game


func _ready() -> void:
	await get_tree().create_timer(float(Settings.arg("death-at", "8")), true).timeout
	var me: Player = game.local_player
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	game._t_spawn = 99999.0
	var ahead := -me.global_basis.z
	var c: Creature = game.spawn_creature(Settings.arg("death"), me.global_position + ahead * 2.4 + Vector3.UP * 0.2)
	await get_tree().create_timer(0.3, true).timeout
	if Settings.has_arg("death-friend"):
		me._go_down()
		game._finisher.rpc(me.peer_id, c.cid, me.global_position + ahead * c.finisher_reach(), atan2(-ahead.x, -ahead.z), false, me.global_position)
	else:
		me.hp = 1.0
		game.damage_player(me.peer_id, 999.0, c.global_position, 0.0, c.cid)
	await get_tree().process_frame
	var d = game.death_scenes.get(me.peer_id)
	if d == null:
		print("DEATH no scene")
		get_tree().quit()
		return
	var shots: Array[Image] = []
	var when: Array = AT
	if d.special:   # (the witch, the dwarf, the Grey: longer, and their own moments)
		when = [0.3, 0.52, 0.8, 1.0, 1.45, 1.9, 2.2, 2.5, 2.9, 3.05, 3.4, 3.8, 4.3, 5.0]
	for at: float in when:
		while is_instance_valid(d) and d.t < at and not d.ended:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.resize(800, 450, Image.INTERPOLATE_BILINEAR)
		shots.append(im)
	var sheet := Image.create(1600, 450 * int(ceil(shots.size() / 2.0)), false, Image.FORMAT_RGB8)
	for i in range(shots.size()):
		sheet.blit_rect(shots[i], Rect2i(0, 0, 800, 450), Vector2i((i % 2) * 800, (i / 2) * 450))
	sheet.save_png(Settings.arg("death-sheet"))
	print("DEATH sheet saved")
	get_tree().quit()
