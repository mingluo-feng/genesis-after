extends SceneTree

const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const R = preload("res://game/history/records.gd")
var screen


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(name+".png")) == OK)


func _select(slot):
	for i in screen.load_list.item_count:
		if screen.load_list.get_item_metadata(i) == slot:
			screen.load_list.select(i)
			screen.load_list.item_selected.emit(i)
			return
	assert(false)


func _check(w):
	assert(screen.load_choices.keys() == w.order)
	for id in w.order:
		var c = w.nations[id]
		var row = screen.load_choices[id]
		var s = row.stats
		for i in 3:
			assert(s.shares[i] == c.shares[i])
		for key in ["pop","food","ore","beast","rule","tech","culture","moves","ap","points","research","level","land"]:
			assert(s[key] == c[key],id+" "+key+" "+str(s[key])+" vs "+str(c[key]))
		assert(s.limit == w._cap(c))
		assert(row.cells.pop.text == "%d/%d" % [c.pop,w._cap(c)])
		assert(row.cells.moves.text == "%d/%d" % [c.moves,c.ap])
		assert(row.cells.land.text == str(c.land.size()))
		assert(row.cells.points.text == str(int(c.points)))
		assert(row.tooltip_text.contains(screen.C.num(c.ore)))


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var demo = Sim.new()
	demo.start_history_demo()
	for i in 60: demo.step()
	var old = R.store(demo)
	var old_hash = FileAccess.get_sha256("user://"+old)
	var world = Sim.new()
	world.start("云海")
	world.change_player(world.order[1])
	for i in 27: world.step()
	var saved = R.store(world)
	var old_branch = R.branch(demo,0)
	assert(old_branch.take("chong"))
	assert(old_branch.hand.act(old_branch,["invest","tech"]))
	var mid = R.store(old_branch)
	var initial = R.fingerprint(screen.sim)
	screen._choose()
	_select(old)
	assert(not screen.dialog.get_ok_button().disabled)
	_select(saved)
	_check(world)
	assert(screen.load_time.text=="第27年末")
	assert(not screen.dialog.get_ok_button().disabled)
	screen.load_headers.pop.pressed.emit()
	var first = screen.load_roster.get_child(0)
	assert(world.nations.values().all(func(c): return c.pop <= first.stats.pop))
	first.pressed.emit()
	assert(screen.load_details.text.contains(world.geography.place_name(first.stats.land[0])))
	assert(screen.load_details.text.contains(screen.C.num(first.stats.research)))
	await _shot("compare")
	assert(first.cells.points.get_global_rect().end.x <= screen.load_scroll.get_global_rect().end.x)
	assert(screen.dialog.size.x <= root.get_visible_rect().size.x)
	screen.load_headers.pop.pressed.emit()
	assert(screen.load_roster.get_child(-1).stats.pop == first.stats.pop)
	screen.load_headers.order.pressed.emit()
	assert(screen.load_roster.get_child(0).country == world.order[0])
	_select(old)
	assert(not screen.dialog.get_ok_button().disabled)
	_check(demo)
	assert(screen.load_choices.leviathan.tag.text.contains("人口归零"))
	assert(screen.load_choices.leviathan.subtitle.text == "偏好水域 · 科技优先")
	await _shot("old")
	assert(FileAccess.get_sha256("user://"+old) == old_hash)
	root.size = Vector2i(980,640)
	await process_frame
	_select(mid)
	assert(not screen.dialog.get_ok_button().disabled)
	_check(old_branch)
	assert(screen.load_pending and screen.load_choices.chong.stats.tech == old_branch.nations.chong.tech)
	assert(screen.load_time.text.contains("手操"))
	screen.load_headers.tech.pressed.emit()
	await _shot("small")
	assert(screen.dialog.size.x <= root.get_visible_rect().size.x)
	assert(screen.dialog.size.y <= root.get_visible_rect().size.y)
	screen.dialog.hide()
	assert(R.fingerprint(screen.sim) == initial)
	print("SAVE COMPARISON PASS")
	quit()
