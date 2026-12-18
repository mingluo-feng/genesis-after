extends RefCounted
## 从 HistoryLinks 的封存页提取可核验事实。每条只使用锚点及更早的证据。
## 不存文案、分量、价值判断或对未来的猜测。连续年份只保存两端，按需展开。
const Ledger = preload("res://game/history/event_evidence.gd")
const Economy = preload("res://simulation/economy/economy.gd")
var graph
var items = []
var by_year = []
var _receipts = {}
var _states = {}


func build(index):
	graph = index
	items = []
	by_year = []
	_receipts = {}
	_states = {}
	return append_sealed()


# 关联索引只追加了新封页时，沿用本卷的首次、连续状态和既往得失。
func append_sealed():
	var states = _states
	for n in range(by_year.size(),graph.by_year.size()):
		var ids = graph.by_year[n]
		by_year.append([])
		for id in ids:
			var e = graph.entries[id]
			if not states.has(e.country):
				states[e.country] = {"seen":{},"runs":{},"failed":{},"prior":"","flows":[],
					"zero":"","last_zero":"","peak":"","sent":0,"lost":0}
				_receipts[e.country] = {}
			var state = states[e.country]
			match e.kind:
				"founded":
					state.prior = id
					state.peak = id
					_add(e,"founding",{"region":e.data.region,"terrain":e.data.terrain,
						"pop":e.data.pop,"food":e.data.food,"ore":e.data.ore})
				"explore","expand":
					_field(e,state,states)
				"retreat":
					_add(e,"retreat",{"region":e.data.region,"reason":e.data.reason})
				"plan":
					_add(e,"allocation",{"before":e.data.before,"after":e.data.after,"reason":e.data.reason})
				"settlement":
					_close(e,state)
				"growth","famine","overflow","discovery","effective":
					_result(e,state)
				"custom":
					_custom(e)
	return self


# 按素材可以成立的年份筛选。country 是叙述主体，actor 是实际行动国。
func select(country="",first=0,last=-1,topic=""):
	var result = []
	var stop = graph.cutoff if last < 0 else mini(graph.cutoff,last)
	for n in range(maxi(0,first),stop+1):
		for item in by_year[n]:
			if country and country != item.country: continue
			if topic and topic != item.topic: continue
			result.append(item)
	return result


func _add(e,topic,facts,prior=[],relation="fact",subject="",span={}):
	var ids = []
	for id in prior:
		if id and id != e.id and id not in ids: ids.append(id)
	ids.append(e.id)
	var country = subject if subject else e.country
	var item = {"topic":topic,"country":country,"actor":e.country,"year":e.round,
		"anchor":e.id,"sources":ids,"facts":facts.duplicate(true),"relation":relation,"span":span}
	items.append(item)
	by_year[e.round].append(item)


# 校验每一年的结算确实存在。拒绝借用其他卷、尚未发生或已过期的编号。
func evidence(item):
	var ids = {}
	var anchor = graph.entries.get(item.anchor)
	if not anchor: return []
	for id in item.sources:
		var e = graph.entries.get(id)
		if not e or e.world != anchor.world or _earlier(anchor,e): return []
		ids[id] = e
	if item.span:
		var rows = _receipts.get(item.country,{})
		for n in range(item.span.start,item.span.end+1):
			if not rows.has(n): return []
			var e = graph.entries[rows[n]]
			if _earlier(anchor,e): return []
			ids[e.id] = e
	var result = ids.values()
	result.sort_custom(_earlier)
	return result


static func _earlier(x,y):
	return x.round < y.round if x.round != y.round else x.seq < y.seq


static func _first(state,key):
	if state.seen.has(key): return false
	state.seen[key] = true
	return true


func _incoming(e,rule,kind):
	for edge in graph.incoming.get(e.id,[]):
		if edge.rule == rule and edge.type == kind:
			return graph.entries[edge.from]
	return {}


