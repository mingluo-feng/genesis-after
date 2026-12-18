extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Links = preload("res://game/history/history_links.gd")
const Materials = preload("res://game/narrative/narrative_material.gd")
const Ledger = preload("res://game/history/event_evidence.gd")
const C = preload("res://game/history/chronicle.gd")


func _book(w,cut):
	return Materials.new().build(Links.new().build(w.journal.pages,cut))


func _one(m,cid,year,topic):
	var rows = m.select(cid,year,year,topic)
	assert(rows.size() == 1,str([cid,year,topic,rows.size()]))
	return rows.front()


func _audit(m):
	var counts = {}
	for item in m.items:
		var proof = m.evidence(item)
		assert(proof.size() >= item.sources.size() and proof.back().id == item.anchor)
		var e = proof.back()
		assert(e.round == item.year and e.country == item.actor and item.year <= m.graph.cutoff)
		if item.topic == "stores":
			var v = item.facts
			assert(is_equal_approx(v.before+v.harvest-v.consumed-v.paid-v.overflow,v.after))
			assert(e.data.after.pop > 0 and v.after == e.data.after.food)
		assert(not item.has("text") and not item.has("score"))
		for entry in proof:
			assert(entry.round <= item.year and entry.world == e.world)
		if item.relation in ["condition","cause"]:
			assert(m.graph.links(e.id,true,[item.relation]).any(func(edge): return edge.from in item.sources))
		if item.span:
			var years = {}
			for entry in proof:
				if entry.kind != "settlement": continue
				years[entry.round] = true
				assert(entry.country == item.country)
				var d = entry.data
				match item.topic:
					"fallow": assert(d.before.pop > 0 and d.harvest == 0 and d.shares[0] == 100)
					"empty_stores": assert(d.after.pop > 0 and d.after.food == 0)
					"research_run": assert(d.study > 0)
					"land_run":
						if entry.round >= item.span.start:
							var prev = proof[proof.find(entry)-1]
							assert(prev.round+1 == entry.round and d.land > prev.data.land)
					"border_legacy": assert(d.after.pop == 0)
			for n in range(item.span.start,item.span.end+1): assert(years.has(n))
		counts[item.topic] = counts.get(item.topic,0)+1
	print("MATERIAL ",m.items.size()," ",counts)
	return counts.size() >= 20


func _sample(m):
	var loss = _one(m,"leviathan",1,"scout_loss")
	assert(loss.facts.fraction == 0.5 and loss.facts.before == 2 and loss.facts.lost == 1)
	var turn = _one(m,"leviathan",4,"fallow")
	assert(turn.facts.years == 3 and turn.facts.assigned == 1 and turn.facts.active == 0)
	assert(m.evidence(turn).map(C.ref_no) == ["2.05","2.15","3.13","4.13"])
	var last = _one(m,"leviathan",4,"last_ration")
	assert(last.facts.short == 0.125 and last.facts.consumed == 0.875 and last.facts.demand == 1)
	assert(last.facts.fraction == 0.125 and last.relation == "cause")
	assert(m.evidence(last).map(C.ref_no) == ["4.13","4.14"])
	var legacy = _one(m,"leviathan",22,"border_legacy")
	assert(legacy.actor == "chong" and legacy.facts.region == "灵岭" and legacy.facts.target == "雨林")
	assert(legacy.facts.since_zero == 18 and legacy.facts.delta == -1 and legacy.facts.success)
	assert(legacy.relation == "condition" and m.evidence(legacy).size() == 20)
	assert(m.evidence(legacy).front().id == m.graph.by_year[0][1])
	assert(m.select("leviathan",5,60).all(func(item): return item.topic == "border_legacy"))
	var costly = _one(m,"chong",1,"costly_claim")
	assert(m.evidence(costly).map(C.ref_no) == ["1.11","1.12"])
	assert(costly.facts.lost == 1 and costly.facts.sent == 1 and costly.facts.food == 2)
	var route = _one(m,"tuomatou",4,"choice_claim")
	assert(route.facts.alternative == "龙原" and route.facts.region == "云川" and route.facts.years == 2)
	assert(m.evidence(route).map(C.ref_no) == ["2.03","4.02"])
	var retry = _one(m,"tuomatou",3,"return_claim")
	assert(retry.facts.region == "灵关" and retry.facts.failures == 2)
	assert(m.evidence(retry).map(C.ref_no) == ["1.03","2.02","3.02"])
	var balance = _one(m,"tuomatou",19,"unchanged_population")
	assert(balance.facts.pop == 3 and balance.facts.born == 1 and balance.facts.sent == 1 and balance.facts.lost == 0,str(balance))
	var adopted = _one(m,"niciyuan",24,"first_use")
	assert(m.evidence(adopted).map(C.ref_no) == ["23.17","24.14","24.15"])
	assert(m.select("chong",60,60,"adoption").is_empty())
	var empty = _one(m,"mingmingming",60,"empty_stores")
	assert(empty.facts.years == 56 and m.evidence(empty).size() == 56)
	for cid in ["tuomatou","chong","niciyuan"]:
		assert(m.select(cid,0,60,"claim").filter(func(row): return row.facts.first).size() == 1)
	return true


