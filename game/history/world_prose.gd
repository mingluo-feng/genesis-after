extends RefCounted
## 十年卷的正文。依事件顺序编排，所有判定都截到卷末，不从更晚的卷借用后果。
const C = preload("res://game/history/chronicle.gd")
const Prose = preload("res://game/history/history_prose.gd")
const Materials = preload("res://game/narrative/narrative_material.gd")
const Memory = preload("res://game/narrative/narrative_memory.gd")
var graph
var races
var book
var memory
var data
var profiles
var part
var selected
var heading
var subjects


func build(index,countries,config=null):
	graph = index
	races = countries
	book = Materials.new().build(index)
	if config == null:
		var writer = C.author()
		config = writer.prose
		memory = Memory.new(writer.views)
		memory.configure(writer.memory_data)
	else:
		memory = Memory.new()
	memory.build(book)
	data = config.world
	profiles = config.profiles
	return self


func _name(cid):
	return races[cid].name


func _add(key,fields,refs,proof=[],role="record"):
	var pair = data[key]
	var ids = Prose.sorted_ids(graph,refs)
	var last = graph.entries[ids.back()].round
	if not heading: heading = pair[0].format(fields)
	selected.append({"topic":key,"kind":role,"text":pair[1].format(fields),"refs":ids,
		"sources":Prose.sorted_ids(graph,ids+proof),"year":last})
	for id in refs: subjects[graph.entries[id].country] = true


func _entries(kind):
	var out = []
	for id in part.events:
		var e = graph.entries[id]
		if e.kind == kind: out.append(e)
	return out


func _rows(topic,cid=""):
	return book.select(cid,part.first,part.last,topic)


func _opening():
	var places = []
	for id in part.finish.ids:
		var e = graph.entries[id]
		places.append(_name(e.country)+"的"+e.data.region)
	_add("founded",{"list":"、".join(places)},part.finish.ids)


# 邻接修正是判定条件。哪怕同年又取新地，也只有实际把前一处列作己方邻地时才续写。
func _border():
	var cross = memory.select("",part.first,part.last,"neutral")
	for row in cross:
		if not row.world: continue
		var e = graph.entries[row.anchor]
		var land = null
		var zero = null
		for id in row.sources:
			var old = graph.entries[id]
			if old.kind in ["founded","expand"] and old.country == row.country: land = old
			if old.kind == "famine" and old.data.after == 0: zero = old
		if not land or not zero: continue
		var change = 0
		for neighbor in e.data.check.neighbors:
			if neighbor.region == land.data.region and neighbor.country == row.country:
				change = neighbor.delta
				break
		if change == 0: continue
		var f = {"at":graph.calendar.date(row.start),"country":_name(row.country),"fallen":graph.calendar.date(zero.round),
			"target":e.data.region,"region":land.data.region,"other":_name(e.country),"end":graph.calendar.date(e.round),
			"absence":Prose.amount(e.round-zero.round)+"年","effect":"为这次扩张添了一重阻力" if change < 0 else "给这次扩张提供了支援",
			"result":e.data.region+"最终入了版图。" if e.data.success else "这次扩张未成。"}
		if row.key == "revisit":
			_add("legacy",f,[row.origin,zero.id])
		var proof = memory.select(row.country,row.year,row.year,"neutral",true).filter(func(m): return m.anchor == row.anchor and m.id == row.id).front()
		_add("boundary",f,[land.id,e.id],proof.sources)
		if e.data.success:
			for later in _entries("expand"):
				if later.round <= e.round or later.country != e.country: continue
				for neighbor in later.data.check.neighbors:
					if neighbor.country == e.country and neighbor.region == e.data.region and neighbor.delta > 0:
						f.at = graph.calendar.date(later.round)
						f.next = later.data.region
						f.result = f.next+"也入了版图。" if later.data.success else "这一次却未能取得新地。"
						_add("assist",f,[later.id],[e.id])
						break
				if selected.back().topic == "assist": break
		var reader = races[row.country].id
		var note = memory.select(row.country,row.year,row.year,reader).filter(func(m): return m.id == row.id and m.anchor == row.anchor).front()
		heading = "典故　「"+note.name+"」"
		var reflection = profiles.get(reader,{}).get("border_note",data.footnote[1])
		selected.append({"topic":"memory","kind":"comment","year":selected.back().year,
			"text":"史评 · "+_name(row.country)+"视角　"+reflection,"memory":note,
			"refs":[],"sources":row.sources})
		return true
	return false


