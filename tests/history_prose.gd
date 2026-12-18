extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")
const Archive = preload("res://game/history/history_archive.gd")
const Links = preload("res://game/history/history_links.gd")
const Records = preload("res://game/history/records.gd")
var notes = ["# 五国国史与世界通史试读","","同一份地区世界 `industry-0` 的六十年封存记录。国史按各国纪年，通史按世界纪年。各国以本国公文体例编写。游戏内在「史书」下点「查阅出处」，可按段查阅原始战报。"]
var book = ["# 五国分篇试读","","固定样本 `industry-0`。以下按游戏中的分篇顺序收录国史正文，另附的题记与边评留在游戏中。"]
var total = 0


func _archive(w,n):
	return Archive.new().build(Links.new().build(w.journal.pages,n),w.races,w.land)


func _verify(rows,graph,first,last,cid=""):
	assert(rows.size() > 0)
	var seen = {}
	var year = -1
	for p in rows:
		assert(not p.text.is_empty() and not p.text.contains("{") and not p.text.contains("}"))
		assert(p.year <= last and p.year >= year,str(rows))
		assert(not seen.has(p.text))
		assert(p.sources and (p.refs or p.get("kind","") == "comment"))
		assert(p.refs.all(func(id): return id in p.sources))
		for id in p.sources:
			var e = graph.entries[id]
			assert(e.round <= last and (cid == "" or e.country == cid or p.get("foreign") == e.id))
		if cid: assert(p.year >= first and p.refs.any(func(id): return graph.entries[id].round >= first))
		seen[p.text] = true
		year = p.year
		total += 1
	return true


func _reading(v):
	assert(v.passages and not v.text.contains("〔") and not v.text.contains("←"))
	assert(v.text == "\n\n".join(v.passages.map(func(p): return p.text)))
	var rows = []
	for passage in v.passages:
		assert(passage.items.size() > 1 or v.paragraphs.size() == 1 or v.stop-v.start >= 15)
		for item in passage.items:
			assert(item.refs.all(func(id): return id in passage.refs))
			assert(item.sources.all(func(id): return id in passage.sources))
			rows.append(item)
	assert(rows.size() == v.paragraphs.size() and rows.all(func(row): return row in v.paragraphs))
	return true