func _field(e,state,states):
	var d = e.data
	var facts = {"region":d.region,"terrain":d.terrain,"success":d.success}
	var cost = Ledger.dispatched(d)
	if cost: state.flows.append(e.id)
	if e.kind == "explore":
		if cost > 0:
			state.lost += cost
			facts.lost = cost
			facts.before = d.before.pop
			facts.after = d.after.pop
			facts.fraction = float(cost)/d.before.pop
			_add(e,"scout_loss",facts)
		else:
			facts.first = _first(state,"scout")
			_add(e,"scout",facts)
		return
	_border(e,states)
	facts.food = Economy.quant(Ledger.expansion_food(d))
	if not d.success:
		if not state.failed.has(d.region): state.failed[d.region] = []
		state.failed[d.region].append(e.id)
		_add(e,"repulse",facts)
		return
	if not d.check.has("settlers"): state.sent += cost
	facts.sent = cost
	facts.land = d.after.land
	facts.first = _first(state,"claim")
	_add(e,"claim",facts)
	var scout = _incoming(e,"scouted","condition")
	if scout:
		var loss = scout.data.before.pop-scout.data.after.pop
		if loss > 0:
			_add(e,"costly_claim",{"region":d.region,"lost":loss,"sent":cost,
				"food":facts.food,"years":e.round-scout.round},[scout.id],"sequence")
		for key in scout.evidence.traits:
			var change = scout.evidence.traits[key]
			if change.changed:
				_add(e,"choice_claim",{"region":d.region,"preference":key,"alternative":change.without,
					"years":e.round-scout.round},[scout.id],"sequence")
	if state.failed.has(d.region):
		var failures = state.failed[d.region]
		_add(e,"return_claim",{"region":d.region,"failures":failures.size(),
			"years":e.round-graph.entries[failures.front()].round},failures,"sequence")
		state.failed.erase(d.region)


# 年内扩张发生在结算前。只用当时已经成立的归属和上年以前的人口记录。
func _border(e,states):
	for edge in graph.incoming.get(e.id,[]):
		if edge.rule != "border" or edge.type != "condition": continue
		var claim = graph.entries[edge.from]
		if claim.country == e.country or claim.round >= e.round: continue
		var region = claim.data.region
		var owner = states[claim.country]
		var cited = [claim.id]
		var span = {}
		var facts = {"region":region,"target":e.data.region,"other":e.country,
			"years":e.round-claim.round,"success":e.data.success}
		for neighbor in e.data.check.neighbors:
			if neighbor.region == region and neighbor.country == claim.country:
				facts.delta = neighbor.delta
				break
		if not facts.has("delta"): continue
		if owner.zero and graph.entries[owner.last_zero].round == e.round-1:
			var zero = graph.entries[owner.zero]
			facts.since_zero = e.round-zero.round
			cited.append_array([zero.id,owner.last_zero])
			span = {"start":zero.round,"end":e.round-1}
		_add(e,"border_legacy",facts,cited,"condition",claim.country,span)


static func _pop(e):
	return e.data.pop if e.kind == "founded" else e.data.after.pop


func _run(e,state,topic,active):
	if not active:
		state.runs.erase(topic)
		return
	var run = state.runs.get(topic)
	if not run or run.last != e.round-1:
		run = {"id":e.id,"start":e.round}
		if topic == "land_run": run.base = state.prior
		state.runs[topic] = run
	run.last = e.round
	var facts = {"start":run.start,"years":e.round-run.start+1}
	var sources = [run.id]
	if topic == "land_run":
		sources.push_front(run.base)
		facts.before = graph.entries[run.base].data.land
		facts.after = e.data.land
	if topic == "fallow":
		var plan = _incoming(graph.entries[run.id],"allocation","condition")
		if plan: sources.push_front(plan.id)
		facts.assigned = e.evidence.inputs.assigned[0]
		facts.active = e.evidence.inputs.active[0]
		facts.limits = e.data.limits
	if facts.years > 1 or topic == "fallow":
		_add(e,topic,facts,sources,"sequence","",{"start":run.start,"end":e.round})


