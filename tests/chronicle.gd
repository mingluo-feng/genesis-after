extends SceneTree

const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")
const Hist = preload("res://game/history/historians.gd")
var screen


func _initialize():
	call_deferred("_run")


func _shot(name):
	await process_frame
	await process_frame
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(name+".png")
		var error = root.get_texture().get_image().save_png(path)
		assert(error == OK)


func _run():
	var w = Sim.new()
	w.start_history_demo()
	assert(w.history.size() == 1 and w.journal.pages.size() == 1)
	for i in 60:
		w.step()
	var pages = w.journal.pages
	var before = JSON.stringify(pages)
	var stamp = Records.fingerprint(w)
	assert(_verify(w))
	assert(_check_eras(w))
	assert(_check_opinions(w))
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.journal.pages == pages)
	assert(_branch(w))
	assert(_intervals())
	var a = C.volume(pages,"leviathan",0,60)
	var b = C.volume(pages,"niciyuan",0,60)
	assert(a.zero == 4 and b.discoveries.size() == 2)
	var famine_round = a.hunger[0].start
	var tech_round = b.discoveries[0].round
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		_export(w,args[args.find("--capture")+1],famine_round,tech_round)
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._history_demo()
	assert(screen.sim.journal.pages == pages and screen.book.visible and screen.book.chosen == 4)
	screen.book.hide()
	screen._install(w)
	screen._scrub(41)
	screen._select("tuomatou")
	screen._open_book()
	var book = screen.book
	assert(book.body.visible and not book.reports.visible and book.cutoff == 41)
	await _shot("overview")
	book.next_chapter.pressed.emit()
	assert(book.chapters.get_selected_items()[0] == 1)
	book.show_era(3)
	await _shot("port")
	var chapter = book.chapters.get_selected_items()[0]
	book.report_tab.pressed.emit()
	assert(book.reports.visible and book.chosen == 3 and book.years.item_count == 42)
	await _shot("port-report")
	var normal = book.report.get_parsed_text()
	var prior_ref = book.active_ref
	book.draft_button.pressed.emit()
	assert(book.reading_draft and book.chosen == 3 and book.active_ref == prior_ref)
	assert(book.report.get_parsed_text().contains(C.annual(w.journal.pages,"tuomatou",3,true).text))
	await _shot("port-report-base")
	book.history_tab.pressed.emit()
	var span = book.spans[chapter]
	assert(book.source_volume.text == C.volume(w.journal.pages,"tuomatou",span[0],span[1],book.voice,true).text)
	book.source_button.pressed.emit()
	assert(book.reading_sources and "第1段" in book.source_notes.get_parsed_text())
	book.source_button.pressed.emit()
	await _shot("port-base")
	book.draft_button.pressed.emit()
	book.report_tab.pressed.emit()
	assert(book.report.get_parsed_text() == normal and book.chosen == 3)
	book.country.show_popup()
	await _shot("country-menu")
	var menu = book.country.get_popup()
	assert(menu.visible and menu.item_count == w.order.size())
	assert(menu.size.x <= book.country.size.x and menu.size.y <= book.country.size.y * menu.item_count)
	menu.hide()
	book.history_tab.pressed.emit()
	assert(book.chapters.get_selected_items()[0] == chapter and screen.past == 41)
	book.hide()
	screen._scrub(-1)
	screen._select("niciyuan")
	screen._open_book()
	assert(book.visible and book.cutoff == 60 and book.years.item_count == 61)
	book.country.item_selected.emit(w.order.find("mingmingming"))
	assert("名名名" in book.chapter_heading.text and "末次点名" in book.narrative.get_parsed_text())
	assert(book.source_volume.pen == "名名名 · 颜文字")
	assert(book.chapters.item_count == book.spans.size() and book.spans.size() == book.eras.size()+1)
	await _shot("named")
	book.country.item_selected.emit(w.order.find("leviathan"))
	assert("十八年" in book.narrative.get_parsed_text() and "〔" not in book.narrative.get_parsed_text())
	book.source_button.pressed.emit()
	assert("〔22.06〕" in book.source_notes.get_parsed_text() and "牛牛冲族" in book.source_notes.get_parsed_text())
	book.source_notes.meta_clicked.emit("22.06")
	assert(book.cid == "chong" and book.chosen == 22 and book.active_ref == "22.06")
	book.history_tab.pressed.emit()
	book.country.item_selected.emit(w.order.find("niciyuan"))
	book.show_era(tech_round)
	book.years.ensure_current_is_visible()
	assert(book.chosen == tech_round and book.report.get_parsed_text().contains("农业改良"))
	await _shot("chronicle")
	assert(tech_round == 23 and book.chapter_dates.text.contains("开帖二十四年") and book.narrative.get_parsed_text().contains("楼主"))
	var clean = book.narrative.get_parsed_text()
	assert("楼主回复" in clean and "第25年" in clean and "我把原话贴上来" not in clean)
	assert("〔" not in clean and "分篇依据" not in clean and "\n\n" not in clean)
	assert(book.narrative.visible and not book.source_notes.visible)
	book.source_button.pressed.emit()
	assert(book.source_notes.visible and not book.narrative.visible)
	assert("〔23.17〕" in book.source_notes.get_parsed_text() and "〔24.15〕" in book.source_notes.get_parsed_text())
	await _shot("chapter-sources")
	book.back()
	assert(book.narrative.visible and book.narrative.get_parsed_text() == clean)
	assert(book.body.visible and not book.reports.visible)
	book.read_year.pressed.emit()
	assert(book.reports.visible and not book.body.visible and book.chosen == 23)
	await _shot("year-report")
	assert(book.report.get_parsed_text().contains("〔23.17〕"))
	assert(book.chosen == tech_round and book.reports.visible)
	book.report.meta_clicked.emit("7.06")
	assert(book.chosen == 7 and book.report.get_parsed_text().contains("〔7.06〕"))
	book.history_tab.pressed.emit()
	assert(book.chapter_dates.text.contains("开帖二十四年"))
	book.source_button.pressed.emit()
	book.source_notes.meta_clicked.emit(C.ref_no(b.discoveries[0]))
	assert(not book.reading_sources and book.active_ref == "23.17")
	assert(book.chosen == tech_round)
	book.country.select(1)
	book.country.item_selected.emit(1)
	assert(book.chosen == tech_round and book.cutoff == 60)
	book.show_era(famine_round)
	assert(book.chapter_dates.text.contains("立约五年"))
	assert(book.chosen == famine_round and book.report.get_parsed_text().contains("饥荒"))
	assert(book.years.item_count == 61 and book.narrative.get_parsed_text().contains("此后 56 年"))
	await _shot("famine")
	assert(book.report.get_parsed_text().contains("〔4.14〕"))
	book.country.item_selected.emit(w.order.find("chong"))
	book.show_round(1,"1.11")
	assert(book.report.get_parsed_text().contains("〔1.12〕"))
	assert(book.reports.visible and book.chosen == 1 and book.active_ref == "1.11" and book.report.get_parsed_text().contains("〔1.11〕"))
	await _shot("expansion-report")
	book.country.item_selected.emit(w.order.find("leviathan"))
	book.show_era(famine_round)
	book.show_round(27)
	assert(book.chosen == 27 and book.years.item_count == 61)
	book.show_era(famine_round)
	book.report_tab.pressed.emit()
	book.report.meta_clicked.emit("2.05")
	assert(book.chosen == 2 and book.report.get_parsed_text().contains("100／0／0"))
	book.history_tab.pressed.emit()
	book.source_button.pressed.emit()
	assert(a.hunger[0].source in book.source_notes.get_parsed_text())
	book.source_notes.meta_clicked.emit(a.hunger[0].source)
	assert(book.chosen == famine_round)
	book.jump.pressed.emit()
	assert(not book.visible and screen.focus == "leviathan" and screen.past == famine_round)
	assert(screen.local_news and screen.article.get_parsed_text().contains("饥荒"))
	await _shot("source")
	screen.article.meta_clicked.emit("2.05")
	assert(book.visible and book.chosen == 2 and book.cutoff == 4)
	assert(book.report.get_parsed_text().contains("〔2.05〕"))
	await _shot("citation")
	book.back()
	assert(book.body.visible)
	book.back()
	assert(not book.visible and screen.past == 4 and screen.focus == "leviathan")
	screen._scrub(0)
	screen._open_book()
	assert(book.cutoff == 0 and book.years.item_count == 1 and book.chapters.item_count == 1)
	assert(not book.narrative.get_parsed_text().contains("饥荒"))
	assert(not book.reading_sources and book.source_notes.get_parsed_text().is_empty())
	book.source_button.pressed.emit()
	assert("〔0.02〕" in book.source_notes.get_parsed_text() and "〔4.14〕" not in book.source_notes.get_parsed_text())
	book.source_button.pressed.emit()
	assert(not book.report.get_parsed_text().contains("饥荒"))
	book.hide()
	assert(Records.fingerprint(w) == stamp and JSON.stringify(pages) == before)
	screen._scrub(-1)
	screen._open_book()
	assert(not book.jump.disabled and book.cutoff == 60 and w.journal.pages.size() == 61)
	book.hide()
	screen._select("mingmingming")
	screen.book_button.pressed.emit()
	await process_frame
	var dock = screen.game_view.dock
	var reader = dock.reader
	assert(reader.visible and reader.selector.item_count == book.eras.size()+1)
	reader.selector.item_selected.emit(0)
	assert("末次点名" in reader.narrative.get_parsed_text() and reader.narrative.get_parsed_text()==book.narrative.get_parsed_text())
	await _shot("national-sidebar")
	dock.expand.pressed.emit()
	assert(book.visible and reader.heading.text == book.title.text)
	book.shrink.pressed.emit()
	assert(reader.visible and reader.selector.selected == 0)
	screen._scrub(0)
	assert(reader.selector.item_count == 1 and book.chapters.item_count == 1)
	screen._scrub(-1)
	assert(reader.selector.item_count == book.eras.size()+1)
	dock.collapse.pressed.emit()
	assert(Records.fingerprint(w) == stamp and JSON.stringify(pages) == before)
	print("SAMPLE famine ",famine_round," tech ",tech_round," branch ",w.journal.world)
	print("CHRONICLE PASS")
	quit()