func _national(w,a):
	var pages = w.journal.pages
	var forms = {}
	for cid in w.order:
		var voice = w.reports[cid].annals
		var edition = C.volume(pages,cid,0,60,voice)
		assert(edition.pen and _reading(edition) and _verify(edition.paragraphs,a.graph,0,60,cid))
		# 保留原作者和叙事包预设的文案回归检查。
		var v = C.source_volume(pages,cid,0,60,voice)
		forms[v.form] = true
		assert(_verify(v.paragraphs,a.graph,0,60,cid))
		assert(v.text != C.original_text(v,pages,cid,voice))
		assert(_reading(v))
		assert(v.passages.size() >= 6 and v.text.length() > 320,cid)
		assert(not v.text.contains("{") and not v.text.contains("}"))
		if cid == "leviathan":
			assert(v.passages.back().items.back().foreign == w.journal.world+"/22/6")
			assert("十八年" in v.text and "邻国" not in C.source_volume(pages,cid,0,21,voice).text)
		if cid == "mingmingming":
			assert(v.form == "全体公报" and "全体列阵" in v.text and "「" not in v.text and "五十四年" in v.text)
			assert(v.passages.all(func(p): return "(" in p.text and ")" in p.text))
		if cid == "tuomatou":
			var mine = v.paragraphs.filter(func(p): return p.topic == "mine").front()
			var receipt = a.graph.entries[mine.refs.front()].data
			assert("若只查库底" in mine.text and receipt.before.ore == receipt.after.ore)
			assert(is_equal_approx(receipt.mined,receipt.tools+receipt.study_cost))
			assert(v.paragraphs.any(func(p): return p.topic == "households"))
			assert(v.passages.any(func(p): return "金川" in p.text and "粮仓" in p.text))
		if cid == "chong":
			assert(v.passages.filter(func(p): return w.journal.world+"/1/12" in p.refs).size() == 1)
			assert(v.text.contains("二十九年") and v.text.contains("枫谷"))
		if cid == "niciyuan":
			assert(v.text.count("两个日期") == 1 and v.text.contains("公告格式"))
		notes.append_array(["","## "+w.races[cid].name+"　"+v.title,"",v.text])
		book.append_array(["","## "+w.races[cid].name])
		for era in C.chapters(pages,cid,60,voice):
			var part = C.source_volume(pages,cid,era.start,era.stop,voice)
			assert(_verify(part.paragraphs,a.graph,era.start,era.stop,cid))
			assert(_reading(part))
			if era.kind in ["mine","frontier","terrain","discovery","zero","famine","idle_farm","pause"]:
				assert(part.paragraphs.any(func(p): return era.anchor.id in p.sources),str([cid,era.kind]))
			assert(part.text == C.source_volume(pages.slice(0,era.stop+1),cid,era.start,era.stop,voice).text)
			book.append_array(["","### "+C.period(era.start,era.stop,voice)+"　"+era.title,"",part.text])
	assert(forms.size() == 5)
	var hunger = C.source_volume(pages,"leviathan",4,60)
	assert(hunger.text.contains("此后 56 年") and hunger.text.contains("0.125"))
	var fed = C.source_volume(pages,"mingmingming",0,60,w.reports.mingmingming.annals)
	assert(fed.text.contains("五十六年") and fed.text.contains("发齐") and fed.text.count("饥荒") == 1)
	var before = C.source_volume(pages,"niciyuan",23,23)
	assert(before.text.contains("下一年") and not before.text.contains("用于生产"))
	var used = C.source_volume(pages,"niciyuan",23,24)
	assert(_reading(used) and [w.journal.world+"/23/17",w.journal.world+"/24/15"].all(func(id): return id in used.passages.front().refs))
	var farm = C.source_volume(pages,"leviathan",2,3)
	assert("0.875" in farm.text and "0.125" not in farm.text and farm.passages.front().sources.any(func(id): return a.graph.entries[id].round == 3))
	assert(not C.source_volume(pages,"tuomatou",0,26).text.contains("落野的旧海图"))
	return true


func _world(w,a):
	notes.append_array(["","## 列国通史"])
	var appendix = ["","## 通史出处","","按每卷的叙述顺序列出战报编号。"]
	for part in a.periods:
		var chapter = part.chapter
		assert(_verify(chapter.paragraphs,a.graph,part.first,part.last))
		notes.append_array(["","### "+C.period(part.first,part.last)+"　"+chapter.title])
		var body = []
		var citations = []
		for p in chapter.paragraphs:
			var refs = p.refs.map(func(id): return "〔"+C.ref_no(a.graph.entries[id])+"〕")
			if p.get("kind") == "comment": body.append("\n\n")
			body.append(p.text)
			citations.append("".join(refs))
		notes.append_array(["","".join(body)])
		appendix.append_array(["","**"+C.period(part.first,part.last)+"**　"+"　".join(citations)])
	notes.append_array(appendix)
	var world = a.periods[3].chapter
	assert(world.title.contains("雨林的两张海图"))
	assert(world.paragraphs.map(func(p): return p.topic) == ["legacy","boundary","assist","memory"])
	assert(world.paragraphs[1].refs == [w.journal.world+"/0/2",w.journal.world+"/22/6"])
	assert(world.paragraphs[2].sources == [w.journal.world+"/22/6",w.journal.world+"/23/8"])
	assert(world.paragraphs.back().kind == "comment")
	for n in [0,1,4,9,10,17,21,22,23,27,29,30,48,49,55,59]:
		var cut = _archive(w,n)
		for part in cut.periods:
			assert(_verify(part.chapter.paragraphs,cut.graph,part.first,part.last))
			if part.last == 0 or part.last % 10 == 0:
				assert(part.chapter == a.periods[cut.periods.find(part)].chapter)
		if n == 21: assert(not cut.periods.back().chapter.title.contains("雨林"))
		if n == 22: assert(not cut.periods.back().chapter.paragraphs.any(func(p): return p.topic == "assist"))
	return true


