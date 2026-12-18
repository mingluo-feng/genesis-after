extends RefCounted
## 编排单国篇章。正文按段落组织，关键出处和补充证据另存，文风不参与模拟。
const C = preload("res://game/history/chronicle.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
static var PATH = preload("res://game/game_files.gd").path("data/history/prose.json")
static var defaults = JSON.parse_string(FileAccess.get_file_as_string(PATH))
var book
var voice
var country
var start
var stop
var _rows = {}
var _receipts = {}
var _pool = []
var _style
var _weights
var _data


static func count(n):
	if n == 0: return "零"
	return "一" if n == 1 else C.year(int(n)).trim_suffix("年")


static func amount(n):
	return "两" if n == 2 else count(n)


static func sorted_ids(graph,ids):
	var entries = {}
	for id in ids:
		if id: entries[id] = graph.entries[id]
	var values = entries.values()
	values.sort_custom(func(a,b): return a.round < b.round if a.round != b.round else a.seq < b.seq)
	return values.map(func(e): return e.id)


func _date(n):
	return C.date(n,voice)


func _get(key):
	return _rows.get(key,[])


func _span(a,b):
	var ids = []
	for n in range(a,b+1):
		if _receipts.has(n): ids.append(_receipts[n].id)
	return ids


func _offer(key,weight,ids,fields={},proof=[],family="",axis=""):
	var refs = sorted_ids(book.graph,ids)
	if refs.is_empty(): return
	var sources = sorted_ids(book.graph,refs+proof)
	var a = book.graph.entries[refs.front()].round
	var b = book.graph.entries[refs.back()].round
	var pair = _style.get("lines",{}).get(key,_data.common[key])
	var period = C.period(a,b,voice)
	fields.merge({"at":_date(a),"end":_date(b),"period":period})
	var line = pair[1].format(fields)
	if key == "memory": line = fields.at+"，"+line
	var score = weight+roundi(0.18*_weights.get(axis,0))
	if a == start and start > 0: score += 23
	if key in ["mine","long_land","terrain"] and a == start and start > 0: score += 50
	_pool.append({"topic":key,"fields":fields,"family":family if family else key,"first":a,"year":b,"score":score,
		"title":pair[0].format(fields),"text":line,"sources":sources,"refs":refs,"order":_pool.size(),
		"pattern":pair[1],"full_period":fields.period==period})


func _beginnings():
	if _get("founding"):
		var first = _get("founding").front()
		_offer("found",200,[first.anchor],{"place":first.facts.region+first.facts.terrain,"pop":amount(first.facts.pop),
			"region":first.facts.region,"terrain":first.facts.terrain})
	for pair in [["first_mine","mine",42],["first_harvest","harvest",30],["scout","trial",8],["custom","custom",62]]:
		var rows = _get(pair[0])
		if pair[0]=="custom":
			rows = rows.filter(func(x): return not C.Receipts.is_action(book.graph.entries[x.anchor]))
		if not rows: continue
		var x = rows.front()
		_offer(pair[1],pair[2],[x.anchor],x.facts.duplicate(),[],"","yield" if pair[1] in ["mine","harvest"] else "")
		if pair[0]=="custom": _pool.back().text = C.Receipts.sentence(_pool.back().text)
		if pair[1] == "mine" and _style.has("ore_balance"):
			var d = book.graph.entries[x.anchor].data
			if d.tools > 0 and d.study_cost > 0 and is_equal_approx(d.mined,d.tools+d.study_cost) and is_equal_approx(d.before.ore,d.after.ore):
				_pool.back().text += _style.ore_balance
	var losses = _get("scout_loss")
	if losses:
		var x = losses.front()
		var f = x.facts
		_offer("loss",68,[x.anchor],{"region":f.region,"before":amount(f.before),"after":amount(f.after)},[],"wound","burden")
	for x in _get("costly_claim"):
		if x.facts.years == 0:
			_offer("wound",81,x.sources,{"region":x.facts.region},[],"wound","bond")
			break


func _record_year(entries):
	var row = C.Receipts.collect(entries)
	if not row: return
	var n = book.graph.entries[row.receipt].round
	var refs = sorted_ids(book.graph,row.refs)
	var family = "岁计" if row.topic=="收支" else "有成" if row.gain else "未果"
	var score = 125 if row.reason else 115 if row.short else 90
	_pool.append({"topic":"receipts","title":row.title,"fields":{"gain":row.gain},
		"family":family,"year":n,"first":n,"score":score,"order":_pool.size(),
		"text":_date(n)+"，"+row.text,"refs":refs,"sources":refs.duplicate()})


func _territory():
	var retreats = _get("retreat")
	if retreats:
		var last_exit = retreats.back()
		_offer("retreat",85,[last_exit.anchor],last_exit.facts.duplicate())
	var claims = _get("claim")
	if not claims: return
	var first = claims.front()
	var last = claims.back()
	var terrain = book.graph.entries[first.anchor].data.terrain
	var chain = []
	for x in claims:
		if book.graph.entries[x.anchor].data.terrain != terrain: break
		chain.append(x.anchor)
	if chain.size() >= 5 and first.year == start:
		var end = book.graph.entries[chain.back()]
		_offer("terrain",78,[first.anchor,end.id],{"region":first.facts.region,"target":end.data.region,
			"times":amount(chain.size()),"terrain":terrain},chain,"territory","choice")
	if stop-last.year >= 3 and _receipts.has(last.year) and _receipts.has(stop):
		var a = _receipts[last.year].data
		var b = _receipts[stop].data
		if a.land == b.land and a.after.pop < b.after.pop:
			_offer("transition",73,[last.anchor,_receipts[stop].id],{"region":last.facts.region,
				"before":amount(a.after.pop),"after":amount(b.after.pop)},_span(last.year,stop),"peak","yield")
	if first.year == last.year:
		_offer("land",48,[first.anchor],first.facts.duplicate(),[],"territory","ranks")
	else:
		_offer("frontier",49,[first.anchor,last.anchor],{"region":first.facts.region,"target":last.facts.region},[],"territory","ranks")
	var run = []
	var longest = []
	for x in claims:
		if run and run.back().year == x.year: continue
		if run and run.back().year+1 != x.year: run = []
		run.append(x)
		if run.size() > longest.size(): longest = run
	if longest.size() >= 4:
		var a = longest.front()
		var b = longest.back()
		_offer("long_land",65,[a.anchor,b.anchor],{"region":a.facts.region,"target":b.facts.region,
			"years":amount(longest.size())},longest.map(func(x): return x.anchor),"territory","ranks")
	for x in _get("return_claim"):
		if x.facts.years == 0: continue
		_offer("retry",72,[x.sources.front(),x.anchor],{"region":x.facts.region,"times":amount(x.facts.failures)},
			x.sources,"retry","credit")
		break
	for x in _get("choice_claim"):
		var f = x.facts
		_offer("choice",39,[x.sources.front(),x.anchor],{"region":f.region,"other":f.alternative,
			"preference":Packs.PREFERENCES.get(f.preference,f.preference)},x.sources,"choice","choice")
		if not f.years and _style.has("same_choice"):
			_pool.back().text = _style.same_choice.format({"at":_date(x.year),"region":f.region,
				"other":f.alternative,"preference":Packs.PREFERENCES.get(f.preference,f.preference)})
		break
	for x in _get("unchanged_population"):
		if x.facts.lost > 0 or x.facts.sent <= 0: continue
		var matched = claims.filter(func(row): return row.anchor in x.sources)
		if not matched: continue
		var site = matched.front()
		_offer("balance",70,[site.anchor,x.anchor],{"region":site.facts.region},x.sources,"balance","yield")
		break


func _food():
	var idle = _get("fallow")
	if idle:
		var x = idle.front()
		var limits = x.facts.limits
		var reason = "、".join(limits)+"。" if limits else ""
		if reason and _style.has("constraint"): reason = _style.constraint.format({"limit":reason})
		_offer("idle",88,[x.anchor],{"limit":reason})
		# 同一场歉收按持续时间写。遇到断粮的那年，留给下文交代。
		var through = x.year
		for n in range(x.year+1,stop+1):
			var e = _receipts.get(n)
			if not e or e.data.before.pop == 0 or e.data.harvest or e.data.short or e.data.get("field_share",e.data.shares[0]) != 100: break
			through = n
		if through > x.year:
			var item = _pool.back()
			var rest = _receipts[through].data.after.food
			item.text += ("次年" if through == x.year+1 else "直到"+_date(through))+"仍是全力务农，依旧颗粒无收。"
			if rest > 0 and rest < _receipts[x.year].data.after.food:
				item.text += "到这年岁末，存粮只剩 "+C.num(rest)+" 粮。"
			item.year = through
			item.refs.append(_receipts[through].id)
			item.sources = _span(x.year,through)
	var failures = _get("famine")
	if failures:
		var a = failures.front()
		var b = a
		var lost = 0
		var evidence = []
		for x in failures:
			if x.year > b.year+1: break
			b = x
			lost += x.facts.lost
			evidence.append_array(x.sources)
		_offer("hunger" if a != b else "famine",110,[a.anchor,b.anchor],{"lost":amount(lost)},evidence)
		if b.year < stop:
			var next = _receipts.get(b.year+1)
			if next and next.data.before.pop > 0 and next.data.eat > 0 and next.data.short == 0 and next.data.after.food == 0 and _receipts[b.year].data.after.food == 0:
				_offer("relief",95,[next.id],{},b.sources)
	var empty = _get("empty_stores")
	if empty:
		var x = empty.back()
		var d = book.graph.entries[x.anchor].data
		if x.facts.years >= 5 and d.eat > 0 and d.short == 0:
			_offer("bare",64,[x.anchor],{"years":amount(x.facts.years)},book.evidence(x).map(func(e): return e.id),"","ranks")
	var decline = []
	var best = []
	for e in _receipts.values():
		if e.round <= start: continue
		var previous = _receipts.get(e.round-1)
		if previous and e.data.after.food < previous.data.after.food:
			if not decline: decline.append(previous.id)
			decline.append(e.id)
			if decline.size() > best.size(): best = decline
		else: decline = []
	if best.size() >= 3:
		_offer("decline",32,[best.front(),best.back()],{},best,"","yield")
	for x in _get("last_ration"):
		_offer("last",140,[x.sources.front(),x.anchor],{"short":C.num(x.facts.short)})
		if x.year == start and _receipts.has(x.year-1):
			var prev = _receipts[x.year-1]
			if prev.data.before.pop > 0 and prev.data.harvest == 0 and prev.data.after.food > 0:
				var item = _pool.back()
				item.text = "上年田里没有收成，留下的 "+C.num(prev.data.after.food)+" 粮成了开年的家底。"+item.text
				item.sources.push_front(prev.id)
		break
	var zero = stop+1
	for n in range(stop,maxi(1,start)-1,-1):
		if not _receipts.has(n) or _receipts[n].data.after.pop != 0: break
		zero = n
	if zero <= stop:
		if zero == start and _receipts[zero].data.before.pop == 0 and (not _receipts.has(zero-1) or _receipts[zero-1].data.after.pop == 0):
			_offer("vacant",130,[_receipts[zero].id,_receipts[stop].id],{},_span(zero,stop))
		else:
			if not _get("last_ration"): _offer("end_land",140,[_receipts[zero].id])
			if zero < stop:
				_offer("silence",130,[_receipts[stop].id],{"years":stop-zero},_span(zero,stop))
	var spill = _get("overflow")
	if spill: _offer("overflow",60,[spill.front().anchor],{},spill.front().sources,"","yield")


func _research():
	var discoveries = _get("discovery")
	var uses = _get("first_use")
	var previous_use = null
	if discoveries and start > 0:
		var earlier = book.select(country,0,start-1,"first_use")
		if earlier: previous_use = earlier.back()
	for x in discoveries:
		var matched = uses.filter(func(row): return x.anchor in row.sources)
		var fields = {"level":count(x.facts.level)}
		var group = "latest" if x == discoveries.back() and x != discoveries.front() else "change"
		if matched:
			var u = matched.front()
			var repeat = previous_use and previous_use.year < x.year
			var proof = x.sources+u.sources
			if repeat: proof.append_array(previous_use.sources)
			_offer("return_use" if repeat else "use",93,[x.anchor,u.anchor],fields,proof,group,"craft")
			previous_use = u
		else:
			_offer("discovery",91,[x.anchor],fields,x.sources,group,"credit")
	for row in uses:
		if book.graph.entries[row.sources.front()].round < start:
			_offer("first_use",74,[row.anchor],{"level":count(row.facts.level)},row.sources,"change","craft")
	for row in _get("adoption"):
		if not uses and not discoveries:
			_offer("adoption",58,[row.anchor],{"level":count(row.facts.level)},row.sources)
	var began = -1
	var studied = false
	var gap = -1
	for n in range(1,stop+1):
		var e = _receipts.get(n)
		if not e or e.data.before.pop == 0:
			studied = false
			gap = -1
			continue
		if e.data.study > 0:
			if gap >= 0 and n-gap >= 5 and n >= start:
				if gap >= start:
					_offer("resume",42 if _weights.get("craft",0) < 80 else 67,[_receipts[gap].id,e.id],
						{"period":C.period(gap,n-1,voice),"years":amount(n-gap)},_span(gap,n),"lull","craft")
				else: _offer("renew",50,[e.id],{},_span(gap,n),"lull","craft")
			if not studied or gap >= 0: began = n
			studied = true
			gap = -1
		elif studied and gap < 0: gap = n
	if gap >= 0 and stop-maxi(gap,start) >= 4:
		var a = maxi(gap,start)
		_offer("pause",48,[_receipts[a].id,_receipts[stop].id],{"years":amount(stop-a+1)},_span(a,stop),"lull","craft")
	if studied and gap < 0 and began >= 0 and stop-began >= 2 and not discoveries:
		_offer("research",42,[_receipts[stop].id],{"years":amount(stop-began+1)},_span(began,stop),"","craft")


func _people(memories):
	var peaks = _get("population_peak")
	if peaks:
		var peak = peaks.back()
		_offer("later" if peaks.size() > 1 else "peak",57,[peak.anchor],{"pop":amount(peak.facts.pop)},peak.sources,"peak","bond")
	for row in memories:
		if row.world or row.key not in ["surpass","alternative","balance","sequel"]: continue
		var score = {"surpass":86,"alternative":76,"balance":49,"sequel":63}[row.key]
		var family = {"surpass":"peak","alternative":"choice","balance":"balance","sequel":"latest"}[row.key]
		_offer("memory",score,[row.anchor],{"name":row.name,"text":row.text},row.sources,family,row.axis)
		_pool.back().memory_key = row.key
		if _style.get("lines",{}).get("memory",_data.common.memory) == _data.common.memory:
			var bridge = {
				"alternative":"，{place}终于入了版图。「{name}」的故事，还得从{old}说起。",
				"balance":"，又见「{name}」里那一幕。",
				"surpass":"，旧事「{name}」有了下文。",
				"sequel":"，再翻「{name}」，前后的进境便可对读。"}
			var lead = _date(row.year)+_style.get("recall_"+row.key,bridge[row.key]).format({"name":row.name,"old":_date(row.start),
				"place":book.graph.entries[row.anchor].data.get("region","")})
			_pool.back().text = lead+row.text
		_pool.back().refs = sorted_ids(book.graph,row.citations+[row.anchor])
		if row.key == "surpass" and row.start >= start:
			_pool.back().echo = row.origin
	if _receipts.has(stop) and _receipts[stop].data.after.pop > 0:
		_offer("quiet",0,[_receipts[stop].id],{"pop":amount(_receipts[stop].data.after.pop)})


func _arrange():
	_pool.sort_custom(func(a,b): return a.score > b.score if a.score != b.score else a.order < b.order)
	var selected = []
	var families = {}
	var anchors = {}
	var echo = {}
	var limit = 6 if start == 0 and stop > 10 else 4
	for item in _pool:
		if families.has(item.family) or (item.score < 30 and selected): continue
		if item.topic == "mine" and families.has("last"): continue
		if item.topic in ["trial","harvest"] and selected.size() >= 2: continue
		if item.family == "lull" and families.has("peak") and item.score < 60: continue
		if families.has("territory") and item.topic == "trial": continue
		if item.topic == "retry" and families.has("wound") and start == 0 and stop > 10: continue
		if item.refs.any(func(id): return anchors.has(id)):
			if item.topic != "wound" or not echo or not item.refs.has(echo.echo): continue
			# 前文已经写出同一次折损，回顾段接着写后果，省去重复的起因和编号。
			var seed = book.graph.entries[echo.echo]
			var pair = _style.get("lines",{}).get("echo",_data.common.echo)
			echo.text = pair[1].format({"site":seed.data.region,
				"when":_date(echo.year),"years":amount(echo.year-seed.round)})
			echo.refs = [echo.refs.back()]
		if item.has("echo"): echo = item
		if item.topic == "memory" and families.has("named"): continue
		if item.topic == "memory": families.named = true
		families[item.family] = true
		for id in item.refs: anchors[id] = true
		selected.append(item)
		if selected.size() == limit: break
	var title = ""
	for p in selected:
		if p.topic not in ["found","silence","quiet"]:
			title = p.title
			break
	if not title and selected: title = selected.front().title
	selected.sort_custom(func(a,b):
		if a.year != b.year: return a.year < b.year
		return book.graph.entries[a.refs.back()].seq < book.graph.entries[b.refs.back()].seq)
	var passages = []
	if stop-start >= 15:
		var original = _pool
		_pool = _pool.duplicate(true)
		passages = preload("res://game/history/history_volume.gd").new().build(self,selected)
		_pool = original
	if passages:
		selected = []
		for p in passages: selected.append_array(p.items)
		selected.sort_custom(func(a,b): return a.year < b.year)
	else: passages = _weave(selected)
	var text = passages.map(func(p): return p.text)
	return {"title":title,"form":_style.get("form","纪事"),"paragraphs":selected,
		"passages":passages,"text":"\n\n".join(text)}


# 把两桩相隔多年的事接起来时，先查中间的逐年结算。没有凭据就不补因果。
func _context(item,rows):
	var a = item.first
	var b = item.year
	if item.topic in ["long_land","terrain","frontier"] and b-a >= 3 and not rows.any(func(p): return p.get("memory_key") == "balance"):
		var unchanged = 0
		var proof = []
		for row in _get("unchanged_population"):
			if row.year < a or row.year > b or row.facts.lost or not row.facts.sent: continue
			unchanged += 1
			proof.append_array(row.sources)
		if unchanged >= 2:
			item.fields["balanced"] = unchanged
			item.text += _style.get("balance_span","其间有{times}年，外派与新生恰好相抵，年末人数与上年相同。").format({"times":amount(unchanged)})
			item.sources = sorted_ids(book.graph,item.sources+proof+_span(a,b))
	if item.topic in ["discovery","use"]:
		var began = a
		while _receipts.has(began-1) and _receipts[began-1].data.study > 0: began -= 1
		if a-began >= 2 and _receipts[a].data.study > 0:
			var opening = _style.get("effort","从{since}算起，研究已接连推进了{years}年。")
			item.began = began
			item.text = opening.format({"since":_date(began),"years":amount(a-began+1)})+item.text
			item.sources = sorted_ids(book.graph,item.sources+_span(began,a))
	if item.topic == "bare":
		var since = b
		while _receipts.has(since-1):
			var d = _receipts[since-1].data
			if d.short or d.eat <= 0 or d.after.food > 0: break
			since -= 1
		if b-since >= 4 and _receipts.has(since-1) and _receipts[since-1].data.short > 0:
			item.fields["fed"] = b-since+1
			item.text += _style.get("fed_span","自{since}起，连续{years}年，口粮年年分足，仓里却从未留下余粮。").format({
				"since":_date(since),"years":amount(b-since+1)})
			item.sources = sorted_ids(book.graph,item.sources+_span(since-1,b))


# 由人口重新超过开国数，接到下一个相距较远的转折。逐年核验疆域和人数。
func _settled(prev,item):
	if prev.get("memory_key") != "surpass": return ""
	var a = prev.year
	var b = item.get("began",item.first)-1
	if b-a < 5: return ""
	var first = _receipts[a].data
	var last = _receipts[b].data
	if first.after.pop >= last.after.pop: return ""
	for n in range(a+1,b+1):
		if _receipts[n].data.land != first.land or not _receipts[n].data.after.pop: return ""
	if _get("retreat").any(func(x): return a < x.year and x.year <= b): return ""
	item.sources = sorted_ids(book.graph,item.sources+_span(a,b))
	var line = _style.get("settled","此后直到{end}，疆域未变，年末在册人口却从{before}人增至{after}人。")
	return line.format({"end":_date(b),"before":amount(first.after.pop),"after":amount(last.after.pop)})


func _thread(item):
	match item.topic:
		"memory": return "people" if item.memory_key == "surpass" else ("study" if item.memory_key == "sequel" else "land")
		"frontier","terrain","trial","land","long_land","retry","choice","balance","transition","retreat": return "land"
		"idle","last","hunger","famine","relief","bare","silence","vacant","decline","harvest","overflow": return "food"
		"resume","pause","discovery","adoption","first_use","return_use","renew","use","research": return "study"
	return "people"


# 在转折处分段，保留同一事件的起因与结果。短篇连写，较长篇章每段至少两则。
func _break_at(rows):
	# 两年连续回执分段，前一年的族录引句紧随当年岁计。
	for i in range(1,rows.size()):
		if rows[i].topic=="receipts" and rows[i-1].topic=="receipts" and rows[i].year>rows[i-1].year:
			return i
	if rows.size() < 4: return -1
	var best = -1
	var score = -INF
	for i in range(2,rows.size()-1):
		var prev = rows[i-1]
		var next = rows[i]
		var value = mini(8,maxi(0,next.first-prev.year))-abs(i*2-rows.size())*2
		if _thread(prev) != _thread(next): value += 10
		if next.topic in ["hunger","famine","idle","use","long_land","terrain"]: value += 5
		if next.topic in ["silence","relief","bare"] or prev.topic == "idle": value -= 20
		if next.first == prev.year: value -= 3
		if value > score:
			best = i
			score = value
	return best


func _weave(selected):
	# 先交代覆盖多年、横跨数件史事的背景。原有证据索引仍按确认年份排列。
	var rows = selected.duplicate()
	for span in selected:
		if span.topic not in ["long_land","frontier"]: continue
		var index = rows.find(span)
		var pos = index
		while pos > 0 and rows[pos-1].first > span.first: pos -= 1
		if pos < index:
			rows.remove_at(index)
			rows.insert(pos,span)
	var split = _break_at(rows)
	var passages = []
	var prev = null
	for i in rows.size():
		var item = rows[i]
		_context(item,rows)
		if i == 0 or i == split:
			passages.append({"text":"","items":[],"refs":[],"sources":[]})
		var p = passages.back()
		var line = item.text
		if prev:
			var gap = item.first-prev.year
			var at = _date(item.first)
			if prev.year > 0 and line.begins_with(at+"，") and i != split and gap in [0,1] and prev.topic != "idle" and not item.has("memory_key"):
				line = ("同年" if gap == 0 else "次年")+line.substr(at.length())
			if prev.topic == "use" and item.topic == "frontier" and gap > 0:
				line = "新农法用上之后，疆域也有了变化。"+line
			elif item.topic == "resume" and gap < 0:
				if prev.topic == "decline" and prev.first >= item.first:
					line = "这几年的粮账，正夹在研究停顿的那一段里。"+line
				elif _thread(prev) == "land":
					line = _style.get("paused_during_claim","拓地之时，研究却有过一段停顿。")+line
			elif gap < 0 and item.year < prev.year and item.first > prev.first:
				if item.topic == "decline":
					line = _style.get("decline_during_claim","同期的粮账又是另一番光景。")+line
				elif not item.has("memory_key"): line = "其间，"+line
			line = _settled(prev,item)+line
		p.text += line
		p.items.append(item)
		p.refs.append_array(item.refs)
		p.sources.append_array(item.sources)
		prev = item
	for p in passages:
		p.refs = sorted_ids(book.graph,p.refs)
		p.sources = sorted_ids(book.graph,p.sources)
	return passages


func compose(material,memory,views,cid,first,last,calendar,data=defaults,reader=""):
	book = material
	voice = calendar
	country = cid
	start = first
	stop = last
	_data = data
	_rows = {}
	_receipts = {}
	_pool = []
	if not reader:
		reader = book.graph.entries[book.select(cid,0,last,"founding").front().anchor].civilization
	_style = data.profiles.get(reader,{})
	_weights = views.profile(reader).weights
	for n in range(1,last+1):
		var entries = []
		for id in book.graph.by_year[n]:
			var e = book.graph.entries[id]
			if e.country != cid: continue
			entries.append(e)
			if e.kind == "settlement": _receipts[n] = e
		if n>=start: _record_year(entries)
	for x in book.select(cid,first,last):
		if x.actor != cid: continue
		if not _rows.has(x.topic): _rows[x.topic] = []
		_rows[x.topic].append(x)
	_beginnings()
	_territory()
	_food()
	_research()
	_people(memory.select(cid,first,last,reader,true))
	return _arrange()
