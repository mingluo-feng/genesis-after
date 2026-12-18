extends SceneTree
const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1].path_join(label+".png")) == OK)


func _select(control,i):
	control.select(i)
	control.item_selected.emit(i)
	if control is ItemList: control.ensure_current_is_visible()


func _choose(control,key):
	for i in control.item_count:
		if control.get_item_metadata(i) == key:
			_select(control,i)
			return
	assert(false,"Missing "+key)


func _run():
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var stamp = Records.fingerprint(w)
	var before = JSON.stringify(w.journal.pages)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen._select("leviathan")
	screen._show_news(false)
	await _shot("entry")
	screen.archive_button.pressed.emit()
	var book = screen.book
	assert(not book.visible)
	var p = book.archive_panel
	var prefix = w.journal.line
	var check = prefix+"/22/6"
	assert(p.visible and p.list.item_count == 7)
	_select(p.list,3)
	assert(p.reader.get_parsed_text().contains("〔22.06〕"))
	await _shot("world")
	p.reader.meta_clicked.emit(check)
	var g = p.diagram
	assert(g.current == check and p.graph_view.visible)
	var origin = prefix+"/0/2"
	var index = g.sides[0].edges.find_custom(func(edge): return edge.from == origin)
	assert(index >= 0)
	while index >= g.offsets[0]+3: g.sides[0].next.pressed.emit()
	var node = g.nodes[index%3]
	node.mouse_entered.emit()
	assert(p.reason.text.contains("灵岭"))
	await _shot("graph")
	assert(p.site.get_global_rect().end.y < p.size.y and p.site.visible)
	node.pressed.emit()
	assert(g.current == origin)
	p.back.pressed.emit()
	assert(g.current == check and g.offsets[0] == index-index%3)
	p.inspect.pressed.emit()
	assert(book.visible and not p.visible and book.cid == "chong" and book.chosen == 22)
	assert(book.field_details.visible and book.field_details.details.get_parsed_text().contains("灵岭"))
	await _shot("proof")
	book.field_details.hide()
	screen.archive_button.pressed.emit()
	# 从原判定继续查下一年的具体影响，验证图上前后两条边都指向各自的真实行动。
	assert(g.current == check)
	var later = prefix+"/23/8"
	var j = g.sides[1].edges.find_custom(func(edge): return edge.to == later and edge.rule == "border")
	assert(j >= 0)
	while j >= g.offsets[1]+3: g.sides[1].next.pressed.emit()
	var follow = g.nodes[3+j%3]
	follow.mouse_entered.emit()
	assert(p.reason.text.contains("雨林") and p.reason.text.contains("+1"))
	follow.pressed.emit()
	assert(g.current == later and p.detail.text.contains("落岬"))
	p.inspect.pressed.emit()
	assert(book.chosen == 23 and book.cid == "chong" and book.field_details.visible)
	var lines = Array(book.field_details.details.get_parsed_text().split("\n"))
	assert(lines.any(func(line): return line.contains("雨林") and line.contains(w.races.chong.name) and line.ends_with("+1")))
	await _shot("later")
	book.field_details.hide()
	screen.archive_button.pressed.emit()
	p.back.pressed.emit()
	assert(g.current == check)
	p._close_graph()
	p.reader.meta_clicked.emit("topic/pop")
	assert(p.section == 1 and p.subject == "pop" and p.list.get_selected_items()[0] == 3)
	assert(p.summary.plus-p.summary.minus == 5)
	_choose(p.resource,"food")
	_select(p.list,1)
	assert(p.results and p.pagination.visible and p.reader.get_parsed_text().contains("实际口粮"))
	p.next.pressed.emit()
	assert(p.offset == p.PAGE)
	p.prev.pressed.emit()
	await _shot("food")
	assert(p.reader.get_v_scroll_bar().value == 0,str(p.reader.get_v_scroll_bar().value))
	p.tabs[2].pressed.emit()
	_choose(p.list,"灵岭")
	assert(p.reader.get_parsed_text().contains("灵岭修正 -1"))
	await _shot("region")
	p.tabs[3].pressed.emit()
	_choose(p.list,"coastal")
	p.changed_only.button_pressed = true
	assert(p.results.size() == 15 and p.reader.get_parsed_text().contains("龙原"))
	assert(p.reader.get_parsed_text().contains("同地拓入版图〔4.02〕"))
	await _shot("traits")
	p.tabs[4].pressed.emit()
	assert(p.results.size() == 872)
	_choose(p.country,"chong")
	_choose(p.resource,"food")
	_choose(p.region,"枫谷")
	_choose(p.trait_key,"support_first")
	p.first.value = 1
	p.last.value = 1
	p.query.text = "field.expand"
	p.query.text_changed.emit(p.query.text)
	assert(p.results == [prefix+"/1/12"])
	await _shot("search")
	p.first.value = 2
	assert(p.results.is_empty())
	p.clear_button.pressed.emit()
	assert(p.results.size() == 872)
	p.reader.meta_clicked.emit(prefix+"/4/13")
	p.report.pressed.emit()
	assert(book.cid == "leviathan" and book.chosen == 4)
	book.report.meta_clicked.emit("graph/4.13")
	assert(p.visible and g.current == prefix+"/4/13")
	await _shot("receipt")
	assert(screen.focus == "leviathan" and screen.past == -1)
	p.tabs[2].pressed.emit()
	_choose(p.list,"灵岭")
	p.reader.meta_clicked.emit(check)
	p.site.pressed.emit()
	assert(not book.visible and not p.model and not book.links)
	assert(screen.past == 22 and screen.selected == "雨林" and screen.focus == "chong")
	await _shot("map")
	screen._scrub(0)
	screen._open_book()
	screen.archive_button.pressed.emit()
	assert(p.visible and p.model.graph.cutoff == 0)
	p.reader.meta_clicked.emit(check)
	assert(not g.current and p.list.item_count == 1)
	p.tabs[3].pressed.emit()
	assert(not p.list.item_count)
	p.tabs[4].pressed.emit()
	assert(p.results.size() == 5)
	book.hide()
	assert(Records.fingerprint(w) == stamp and JSON.stringify(w.journal.pages) == before)
	print("ARCHIVE UI PASS")
	quit()