func _check_opinions(w):
	var count = 0
	for page in w.journal.pages:
		for k in w.order:
			for item in Hist.subjects(page[k]):
				count += 1
				assert(item.event in page[k] and Hist.facts(item).contains(C.ref_no(item.event)))
				if item.prior:
					assert(item.prior in page[k] and item.prior.seq < item.event.seq)
					assert(item.prior.data.region == item.event.data.region)
				var values = {}
				var readings = {}
				for author in w.order:
					var note = Hist.read_as(item,w.reports[author].annals)
					assert(not note.text.contains("{") and note.value != "未设立场")
					values[note.value] = true
					readings[note.text] = true
				assert(values.size() == 5 and readings.size() == 5)
	var expansion = _subject(w,"chong",1,"costly")
	assert(C.ref_no(expansion.prior) == "1.11" and C.ref_no(expansion.event) == "1.12")
	assert(expansion.fields.lost == 1 and expansion.fields.sent == 1 and expansion.fields.cost == "2")
	var simple = Hist.subjects([expansion.event])[0]
	assert(simple.tag == "gain" and simple.prior == null)
	var other = expansion.prior.duplicate(true)
	other.data.region = "无名谷"
	assert(Hist.subjects([other,expansion.event]).back().tag == "gain")
	assert(Hist.read_as(simple,{}).value == "未设立场")
	for k in w.order:
		var voice = w.reports[k].annals
		assert(Hist.read_as(simple,voice).verdict != Hist.read_as(expansion,voice).verdict)
	print("HISTORIANS ",count," subjects, ",count*w.order.size()," readings")
	return true


