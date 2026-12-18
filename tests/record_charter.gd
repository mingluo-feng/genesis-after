extends SceneTree
const Base = preload("res://labs/translator/records/benchmark/source.gd")
const Book = preload("res://game/history/compilation/compilation.gd")
const Charter = Book.Charter
const M = Book.Materials
const Records = preload("res://game/history/records.gd")
const CID = "leviathan"
var checks = 0
var errors = 0


func check(ok,reason):
	checks += 1
	if not ok:
		errors += 1
		push_error(reason)


func packet(w,n,cid=CID):
	return M.project(M.collect(w,cid,n))


func volume(w,rules):
	var book = Book.new()
	check(book.configure(rules),"有效制度")
	var result = []
	for n in 4: result.append(book.append_year(packet(w,n),w.journal.branches))
	return result


func _cloud(w,live):
	var rules = Charter.defaults(CID)
	var original = volume(w,rules)
	var stamp = [Records.fingerprint(w),hash(w.history),hash(w.journal.pages)]
	check(live==original,"逐年运行与从头重读一致")
	var prefix = w.journal.world
	var sea = prefix+"/1/5"
	var claim = prefix+"/3/6"
	var second = original[2]
	var birth = second.decisions.values().filter(func(d):return d.species.has("human")).front()
	check(second.entries==[prefix+"/2/6"],"海图选青陵海")
	check(original[1].waiting.size()==1 and original[1].waiting.front().id==sea and original[1].waiting.front().due==2,"鲛人当年只留草稿")
	check(second.written.any(func(v):return v.id==sea and v.year==1 and v.sid=="merfolk"),"鲛人次年补记")
	check(second.written.any(func(v):return v.id==birth.id and v.year==2 and v.sid=="human"),"人类当年入谱")
	check(original[3].decisions[claim].refs.size()==3 and original[3].entries==[claim],"回看两次拓地")
	var copy = rules.duplicate(true)
	copy.nation = Charter.preset("tuomatou")
	var other = volume(w,copy)
	check(other[2].entries==[birth.id],"交换国制，改记新生")
	for n in 4:
		for id in original[n].decisions:
			check(original[n].decisions[id].species==other[n].decisions[id].species,"国家不改族录")
	copy = rules.duplicate(true)
	copy.species.merfolk.interval = 1
	copy.species.human.memory = 0
	copy.nation.memory = 1
	var brief = volume(w,copy)
	check(brief[1].waiting.is_empty() and brief[1].written.any(func(v):return v.sid=="merfolk"),"只改族录时间")
	check(brief[3].decisions[claim].refs==[prefix+"/2/5",claim] and prefix+"/1/6" in brief[3].expired,"逐笔过期")
	check(brief[3].decisions.values().any(func(d):return d.species.has("human") and not d.species.human.previous),"族录回看独立")
	copy.species.human.focus = "减员"
	var loss = volume(w,copy)
	check(loss[2].decisions[birth.id].species.is_empty() and loss[2].decisions[birth.id].omitted.has("human"),"不合题材不落笔")
	copy = rules.duplicate(true)
	copy.nation.interval = 3
	copy.nation.memory = 0
	var delayed = volume(w,copy)
	check(delayed[0].written.size()==1 and delayed[1].written.is_empty(),"必记不等周期")
	check(delayed[3].written.filter(func(v):return not v.sid).size()==3 and delayed[3].decisions[claim].refs==[claim],"已选稿保留，未完记忆可过期")
	check(original[1].waiting.is_read_only() and original[1].waiting.front().is_read_only() and second.policy.charter.species.human.is_read_only(),"封页与制度只读")
	var frozen = Book.new()
	check(frozen.configure(rules),"可复制制度")
	rules.nation.interval = 5
	check(frozen.append_year(packet(w,0))==original[0] and not frozen.configure(copy),"外部修改及封页后换制不污染")
	var json = JSON.parse_string(JSON.stringify(second.policy.charter))
	check(volume(w,json)==original,"JSON 往返重现")
	for pair in [["interval",0],["memory",-1],["memory",1.5],["focus","不存在"],["slots",4],["name",null]]:
		var invalid = json.duplicate(true)
		invalid.nation[pair[0]] = pair[1]
		check(not frozen.configure(invalid) and not Charter.validate(invalid),"拒绝异常制度")
	json.species.human.interval = 0
	check(not Charter.validate(json),"单族无效拒绝整份")
	var fork = Records.branch(w,2)
	fork.step()
	var forked = volume(fork,Charter.defaults(CID))
	check(forked.slice(0,3)==original.slice(0,3) and forked[3].context.branch!=original[3].context.branch,"分支独立")
	check(volume(Records.restore(Records.store(w)),Charter.defaults(CID))==original,"存档重建")
	check(stamp==[Records.fingerprint(w),hash(w.history),hash(w.journal.pages)],"不改变模拟、封页与历史")


