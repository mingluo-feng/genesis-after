extends RefCounted
## 编者只读给定截止点的关联索引。起点、可以下判断的年份与最后一条依据分别保存。
const C = preload("res://game/history/chronicle.gd")
static var CONFIG = preload("res://game/game_files.gd").path("data/history/highlights.json")
const CATEGORIES = {"turn":"转折","record":"纪录","anomaly":"异常","continuity":"延续","recovery":"复兴","legacy":"遗产"}
const LIMITS = {"window":[1,100],"baseline":[3,31],"deviation_percent":[1,1000],"minimum_change":[1,10000],
	"run":[2,100],"decline_percent":[1,100],"recovery_years":[1,100],"legacy_years":[1,1000]}
var items = []
var rules
var graph
var records = {}
var error = ""


static func _integer(value,limits):
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(value) and value >= limits[0] and value <= limits[1] and value == floorf(value)


static func problem(config):
	if not config is Dictionary or not config.get("weights") is Dictionary:
		return "需要史事选读取舍参数和各类权重。"
	if config.size() != LIMITS.size()+1 or config.weights.size() != CATEGORIES.size():
		return "参数缺失或包含未识别项。"
	for key in LIMITS:
		if not _integer(config.get(key),LIMITS[key]):
			return "%s 应在 %d 至 %d 之间取整数。" % [key,LIMITS[key][0],LIMITS[key][1]]
	for category in CATEGORIES:
		if not _integer(config.weights.get(category),[0,35]):
			return CATEGORIES[category]+"的权重应为 0 至 35 的整数。"
	return ""


func build(index,config=null):
	graph = index
	items.clear()
	if config == null:
		config = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	error = problem(config)
	if error:
		return self
	rules = config.duplicate(true)
	for key in LIMITS:
		rules[key] = int(rules[key])
	records.clear()
	var claims = []
	for year in graph.by_year:
		for id in year:
			var e = graph.entries[id]
			match e.kind:
				"founded":
					records[e.country] = [e]
				"settlement":
					if records.has(e.country):
						records[e.country].append(e)
				"famine":
					if e.data.after == 0 and e.data.before > 0:
						_last_people(e)
				"effective":
					_agriculture(e)
			if e.kind == "founded" or (e.data.get("operation",e.kind) == "expand" and e.data.success):
				claims.append(e)
	for claim in claims:
		_border(claim,records.get(claim.country,[]))
	for cid in records:
		_country(records[cid])
	items.sort_custom(_higher)
	return self


static func _higher(a,b):
	if a.score != b.score: return a.score > b.score
	if a.confirmed != b.confirmed: return a.confirmed < b.confirmed
	return a.key < b.key


func select(cid="",category=""):
	return items.filter(func(item): return (not cid or item.country == cid) and (not category or item.category == category))


func series(item):
	var rows = records[item.country]
	var key = {"harvest":"产粮","land_run":"地区数","empty_run":"余粮","research_run":"新增研究",
		"farm_legacy":"已生效改良等级","first_use":"已生效改良等级"}.get(item.topic,"人口")
	var first = item.start
	for id in item.sources:
		first = mini(first,graph.entries[id].round)
	if item.topic in ["peak","zero"]: first = 0
	var last = item.last-1 if item.topic == "border_legacy" else item.last
	var points = []
	for e in rows:
		if e.round<first: continue
		if e.round>last: break
		var d = e.data
		var value
		match key:
			"产粮": value = d.harvest
			"地区数": value = d.land
			"余粮": value = d.after.food
			"新增研究": value = d.study
			"已生效改良等级": value = d.before.level
			_: value = _population(e)
		points.append({"id":e.id,"year":e.round,"value":value})
	return {"label":key,"points":points}