func _subject(w,k,n,tag):
	for item in Hist.subjects(w.journal.pages[n][k]):
		if item.tag == tag: return item
	assert(false,"Missing sample event "+tag)
	return null


func _check_eras(w):
	var pages = w.journal.pages
	var calendars = {}
	assert(C.year(1) == "元年" and C.year(10) == "十年" and C.year(21) == "二十一年")
	assert(C.year(101) == "一百零一年" and C.year(1001) == "一千零一年")
	for k in w.order:
		var voice = w.reports[k].annals
		calendars[voice.calendar] = true
		for n in pages.size():
			var all = C.chapters(pages,k,n,voice)
			assert(all == C.chapters(pages.slice(0,n+1),k,n,voice))
			var next = 0
			for era in all:
				assert(era.start == next and era.stop >= era.start and era.confirmed <= n)
				assert(era.anchor in pages[era.start][k])
				next = era.stop+1
			assert(next == n+1)
			var report = C.report(w,k,n)
			assert(not report.contains("轮") and report.contains(C.date(n,C.national_voice(w,k,n))))
		var book = C.volume(pages,k,0,60,voice)
		assert(not book.text.contains("轮"))
	assert(calendars.size() == w.order.size())
	var a = C.chapters(pages,"leviathan",60)
	assert(a.map(func(e): return e.start) == [0,2,4] and a.back().kind == "zero")
	var b = C.chapters(pages,"niciyuan",60)
	assert(b.any(func(e): return e.kind == "discovery" and e.start == 23))
	assert(not C.chapters(pages,"niciyuan",22).any(func(e): return e.kind == "discovery"))
	assert(not C.chapters(pages,"tuomatou",22).any(func(e): return e.kind == "terrain"))
	assert(C.chapters(pages,"tuomatou",23).any(func(e): return e.start == 19 and e.confirmed == 23))
	var fork = Records.branch(w,5)
	fork.step()
	assert(fork.journal.pages[6].tuomatou[0].branch != pages[6].tuomatou[0].branch)
	assert(C.report(fork,"tuomatou",6) == C.report(w,"tuomatou",6))
	return true


