extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const R = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
const Links = preload("res://game/history/history_links.gd")
const Archive = preload("res://game/history/history_archive.gd")
const Branch = preload("res://game/history/branch_history.gd")
const Scene = preload("res://world.tscn")


func _initialize():
	call_deferred("_run")


# 用可回放的手操输入制造断粮，不修改人口和领土。
func _starve(w):
	var cid = w.order.front()
	for i in 100:
		assert(w.take(cid))
		if w.nations[cid].shares != [0,0,100]: assert(w.hand.act(w,["shares",[0,0,100]]))
		w.hand.finish(w)
		if not w.nations[cid].pop: return w.turn-1
	return -1


func _resettled():
	var w = Sim.new()
	w.cfg.rules_version = "evolution-7" # 固定旧局故都易主，验证兼容
	w.use_history_demo_stats()
	w.start("t152")
	var cid = "tuomatou"
	var site = w.capital_site(cid)
	for i in 30: w.step()
	var n = w.nations[cid].fell
	var e = w.journal.pages[n][cid].back()
	assert(not w.history[n].owners.has(site) and w.owners.has(site) and w.owners[site] != cid)
	var graph = Links.new().build(w.journal.pages,30)
	var archive = Archive.new().build(graph,w.races,w.land)
	var local = archive.gazetteer(site)
	assert(e.id in local.ids and graph.entries[local.claim].country == w.owners[site])
	assert(graph.links(local.claim,true).any(func(link): return link.rule == "resettled" and link.from == e.id))
	assert(archive.periods[1].chapter.paragraphs.any(func(p): return p.topic == "fall"))
	return true


func _run():
	assert(_resettled())
	var w = Sim.new()
	w.start("云海")
	var cid = w.order.front()
	var capital = w.capital_site(cid)
	var n = _starve(w)
	assert(n > 0 and w.nations[cid].fell == n)
	var pages = w.journal.pages
	var e = pages[n][cid].back()
	assert(e.kind == "fall" and e.data.region == capital and e.data.regions == [capital])
	assert(w.history[n-1].owners[capital] == cid and not w.owners.has(capital))
	assert(not w.nations[cid].land and not w.take(cid))
	var before = w.nations[cid].duplicate(true)
	var graph = Links.new().build(pages,n)
	assert(graph.links(e.id,true,["cause"]).front().from == e.source)
	assert(Archive.new().build(graph,w.races,w.land).gazetteer(capital).vacated == e.id)
	assert(C.point(pages,cid,n).land == 0 and C.point(pages,cid,n-1).land == 1)
	assert("灭亡" in C.report(w,cid,n) and "灭亡" not in C.report(w,cid,n-1))
	assert("缺粮" in C.headline(pages,cid,n-1) and capital in C.report(w,cid,n-1,true))
	for i in 20: w.step()
	assert(before == w.nations[cid] and not pages.back()[cid])
	assert(C.chapters(pages,cid,n+20).back().stop == n)
	var v = C.volume(pages,cid,0,n+20)
	assert(v.stop == n and v.closing.land == 0 and v.released == 1 and "灭亡" in v.text)
	assert("灭亡" in C.report(w,cid,n+20))
	var slot = R.store(w)
	assert(R.valid_preview(R.read_slot(slot)))
	var restored = R.restore(slot)
	assert(restored and restored.history == w.history and restored.journal.pages == pages)
	var fork = R.branch(w,n+1)
	assert(fork and not fork.take(cid))
	fork.step()
	var compare = Branch.new()
	assert(compare.build(w,fork,n+2) and compare.common == n+1)
	assert(compare.countries[cid].years.back().ends[0].land == 0)
	assert(R.branch(w,n-1).take(cid))
	var old = Sim.new()
	old.cfg.rules_version = Sim.FRONTIER
	old.use_history_demo_stats()
	old.start("云海")
	var previous = Sim.new()
	previous.cfg.rules_version = "evolution-7"
	previous.use_history_demo_stats()
	previous.start("云海")
	var previous_fall = _starve(previous)
	assert(previous_fall > 0 and _starve(old) == previous_fall)
	old.step()
	assert(old.owners[old.capital_site(cid)] == cid and old.journal.pages.back()[cid])
	assert(R.store(old).is_empty())
	var alone = Sim.new(false)
	assert(alone.configure_templates([cid]))
	alone.start("云海")
	assert(_starve(alone) > 0 and not alone.owners)
	var stamp = R.fingerprint(alone)
	alone.step()
	assert(stamp == R.fingerprint(alone) and R.restore(R.store(alone)))
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(restored)
	screen._select(cid)
	screen.game_view._locate_capital()
	assert(screen.selected == capital and "故都" in screen._region_note(capital))
	assert("灭国" in screen.counts.text and screen.take_entry.disabled)
	assert(screen.map.chart.world.index[capital] not in screen.map.chart.capital_ids)
	screen._show_news(true)
	assert("灭亡" in screen.article.get_parsed_text())
	screen._open_book()
	var book = screen.book
	book.show_round(n+20)
	assert(book.chosen == n and book.years.item_count == n+1)
	book.show_round(n,C.ref_no(e))
	assert(book.report_actions.check.visible)
	book.report_actions.check.pressed.emit()
	assert(book.field_details.visible and capital in book.field_details.details.get_parsed_text())
	book.field_details.hide()
	book.hide()
	screen._scrub(n-1)
	assert(not screen.take_entry.disabled and "故都" not in screen._region_note(capital))
	screen._scrub(n)
	screen._country_clicked(cid)
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(args[args.find("--capture")+1]) == OK)
	screen._install(alone)
	assert(screen.play.disabled and screen.advance.disabled)
	print("FALL PASS year=",n," capital=",capital)
	quit()