func _food():
	var deaths = _rows("last_ration")
	if deaths:
		var x = deaths.front()
		for failed in _rows("fallow",x.country):
			if failed.year >= x.year: break
			var limits = failed.facts.limits
			_add("failed_crop",{"at":graph.calendar.date(failed.year),"country":_name(x.country),
				"limit":"、".join(limits)+"。" if limits else ""},[failed.anchor],failed.sources)
			break
		_add("crisis",{"country":_name(x.country),"at":graph.calendar.date(x.year)},[x.anchor],x.sources)
	for row in _rows("famine"):
		if row.country in subjects: continue
		_add("hunger",{"country":_name(row.country),"at":graph.calendar.date(row.year)},[row.anchor],row.sources)
		for item in _rows("empty_stores",row.country):
			var e = graph.entries[item.anchor]
			if item.year > row.year and item.facts.start <= row.year and e.data.short == 0 and e.data.eat > 0:
				_add("relief",{"country":_name(row.country),"at":graph.calendar.date(item.year)},[e.id],item.sources)
				break
		break
	if selected: return
	for spill in _rows("overflow"):
		for empty in book.select("",spill.year,spill.year,"empty_stores"):
			var d = graph.entries[empty.anchor].data
			if empty.country == spill.country or d.short > 0 or d.eat <= 0: continue
			_add("contrast",{"at":graph.calendar.date(spill.year),"country":_name(spill.country),"other":_name(empty.country)},
				[spill.anchor,empty.anchor],spill.sources)
			return
	if _rows("overflow"):
		var x = _rows("overflow").front()
		_add("overflow",{"at":graph.calendar.date(x.year),"country":_name(x.country)},[x.anchor],x.sources)


func _pause(row):
	var previous = null
	var gap = []
	for n in range(1,row.year+1):
		for id in graph.by_year[n]:
			var e = graph.entries[id]
			if e.country != row.country or e.kind != "settlement": continue
			if e.data.study > 0:
				if previous and gap.size() >= 5 and n >= part.first:
					_add("pause",{"at":graph.calendar.date(graph.entries[gap.front()].round),"end":graph.calendar.date(n),
						"country":_name(row.country),"years":Prose.amount(gap.size())},[gap.front(),id],gap+[previous])
					return
				previous = id
				gap = []
			elif e.data.before.pop > 0:
				gap.append(id)
			else:
				previous = null
				gap = []


func _research():
	for use in _rows("first_use"):
		if graph.entries[use.sources.front()].round >= part.first or selected.size() >= 3: continue
		_add("wait",{"at":graph.calendar.date(use.year),"country":_name(use.country),"level":Prose.count(use.facts.level)},[use.anchor],use.sources)
	for row in _rows("discovery"):
		if selected.size() >= 3: return
		if not selected: _pause(row)
		var fields = {"country":_name(row.country),"at":graph.calendar.date(row.year),"level":Prose.count(row.facts.level)}
		var use = _rows("first_use",row.country).filter(func(u): return row.anchor in u.sources)
		if use:
			fields.end = graph.calendar.date(use.front().year)
			_add("experiment",fields,[row.anchor,use.front().anchor],row.sources+use.front().sources)
		else:
			_add("research",fields,[row.anchor],row.sources)


func _withdrawal():
	# 只在新主真正入册的年份叙述易主，尚未收复的边地不预判归属。
	for e in _entries("expand"):
		if not e.data.success: continue
		for edge in graph.links(e.id,true,["condition"]):
			if edge.rule != "resettled": continue
			var old = graph.entries[edge.from]
			if e.country == old.country: continue
			_add("succession",{"region":e.data.region,"at":graph.calendar.date(old.round),"end":graph.calendar.date(e.round),
				"country":_name(old.country),"other":_name(e.country)},[old.id,e.id])
			return
	if part.retreats:
		var e = _entries("retreat").front()
		_add("retreat",{"region":e.data.region,"at":graph.calendar.date(e.round),"country":_name(e.country),
			"reason":e.data.reason},[e.id])


