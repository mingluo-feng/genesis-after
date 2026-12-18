extends SceneTree
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Book = preload("res://game/history/compilation/compilation.gd")
const M = Book.Materials
const Records = preload("res://game/history/records.gd")
const CID = "leviathan"
var checks = 0
var errors = 0


func check(ok,title):
	checks += 1
	if not ok:
		errors += 1
		push_error(title)


func packet(w,n,cid=CID):
	return M.project(M.collect(w,cid,n))


func compile(w,prefer=false,slots=2,cid=CID):
	var book = Book.new(prefer,slots)
	var pages = []
	for n in 4:
		pages.append(book.append_year(packet(w,n,cid),w.journal.branches))
	return pages


func _cloud(w):
	var stamp = [Records.fingerprint(w),hash(w.journal.pages),hash(w.history)]
	var pages = compile(w)
	var p = pages[2]
	var q = pages[3]
	var prefix = w.journal.world
	var claim = q.decisions[prefix+"/3/6"]
	check(p.pending.size()==1 and p.pending.front().count==2 and not p.decisions[prefix+"/2/5"].chosen,"未入选也记住")
	check(claim.refs==[prefix+"/1/6",prefix+"/2/5",prefix+"/3/6"] and claim.chosen,"取得落津仅续两次同地扩张")
	check(q.pending.size()==1 and q.pending.front().last.id==prefix+"/3/7","另地单列")
	check(p.is_read_only() and p.pending.front().last.is_read_only() and p.decisions.is_read_only(),"封稿只读")
	var newborn = p.decisions.values().filter(func(d):return d.species.has("human")).front()
	var again = q.decisions.values().filter(func(d):return d.species.has("human")).front()
	check(again.species.human.previous.id==newborn.id and "1个新生儿" in newborn.species.human.text,"家谱续记，实际人类一人")
	check(not newborn.species.human.previous and "同行者" in pages[1].decisions[prefix+"/1/5"].species.merfolk.text,"各族分开")
	var state = compile(w,false,1)[2]
	var local = compile(w,true,1)[2]
	check(state.entries==[prefix+"/2/6"] and local.entries==[newborn.id],"互换优先级")
	check(state.decisions[newborn.id].species==local.decisions[newborn.id].species,"年鉴名额不删族录")
	var minimal = compile(w,false,0)
	check(minimal[0].entries.size()==1 and minimal[2].entries.is_empty() and minimal[3].pending==q.pending,"可留白，记忆独立")
	var single = Book.new().append_year(packet(w,3))
	check(single.decisions[claim.id].refs==[claim.id],"单年不追溯")
	var other = compile(w,false,2,"mingmingming")
	check("研究新增" in other[2].decisions[prefix+"/2/26"].text,"整单的研究提名取实际研究量")
	check(other[3].decisions[prefix+"/3/28"].refs==[prefix+"/2/28",prefix+"/3/28"],"按来源核实施行")
	var book = Book.new()
	var rev = Book.new()
	for n in 3:
		var source = M.collect(w,CID,n)
		var keys = source.entries.keys()
		keys.reverse()
		var reversed = {}
		for id in keys: reversed[id] = source.entries[id]
		source.entries = reversed
		check(rev.append_year(M.project(source))==pages[n],"换序 "+str(n))
		check(book.append_year(packet(w,n))==pages[n],"逐年与重读一致 "+str(n))
	check(not book.append_year(packet(w,2)) and not book.append_year(packet(w,3,"mingmingming")),"拒绝重复及跨国")
	var fork = Records.branch(w,2)
	fork.step()
	check(not book.append_year(packet(fork,3)),"无分支凭据时拒绝")
	check(book.append_year(packet(fork,3),fork.journal.branches)==compile(fork)[3],"共有出处可接分支")
	check(not book.append_year(packet(w,3)) and compile(w)==pages,"原本独立")
	var old = M.collect(w,CID,2)
	old.names["雨溪"] = "归舟"
	var renamed = Book.new().append_year(M.project(old))
	check("归舟" in renamed.decisions[newborn.id].species.human.text,"显示名与稳定编号分离")
	var local_data = old.entries[prefix+"/2/20"].evidence.inputs.local
	local_data.vitals.append(local_data.vitals.front().duplicate(true))
	var unclear = Book.new().append_year(M.project(old))
	check(unclear.decisions.values().all(func(d):return not d.species.has("human")),"歧义不冒录")
	check(stamp==[Records.fingerprint(w),hash(w.journal.pages),hash(w.history)],"不改世界、历史与封页")
	check(compile(Records.restore(Records.store(w)))==pages,"读档重建")


func _special():
	for enabled in [true,false]:
		var w = Source.faith(enabled)
		var book = Book.new(false,0)
		var p = book.append_year(packet(w,3,"tuomatou"))
		var lines = p.entries.map(func(id):return p.decisions[id].text)
		check(book.stopped==enabled and p.stopped==enabled,"实际解体时停笔")
		if enabled:
			check(lines.has("302人转为无主地居民。") and lines.has("国家因「信仰耗尽」解体。"),"必记解体与转归")
			var later = packet(w,3,"tuomatou").duplicate(true)
			later.context.year = 4
			check(not book.append_year(later),"停笔后不增稿")
	var forest = Source.forest()
	var p = Book.new().append_year(packet(forest,1,forest.order.front()))
	var items = p.pending.filter(func(t):return p.decisions[t.last.id].kind=="feedback").map(func(t):return t.last.text)
	var claim = forest.journal.pages[1][forest.order.front()].filter(func(e):return e.kind=="expand" and not e.data.success).front()
	var place = forest.journal.reading.names.get(claim.data.region,claim.data.region)
	check(p.pending.size()==4 and p.pending.any(func(t):return t.last.id==claim.id and place in t.last.text),"拓地独立于资源缺口")
	check(items.size()==3 and items.any(func(t):return "实际3.6" in t) and items.any(func(t):return "实际5.4" in t)
		and items.any(func(t):return "提水" in t and "实际0" in t),"分摊、零实耗和无效操作")
	check(p.decisions.values().any(func(d):return "采集" in d.text and d.species.size()==1),"在地居民独立记录")


func _long(w):
	for i in 57: w.step()
	var stats = {"years":0,"rows":0,"entries":0,"voices":0,"continued":0,"changed":0,"blank":0}
	for cid in w.order:
		var books = [Book.new(),Book.new(false,1),Book.new(true,1)]
		var ids = {}
		for n in 61:
			var facts = packet(w,n,cid)
			var set_of_pages = books.map(func(b):return b.append_year(facts,w.journal.branches))
			var p = set_of_pages[0]
			ids.merge(facts.rows)
			if not n: continue
			stats.years += 1
			stats.rows += p.decisions.size()
			stats.entries += p.entries.size()
			if not p.entries: stats.blank += 1
			if set_of_pages[1].entries!=set_of_pages[2].entries: stats.changed += 1
			for d in p.decisions.values():
				stats.voices += d.species.size()
				if d.refs.size()>1 and d.chosen: stats.continued += 1
				check(d.refs.all(func(id):return ids.has(id)),"出处不晚于当年")
			if p.stopped: break
	print("LONG ",stats)


func _initialize():
	var w = Source.Sim.new()
	w.start("云海")
	for i in 3: w.step()
	_cloud(w)
	_special()
	if "--long" in OS.get_cmdline_user_args(): _long(w)
	print("COMPILATION checks ",checks," errors ",errors)
	quit(errors)
