extends RefCounted
## 长卷按史事展开。每段对应一个问题，证据可跨年，正文和出处按同一段落索引。
## h 是本次 HistoryProse 编排实例。只用它已截到卷末的材料和封页。
var h
var events
var receipts
var sections = []
var used = {}
var by_kind = {}


func _one(topic):
	for item in h._pool:
		if item.topic == topic: return item
	return null


func _piece(topic,refs,fields,proof=[]):
	h._offer(topic,0,refs,fields,proof)
	return h._pool.pop_back()


func _section(items):
	var rows = []
	var refs = []
	var proof = []
	var lines = []
	for item in items:
		if not item or used.has(item.order): continue
		if item.order < h._pool.size(): used[item.order] = true
		rows.append(item)
		refs.append_array(item.refs)
		proof.append_array(item.sources)
		lines.append(item.text)
	if not rows: return
	var first = rows.front()
	var sort_year = first.first if first.topic in ["long_land","march","turn_inward","terrain"] else rows.back().year
	if first.topic in ["homecoming","bare","old_border","border"]: sort_year = h.stop+1
	sections.append({"text":"".join(lines),"items":rows,"refs":h.sorted_ids(h.book.graph,refs),
		"sources":h.sorted_ids(h.book.graph,proof),"year":sort_year,"pos":sections.size()})


func _value(n):
	return h.amount(int(n))


func _start():
	var founding = _one("found")
	var wound = _one("wound")
	var loss = _one("loss")
	var retry = _one("retry")
	var mine = _one("mine")
	var harvest = _one("harvest")
	var arrival = _one("balance")
	if retry and arrival and retry.refs.back() in arrival.refs:
		arrival = _piece("same_roll",arrival.refs,{},arrival.sources)
		retry.text += arrival.text
		retry.refs = h.sorted_ids(h.book.graph,retry.refs+arrival.refs)
		retry.sources = h.sorted_ids(h.book.graph,retry.sources+arrival.sources)
		arrival = null
	if wound:
		_section([founding,wound])
		if loss and loss.refs[0] not in wound.refs and loss.year == wound.year:
			var e = events[loss.refs[0]]
			var recovery = h._get("return_claim").filter(func(x): return x.facts.region == e.data.region and x.year > e.round)
			if recovery:
				var back = recovery.front()
				_section([_piece("second_wound",[e.id,back.anchor],{"region":e.data.region,
					"old":h._date(e.round),"back":h._date(back.year)},back.sources)])
				if retry and back.anchor in retry.refs: retry = null
	elif loss:
		_section([founding,loss])
	elif retry:
		_section([founding,retry])
		retry = null
	elif founding:
		var peak = _one("peak")
		var births = by_kind.get("growth",[]).filter(func(e): return e.round == 1 and e.data.born == 1)
		if peak and peak.year == 1 and births:
			_section([founding,_piece("first_child",[births.front().id],{"pop":_value(births.front().data.after)},peak.sources)])
		else: _section([founding,peak if peak and peak.year == 1 else harvest])
	if retry and (not wound or not retry.refs.any(func(id): return id in wound.refs)):
		_section([retry])
	if mine:
		var d = receipts[mine.year].data
		if d.harvest == 0 and d.after.food < d.before.food:
			_section([mine,_piece("ore_not_food",[receipts[mine.year].id],{"left":h.C.num(d.after.food)})])
		elif arrival and arrival.year <= mine.year:
			if arrival.year == mine.year:
				_section([arrival,_piece("same_mine",mine.refs,{},mine.sources)])
			else: _section([arrival,mine])
		elif not _one("last"):
			_section([mine,arrival if arrival and arrival.year-mine.year <= 2 else null])
	if arrival and not used.has(arrival.order) and not (wound and arrival.refs.any(func(id): return id in wound.refs)):
		_section([arrival])
	for item in h._pool:
		if item.topic == "custom": _section([item])


