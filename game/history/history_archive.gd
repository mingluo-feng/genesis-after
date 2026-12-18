extends RefCounted
## 卷目与检索都使用同一份封存索引。只保留记录编号和汇总，不读当前领主或国家状态。
const C = preload("res://game/history/chronicle.gd")
const Ledger = preload("res://game/history/event_evidence.gd")
const Preferences = preload("res://simulation/countries/civilizations.gd").PREFERENCES
const Highlights = preload("res://game/history/history_highlights.gd")
const KINDS = {"founded":"定都","invest":"投入","plan":"产业调整","explore":"探索","expand":"扩张","retreat":"撤守","hold":"守土","fall":"灭国",
	"settlement":"结算","growth":"增长","famine":"饥荒","discovery":"发现","effective":"生效","overflow":"满仓","custom":"自定义"}
var graph
var races
var periods = []
var topics = {}
var regions = {}
var traits = {}
var review_error = ""


func build(index,countries,land):
	graph = index
	races = countries
	periods = []
	topics = {}
	regions = {}
	traits = {}
	var stories = {}
	for region in land: regions[region] = region
	var review = Highlights.new().build(graph)
	review_error = review.error
	for item in review.items:
		# 仍在延续的史事写在最后取证年，避免把后来才有的证据放到早卷。
		if not stories.has(item.last): stories[item.last] = []
		stories[item.last].append(item)
	var previous = {}
	for year in range(graph.cutoff+1):
		if year == 0 or year % 10 == 1:
			periods.append({"first":year,"last":year,"start":previous,"finish":{},"events":[],
				"stories":[],"claims":0,"retreats":0,"released":0,"loss":0,"born":0,"scout_loss":0,"sent":0})
		var part = periods.back()
		part.last = year
		part.stories.append_array(stories.get(year,[]))
		var end = {"pop":0,"land":0,"ids":[]}
		for id in graph.by_year[year]:
			var e = graph.entries[id]
			part.events.append(id)
			if e.kind in ["founded","settlement"]:
				end.pop += e.data.pop if e.kind=="founded" else e.data.after.pop
				end.land += e.data.land
				end.ids.append(id)
			elif e.data.get("operation",e.kind) == "expand" and e.data.success:
				part.claims += 1
				part.sent += e.data.settlers if e.data.has("action_id") else Ledger.dispatched(e.data)
			elif e.kind == "fall":
				end.land -= e.data.regions.size()
				part.released += e.data.regions.size()
			elif e.kind == "retreat": part.retreats += 1
			elif e.data.get("operation",e.kind) == "explore": part.scout_loss += e.data.before.pop-e.data.after.pop
			elif e.kind == "famine": part.loss += e.data.lost
			elif e.kind == "growth": part.born += e.data.after-e.data.before
			var site = place(e)
			if site: regions[site] = site
			for key in e.evidence.traits:
				traits[key] = Preferences.get(key,key)
			for key in e.evidence.accounts:
				if active(e,key): topics[key] = Ledger.label(key,e.evidence.accounts[key])
		part.finish = end
		previous = end
	var prose = preload("res://game/history/world_prose.gd").new().build(graph,races)
	for part in periods:
		part.chapter = prose.compose(part)
	return self


static func place(e):
	var site = e.data.get("region",e.evidence.environment.get("region",""))
	return site if site is String else ""


static func at_place(e,region):
	return region in e.data.regions if e.kind == "fall" else place(e) == region


static func neighbor(e,region):
	if e.kind not in ["explore","expand"]: return {}
	for row in e.data.check.get("neighbors",e.evidence.decision.get("neighbors",[])):
		if row.region == region: return row
	return {}


static func active(e,key):
	var row = e.evidence.accounts.get(key)
	return row != null and (row.before != row.after or row.flows.values().any(func(v): return v != 0))


func caption(e):
	return races[e.country].name+" · "+KINDS.get(e.kind,e.kind)+place(e)


func search(filters):
	var found = []
	var region = filters.get("region","")
	var country = filters.get("country","")
	var key = filters.get("resource","")
	var trait_key = filters.get("trait","")
	var words = Array(filters.get("text","").strip_edges().split(" ",false))
	var first = maxi(0,filters.get("first",0))
	var last = mini(graph.cutoff,filters.get("last",graph.cutoff))
	for n in range(first,last+1):
		for id in graph.by_year[n]:
			var e = graph.entries[id]
			if country and country not in e.evidence.parties: continue
			if region and not at_place(e,region) and not neighbor(e,region): continue
			if key and not active(e,key): continue
			if trait_key and not e.evidence.traits.has(trait_key): continue
			if not words.is_empty():
				var content = " ".join([C.ref_no(e),id,caption(e),e.kind,e.evidence.rule,C.describe(e)])
				if not words.all(func(word): return content.containsn(word)): continue
			found.append(id)
	return found


# 专题按原始流水归集，净值为零的收支也能找到。结果类记录不重复扣款。
func ledger(part,key,country=""):
	var result = {"ids":[],"plus":0.0,"minus":0.0,"flows":{},"by_country":{}}
	for id in part.events:
		var e = graph.entries[id]
		if country and country != e.country: continue
		if not active(e,key): continue
		result.ids.append(id)
		var row = e.evidence.accounts[key]
		result.by_country[e.country] = result.by_country.get(e.country,0.0)+row.after-row.before
		for reason in row.flows:
			var amount = row.flows[reason]
			if not amount: continue
			result.flows[reason] = result.flows.get(reason,0.0)+amount
			if amount > 0: result.plus += amount
			else: result.minus -= amount
	return result


func gazetteer(region):
	var result = {"ids":search({"region":region}),"local":0,"nearby":0,"claim":"","vacated":"","visitors":[]}
	for id in result.ids:
		var e = graph.entries[id]
		if not at_place(e,region):
			result.nearby += 1
			continue
		result.local += 1
		if e.country not in result.visitors: result.visitors.append(e.country)
		if e.kind == "founded" or (e.data.get("operation",e.kind) == "expand" and e.data.success):
			result.claim = id
			result.vacated = ""
		elif e.kind in ["retreat","fall"]:
			result.claim = ""
			result.vacated = id
	return result


func influence(key,country=""):
	var result = {"ids":[],"changed":[],"same":0,"unknown":0,"claims":{}}
	for id in search({"trait":key}):
		var e = graph.entries[id]
		if country and e.country != country: continue
		result.ids.append(id)
		var row = e.evidence.traits[key]
		if not row is Dictionary or not row.has("changed") or not row.has("without"):
			result.unknown += 1
		elif row.changed:
			result.changed.append(id)
			for edge in graph.outgoing.get(id,[]):
				if edge.rule == "scouted" and graph.entries[edge.to].data.success:
					result.claims[id] = edge.to
					break
		else:
			result.same += 1
	return result
