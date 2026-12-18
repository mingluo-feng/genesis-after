extends RefCounted
## 局内只修改独立对象和关系。服务效果由当前关系图和开局定义共同决定。
const Intervention = preload("res://simulation/genesis/intervention.gd")
const Live = preload("live.gd")
const Foundation = preload("foundation.gd")
const Rules = Live.Rules
const Life = preload("lifecycle.gd")
const Relations = preload("relations.gd")
const STRUCTURE = ["产生","消亡","建立","断开"]


static func _fail(reason):
	return {"ok":false,"error":reason}


static func initial(w):
	var base = w.evolution_plan.get("definitions",w.world_setup.get("evolution_traits",{}))
	if w.world_setup.has("evolution_traits"): return base
	return Live.available(base)


static func opening_graph(plan):
	return {"objects":plan.get("initial_objects",[]),"links":plan.get("initial_links",[])}


static func current(w):
	if w.evolution_state: return w.evolution_state
	return {"pack":initial(w),"used":{},"graph":opening_graph(w.evolution_plan),"entries":[]}


static func snapshot(state):
	return {"groups":state.pack.groups.duplicate(),"bindings":state.pack.bindings.duplicate(true),
		"graph":state.graph.duplicate(true),"entries":state.entries.duplicate(true)}


static func _edge_problem(pack,edge,types,hosts):
	if not edge is Array or edge.size()!=3 or not Rules._id(edge[0]): return "关系名无效"
	for ref in [edge[1],edge[2]]:
		if not ref is Array or ref.size()!=2 or not ref[0] is String or not ref[1] is String:
			return "关系需要两个合法端点"
	if edge[1]==edge[2]: return "终点须与起点不同"
	if edge[1][0]!="site":
		var kind = edge[1][0]
		if kind!=edge[2][0] or not types.has([edge[0],kind]): return "本局未定义这类种族或国家关系"
		if not hosts[kind].has_all([edge[1][1],edge[2][1]]): return "关系端点不存在"
		return ""
	if edge[2][0]!="site":
		var definition = pack.traits.get(edge[0])
		if not definition or definition.kind!=edge[2][0]: return "特性与目标类型不符"
	return ""


# 将本批新名字加入临时定义表。原有业务对象只能作终点，无产生、消亡权限。
static func _structure(pack,before,requests,tick,types,hosts,automatic=null):
	var nodes = {}
	var edges = {}
	for ref in before.objects: nodes[ref] = true
	if automatic!=null:
		for id in automatic.templates: nodes.get_or_add(["site",id],false)
	for edge in before.links: edges[edge] = true
	for o in requests:
		if not Rules._shape(o,["op","source","target"]): return _fail("对象变更字段无效")
		var target = o.target
		if o.op in ["产生","消亡"]:
			if not target is Array or target.size()!=2 or target[0]!="site" or not Rules._id(target[1]):
				return _fail("只可增删独立对象，名称限 1 至 80 字")
			nodes.get_or_add(target,false)
		else:
			var issue = _edge_problem(pack,target,types,hosts)
			if issue: return _fail(issue)
			edges.get_or_add(target,false)
	if nodes.size()>1024 or edges.size()>4096: return _fail("每批至多涉及 1024 个独立对象和 4096 条关系")
	var defs = {"format":Relations.FORMAT,"objects":[],"links":[]}
	for edge in edges:
		for ref in [edge[1],edge[2]]:
			if ref[0]=="site" and not nodes.has(ref): return _fail("对象不存在 · "+ref[1])
			nodes.get_or_add(ref,true)
		defs.links.append({"name":edge[0],"from":edge[1],"to":edge[2],"start":edges[edge]})
	if automatic!=null:
		for ref in nodes:
			if automatic.inactive.has(ref):
				requests.append({"source":"业务对象不在场","op":"消亡","target":ref})
	for ref in nodes:
		defs.objects.append({"kind":ref[0],"id":ref[1],"start":nodes[ref]})
	var compiled = Relations.prepare(defs)
	if not compiled.ok: return compiled
	compiled.initial.tick = tick-1
	var result = Relations.step(compiled,compiled.initial,requests)
	if not result.ok: return result
	if automatic==null:
		for event in result.events:
			if not event.actual: return _fail(event.op+"失败 · "+event.reason)
	var objects = result.frame.objects.filter(func(ref):return ref[0]=="site")
	return {"ok":true,"graph":{"objects":objects,"links":result.frame.links},"events":result.events}


# 服务关系派生临时效果，沿用开局定义的互斥、周期和端口校验。
static func _compile(w,pack,graph,tick=-1):
	var plan = Foundation.Design.effective(Live.registry(w.geography,w.races),pack,graph,w.turn if tick<0 else tick)
	if plan.ok: plan.definitions = initial(w)
	if plan.ok and w.evolution_plan.has("initial_links"):
		plan.initial_links = w.evolution_plan.initial_links
		plan.initial_objects = w.evolution_plan.get("initial_objects",[])
		plan.declared = w.evolution_plan.get("declared",plan.initial_links)
		plan.graph = graph
		plan.pack = pack
		plan.peers = Foundation.peers(graph.links)
	return plan


static func types_for(w):
	var result = {}
	for edge in w.evolution_plan.get("declared",w.evolution_plan.get("initial_links",[])):
		if edge[1][0]!="site": result[[edge[0],edge[1][0]]] = true
	return result


