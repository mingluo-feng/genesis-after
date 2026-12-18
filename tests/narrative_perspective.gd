extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Links = preload("res://game/history/history_links.gd")
const Materials = preload("res://game/narrative/narrative_material.gd")
const Views = preload("res://game/narrative/narrative_perspective.gd")
const Ledger = preload("res://game/history/event_evidence.gd")
const C = preload("res://game/history/chronicle.gd")


func _book(w,year):
	return Materials.new().build(Links.new().build(w.journal.pages,year))


func _check_data(v,m):
	var data = JSON.parse_string(FileAccess.get_file_as_string(Views.PATH))
	for item in m.items: assert(data.topics.has(item.topic))
	var old = v.profile("chong")
	for invalid in [null,{},{"schema":2}]:
		assert(v.configure(invalid) != "")
	var broken = data.duplicate(true)
	broken.topics.stores[2] = "missing"
	assert(v.configure(broken) != "")
	assert(v.profile("chong") == old)
	for weight in [-1,101,2.5,"均衡",true]:
		var bad = old.duplicate(true)
		bad.weights.bond = weight
		assert(v.install("chong",bad) != "")
	var copy = v.profile("chong")
	copy.motifs.bond = ["断线","见〔5.13〕"]
	assert(v.install("chong",copy) != "")
	copy = v.profile("chong")
	copy.concepts.erase("food")
	assert(v.install("chong",copy) != "" and old == v.profile("chong"))
	assert(v.profile("user_salt") == v.profile("neutral"))
	assert(v.choose(m,"user_salt") == v.choose(m,"neutral"))
	var pack = v.profile("chong")
	pack.name = "盐民"
	pack.concepts.food = "口食"
	pack.motifs["yield"] = ["盐田","够分几家？"]
	assert(v.install("user_salt",pack) == "")
	var before = v.choose(m,"user_salt","chong",1,1,1).front()
	pack.weights = v.profile("tuomatou").weights
	assert(v.choose(m,"user_salt","chong",1,1,1).front() == before)
	assert(v.install("user_salt",pack) == "")
	var after = v.choose(m,"user_salt","chong",1,1,1).front()
	assert(before.material.topic == "growth" and after.material.topic == "first_harvest")
	assert(after.lens.image == "盐田" and after.lens.term == "口食")
	assert(old == v.profile("chong"))
	var w = Sim.new()
	w.start("salt")
	var rows = {"salt":Ledger.account(1,1,{"晒盐":3,"互赠":-3},"海盐")}
	var id = w.journal.custom(w.order[0],"salt.trade","盐出入相抵。",rows,{}, {},[w.order[1]])
	w.step()
	var salt = _book(w,1)
	data.rules["salt.trade"] = ["盐田互赠",95,"burden","choice",""]
	var mod = Views.new()
	assert(mod.configure(data) == "")
	var pick = mod.choose(salt,"leviathan",w.order[0],1,1,1).front()
	assert(pick.label == "盐田互赠" and pick.material.anchor == id and pick.lens.axis == "burden")
	assert(v.rank(salt,"leviathan").any(func(row): return row.label == "扩展记录"))
	return true