func _verify(w):
	var ids = {}
	var pages = w.journal.pages
	assert(pages.size() == 61)
	for n in pages.size():
		var count = 0
		var seq = {}
		for cid in w.order:
			var entries = pages[n][cid]
			var end = w.history[n].nations[cid]
			var settlements = 0
			for e in entries:
				assert(e.round == n and e.country == cid and e.civilization == w.races[cid].id)
				assert(e.world == w.journal.world and not ids.has(e.id) and not seq.has(e.seq))
				assert(not C.describe(e).is_empty())
				if e.kind in ["founded","explore","expand"]:
					assert(w.geography.index.has(e.data.region) and w.land[e.data.region] == e.data.terrain)
				if e.source != "":
					assert(ids.has(e.source) and ids[e.source].country == cid)
				ids[e.id] = e
				seq[e.seq] = true
				count += 1
				if e.kind == "settlement":
					settlements += 1
					for key in ["pop","food","ore","research","level"]:
						assert(e.data.after[key] == end[key])
					assert(e.data.land == end.land.size() and e.data.shares == end.shares)
				if e.kind == "effective":
					assert(ids[e.source].kind == "discovery" and ids[e.source].round == n-1)
			assert(settlements == int(n > 0))
			var v = C.volume(pages,cid,0,n)
			assert(v.opening.after.pop + v.born - v.famine - v.scouting - v.settlers == end.pop)
			assert(v.gains-v.retreats+1 == end.land.size() and v.famine == end.deaths)
		assert(seq.has(count))
	print("SAMPLE ",ids.size()," events, 300 settlements")
	return true


func _branch(w):
	var fork = Records.branch(w,12)
	assert(fork and fork.journal.pages == w.journal.pages.slice(0,13))
	assert(fork.journal.line != w.journal.line)
	var pending = Records.restore(Records.store(fork))
	assert(pending and pending.journal.pending == fork.journal.pending)
	assert(pending.journal.pages == fork.journal.pages and pending.journal.pages.size() == 13)
	fork.step()
	pending.step()
	assert(fork.journal.pages == pending.journal.pages)
	assert(fork.journal.pages[13].chong.all(func(e): return e.actor in ["ai","system"]))
	fork.step()
	assert(fork.history == w.history.slice(0,15))
	var second = Records.branch(fork,13)
	assert(second and second.journal.pages == fork.journal.pages.slice(0,14))
	second.step()
	var loaded = Records.restore(Records.store(second))
	assert(loaded and loaded.journal.pages == second.journal.pages and loaded.journal.branches == second.journal.branches)
	assert(second.journal.pages[14].chong[0].branch != fork.journal.pages[14].chong[0].branch)
	assert(w.journal.pages.size() == 61)
	return true


func _intervals():
	# 单独构造持续缺粮和再次发生的区间，不混入样本世界。
	var w = Sim.new()
	# 此样本直接改写全国总数，沿用史书示例的全国结算规则。
	w.cfg.rules_version = Sim.LEGACY
	w.start("interval-test")
	var k = w.order[0]
	w.nations[k].shares = [0,0,100]
	for n in 4:
		var c = w.nations[k]
		c.pop = 3
		c.food = 4 if n == 2 else 0
		w._settle(c)
		w.turn += 1
		w._record()
	var spans = C.volume(w.journal.pages,k,0,4).hunger
	assert(spans.size() == 2 and spans[0].start == 1 and spans[0].end == 2 and spans[1].start == 4)
	var hunger = _subject(w,k,1,"hunger")
	for author in w.order:
		var note = Hist.read_as(hunger,w.reports[author].annals)
		assert(note.value != "未设立场" and not note.text.contains("{"))
	return true


