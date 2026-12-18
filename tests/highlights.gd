extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Links = preload("res://game/history/history_links.gd")
const Highlights = preload("res://game/history/history_highlights.gd")
const C = preload("res://game/history/chronicle.gd")


func _review(w,cut):
	return Highlights.new().build(Links.new().build(w.journal.pages,cut))


func _find(h,cid,topic,year=-1):
	for item in h.select(cid):
		if item.topic == topic and (year < 0 or item.start == year):
			return item
	return {}


func _init():
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var stamp = Records.fingerprint(w)
	var before = JSON.stringify(w.journal.pages)
	var h = _review(w,60)
	assert(h.error.is_empty() and _audit(h))
	var counts = {}
	for key in Highlights.CATEGORIES:
		counts[key] = h.select("",key).size()
		assert(counts[key] > 0)
	print("SELECTION ",h.items.size()," ",counts)
	assert(_cutoffs(w,h))
	assert(_controlled())
	assert(_configuration(h))
	assert(_review(Records.restore(Records.store(w)),60).items == h.items)
	var fork = Records.branch(w,21)
	assert(_review(fork,21).items == _review(w,21).items)
	fork.step()
	var forked = _review(fork,22)
	var legacy = _find(forked,"leviathan","border_legacy")
	assert(legacy.sources.back().begins_with(fork.journal.line+"/") and legacy.anchor.begins_with(w.journal.line+"/"))
	assert(forked.items == _review(Records.restore(Records.store(fork)),22).items)
	assert(JSON.stringify(w.journal.pages) == before and Records.fingerprint(w) == stamp)
	for n in 180: w.step()
	var long = _review(w,240)
	assert(_audit(long))
	var empty = _find(long,"mingmingming","empty_run")
	assert(empty.last == 240 and empty.confirmed == 9 and empty.sources.size() == 236)
	print("LONG ",long.items.size()," stories, empty reserves ",empty.metrics.years," years")
	print("HIGHLIGHTS PASS")
	quit()


func _audit(h):
	var keys = {}
	var score = 101
	for item in h.items:
		assert(not keys.has(item.key))
		keys[item.key] = true
		assert(item.score <= score and item.score >= 0)
		score = item.score
		assert(item.anchor in item.sources and item.start <= item.confirmed and item.confirmed <= item.last)
		assert(item.last <= h.graph.cutoff and item.text and item.reason)
		var total = 0
		for value in item.parts.values(): total += value
		assert(score == total)
		for id in item.sources:
			var e = h.graph.entries[id]
			assert(e.round <= item.last and C.describe(e))
		for point in h.series(item).points:
			var e = h.graph.entries[point.id]
			assert(e.country == item.country and e.round == point.year and e.round <= item.last)
		if item.topic == "border_legacy":
			var last = item.sources.back()
			assert(h.graph.links(last,true).any(func(edge): return edge.from == item.anchor and edge.rule == "border"))
		if item.topic == "farm_legacy":
			for id in item.sources.slice(2):
				assert(h.graph.links(id,true).any(func(edge): return edge.from == item.anchor and edge.rule == "yield"))
	return true


func _cutoffs(w,h):
	assert(_review(w,0).items.is_empty())
	var first = _find(h,"leviathan","zero")
	assert(first.confirmed == 4 and not _find(_review(w,3),"leviathan","zero"))
	var legacy = _find(h,"leviathan","border_legacy")
	assert(legacy.start == 0 and legacy.confirmed == 22 and legacy.metrics.zero == 4)
	assert(C.ref_no(h.graph.entries[legacy.sources.back()]) == "22.06")
	assert(not _find(_review(w,21),"leviathan","border_legacy"))
	assert(_find(_review(w,22),"leviathan","border_legacy") == legacy)
	assert(not _find(_review(w,8),"mingmingming","empty_run"))
	var run = _find(_review(w,9),"mingmingming","empty_run")
	assert(run.confirmed == 9 and run.start == 5 and run.last == 9 and run.metrics.years == 5)
	assert(not _find(_review(w,28),"chong","recovered",2))
	assert(_find(_review(w,29),"chong","recovered",2).metrics == {"peak":6,"low":2})
	assert(not _find(_review(w,33),"tuomatou","settled_growth"))
	var transition = _find(_review(w,34),"tuomatou","settled_growth")
	assert(transition.start == 30 and transition.confirmed == 34)
	assert(transition.metrics == {"from":3,"gain":3,"expanded":4,"grew":3})
	assert(not _find(_review(w,23),"niciyuan","first_use"))
	assert(_find(_review(w,24),"niciyuan","first_use").confirmed == 24)
	assert(not _find(_review(w,33),"niciyuan","farm_legacy"))
	assert(_find(_review(w,34),"niciyuan","farm_legacy").confirmed == 34)
	var harvest = _find(h,"niciyuan","harvest",29)
	assert(is_equal_approx(harvest.metrics.median,2.8) and is_equal_approx(harvest.metrics.value,8.4))
	for n in [0,4,8,9,21,22,23,24,28,29,34,60]:
		var visible = _review(w,n)
		var prefix = w.journal.pages.slice(0,n+1)
		assert(visible.items == Highlights.new().build(Links.new().build(prefix,n)).items)
		assert(_audit(visible))
	return true


# 独立试算。十年同增十人，比较不同基数。手工页不会写入五国样本或存档。
func _controlled():
	var pages = []
	for n in 11:
		var page = {}
		var seq = 0
		for cid in ["small","large"]:
			seq += 1
			var base = 2 if cid == "small" else 100
			var data = {"land":1,"pop":base}
			if n:
				data = {"land":1,"before":{"pop":base+n-1,"food":1,"ore":0,"research":0,"level":0},"after":{"pop":base+n,"food":1},
					"study":0,"harvest":10 if n == 6 else 0}
			page[cid] = [{"id":"test/%d/%d" % [n,seq],"round":n,"seq":seq,"world":"test","country":cid,
				"kind":"settlement" if n else "founded","data":data,"source":""}]
			if not n: data.region = cid
		pages.append(page)
	var h = Highlights.new().build(Links.new().build(pages,10))
	var a = _find(h,"small","growth_window")
	var b = _find(h,"large","growth_window")
	assert(a.metrics.gain == 10 and b.metrics.gain == 10 and a.score > b.score)
	assert(_find(h,"small","harvest",6).metrics.median == 0)
	assert(not _find(Highlights.new().build(Links.new().build(pages,9)),"small","growth_window"))
	print("SAME GAIN ",a.score," vs ",b.score)
	return true


func _configuration(h):
	var config = h.rules.duplicate(true)
	config.run = 7
	config.weights.continuity = 0
	var changed = Highlights.new().build(h.graph,config)
	assert(changed.error.is_empty())
	var empty = _find(changed,"mingmingming","empty_run")
	assert(empty.confirmed == 11 and empty.parts["类别"] == 0)
	for invalid in [0,-1,3.5,INF,null,"3"]:
		config.run = invalid
		assert(Highlights.problem(config) != "")
		assert(Highlights.new().build(h.graph,config).items.is_empty())
	assert(h.rules.run == 5)
	return true
