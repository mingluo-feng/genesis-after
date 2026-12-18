extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Links = preload("res://game/history/history_links.gd")
const Materials = preload("res://game/narrative/narrative_material.gd")
const Memory = preload("res://game/narrative/narrative_memory.gd")
const Writer = preload("res://game/history/annual_report.gd")
const Ledger = preload("res://game/history/event_evidence.gd")
const C = preload("res://game/history/chronicle.gd")
var examples = ["# 典故试读","","固定样本 `industry-0`。题名和措辞由阅读视角给出。每行列出旧事和重提时的关键证据。跨国材料单列，未写进已无人口国家的战报。","",
	"| 记年 | 视角 | 题名 | 典故 | 关键编号 |","| --- | --- | --- | --- | --- |"]


func _memory(w,cid,n,key,expand=false):
	var choices = C.memories(w.journal.pages,cid,n,n,cid,expand)
	for row in choices:
		if row.key == key: return row
	assert(false,str([cid,n,key,choices]))
	return {}


func _audit(w):
	var pages = w.journal.pages
	var graph = Links.new().build(pages,60)
	var count = 0
	var shown = 0
	var names = {}
	var seen = {}
	for cid in w.order:
		var reader = w.races[cid].id
		var short_rows = C.memories(pages,cid,0,60,reader)
		var long_rows = C.memories(pages,cid,0,60,reader,true)
		assert(short_rows.size() > 0 and short_rows.size() == long_rows.size())
		for i in short_rows.size():
			var r = short_rows[i]
			var all = long_rows[i]
			assert(r.start < r.year and r.country == cid and all.id == r.id)
			assert(r.sources.has(r.origin) and r.sources.back() == r.anchor)
			assert(r.citations.has(r.origin) and r.citations.all(func(id): return id in r.sources and graph.entries[id].round < r.year))
			assert(r.sources.all(func(id): return id in all.sources))
			assert(not (r.name+r.text).contains("{") and not (r.name+r.text).contains("}"))
			if names.has(r.id): assert(names[r.id] == r.name)
			names[r.id] = r.name
			var prior = null
			for id in all.sources:
				var e = graph.entries[id]
				assert(e.round <= r.year and (r.world or e.country == cid))
				if prior: assert(prior.round < e.round or (prior.round == e.round and prior.seq < e.seq))
				prior = e
			assert(prior.id == r.anchor and prior.round == r.year and prior.country == r.actor)
			assert(graph.entries[r.origin].round == r.start)
			assert(r.world == (r.country != r.actor))
			count += 1
	for n in range(1,61):
		for cid in w.order:
			var lead = C.annual(pages,cid,n)
			var report = C.report(w,cid,n)
			var m = lead.memory
			if not m:
				assert(not report.contains("典出〔"))
				continue
			assert(m.country == cid and not m.world and m.year == n)
			assert(report.count("典故　「"+m.name+"」") == 1 and report.contains(m.text))
			assert(C.headline(pages,cid,n).contains(m.name))
			var line = "典出"
			for id in m.citations:
				line += "〔"+C.ref_no(graph.entries[id])+"〕"
			assert(report.contains(line) and report.count("典出") == 1)
			assert(seen.get([cid,m.key],-1) < n-1)
			seen[[cid,m.key]] = n
			shown += 1
			var refs = m.sources.map(func(id): return "〔"+C.ref_no(graph.entries[id])+"〕")
			examples.append("| %s | %s | %s | %s | %s |" % [C.date(n),w.races[cid].name,m.name,m.text,"".join(refs)])
	var cross = _memory(w,"leviathan",22,"revisit")
	examples.append_array(["","## 通史候选","","「"+cross.name+"」"+cross.text,"",
		"证据　"+"".join(cross.sources.map(func(id): return "〔"+C.ref_no(graph.entries[id])+"〕"))])
	print("MEMORIES ",count," mentions, ",names.size()," names, ",shown," in annual reports")
	return count > shown and shown >= 10


func _sample(w):
	var pages = w.journal.pages
	var r = _memory(w,"tuomatou",3,"return")
	assert(r.text.contains("两次") and r.name == "灵关悬账")
	assert(r.citations == [w.journal.world+"/1/3"])
	assert(not C.report(w,"tuomatou",1).contains(r.name))
	var map = _memory(w,"tuomatou",27,"alternative")
	assert(map.name == "落野的旧海图" and map.start == 10 and map.text.contains("鹤泽") and map.text.contains("十七年"))
	assert(C.report(w,"tuomatou",27).contains("典出〔10.02〕〔10.03〕"))
	assert(C.memories(pages,"tuomatou",1,26,"tuomatou").all(func(row): return row.id != map.id))
	var first = _memory(w,"niciyuan",24,"apply")
	var next = _memory(w,"niciyuan",48,"sequel")
	assert(next.id == first.id and next.name == first.name and next.start == 23)
	assert(C.report(w,"niciyuan",48).contains("典出〔23.17〕〔24.15〕"))
	assert(_memory(w,"niciyuan",49,"apply").id != next.id)
	assert(_memory(w,"chong",30,"surpass").start == 1)
	assert(_memory(w,"chong",30,"surpass",true).sources.size() == 33)
	assert(C.report(w,"chong",30).contains("典出〔1.11〕〔1.12〕"))
	var same = C.memories(pages,"chong",2,2,"chong")
	var other = C.memories(pages,"chong",2,2,"mingmingming")
	assert(same.size() == 2 and same[0].name != other[0].name and same[0].sources == other[0].sources)
	var book = Materials.new().build(Links.new().build(pages,60))
	var pool = Memory.new().build(book)
	assert(pool.recall("chong",2,"chong").key == "scar")
	assert(pool.recall("chong",2,"mingmingming").key == "return")
	var cross = _memory(w,"leviathan",22,"revisit",true)
	assert(cross.world and cross.actor == "chong" and cross.name == "雨林的两张海图")
	assert(cross.sources.size() >= 21 and cross.sources.has(w.journal.world+"/1/7"))
	assert(cross.sources.has(w.journal.world+"/4/14") and cross.anchor == w.journal.world+"/22/6")
	assert(C.annual(pages,"leviathan",22).memory.is_empty())
	var early = _memory(w,"mingmingming",7,"recover")
	for n in [15,30,55]:
		var later = _memory(w,"mingmingming",n,"remember")
		assert(later.name == early.name and early.id == later.id and later.start == 5)
	assert(_memory(w,"mingmingming",55,"remember",true).sources.size() == 52)
	return true