func _replay(w,a):
	var saved = Records.restore(Records.store(w))
	assert(_archive(saved,60).periods == a.periods)
	for cid in w.order:
		assert(C.volume(w.journal.pages,cid,0,60) == C.volume(saved.journal.pages,cid,0,60))
	var fork = Records.branch(w,21,"0123456789abcdef")
	for i in 39: fork.step()
	var forked = _archive(fork,60)
	for i in 3: assert(a.periods[i].chapter == forked.periods[i].chapter)
	for part in forked.periods:
		assert(_verify(part.chapter.paragraphs,forked.graph,part.first,part.last))
	for cid in fork.order:
		var v = C.volume(fork.journal.pages,cid,0,60)
		assert(_verify(v.paragraphs,forked.graph,0,60,cid))
		for p in v.paragraphs:
			for id in p.sources:
				var e = forked.graph.entries[id]
				assert(e.round <= 21 or e.branch == fork.journal.line)
	return true


func _other_worlds():
	for seed in ["云海","山门","盐路"]:
		var w = Sim.new()
		var personal = w.races.chong.duplicate(true)
		personal.id = "user_0123456789abcdef01234567"
		personal.name = "海盐社"
		if seed == "盐路": assert(w.configure({personal.id:personal,"leviathan":w.races.leviathan}))
		elif seed == "山门": assert(w.configure_templates(["niciyuan"]))
		w.start(seed)
		if seed == "盐路":
			var ledger = preload("res://game/history/event_evidence.gd")
			var rows = {"salt":ledger.account(0,3,{"采盐":3},"海盐")}
			assert(w.journal.custom(personal.id,"salt.harvest","滩头采盐。",rows))
		for i in 42: w.step()
		var before = Records.fingerprint(w)
		var a = _archive(w,42)
		for part in a.periods: assert(_verify(part.chapter.paragraphs,a.graph,part.first,part.last))
		for cid in w.order:
			for span in [[0,0],[0,42],[2,5],[9,26],[30,42]]:
				var v = C.volume(w.journal.pages,cid,span[0],span[1])
				assert(_verify(v.paragraphs,a.graph,span[0],span[1],cid))
				assert(v.text == C.volume(w.journal.pages.slice(0,span[1]+1,true),cid,span[0],span[1]).text)
			for n in range(1,43):
				var v = C.volume(w.journal.pages,cid,n,n)
				assert(_verify(v.paragraphs,a.graph,n,n,cid))
			if cid == personal.id:
				var v = C.volume(w.journal.pages,cid,1,1)
				assert(v.form == "纪事" and v.text.contains("滩头采盐") and not v.text.contains("牛牛"))
		assert(before == Records.fingerprint(w))
	return true


func _init():
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var stamp = Records.fingerprint(w)
	var before = JSON.stringify(w.journal.pages)
	var a = _archive(w,60)
	assert(_national(w,a) and _world(w,a) and _replay(w,a) and _other_worlds())
	assert(stamp == Records.fingerprint(w) and before == JSON.stringify(w.journal.pages))
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		var folder = args[args.find("--capture")+1]
		var out = FileAccess.open(folder.path_join("prose.md"),FileAccess.WRITE)
		out.store_line("\n".join(notes))
		out.close()
		out = FileAccess.open(folder.path_join("chapters.md"),FileAccess.WRITE)
		out.store_line("\n".join(book))
		out.close()
	for i in 180: w.step()
	var long_book = _archive(w,240)
	for part in long_book.periods: assert(_verify(part.chapter.paragraphs,long_book.graph,part.first,part.last))
	for cid in w.order:
		assert(_verify(C.volume(w.journal.pages,cid,0,240).paragraphs,long_book.graph,0,240,cid))
	print("HISTORY PROSE PASS ",total," paragraphs audited")
	quit()