func _story(category,topic,anchor,confirmed,title,text,reason,sources,ratio=0.0,metrics={}):
	var ids = []
	var seen = {}
	var countries = {}
	var latest = 0
	for entry in sources:
		if seen.has(entry.id): continue
		seen[entry.id] = true
		ids.append(entry.id)
		countries[entry.country] = true
		latest = maxi(latest,entry.round)
	assert(seen.has(anchor.id) and confirmed >= anchor.round and confirmed <= latest and latest <= graph.cutoff)
	var parts = {"类别":int(rules.weights[category]),"相对幅度":roundi(40.0*ratio/(1.0+ratio)),
		"跨度":mini(15,latest-anchor.round),"跨国":10 if countries.size() > 1 else 0}
	var score = 0
	for n in parts.values(): score += n
	items.append({"key":topic+"/"+anchor.id,"category":category,"topic":topic,"country":anchor.country,
		"anchor":anchor.id,"start":anchor.round,"confirmed":confirmed,"last":latest,"title":title,
		"text":text,"reason":reason,"sources":ids,"parts":parts,"score":score,"metrics":metrics})


func _last_people(e):
	var receipt = graph.entries.get(e.source)
	if not receipt or receipt.kind != "settlement": return
	var d = receipt.data
	var sources = [receipt,e]
	for edge in graph.links(receipt.id,true,["condition"]):
		if edge.rule in ["allocation","capacity"]:
			sources.push_front(graph.entries[edge.from])
	_story("turn","zero",e,e.round,"最后的口粮",
		"当年需要 %s 粮，实际供给 %s。缺口 %s 使最后 %d 人离开人口簿。" % [
			C.num(d.eat),C.num(d.eat-d.short),C.num(d.short),e.data.lost],
		"结算前尚有人口，缺粮减员后归零。此前的产业比例和用地只说明结算条件。",sources,1.0)


func _agriculture(active):
	var discovery = graph.entries.get(active.source)
	if not discovery or discovery.kind != "discovery": return
	var uses = []
	var confirmed = -1
	for edge in graph.links(active.id,false,["condition"]):
		if edge.rule != "yield": continue
		var harvest = graph.entries[edge.to]
		uses.append(harvest)
		if confirmed < 0 and uses.size() >= 2 and harvest.round-active.round >= rules.legacy_years:
			confirmed = harvest.round
	if uses.is_empty(): return
	var first = uses.front()
	var p = first.evidence.inputs
	_story("turn","first_use",discovery,first.round,"改良走进田间",
		"%s研究达标，%s开始采用 %d 级农法。到%s，有 %s 单位平原投入实际用上了改良。" % [
			graph.calendar.date(discovery.round),graph.calendar.date(active.round),active.data.level,graph.calendar.date(first.round),C.num(p.equipped)],
		"研究达标后，还须在结算中看到配备农具的实际投入，才确认农法得到应用。",[discovery,active,first])
	if confirmed >= 0:
		_story("legacy","farm_legacy",active,confirmed,"沿用多年的农法",
			"从%s到%s，共有 %d 年的平原生产用到 %d 级农法。" % [
				graph.calendar.date(first.round),graph.calendar.date(uses.back().round),uses.size(),active.data.level],
			"生效至少 %d 年后仍有使用记录。只累计确实应用改良的年份，不要求逐年连续。" % rules.legacy_years,
			[discovery,active]+uses,0.0,{"uses":uses.size()})