func _close(e,state):
	var d = e.data
	var p = e.evidence.inputs
	_receipts[e.country][e.round] = e.id
	var prior = graph.entries.get(state.prior)
	if d.before.pop > 0:
		# 结算期初已扣除本年行动支出。只比较这笔账，不能冒充整年净变化。
		if d.after.pop > 0:
			var food = e.evidence.accounts.food
			_add(e,"stores",{"before":food.before,"after":food.after,
				"change":Economy.quant(food.after-food.before),"harvest":d.harvest,
				"consumed":-food.flows["实际口粮"],"paid":d.paid,"overflow":d.overflow})
		_run(e,state,"fallow",d.get("field_share",d.shares[0]) == 100 and p.assigned[0] > 0 and d.harvest == 0)
		_run(e,state,"empty_stores",d.after.pop > 0 and d.after.food == 0)
		_run(e,state,"research_run",d.study > 0)
		_run(e,state,"land_run",prior and prior.round == e.round-1 and d.land > prior.data.land)
		if d.harvest > 0 and _first(state,"harvest"):
			_add(e,"first_harvest",{"amount":d.harvest})
		if d.mined > 0 and _first(state,"mine"):
			_add(e,"first_mine",{"amount":d.mined})
		var active = _incoming(e,"yield","condition")
		if active and _incoming(active,"activation","cause") and _first(state,"yield/"+active.id):
			_add(e,"first_use",{"level":d.before.level,"equipped":p.equipped,
				"years":e.round-active.round},[active.source,active.id],"condition")
		var peak = graph.entries.get(state.peak)
		if peak and d.after.pop > _pop(peak):
			_add(e,"population_peak",{"old":_pop(peak),"pop":d.after.pop},[peak.id],"comparison")
			state.peak = e.id
	else:
		state.runs.clear()
	if d.after.pop == 0:
		if not state.last_zero or graph.entries[state.last_zero].round != e.round-1:
			state.zero = e.id
		state.last_zero = e.id
	else:
		state.zero = ""
		state.last_zero = ""
	var births = e.evidence.accounts.pop.flows["新增"]
	if prior and prior.round == e.round-1 and births > 0 and _pop(prior) == d.after.pop and births == state.lost+state.sent:
		_add(e,"unchanged_population",{"pop":d.after.pop,"born":births,"sent":state.sent,
			"lost":state.lost},[prior.id]+state.flows,"comparison")
	state.prior = e.id
	state.lost = 0
	state.sent = 0
	state.flows = []


func _result(e,state):
	var d = e.data
	if e.kind == "effective":
		var prior = _incoming(e,"activation","cause")
		if prior: _add(e,"adoption",{"level":d.level},[prior.id],"cause")
		return
	var receipt = _incoming(e,"receipt","cause")
	if not receipt: return
	var source = [receipt.id]
	match e.kind:
		"famine":
			var b = receipt.data
			var facts = {"before":d.before,"lost":d.lost,"after":d.after,"short":d.short,
				"demand":b.eat,"consumed":-receipt.evidence.accounts.food.flows["实际口粮"],
				"fraction":d.short/b.eat,"first":_first(state,"famine")}
			_add(e,"last_ration" if d.after == 0 else "famine",facts,source,"cause")
		"growth":
			_add(e,"growth",{"born":d.born,"after":d.after,"paid":d.paid,
				"first":_first(state,"growth")},source,"cause")
		"overflow":
			_add(e,"overflow",{"amount":d.food,"first":_first(state,"overflow")},source,"cause")
		"discovery":
			_add(e,"discovery",{"level":d.after,"research":d.research},source,"cause")


func _custom(e):
	# 扩展只携带实际提供的数据。净额为零也保留真实发生的收支。
	var flows = {}
	for key in e.evidence.accounts:
		var row = e.evidence.accounts[key]
		if row.flows.values().any(func(v): return v != 0):
			flows[key] = {"label":Ledger.label(key,row),"before":row.before,"after":row.after,"flows":row.flows}
	_add(e,"custom",{"summary":e.data.summary,"rule":e.evidence.rule,"accounts":flows,
		"environment":e.evidence.environment,"traits":e.evidence.traits,"parties":e.evidence.parties})