func _custom():
	var w = Sim.new()
	w.start("salt")
	var j = w.journal
	var rows = {"salt":Ledger.account(1,1,{"晒盐":3,"互赠":-3},"海盐")}
	var id = j.custom(w.order[0],"salt.trade","盐出入相抵。",rows,{"region":"滩头"},{"盐田":true},[w.order[1]])
	assert(id)
	assert(_book(w,1).select("",0,1,"custom").is_empty())
	w.step()
	var entry = _one(_book(w,1),w.order[0],1,"custom")
	assert(entry.anchor == id and entry.facts.accounts.salt.flows["晒盐"] == 3 and entry.facts.parties.size() == 2)
	entry.facts.accounts.salt.flows["晒盐"] = 96
	return j.pages[1][w.order[0]].front().evidence.accounts.salt.flows["晒盐"] == 3


func _init():
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var before = JSON.stringify(w.journal.pages)
	var stamp = Records.fingerprint(w)
	var m = _book(w,60)
	assert(_audit(m) and _sample(m) and _custom())
	for n in 61:
		for cid in w.order:
			if w.history[n].nations[cid].pop > 0: assert(not m.select(cid,n,n).is_empty())
	for n in [0,1,3,4,9,21,22,23,24,59]:
		var cut = _book(w,n)
		assert(cut.items == m.select("",0,n))
		assert(cut.items == Materials.new().build(Links.new().build(w.journal.pages.slice(0,n+1),n)).items)
	var saved = Records.restore(Records.store(w))
	assert(_book(saved,60).items == m.items)
	var fork = Records.branch(w,21,"0123456789abcdef")
	for i in 8: fork.step()
	var branch = _book(fork,29)
	assert(branch.select("",0,21) == m.select("",0,21))
	for row in branch.select("",22):
		assert(row.anchor.begins_with(fork.journal.line+"/"))
		assert(branch.evidence(row).all(func(e): return e.round <= 21 or e.branch == fork.journal.line))
	assert(branch.evidence(_one(m,"leviathan",22,"border_legacy")).is_empty())
	assert(_book(Records.restore(Records.store(fork)),29).items == branch.items)
	assert(Records.fingerprint(w) == stamp and JSON.stringify(w.journal.pages) == before)
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		var out = FileAccess.open(args[args.find("--capture")+1].path_join("materials.jsonl"),FileAccess.WRITE)
		for row in m.items: out.store_line(JSON.stringify(row))
		out.close()
	for i in 180: w.step()
	var long_book = _book(w,240)
	var span = _one(long_book,"mingmingming",240,"empty_stores")
	assert(span.sources.size() == 2 and long_book.evidence(span).size() == 236)
	assert(long_book.select("",0,60) == m.items)
	print("NARRATIVE MATERIAL PASS ",long_book.items.size()," in 240 years")
	quit()