func _replay(w):
	var pages = w.journal.pages
	var saved = Records.restore(Records.store(w))
	var rows = C.memories(pages,"",0,60,"neutral",true)
	assert(rows == C.memories(saved.journal.pages,"",0,60,"neutral",true))
	var writer = Writer.new()
	for n in [60,55,48,30,27,24,22,21,4,1,0]:
		var want = rows.filter(func(row): return row.year <= n)
		# 缓存中已有后年内容，传入共享封页的短卷仍只能看到实际卷末。
		assert(writer.memories(pages.slice(0,n+1),"",0,60,"neutral",true) == want)
		assert(Writer.new().memories(pages,"",0,n,"neutral",true) == want)
	var fork = Records.branch(w,21,"0123456789abcdef")
	for i in 39: fork.step()
	var graph = Links.new().build(fork.journal.pages,60)
	var changed = C.memories(fork.journal.pages,"",0,60,"neutral",true)
	assert(changed.filter(func(r): return r.year <= 21) == rows.filter(func(r): return r.year <= 21))
	var later = changed.filter(func(r): return r.year > 21)
	assert(later)
	for row in later:
		assert(row.anchor.begins_with(fork.journal.line+"/"))
		for id in row.sources:
			var e = graph.entries[id]
			assert(e.round <= 21 or e.branch == fork.journal.line)
	assert(changed == C.memories(Records.restore(Records.store(fork)).journal.pages,"",0,60,"neutral",true))
	assert(rows == C.memories(pages,"",0,60,"neutral",true))
	return true


func _custom():
	var w = Sim.new()
	w.start("salt")
	var cid = w.order[0]
	var ledger = {"salt":Ledger.account(1,1,{"晒盐":3,"互赠":-3},"海盐")}
	var first = w.journal.custom(cid,"salt.trade","海盐互赠。",ledger)
	w.step()
	w.step()
	var last = w.journal.custom(cid,"salt.trade","又一次互赠。",ledger)
	w.step()
	var book = Materials.new().build(Links.new().build(w.journal.pages,3))
	var pool = Memory.new().build(book)
	var config = JSON.parse_string(FileAccess.get_file_as_string(Memory.PATH))
	assert(pool.select(cid,3,3,cid).all(func(r): return r.key != "custom"))
	config.custom["salt.trade"] = ["旧盐契","隔了{gap}，又有一次互赠。"]
	assert(pool.configure(config) == "")
	var chosen = pool.select(cid,3,3,cid).filter(func(r): return r.key == "custom")
	assert(chosen.size() == 1 and chosen.front().sources == [first,last])
	assert(chosen.front().text == "隔了两年，又有一次互赠。")
	var writer = Writer.new()
	assert(writer.configure_memories(config) == "")
	assert(chosen.front() in writer.memories(w.journal.pages,cid,1,3,cid))
	config.profiles.tuomatou.balance[0] = "{gap}后重提"
	assert(writer.configure_memories(config) != "")
	config.profiles.tuomatou.balance[0] = "{old}的两行账"
	config.custom["salt.trade"] = ["伪证〔1.02〕","{future}"]
	assert(pool.configure(config) != "")
	assert(chosen.front() in pool.select(cid,3,3,cid))
	return true


func _init():
	var w = Sim.new()
	w.start_history_demo()
	for n in 60: w.step()
	var stamp = Records.fingerprint(w)
	var before = JSON.stringify(w.journal.pages)
	assert(_audit(w) and _sample(w) and _replay(w) and _custom())
	assert(Records.fingerprint(w) == stamp and JSON.stringify(w.journal.pages) == before)
	for n in 180: w.step()
	var long_story = _memory(w,"mingmingming",205,"remember",true)
	assert(long_story.text.contains("二百年") and long_story.start == 5 and long_story.sources.size() == 202)
	assert(C.memories(w.journal.pages,"mingmingming",206,240,"mingmingming").is_empty())
	examples.append_array(["","## 同种子长局","","建国二百零五年　「"+long_story.name+"」"+long_story.text,"",
		"从第五年至第二百零五年，逐年展开共 %d 条证据。" % long_story.sources.size()])
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		var out = FileAccess.open(args[args.find("--capture")+1].path_join("memories.md"),FileAccess.WRITE)
		out.store_line("\n".join(examples))
		out.close()
	print("NARRATIVE MEMORY PASS ",long_story.sources.size()," records across 200 years")
	quit()