func _frontiers():
	var pairs = {}
	var attempts = _rows("claim")
	var best = []
	for row in attempts:
		if not pairs.has(row.year): pairs[row.year] = []
		for other in pairs[row.year]:
			if other.country == row.country: continue
			var evidence = []
			var points = [other.anchor,row.anchor]
			for x in [other,row]:
				for match_row in book.select(x.country,x.year,x.year,"unchanged_population"):
					if x.anchor in match_row.sources and match_row.facts.lost == 0:
						evidence.append_array(match_row.sources)
						points.append(match_row.anchor)
						break
			if not best: best = [other,row]
			if other.anchor in evidence and row.anchor in evidence:
				_add("simultaneous",_pair_fields(other,row),points,evidence)
				return
		pairs[row.year].append(row)
	if best:
		_add("parallel",_pair_fields(best[0],best[1]),[best[0].anchor,best[1].anchor])
	elif attempts:
		var x = attempts.front()
		_add("claim",{"at":graph.calendar.date(x.year),"country":_name(x.country),"region":x.facts.region},[x.anchor])


func _pair_fields(a,b):
	return {"at":graph.calendar.date(a.year),"country":_name(a.country),"other":_name(b.country),
		"region":a.facts.region,"target":b.facts.region}


func _settled():
	var fields = {"period":graph.calendar.period(part.first,part.last),"before":Prose.amount(part.start.pop),"after":Prose.amount(part.finish.pop)}
	var key = "inside" if part.start.pop < part.finish.pop else "unchanged"
	if part.start.pop == part.finish.pop:
		key = "same"
		fields.end = graph.calendar.date(part.last)
	var proof = part.start.ids+part.events
	if key == "same" and part.first > 1:
		var began = part.first
		for n in range(part.first-1,0,-1):
			if graph.by_year[n].any(func(id): return graph.entries[id].kind == "expand" and graph.entries[id].data.success): break
			began = n
			proof.append_array(graph.by_year[n])
		if began < part.first:
			key = "continue"
			fields.merge({"at":graph.calendar.date(began),"years":Prose.amount(part.last-began+1),"pop":Prose.amount(part.finish.pop)})
	_add(key,fields,part.finish.ids,proof)
	var best = 0
	var refs = []
	var names = {}
	for id in part.start.ids: names[graph.entries[id].country] = id
	for id in part.finish.ids:
		var e = graph.entries[id]
		if e.country not in names or e.kind!="settlement": continue
		var old = graph.entries[names[e.country]]
		var before = old.data.get("after",old.data).pop
		if e.data.after.pop-before > best:
			best = e.data.after.pop-before
			fields = {"country":_name(e.country),"gain":Prose.amount(best),"after":Prose.amount(e.data.after.pop),"end":graph.calendar.date(part.last)}
			refs = [old.id,id]
	if best: _add("growth",fields,refs)


func _meeting():
	for x in _rows("border_legacy"):
		if x.country not in subjects or x.year <= selected.front().year: continue
		var f = x.facts
		if f.delta == 0 or f.has("since_zero"): continue
		_add("after_border",{"at":graph.calendar.date(x.year),"region":f.region,"target":f.target,
			"country":_name(x.country),"other":_name(x.actor),
			"effect":"给扩张添了阻力" if f.delta < 0 else "给扩张添了助力",
			"result":f.target+"最终入了版图。" if f.success else "这次未能取得新地。"},x.sources)
		break


func compose(period):
	part = period
	selected = []
	subjects = {}
	heading = ""
	if part.first == 0:
		_opening()
	elif not _border():
		_food()
		_research()
		_withdrawal()
		if not selected:
			if part.claims:
				_frontiers()
				_meeting()
			else: _settled()
	for e in _entries("fall"):
		var line = "%s末，%s人口归零，国家灭亡。原辖 %d 区成为无主地，故都为%s。" % [
			graph.calendar.date(e.round),_name(e.country),e.data.regions.size(),e.data.region]
		selected.append({"topic":"fall","kind":"record","text":line,"refs":[e.id],
			"sources":[e.source,e.id],"year":e.round})
	# 同一卷可能有多条并行的线索，按最后取证年排，保留同年的编排次序。
	for i in selected.size(): selected[i].order = i
	selected.sort_custom(func(a,b): return a.year < b.year if a.year != b.year else a.order < b.order)
	return {"title":heading,"paragraphs":selected}
