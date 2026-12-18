extends RefCounted
## 从单条时间线已封存的页构建。索引只保存事件引用，不写进世界或回放。
const C = preload("res://game/history/chronicle.gd")
const Ledger = preload("res://game/history/event_evidence.gd")
const TYPES = {"cause":"直接因果","condition":"前置条件","association":"史事关联"}
const RESULTS = {"fall":"年末人口归零，国家灭亡，全部辖地转为无主地","famine":"结算中的口粮缺口触发减员","growth":"结算满足人口增长条件",
	"overflow":"结算后超出粮仓容量","discovery":"累计研究达到改良门槛"}
var calendar = preload("res://game/history/world_calendar.gd").new()
var entries = {}
var incoming = {}
var outgoing = {}
var by_year = []
var cutoff = -1
var _continuation = {}


func build(pages,through):
	entries.clear()
	incoming.clear()
	outgoing.clear()
	by_year.clear()
	cutoff = -1
	_continuation = {"states":{},"territories":{},"sites":{}}
	return append_sealed(pages,through)


# 只追加同一时间线的新封页。换卷、换分支或收窄索引时重新 build。
func append_sealed(pages,through):
	var start = cutoff+1
	cutoff = clampi(through,-1,pages.size()-1)
	if cutoff < start-1 or not _continuation: return build(pages,through)
	var states = _continuation.states
	var territories = _continuation.territories
	var sites = _continuation.sites
	for n in range(start,cutoff+1):
		var ordered = []
		for cid in pages[n]:
			ordered.append_array(pages[n][cid])
		ordered.sort_custom(func(a,b): return a.seq < b.seq)
		var ids = []
		for e in ordered:
			if e.round != n or entries.has(e.id):
				continue
			if not states.has(e.country):
				states[e.country] = {"balances":{},"explored":{},"land":"","last":{},"effective":""}
			var state = states[e.country]
			# 目标尚未加入 entries，因此只能连到可见且早于它的事件。
			_source(e)
			_conditions(e,state,territories)
			_context(e,state,sites)
			for link in e.get("evidence",{}).get("links",[]):
				_connect(link.id,e,link.type,"extension",link.reason)
			entries[e.id] = e
			ids.append(e.id)
		by_year.append(ids)
	return self


func _connect(prior,event,type,rule,reason):
	var origin = entries.get(prior)
	if not origin or origin.world != event.world or not TYPES.has(type):
		return
	if origin.round == event.round and origin.seq >= event.seq:
		return
	var edge = {"from":prior,"to":event.id,"type":type,"rule":rule,"reason":reason}
	if not incoming.has(event.id):
		incoming[event.id] = []
	if not outgoing.has(prior):
		outgoing[prior] = []
	incoming[event.id].append(edge)
	outgoing[prior].append(edge)


func _source(e):
	var prior = entries.get(e.source)
	if not prior or prior.country != e.country:
		return
	var d = e.data
	if RESULTS.has(e.kind) and prior.kind == "settlement" and prior.round == e.round:
		var reason = RESULTS[e.kind]
		if e.kind == "famine":
			reason = "缺粮 %s，按饥荒规则减员 %d 人" % [C.num(d.short),d.lost]
		_connect(prior.id,e,"cause","receipt",reason)
	elif e.kind == "effective" and prior.kind == "discovery" and prior.data.effective_round == e.round and prior.data.after == d.level:
		_connect(prior.id,e,"cause","activation","上年达标，本年开始采用 %d 级农业改良" % d.level)
	elif e.kind == "settlement" and prior.kind == "plan" and d.shares == prior.data.after and d.before.pop > 0:
		_connect(prior.id,e,"condition","allocation","本次结算采用"+C.allocation(d,d.shares) if d.has("sectors") else "本次结算采用农／工／研 %d／%d／%d（%%）" % d.shares)