func _feedback():
	var forest = Base.forest()
	var cid = forest.order.front()
	var first = packet(forest,1,cid)
	var harvest = first.rows.values().filter(func(r):return r.kind=="feedback" and r.values.rule=="采集").front()
	# 合成下一期足额申请，分别缩短国家、种族记忆。
	var next = first.duplicate(true)
	next.context.year = 2
	var r = harvest.duplicate(true)
	r.id = "test-2"
	r.ref = r.id
	r.values.actual = r.values.requested
	r.text = "本次足额。"
	next.rows = {r.id:r}
	next.evidence = {r.id:{"row":r.values}}
	for nation_memory in [0,2]:
		var rules = Charter.defaults(cid)
		rules.nation.memory = nation_memory
		rules.species.default.memory = 2-nation_memory
		var book = Book.new()
		book.configure(rules)
		book.append_year(first)
		var d = book.append_year(next).decisions[r.id]
		check((d.refs.size()==2)==(nation_memory>0) and d.species.has(harvest.values.id)==(nation_memory==0),"国家与种族分别追踪地块申请")


func _fall():
	var w = Base.faith(true)
	var rules = Charter.defaults("tuomatou")
	rules.nation.interval = 10
	for r in rules.species.values(): r.interval = 10
	var book = Book.new()
	book.configure(rules)
	var page
	for n in 4: page = book.append_year(packet(w,n,"tuomatou"))
	check(page.stopped and page.waiting.is_empty() and page.written.any(func(v):return v.year<3),"解体当年结清待稿")
	check(page.written.any(func(v):return page.decisions.has(v.id) and page.decisions[v.id].kind=="fall"),"解体必记")


func _long(w):
	for i in 57: w.step()
	var stats = {"years":0,"different":0,"focus_only":0,"nation":0,"species":0,"late_nation":0,"late_species":0,"waiting":0}
	for i in w.order.size():
		var cid = w.order[i]
		var a = Book.new()
		var b = Book.new()
		var rules = Charter.defaults(cid)
		a.configure(rules)
		rules.nation = Charter.preset(w.order[(i+1)%w.order.size()])
		b.configure(rules)
		var c = Book.new()
		var controlled = Charter.defaults(cid)
		controlled.nation.focus = rules.nation.focus
		c.configure(controlled)
		var selected = {}
		var written = {}
		for n in 61:
			var facts = packet(w,n,cid)
			var page = a.append_year(facts)
			var alt = b.append_year(facts)
			var contrast = c.append_year(facts)
			check(page.decisions.keys().all(func(id):return page.decisions[id].species==alt.decisions[id].species),"交换国制不改变族录")
			if n>0:
				stats.years += 1
				if page.entries!=alt.entries: stats.different += 1
				if page.entries!=contrast.entries: stats.focus_only += 1
			for d in page.decisions.values():
				if d.chosen: selected[[d.id,""]] = n
				for sid in d.species: selected[[d.id,sid]] = n
			for item in page.written:
				var key = [item.id,item.sid]
				check(selected.get(key)==item.year and item.year<=n and not written.has(key) and (page.stopped or item.due==n),"每笔只写一次，未读未来")
				written[key] = n
				if n:
					var role = "species" if item.sid else "nation"
					stats[role] += 1
					if item.year<n: stats["late_"+role] += 1
			check(selected.size()==written.size()+page.waiting.size(),"稿件守恒")
			if n==60 or page.stopped: stats.waiting += page.waiting.size()
			if page.stopped: break
	print("CHARTER LONG ",stats)


func _initialize():
	var w = Base.Sim.new()
	w.start("云海")
	var live = []
	var book = Book.new()
	book.configure(Charter.defaults(CID))
	for n in 4:
		if n: w.step()
		live.append(book.append_year(packet(w,n)))
	_cloud(w,live)
	_fall()
	_feedback()
	if "--long" in OS.get_cmdline_user_args(): _long(w)
	print("CHARTER checks ",checks," errors ",errors)
	quit(errors)
