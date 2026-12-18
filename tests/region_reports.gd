extends SceneTree

const Scene = preload("res://world.tscn")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
const Voice = preload("res://game/narrative/voice_pack.gd")
const Annals = preload("res://game/narrative/voice_annals.gd")


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(label+".png")
		assert(root.get_texture().get_image().save_png(path) == OK)


func _verify_fields(w):
	assert(Sim.field_verdict(10,10,0,w.rules).reason == "auto_success")
	assert(Sim.field_verdict(6,10,3,w.rules).reason == "guarantee")
	assert(Sim.field_verdict(6,10,2,w.rules).reason == "auto_fail")
	assert(Sim.field_verdict(6,6,3,w.rules).reason == "roll")
	assert(Sim.field_verdict(6,7,0,w.rules).reason == "above_target")
	# 按行动顺序重建归属，避免把年末地图当成行动前的地图。
	var owners = w.history[0].owners.duplicate()
	var draws = 0
	var attempts = {}
	for cid in w.order:
		attempts[cid] = {}
	for n in range(1,w.journal.pages.size()):
		var actions = []
		for cid in w.order:
			for e in w.journal.pages[n][cid]:
				if e.kind in ["explore","expand","retreat","fall"]:
					actions.append(e)
		actions.sort_custom(func(a,b): return a.seq < b.seq)
		for e in actions:
			var d = e.data
			if e.kind == "fall":
				for region in d.regions:
					assert(owners[region] == e.country)
					owners.erase(region)
				continue
			if e.kind == "retreat":
				assert(owners[d.region] == e.country)
				owners.erase(d.region)
				continue
			var check = d.check
			var region = d.region
			assert(w.land[region] == d.terrain and check.owner == owners.get(region,""))
			assert(d.before.moves-d.after.moves == check.cost.ap)
			assert(check.version == w.cfg.rules_version and d.roll >= 1 and d.roll <= check.die)
			assert(check.draw > draws and check.draw <= w.dice)
			draws = check.draw
			assert(d.target == check.base+check.modifier)
			var success = d.target >= check.autoSuccessAt or (d.roll <= d.target and d.roll != check.autoFail)
			if e.kind == "explore":
				var prior = attempts[e.country].get(region,0)
				assert(check.modifier == prior and check.attempt == prior+1)
				attempts[e.country][region] = prior+1
				success = success or check.attempt >= check.exploreGuaranteedAt
				assert(d.before.pop-d.after.pop == (0 if success else check.cost.pop))
				if success:
					if w.geography.independent():
						var p = w.geography.parameters(region)
						for item in ["food","ore","beast"]:
							assert(check.goods.get(item,0)==p[item])
					else: assert(check.goods == w.terrain[d.terrain]["yield"])
					for key in check.goods:
						assert(is_equal_approx(d.after[key]-d.before[key],check.goods[key]*check.multiplier))
			else:
				var expected = []
				var delta = 0
				for other in w.near[region]:
					if owners.has(other):
						var sign = 1 if owners[other] == e.country else -1
						expected.append({"region":other,"country":owners[other],"delta":sign})
						delta += sign
				assert(expected == check.neighbors and delta == check.modifier)
				if w.local_state and success:
					var local = w.history[n-1].tiles[region]
					assert(d.after.food == d.before.food-check.cost.food+local.food)
					assert(d.after.pop == d.before.pop+w.Regional.Growth._population(local))
					assert(check.settlers >= 0 and check.settlers <= 100)
				else:
					assert(is_equal_approx(d.before.food-d.after.food,check.cost.food))
					assert(d.before.pop-d.after.pop == (check.cost.pop if success else 0))
				if success:
					owners[region] = e.country
			assert(success == d.success)
		assert(owners == w.history[n].owners)
	return draws > 0