func _border(claim,rows):
	for edge in graph.links(claim.id,false,["condition"]):
		if edge.rule != "border": continue
		var later = graph.entries[edge.to]
		var years = later.round-claim.round
		if later.country == claim.country or years < rules.legacy_years: continue
		var sources = [claim]
		var region = claim.data.region
		var title = region+"留下的边界"
		var text = "%s%s%s。" % [graph.calendar.date(claim.round),"定都于" if claim.kind == "founded" else "取得",region]
		# 只向前查到对方行动前，不能用本年稍后的结算解释先前的行动。
		var prior = later.round-1-(rows[0].round if rows else 0)
		var zero = -1
		if prior >= 0 and prior < rows.size() and rows[prior].round > claim.round and rows[prior].round == later.round-1 and _population(rows[prior]) == 0:
			var i = prior
			while i>0 and rows[i-1].round>claim.round and _population(rows[i-1])==0: i -= 1
			zero = rows[i].round
			title = region+" · 人去界存"
			text += "%s末人口归零，直到对方行动前仍未恢复。" % graph.calendar.date(zero)
			sources.append(rows[i])
			if prior != i: sources.append(rows[prior])
		sources.append(later)
		text += "到%s，另一国向%s扩张，%s。" % [graph.calendar.date(later.round),later.data.region,edge.reason]
		_story("legacy","border_legacy",claim,later.round,title,text,
			"时隔 %d 年，这块领土仍影响他国的扩张判定。取间隔至少 %d 年的首例，修正值本身不能决定成败。" % [years,rules.legacy_years],
			sources,0.0,{"years":years,"other":later.country,"zero":zero})
		break


static func _population(e):
	return int(e.data.pop if e.kind == "founded" else e.data.after.pop)


func _country(rows):
	if rows.size() < 2: return
	var peak = rows[0]
	var previous = null
	var high = rows[0]
	var low = rows[0]
	var gain = 0
	var endpoint = -1
	var years = {"land_run":[],"research_run":[],"empty_run":[]}
	for n in range(1,rows.size()):
		var e = rows[n]
		var d = e.data
		var pop = _population(e)
		if e.round != rows[0].round+n: break
		if pop > _population(peak):
			previous = peak
			peak = e
		if n >= rules.window:
			var delta = pop-_population(rows[n-rules.window])
			if delta > gain and _population(rows[n-rules.window]) > 0:
				endpoint = n
				gain = delta
		if pop < _population(low):
			low = e
		if pop >= _population(high):
			_recovery(high,low,e)
			high = e
			low = e
		if d.before.pop > 0 and n > rules.baseline:
			_anomaly(rows,n)
		if n >= rules.run*2 and pop > 0:
			_shift(rows,n)
		var activity = {"land_run":d.land > rows[n-1].data.land,"research_run":d.study > 0,"empty_run":d.after.food == 0}
		for topic in years:
			if pop > 0 and activity[topic]:
				years[topic].append(e)
			else:
				_run(topic,years[topic])
				years[topic].clear()
	for topic in years:
		_run(topic,years[topic])
	if previous:
		var old = _population(previous)
		_story("record","peak",peak,peak.round,"人口新高 · %d 人" % _population(peak),
			"前一次纪录是%s的 %d 人。到%s，年末人口首次达到 %d 人。" % [
				graph.calendar.date(previous.round),old,graph.calendar.date(peak.round),_population(peak)],
			"比较建国和逐年结算的人口，仅列截至当前的最高纪录。持平不刷新。",[previous,peak],
			float(_population(peak)-old)/maxi(1,old))
	if endpoint >= 0:
		var start = rows[endpoint-rules.window]
		var finish = rows[endpoint]
		var base = _population(start)
		_story("record","growth_window",start,finish.round,"%d 年人口净增纪录" % rules.window,
			"人口从 %d 人增至 %d 人，净增 %d 人，相当于期初人口的 %s%%。" % [
				base,_population(finish),gain,C.num(snappedf(100.0*gain/base,0.1))],
			"逐年比较长度为 %d 年的完整区间，选净增人数最多的一段。同值取最早，排序另考虑本国期初规模。" % rules.window,
			[start,finish],float(gain)/base,{"base":base,"gain":gain})