# 手动操作已经写入本年初的图。自动请求在年末统一解决，下一年再沿新图取样。
static func resolve_year(w,civil,result):
	var base = civil.extra
	if not base or not civil.plan.structural: return
	var before = base.get("graph",opening_graph(base))
	var pack = base.get("pack",base.definitions)
	var inactive = {}
	for cid in result.state.countries:
		var profile = result.state.countries[cid]
		if profile.has("fallen_year") or profile.has("awaiting"): inactive[["country",cid]] = true
	for sid in result.species:
		if not result.species[sid].total: inactive[["species",sid]] = true
	var requests = civil.graph_orders.duplicate(true)
	if not requests and not before.links.any(func(edge):return inactive.has(edge[1]) or inactive.has(edge[2])): return
	var hosts = Live.registry(w.geography,w.races)
	var context = {"templates":civil.plan.design.objects,"inactive":inactive}
	var change = _structure(pack,before,requests,civil.year,types_for(w),hosts,context)
	if not change.ok:
		civil.report.errors.append(change.error)
		return
	var plan = _compile(w,pack,change.graph,civil.year+1)
	if not plan.ok:
		# 新服务可能与已有的效果互斥。拒绝本批新边，消亡和断开仍需兑现。
		civil.report.errors.append("本批建立未提交 · "+plan.error)
		change.graph.links = change.graph.links.filter(func(edge):return edge in before.links)
		for e in change.events:
			if e.op=="建立" and e.actual:
				e.actual = 0
				e.reason = plan.error
		plan = _compile(w,pack,change.graph,civil.year+1)
	for e in change.events:
		if e.op=="消亡" and e.target[0]!="site": continue
		civil.report.get_or_add("structure",[]).append(e)
	if plan.ok and change.graph!=before: result.graph_update = {"plan":plan,"graph":change.graph}


static func advance_graph(w,change):
	var state = current(w).merged({"graph":change.graph},true)
	install(w,state,change.plan)


static func country_present(w,id):
	if not w.world_setup.has("civil_laws") or not w.foundation_plan.structural: return true
	return w.nations.has(id) and not w.nations[id].land.is_empty()


static func prepare(w,orders):
	if not w.local_state: return _fail("当前世界没有地区数据")
	if not w.owners: return _fail("世界已经结束")
	if not orders is Array or not orders or orders.size()>4096: return _fail("请选择 1 至 4096 项变更")
	var state = current(w)
	var used = state.used.duplicate()
	var types = types_for(w)
	var hosts = Live.registry(w.geography,w.races)
	for order in orders:
		if not order is Dictionary or not Rules._id(order.get("source")) or not order.get("op") is String:
			return _fail("变更需要操作和来源")
		if order.op not in STRUCTURE: return _fail("局内只能管理对象与关系")
		if used.has(order.source): return _fail("该来源已经使用 · "+order.source)
		used[order.source] = w.turn
		if order.op=="建立":
			var issue = _edge_problem(state.pack,order.get("target"),types,hosts)
			if issue: return _fail(issue)
			for point in order.target.slice(1):
				if point[0]=="country" and not country_present(w,point[1]):
					return _fail("国家尚未建立或已经消亡")
	var change = _structure(state.pack,state.graph,orders,w.turn,types,hosts)
	if not change.ok: return change
	var plan = _compile(w,state.pack,change.graph)
	if not plan.ok: return plan
	var effects = w.surface_cycle.effects if w.surface_cycle else {}
	var report = Live.stage(w.local_state,plan,effects).report
	if report.error: return _fail(report.error)
	var log = state.entries.duplicate()
	var recorded = orders.duplicate(true)
	recorded.sort_custom(func(a,b):return a.source < b.source)
	log.append({"year":w.turn,"orders":recorded,"events":change.events})
	return {"ok":true,"plan":plan,"report":report,"orders":recorded,"state":{"pack":state.pack,"used":used,
		"graph":change.graph,"entries":log}}


static func preview(w,orders):
	if Intervention.matches(orders): return Intervention.apply(w,orders,false)
	var trial = prepare(w,orders)
	if not trial.ok: return trial
	var result = {"ok":true,"report":trial.report,"view":snapshot(trial.state)}
	if w.world_setup.has("civil_laws"):
		var projected = w.Regional.run(w,"",[],false,false,trial.plan)
		if not projected.ok: return _fail(projected.error)
		result.civil = {"values":projected.state.foundation,"need":projected.world.need,
			"births":projected.world.births,"deaths":projected.world.deaths,
			"errors":projected.world.foundation.errors,"falls":[],"structure":projected.world.foundation.get("structure",[])}
		for event in projected.events:
			if event.kind=="fall": result.civil.falls.append(event.data.law)
	return result


static func install(w,state,plan):
	w.evolution_plan = plan
	if w.decision_index: w.rebuild_decision_index()
	w.evolution_state = state
	for c in w.nations.values():
		if not c.has("fell"): c.need = w.Regional.totals(w.local_state,c.land,w).need


static func commit(w,orders):
	if Intervention.matches(orders): return Intervention.apply(w,orders,true)
	var result = prepare(w,orders)
	if not result.ok: return result
	install(w,result.state,result.plan)
	return {"ok":true,"orders":result.orders.duplicate(true)}


# 记录当年每笔关系变更及开局方案中按年份生效的效果。
static func seal(w):
	var state = w.evolution_state
	var report = w.annual.evolution
	report.changes = state.entries.duplicate(true)
	report.transitions = Life._transitions(state.pack,state.pack,w.turn)
	w.evolution_state = state.merged({"entries":[]},true)