func _territory():
	_section([_one("retreat")])
	var claims = h._get("claim")
	if not claims: return
	var stretches = []
	var run = []
	for x in claims:
		if run and run.back().year == x.year: continue
		if run and x.year > run.back().year+1:
			if run.size() >= 4: stretches.append(run)
			run = []
		run.append(x)
	if run.size() >= 4: stretches.append(run)
	var terrain = _one("terrain")
	if terrain: _section([terrain])
	var longest = _one("long_land")
	if longest and not (terrain and terrain.first == longest.first):
		h._context(longest,[longest])
		_section([longest])
	var other = []
	for span in stretches:
		if longest and span.front().year == longest.first: continue
		if terrain and span.front().year == terrain.first: continue
		if span.size() > other.size(): other = span
	if other:
		var a = other.front()
		var b = other.back()
		var before = receipts[a.year-1].data if a.year > 1 else events[h.book.select(h.country,0,0,"founding").front().anchor].data
		_section([_piece("march",[a.anchor,b.anchor],{"region":a.facts.region,"target":b.facts.region,
			"years":_value(other.size()),"before":_value(before.land),"after":_value(b.facts.land)},
			other.map(func(x): return x.anchor)+h._span(a.year-1,b.year)+[receipts[a.year-1].id if a.year > 1 else h.book.select(h.country,0,0,"founding").front().anchor])])
	elif not longest and not terrain and _one("frontier"):
		_section([_one("frontier")])
	var memories = h._pool.filter(func(p): return p.get("memory_key") == "alternative")
	if memories:
		_section([memories.front()])
	elif _one("choice"): _section([_one("choice")])
	var last = claims.back()
	if h.stop-last.year < 6: return
	var a = receipts[last.year].data
	var b = receipts[h.stop].data
	if b.after.pop <= a.after.pop or a.land != b.land: return
	var ending = _one("transition")
	if not ending: return
	var midway = -1
	for n in range(last.year+1,h.stop):
		if receipts[n].data.after.pop >= 2*a.after.pop and a.after.pop > 0:
			midway = n
			break
	if midway > last.year+2 and h.stop-midway >= 3:
		_section([_piece("turn_inward",[last.anchor,receipts[midway].id],{"region":last.facts.region,
			"before":_value(a.after.pop),"after":_value(receipts[midway].data.after.pop),"area":_value(a.land)},
			h._span(last.year,midway))])
		_households(midway)
		_section([_piece("homecoming",[receipts[midway].id,receipts[h.stop].id],{"region":last.facts.region,
			"after":_value(b.after.pop),"food":h.C.num(b.after.food),"years":_value(h.stop-last.year)},
			h._span(last.year,h.stop)+[last.anchor])])
	else: _section([ending])


# 选连续两年里最清楚的一次对照，核对收成、口粮和添丁支出。
func _households(midway):
	var pairs = []
	for birth in by_kind.get("growth",[]):
		var n = birth.round
		if n <= midway or birth.data.born != 1: continue
		var a = receipts[n-1].data
		var b = receipts[n].data
		if a.after.food <= a.before.food or b.after.food >= b.before.food: continue
		if b.paid <= 0 or b.harvest < b.eat or b.after.pop != a.after.pop+1: continue
		pairs.append(birth)
	if pairs.size() < 2: return
	var pick = pairs[pairs.size()/2]
	var n = pick.round
	var proof = []
	for e in pairs: proof.append_array([receipts[e.round-1].id,receipts[e.round].id,e.id])
	_section([_piece("households",[receipts[n-1].id,pick.id],{"people":_value(pick.data.after),
		"times":_value(pairs.size()),"since":h._date(midway),"until":h._date(h.stop)},proof+h._span(midway,h.stop))])


func _learning():
	var change = _one("resume")
	if change: _section([change])
	elif _one("pause"): _section([_one("pause")])
	var seen = {}
	for item in h._pool:
		if item.topic not in ["use","discovery","return_use","first_use","adoption","research","renew"]: continue
		if seen.has(item.topic): continue
		seen[item.topic] = true
		h._context(item,h._pool)
		_section([item])
	var spill = h._get("overflow")
	if spill.size() >= 2:
		var a = spill.front()
		var b = spill.back()
		var ids = []
		for row in spill: ids.append_array(row.sources)
		_section([_piece("spilled",[a.anchor,b.anchor],{"times":_value(spill.size())},ids)])
	elif spill: _section([_one("overflow")])


func _food():
	var idle = _one("idle")
	var last = _one("last")
	var hunger = _one("hunger") if _one("hunger") else _one("famine")
	var relief = _one("relief")
	var bare = _one("bare")
	var decline = _one("decline")
	if idle and (not last or idle.year != last.year): _section([idle])
	elif idle and last:
		last.text = idle.text+last.text
		last.sources = h.sorted_ids(h.book.graph,last.sources+idle.sources)
	if decline and not idle:
		var d = receipts[decline.first].data
		var e = receipts[decline.year].data
		var proof = h._span(decline.first,decline.year)
		var detail = _piece("reserve",[proof.front(),proof.back()],
			{"before":h.C.num(d.after.food),"left":h.C.num(e.after.food)},proof)
		_section([decline,detail])
	if last:
		_section([last])
		_section([_one("silence")])
		_legacy(last)
	elif hunger:
		var from = hunger.first
		var to = hunger.year
		var people = receipts[to].data.after.pop
		var lost = 0
		for x in h._get("famine"):
			if x.year >= from and x.year <= to: lost += x.facts.lost
		var tail
		if people > 0 and lost > 0:
			tail = _piece("roll",[receipts[to].id],{"people":_value(people),"lost":_value(lost)},hunger.sources)
		_section([hunger,tail])
	if relief:
		var decision = null
		for e in by_kind.get("plan",[]):
			if e.round == relief.year and e.data.after[0] == 100 and e.data.before[0] < 100:
				decision = _piece("all_farm",[e.id],{"share":h.C.num(e.data.before[0])})
		_section([decision,relief])
	if bare and (not last or bare.year < last.year):
		h._context(bare,h._pool)
		_section([bare])
	if _one("vacant"): _section([_one("vacant")])