func _shift(rows,n):
	# 对照两个等长窗口。前段的最后一年必须拓地，避免同一转折被多次选入。
	var split = n-rules.run
	var start = split-rules.run
	var before = rows[split]
	var after = rows[n]
	if before.data.land <= rows[split-1].data.land or after.data.land != before.data.land:
		return
	var base = _population(before)
	var gain = _population(after)-base
	if base <= 0 or gain <= 0: return
	var expanded = 0
	var grew = 0
	for i in range(start+1,split+1):
		expanded += int(rows[i].data.land > rows[i-1].data.land)
	for i in range(split+1,n+1):
		if rows[i].data.land != before.data.land: return
		grew += int(_population(rows[i]) > _population(rows[i-1]))
	if expanded*2 <= rules.run or grew*2 <= rules.run: return
	_story("turn","settled_growth",rows[split+1],after.round,"疆界停驻，人口增长",
		"此前 %d 年里有 %d 年拓地。自%s起，疆域维持在 %d 区，%d 年间人口从 %d 人增至 %d 人。" % [
			rules.run,expanded,graph.calendar.date(rows[split+1].round),before.data.land,rules.run,base,_population(after)],
		"前段超过半数年份有拓地。后段疆域不变，%d 年中有 %d 年人口增长，且期末净增。两种变化先后出现，原因仍需查证。" % [rules.run,grew],
		rows.slice(start,n+1),float(gain)/base,{"from":base,"gain":gain,"expanded":expanded,"grew":grew})


func _recovery(high,low,finish):
	var peak = _population(high)
	var trough = _population(low)
	var years_below = finish.round-high.round-1
	if peak <= 0 or trough >= peak or years_below < rules.recovery_years: return
	var loss = peak-trough
	if loss*100 < peak*rules.decline_percent: return
	_story("recovery","recovered",low,finish.round,"重返 %d 人" % peak,
		"%s曾有 %d 人，%s降到 %d 人。连续 %d 年低于此前高点后，%s重新达到这个规模。" % [
			graph.calendar.date(high.round),peak,graph.calendar.date(low.round),trough,years_below,graph.calendar.date(finish.round)],
		"低于前峰至少 %d 年，最大回落不低于 %d%%，且已有恢复至前峰的结算。" % [
			rules.recovery_years,rules.decline_percent],[high,low,finish],float(loss)/peak,{"peak":peak,"low":trough})


func _anomaly(rows,n):
	var prior = rows.slice(n-rules.baseline,n)
	var values = []
	for e in prior:
		if e.data.before.pop <= 0: return
		values.append(e.data.harvest)
	values.sort()
	var mid = int(values.size()/2)
	var median = values[mid] if values.size()%2 else (values[mid-1]+values[mid])/2.0
	var event = rows[n]
	var value = event.data.harvest
	var delta = absf(value-median)
	if value >= values.front() and value <= values.back(): return
	if delta < rules.minimum_change or delta*100 < median*rules.deviation_percent: return
	_story("anomaly","harvest",event,event.round,"产粮跃升" if value > median else "产粮骤降",
		"此前 %d 年产粮在 %s 至 %s 之间，中位数为 %s。本年产粮 %s，相差 %s。" % [
			rules.baseline,C.num(values.front()),C.num(values.back()),C.num(median),C.num(value),C.num(delta)],
		"本年产粮超出此前范围，偏离中位数至少 %d 粮且达到中位数的 %d%%。中位数为零时仅用绝对差额。"% [
			rules.minimum_change,rules.deviation_percent],prior+[event],delta/maxf(median,rules.minimum_change),
		{"median":median,"value":value})


func _run(topic,events):
	if events.size() < rules.run: return
	var descriptions = {"land_run":"每年都有新地区入册","research_run":"每年均有新增研究","empty_run":"每年年末仍有人口，粮仓却没有余粮"}
	var titles = {"land_run":"连年拓土","research_run":"研究不辍","empty_run":"空仓度日"}
	_story("continuity",topic,events[0],events[rules.run-1].round,titles[topic]+" · %d 年" % events.size(),
		"从%s到%s，%s。" % [graph.calendar.date(events.front().round),graph.calendar.date(events.back().round),descriptions[topic]],
		"连续 %d 年后才能回溯到起点。此后逐年补充，中断后重新计数。" % rules.run,
		events,0.0,{"years":events.size()})