func _compare(v,w,m):
	var expected = {"tuomatou":"first_harvest","leviathan":"scout_loss","chong":"growth",
		"niciyuan":"claim","mingmingming":"costly_claim"}
	var lines = ["# 同读牛牛冲族第一年","","五种读法共用九条候选。提问用于构思史评，不代表当时有人发言。","",
		"| 视角 | 首选 | 关键记录 | 着眼点 | 用词 | 意象 | 提问 |","| --- | --- | --- | --- | --- | --- | --- |"]
	assert(m.select("chong",1,1).size() == 9)
	for cid in w.order:
		var reader = w.races[cid].id
		var p = v.profile(reader)
		assert(p.name == w.races[cid].name)
		var row = v.choose(m,reader,"chong",1,1,1).front()
		var item = row.material
		var ids = "、".join(m.evidence(item).map(C.ref_no))
		print(reader," ",item.topic," ",ids," ",row.basis)
		assert(item.topic == expected[reader] and item.country == "chong" and item.actor == "chong")
		assert(row.lens.term == p.concepts[row.lens.concept])
		lines.append("| %s | %s | %s | %s | %s | %s | %s |" % [p.name,row.label,ids,row.lens.value,row.lens.term,row.lens.image,row.lens.question])
		var end = v.choose(m,reader,"leviathan",1,4,1).front()
		assert(end.material.topic == "last_ration")
		var old = v.choose(m,reader,"leviathan",22,22,1).front()
		assert(old.material.actor == "chong" and old.material.facts.since_zero == 18)
		assert(old.reader == reader and old.material.country == "leviathan")
	return "\n".join(lines)


func _audit(v,w,m):
	var top_by_year = {}
	var profiles = {}
	for cid in w.order:
		var reader = w.races[cid].id
		var full = v.rank(m,reader)
		assert(full.size() == m.items.size())
		var previous = 1000
		for row in full:
			var b = row.basis
			var total = b.base+b.first+b.circumstance+b.values.values().reduce(func(a,x): return a+x,0)
			assert(total == row.score and row.score <= previous)
			assert(row.material == m.items[row.position] and row.reader == reader)
			assert(row.lens.axis in b.values and m.evidence(row.material).back().id == row.material.anchor)
			previous = row.score
		var picks = []
		for year in range(1,61):
			var rows = v.choose(m,reader,"",year,year,5)
			assert(rows.size() > 0 and rows.size() <= 5)
			var anchors = {}
			var topics = {}
			for row in rows:
				var x = row.material
				assert(x.year == year and not anchors.has(x.anchor) and not topics.has([x.country,x.topic]))
				anchors[x.anchor] = true
				topics[[x.country,x.topic]] = true
			picks.append(rows.front().material.topic)
			if not top_by_year.has(year): top_by_year[year] = {}
			top_by_year[year][picks.back()] = true
		profiles[picks] = true
	var different = top_by_year.values().filter(func(d): return d.size() > 1).size()
	print("WORLD TOPIC DIFFERENCE ",different,"/60, distinct sequences ",profiles.size())
	assert(profiles.size() == 5 and different > 0)
	assert(v.choose(m,"chong","",0,-1,0) == [] and v.choose(m,"chong","",61) == [])
	return true


func _init():
	var v = Views.new()
	var error = v.load_defaults()
	assert(error == "",str(error))
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var before = JSON.stringify(w.journal.pages)
	var stamp = Records.fingerprint(w)
	var m = _book(w,60)
	var items = m.items.duplicate(true)
	var report = _compare(v,w,m)
	assert(_check_data(v,m) and _audit(v,w,m))
	var early = _book(w,21)
	var saved = _book(Records.restore(Records.store(w)),60)
	var fork = Records.branch(w,21,"0123456789abcdef")
	for i in 8: fork.step()
	var branch = _book(fork,29)
	for cid in w.order:
		assert(v.rank(m,cid,"",0,21) == v.rank(early,cid))
		assert(v.rank(m,cid) == v.rank(saved,cid))
		assert(v.choose(branch,cid,"",0,21) == v.choose(early,cid))
		for row in v.choose(branch,cid,"",22,60,8):
			assert(row.material.anchor.begins_with(fork.journal.line+"/") and row.material.year <= 29)
			assert(branch.evidence(row.material).all(func(e): return e.round <= 21 or e.branch == fork.journal.line))
	assert(items == m.items and JSON.stringify(w.journal.pages) == before and stamp == Records.fingerprint(w))
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		var out = FileAccess.open(args[args.find("--capture")+1].path_join("perspectives.md"),FileAccess.WRITE)
		out.store_line(report)
		out.close()
	print("NARRATIVE PERSPECTIVE PASS")
	quit()