func _run():
	var live = Sim.new()
	live.start("云海")
	for i in 80: live.step()
	assert(_verify_fields(live))
	var w = Sim.new()
	w.start_history_demo()
	for i in 60:
		w.step()
	assert(_verify_fields(w))
	var before = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w)
	screen._select("chong")
	screen._open_book()
	var book = screen.book
	book.show_round(1)
	var target = book.field_entries["1.12"]
	var region = target.data.region
	assert(target.kind == "expand" and target.data.success)
	var pack = {"schema":2,"name":"地志","lines":{"expand.success":["{region}与{tile}，{place}。"],"annals.frontier":["{place}"]}}
	pack.lines.take = ["旧版句式"]
	assert(Voice.problem(pack) == "")
	assert(Voice.render(pack,"take",{},0).is_empty() and not Voice.events.has("take"))
	var place = region+"（"+target.data.terrain+"）"
	assert(Voice.quote(pack,target) == region+"与"+region+"，"+place+"。")
	var note = Annals.inscription(w.journal.pages,"chong",1,1,pack)
	assert(note.text == place and note.sources.back() == target)
	book.report.meta_clicked.emit("1.12")
	assert(book.report_actions.check.text == "查判定" and book.report_actions.site.visible)
	await _shot("regional-report")
	for ref in ["1.11","1.12"]:
		book.report.meta_clicked.emit("check/"+ref)
		var dialog = book.field_details
		assert(dialog.visible and dialog.result.text.contains(place))
		var detail = dialog.details.get_parsed_text()
		assert(detail.contains("掷出") and detail.contains("行动力"))
		if ref == "1.12":
			assert(detail.contains("共边") and detail.contains("地区数"))
			for item in target.data.check.neighbors:
				assert(detail.contains(item.region))
			await _shot("regional-verdict")
		dialog.hide()
	book.report_actions.site.pressed.emit()
	assert(not book.visible and screen.past == 1 and screen.focus == "chong")
	assert(screen.selected == region and screen.map.selected == region and screen.frame == w.history[1])
	await _shot("regional-site")
	screen._open_book()
	book.show_round(0)
	book.report.meta_clicked.emit("site/1.12")
	assert(book.visible)
	var capital = w.journal.pages[0].chong[0]
	book.report.meta_clicked.emit("site/"+C.ref_no(capital))
	assert(screen.past == 0 and screen.selected == capital.data.region)
	assert(Records.fingerprint(w) == before and JSON.stringify(w.journal.pages) == pages)
	var held = {}
	for page in live.journal.pages:
		for cid in live.order:
			if page[cid] and page[cid].front().kind == "hold":
				held = page[cid].front()
				break
		if held: break
	assert(held)
	before = Records.fingerprint(live)
	screen._install(live)
	screen._scrub(1)
	screen._show_news(false)
	assert("世界人口 %d" % live.history[1].annual.pop_after in screen.article.get_parsed_text())
	await _shot("regional-world")
	screen.article.meta_clicked.emit("tuomatou")
	var mixed = screen.article.get_parsed_text()
	assert("炉边家谱" in mixed and "人类 255" in mixed and "矮人" in mixed and "仇恨之书" not in mixed)
	await _shot("regional-mixed")
	# 按封存收支找到同时有调粮、迁居和自然死亡的年份，各版模拟的年份可能不同。
	var receipt = {}
	for page in live.journal.pages:
		for e in page.chong:
			if e.kind!="settlement": continue
			var x = e.evidence.inputs
			if not x.natural or not x.local.sent: continue
			if x.local.internal or page.chong.any(func(a): return a.kind=="expand" and a.data.success and a.data.check.settlers>0):
				receipt = e
				break
		if receipt: break
	assert(receipt)
	screen._scrub(receipt.round)
	screen._edition(false)
	screen.article.meta_clicked.emit("chong")
	var text = screen.article.get_parsed_text()
	assert("自然死亡" in text and "调粮" in text and "境内迁居" in text)
	await _shot("regional-national")
	screen.article.meta_clicked.emit(C.ref_no(receipt))
	assert(book.active_ref == C.ref_no(receipt) and book.report_actions.check.text == "查收支")
	book.report_actions.check.pressed.emit()
	var evidence = book.field_details.details.get_parsed_text()
	assert("国家技能" in evidence and "牛牛冲天赋" in evidence)
	for route in receipt.evidence.inputs.local.routes:
		assert(live.geography.place_name(route.from)+" → "+live.geography.place_name(route.to) in evidence)
	await _shot("regional-ledger")
	book.field_details.hide()
	book.hide()
	screen._scrub(1)
	screen._select("leviathan")
	screen._open_book()
	book.show_round(1)
	var report = book.report.get_parsed_text()
	assert(report.count("退潮时少了1名同行者")==1 and "潮水退去，少了" not in report)
	assert("联邦海图旁注" in report and "潮痕路记" in report)
	await _shot("species-annual")
	book.hide()
	screen._scrub(3)
	screen._select("leviathan")
	screen._open_book()
	assert("鲛人 · 潮痕路记" in book.narrative.get_parsed_text())
	var volume = book.source_volume
	assert(volume.species_lines.size()==2 and volume.style_sources.size()==2)
	for sentence in volume.species_lines:
		assert(book.narrative.get_parsed_text().count(sentence.text)==1)
		assert(sentence.text in volume.passages[sentence.section].text)
	await _shot("species-history")
	book.draft_button.pressed.emit()
	assert("潮痕路记" not in book.narrative.get_parsed_text())
	book.draft_button.pressed.emit()
	# 从本局实录查找两次落津事件，检查旁注和点击跳转都指向对应事件。
	var scout = live.journal.pages[1].leviathan.filter(func(e): return e.kind=="explore" and e.data.region=="落津" and not e.data.success)
	var claim = live.journal.pages[3].leviathan.filter(func(e): return e.kind=="expand" and e.data.region=="落津" and e.data.success)
	assert(scout.size()==1 and claim.size()==1)
	var tide = volume.species_notes.filter(func(note): return note.trait=="tide_marks")
	assert(tide.size()==1 and tide[0].refs==[scout[0].id,claim[0].id])
	for event in [scout[0],claim[0]]:
		var ref = C.ref_no(event)
		book.source_button.pressed.emit()
		assert("各族年末人口" in book.source_notes.get_parsed_text())
		if event.kind=="explore": await _shot("species-sources")
		assert("潮痕路记" in book.source_notes.get_parsed_text() and "〔"+ref+"〕" in book.source_notes.get_parsed_text())
		book.source_notes.meta_clicked.emit(ref)
		assert(book.active_ref == ref and book.reports.visible)
		assert(book.field_entries[ref].id == event.id)
		book.history_tab.pressed.emit()
	book.hide()
	screen._scrub(-1)
	screen._select(held.country)
	screen._open_book()
	book.show_round(held.round,C.ref_no(held))
	assert(book.report_actions.check.text == "查守土" and book.report_actions.site.visible)
	book.report_actions.check.pressed.emit()
	assert(book.field_details.visible and live.geography.place_name(held.data.region) in book.field_details.details.get_parsed_text())
	await _shot("culture-hold")
	assert(Records.fingerprint(live) == before)
	print("REGION REPORTS PASS")
	quit()