func _export(w,out,hunger_round,tech):
	var pages = w.journal.pages
	var raw = FileAccess.open(out.path_join("events.jsonl"),FileAccess.WRITE)
	var file = FileAccess.open(out.path_join("sample.md"),FileAccess.WRITE)
	assert(file and raw)
	var count = 0
	for page in pages:
		var events = []
		for cid in w.order:
			events.append_array(page[cid])
		events.sort_custom(func(x,y): return x.seq < y.seq)
		for e in events:
			raw.store_line(JSON.stringify(e))
			count += 1
	raw.close()
	file.store_line("# 五国六十年史 · 同一世界的五种纪年\n")
	file.store_line("种子 `%s`，规则 `%s`，五国全程自主行动。建国六十年共 %d 条记录，包含 300 次国家结算。地图按默认海平面和山势生成 %d 个地区。本例展示各国的不同转折，不代表平均表现。\n" % [w.master,w.cfg.rules_version,count,w.capacity])
	file.store_line("## 同一世界，五条轨迹\n")
	file.store_line("| 国家 | 人口 | 领地（区） | 新生 | 扩张外派 | 探索损失 | 饥荒减员 | 农业改良 |")
	file.store_line("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
	for cid in w.order:
		var v = C.volume(pages,cid,0,60)
		file.store_line("| %s | %d → %d | 1 → %d | %d | %d | %d | %d | %d 级 |" % [
			w.races[cid].name,v.opening.after.pop,v.closing.after.pop,v.closing.land,v.born,v.settlers,v.scouting,v.famine,v.closing.after.level])
	file.store_line("\n〔年份.序号〕对应本世界的原始事件。箭头指向相关决策或结算。扩张外派会扣除国家人口，单独列账。\n")
	file.store_line("## 五族评史\n")
	file.store_line("以下是用五种价值观试写的史论。每组共用上方的史料，评语不代表当事国曾听闻或回应。\n")
	for item in [_subject(w,"chong",1,"costly"),_subject(w,"tuomatou",3,"gain"),_subject(w,"leviathan",hunger_round,"last"),_subject(w,"niciyuan",tech,"discovery")]:
		var e = item.event
		file.store_line("### %s · %s · %s\n" % [C.date(e.round),w.races[e.country].name,item.title])
		file.store_line("> "+Hist.facts(item).replace("\n","\n>\n> ")+"\n")
		for author in w.order:
			var note = Hist.read_as(item,w.reports[author].annals)
			file.store_line("- **%s · %s**　「%s」%s" % [w.races[author].name,note.value,note.verdict,note.text])
		file.store_line("")
	file.store_line("## 各国分期与战报\n")
	file.store_line("各国同时立国，史家按本国事件另分篇章。年号与卷名取自各文明包，文风不会改变历史记录。连续扩张、研究中断等趋势需积累五次证据后才回溯起点。下列卷名标示开篇的转折，期间仍可能出现别的变化。\n")
	for cid in w.order:
		var voice = w.reports[cid].annals
		var eras = C.chapters(pages,cid,60,voice)
		file.store_line("## %s · %s纪年\n" % [w.races[cid].name,voice.calendar])
		file.store_line("| 年代 | 篇章 | 开篇依据 |")
		file.store_line("| --- | --- | --- |")
		for era in eras:
			file.store_line("| %s | %s | %s |" % [C.era_dates(era,voice),era.title,C.turning_point(era)])
		file.store_line("")
		file.store_line(C.volume(pages,cid,0,60,voice).text+"\n")
		var n = eras.back().start
		if cid == "niciyuan": n = tech
		if cid == "leviathan": n = hunger_round
		file.store_line("**%s的战报摘录**\n" % C.date(n,voice))
		file.store_line(C.report(w,cid,n).replace("\n","\n\n")+"\n")
	file.store_line("## 同年对读 · "+C.date(tech)+"\n")
	for cid in w.order:
		var voice = w.reports[cid].annals
		file.store_line("- **"+w.races[cid].name+" · "+C.date(tech,voice)+"**　"+C.headline(pages,cid,tech))
	file.store_line("\n[推演脚本](../tests/chronicle.gd)可重建这份国史、战报与原始事件表。")
	file.close()