# 一个国家消亡后仍可能成为别国的史料。只写实际参与判定的旧界。
func _legacy(last):
	for x in h.book.select(h.country,last.year+1,h.stop,"border_legacy"):
		var f = x.facts
		if not f.has("since_zero") or f.delta == 0: continue
		var proof = h.book.evidence(x).map(func(e): return e.id)
		var ids = [x.sources.front(),last.refs.back(),x.anchor]
		var loss = h.book.select(h.country,0,last.year,"scout_loss").filter(func(r): return r.facts.region == f.target)
		if loss: ids.append(loss.front().anchor)
		var item = _piece("old_border" if loss else "border",[x.anchor],{
			"region":f.region,"target":f.target,"years":_value(f.since_zero),
			"effect":"添了一重阻力" if f.delta < 0 else "提供了助力",
			"result":"仍归了邻国" if f.success else "未被邻国取得"},proof+ids)
		item.refs = h.sorted_ids(h.book.graph,ids)
		item.foreign = x.anchor
		_section([item])
		break


func _continuity():
	# 长期匮乏中，口粮、人数和统治投入是不同的事实，分别核对。
	if not _one("bare") or _one("bare").year != h.stop: return
	var end = h.stop
	var start = end
	var size = receipts[end].data.after.pop
	if size <= 0: return
	while start >= maxi(1,h.start):
		var d = receipts[start].data
		if d.short or d.eat <= 0 or d.after.food or d.after.pop != size or d.get("field_share",d.shares[0]) != 100: break
		start -= 1
	start += 1
	if end-start < 9: return
	var investments = by_kind.get("invest",[]).filter(func(e): return e.data.stat == "rule" and e.round >= start)
	if investments.size() >= 5:
		var first = investments.front()
		var last = investments.back()
		if first.round < last.round:
			_section([_piece("govern",[first.id,last.id],{"times":_value(investments.size()),
				"people":_value(size),"before":_value(first.data.before),"after":_value(last.data.after)},
				investments.map(func(e): return e.id)+h._span(start,end))])
	var anniversary = h.book.select(h.country,h.start,start-1,"famine")
	if anniversary and end-anniversary.front().year >= 10:
		var origin = anniversary.front()
		var mid = origin.year+10
		if mid >= start and mid < end and not receipts[origin.year].data.after.food:
			_section([_piece("ten_years",[origin.anchor,receipts[mid].id],
				{"people":_value(size)},origin.sources+h._span(origin.year,mid))])


func build(parent,selected):
	h = parent
	events = h.book.graph.entries
	receipts = h._receipts
	for n in range(h.start,h.stop+1):
		for id in h.book.graph.by_year[n]:
			var e = events[id]
			if e.country != h.country: continue
			if not by_kind.has(e.kind): by_kind[e.kind] = []
			by_kind[e.kind].append(e)
	_start()
	_territory()
	_food()
	_learning()
	_continuity()
	for item in selected:
		if item.topic=="receipts" or item.get("memory_key") == "surpass": _section([item])
	# 若篇首触发了独立分篇，保留其依据。单调的短史仍用通常的编排。
	if h.start > 0:
		for row in selected:
			if row.first == h.start and not used.has(row.order) and row.topic in ["mine","land","custom","pause","end_land"]:
				_section([row])
	if sections.size() < 3: return []
	sections.sort_custom(func(a,b): return a.year < b.year if a.year != b.year else a.pos < b.pos)
	return _connect()


# 只把时间和内容都相连的两笔放在一起。接续语保留在阅读层，原始史料不改写。
func _connect():
	var result = []
	for part in sections:
		var bridge = ""
		if result:
			var prev = result.back().items.back()
			var next = part.items.front()
			if prev.topic in ["march","long_land","terrain"]:
				if next.topic == "decline" and next.first >= prev.first and next.year <= prev.year:
					bridge = h._style.get("decline_during_claim","同一时期，粮仓里却是另一番景象。")
				elif next.topic == "resume" and next.first <= prev.year and next.year == prev.year+1:
					bridge = h._style.get("paused_during_claim","这些年拓地频繁，研究却有过一段停顿。")
				elif next.get("memory_key") == "alternative" and next.year <= prev.year:
					bridge = h._style.get("during_choice","这中间还有一桩旧事。")
			elif prev.topic == "turn_inward" and next.get("memory_key") == "surpass" and next.year <= prev.year:
				bridge = h._style.get("during_surpass","其间有一年格外值得记下。")
			elif prev.topic == "retry" and next.topic == "mine" and prev.year == next.year:
				bridge = h._style.get("during_mine","同年还有一件新事。")
		if bridge:
			var prior = result.back()
			prior.text += bridge+part.text
			prior.items.append_array(part.items)
			prior.refs = h.sorted_ids(h.book.graph,prior.refs+part.refs)
			prior.sources = h.sorted_ids(h.book.graph,prior.sources+part.sources)
		else: result.append(part)
	return result