func _conditions(e,state,territories):
	var d = e.data
	var proof = e.get("evidence",{})
	var rows = proof.get("accounts",{})
	var living = e.kind != "settlement" or d.before.pop > 0
	var inputs = {}
	if e.kind in ["hold","retreat"]:
		_read(inputs,state,"culture",proof.inputs.get("culture"))
	match e.kind:
		"founded":
			state.land = e.id
			territories[d.region] = e.id
		"fall":
			for region in d.regions:
				_connect(territories.get(region,""),e,"condition","release","灭国前仍辖有"+region)
				territories[region] = e.id
			state.land = e.id
		"retreat":
			_connect(territories.get(d.region,""),e,"condition","withdrawal","此前取得%s，本年撤出" % d.region)
			_read(inputs,state,"pop",proof.inputs.pop)
			_read(inputs,state,"food",proof.inputs.food)
			state.land = e.id
			territories[d.region] = e.id
		"custom":
			if d.has("action_id"):
				for key in rows:
					if key in Ledger.LABELS: _read(inputs,state,key,rows[key].before)
				if d.operation=="explore": state.explored[d.region] = e.id
				if d.operation=="expand":
					if proof.inputs.requires_exploration:
						_connect(state.explored.get(d.region,""),e,"condition","scouted","已探索目标地区")
					if d.success:
						state.land = e.id
						territories[d.region] = e.id
		"invest":
			_read(inputs,state,"points",rows.get("points",{}).get("before"))
		"explore","expand":
			var check = d.get("check",{})
			var region = d.region
			var earlier = state.explored.get(region,"")
			if e.kind == "explore":
				if check.get("attempt",0) > 1:
					_connect(earlier,e,"condition","attempt","上次探索计入本次尝试次数，本次为第 %d 次" % check.attempt)
				state.explored[region] = e.id
			else:
				_connect(earlier,e,"condition","scouted","本国已探索过%s，满足扩张的探索要求" % region)
				_read(inputs,state,"food",d.before.food)
				if d.success:
					var previous = entries.get(territories.get(region,""))
					if previous and previous.kind in ["retreat","fall"]:
						_connect(previous.id,e,"condition","resettled","原主%s后，%s重新开放扩张" % ["灭亡" if previous.kind == "fall" else "撤出",region])
					state.land = e.id
					territories[region] = e.id
			if check.has("stat"):
				if check.has("levels"):
					for key in check.levels: _read(inputs,state,key,check.levels[key])
				else: _read(inputs,state,check.stat,check.base)
			for neighbor in check.get("neighbors",[]):
				var claim = entries.get(territories.get(neighbor.region,""))
				if claim and claim.country == neighbor.country:
					_connect(claim.id,e,"condition","border","%s的归属使本次扩张目标值修正 %+d" % [neighbor.region,neighbor.delta])
		"plan":
			var p = proof.get("decision",{})
			_read(inputs,state,"food",p.get("food"))
			_read(inputs,state,"pop",p.get("pop"))
			_read(inputs,state,"limit",p.get("limit"))
			_connect(state.land,e,"condition","capacity","最近一次疆域变化确定可用土地，参与各方案试算")
		"effective":
			state.effective = e.id
		"settlement":
			if living:
				for key in ["pop","food","ore","research"]:
					_read(inputs,state,key,d.before[key])
				_read(inputs,state,"limit",proof.get("inputs",{}).get("limit"))
				var claim = entries.get(state.land)
				if claim and claim.data.get("after",claim.data).land == d.land:
					_connect(claim.id,e,"condition","capacity","结算按本次疆域变化后的 %d 区计算产能" % d.land)
				var active = entries.get(state.effective)
				var params = proof.get("inputs",{})
				if active and d.before.level == active.data.level and params.get("equipped",0) > 0 and params.get("foodPerDiscovery",0) > 0:
					_connect(active.id,e,"condition","yield","%d 级改良参与 %s 单位有农具平原的产粮计算" % [
						active.data.level,C.num(params.equipped)])
	# 同一笔结算可同时提供多种资源，合并成一条有明细的边。
	for prior in inputs:
		_connect(prior,e,"condition","balances","沿用数值    "+"、".join(inputs[prior]))
	for key in rows:
		var row = rows[key]
		if e.kind == "founded" or row.before != row.after:
			state.balances[key] = {"id":e.id,"amount":row.after}


func _read(inputs,state,key,amount):
	var saved = state.balances.get(key)
	if amount == null or not saved or saved.amount != amount:
		return
	if not inputs.has(saved.id):
		inputs[saved.id] = []
	inputs[saved.id].append("%s %s" % [Ledger.LABELS.get(key,key),C.num(amount)])


func _context(e,state,sites):
	if e.kind == "fall":
		for region in e.data.regions: sites[region] = e.id
	if e.kind in ["founded","explore","expand","retreat","hold"] or (e.data.has("action_id") and e.data.has("region")):
		var region = e.data.region
		var previous = sites.get(region,"")
		if previous and not incoming.get(e.id,[]).any(func(edge): return edge.from == previous):
			_connect(previous,e,"association","place","同在%s发生，未据此推断因果" % region)
		sites[region] = e.id
	if e.kind in ["famine","overflow","growth","discovery"]:
		var previous = state.last.get(e.kind,"")
		if previous:
			_connect(previous,e,"association","recurrence","同一国家再次出现同类事件，相隔 %d 年" % (e.round-entries[previous].round))
		state.last[e.kind] = e.id


func links(id,backwards,types=["cause","condition"]):
	var edges = incoming if backwards else outgoing
	var result = []
	for edge in edges.get(id,[]):
		if edge.type in types:
			result.append(edge)
	return result


# 两段至少包含一次直接因果。保留中间事件，不能把整条路径当成一次直接因果。
func indirect(id,backwards):
	var routes = []
	for first in links(id,backwards):
		var via = first.from if backwards else first.to
		var types = ["cause","condition"] if first.type == "cause" else ["cause"]
		for second in links(via,backwards,types):
			routes.append([second,first] if backwards else [first,second])
	return routes


# 同年只作对照。不生成两两连线，也不把已经有依据的关系重复列出。
func contemporaries(id):
	if not entries.has(id):
		return []
	var known = {id:true}
	for edge in incoming.get(id,[]):
		known[edge.from] = true
	for edge in outgoing.get(id,[]):
		known[edge.to] = true
	return by_year[entries[id].round].filter(func(other): return not known.has(other))


# 最短有向路径。默认不把普通关联纳入解释，沿任一条边都只能走到更晚的记录。
func path(start,finish,types=["cause","condition"]):
	if not entries.has(start) or not entries.has(finish) or start == finish:
		return []
	var queue = [start]
	var parent = {}
	var cursor = 0
	while cursor < queue.size():
		var id = queue[cursor]
		cursor += 1
		for edge in links(id,false,types):
			if parent.has(edge.to) or entries[edge.to].round > entries[finish].round:
				continue
			parent[edge.to] = edge
			if edge.to == finish:
				var route = []
				var current = finish
				while current != start:
					route.append(parent[current])
					current = parent[current].from
				route.reverse()
				return route
			queue.append(edge.to)
	return []
