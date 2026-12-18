extends RefCounted
## 复用地块图的同批冲突规则。公共快照只保存身份、在场关系和期数。
const Graph = preload("../tiles/laws/graph.gd")
const FORMAT = "evolution-relations-1"


static func _fail(issue,frame={}):
	return {"ok":false,"error":issue,"events":[],"frame":frame.duplicate(true) if frame is Dictionary else {}}


static func _shape(row,required,optional=[]):
	if not row is Dictionary or not row.has_all(required): return false
	for key in row:
		if key not in required and key not in optional: return false
	return true


static func _name(s):
	return s is String and s.length() <= 80 and not s.is_empty() and s.strip_edges() == s


# 地块图内部用单一字符串作对象名。转义后不会和关系标题的分隔符碰撞。
static func _object(ref):
	if not ref is Array or ref.size()!=2 or not _name(ref[0]): return ""
	# 地区族群用两个经过 URI 转义的业务编号组合，可能超过普通对象名称的长度。
	if ref[0]=="cohort":
		if not ref[1] is String or ref[1].is_empty() or ref[1].length()>2048 or ref[1].strip_edges()!=ref[1]: return ""
	elif not _name(ref[1]): return ""
	return JSON.stringify(ref).uri_encode()


static func _link(ref):
	if not ref is Array or ref.size()!=3 or not _name(ref[0]): return {}
	var a = _object(ref[1])
	var b = _object(ref[2])
	if not a or not b or a==b: return {}
	return {"name":ref[0],"from":a,"to":b}


static func _ids(table):
	var ids = table.keys()
	ids.sort()
	return ids


static func _frame(plan,tick,objects,links):
	var snapshot = {"tick":tick,"objects":[],"links":[]}
	for id in _ids(objects): snapshot.objects.append(plan.refs[id].duplicate(true))
	for id in _ids(links): snapshot.links.append(plan.refs[id].duplicate(true))
	return snapshot


static func prepare(pack):
	if not _shape(pack,["format","objects","links"]) or pack.format != FORMAT \
			or not pack.objects is Array or not pack.links is Array:
		return _fail("对象关系定义格式无效")
	var graph = Graph.new()
	var plan = {"ok":true,"graph":graph,"refs":{},"captions":{},"guards":{},"registry":{}}
	var active = {}
	var fields = {}
	for obj in pack.objects:
		if not _shape(obj,["kind","id"],["start","conserved"]) or not obj.get("start",true) is bool:
			return _fail("对象必须有类别、编号和有效的开局标记")
		var ref = [obj.kind,obj.id]
		var key = _object(ref)
		if not key or graph.templates.has(key): return _fail("对象编号无效或重复 · " + str(ref))
		var guard = obj.get("conserved",[])
		if not guard is Array: return _fail("守恒项应为字段数组")
		var seen = {}
		for field in guard:
			if not _name(field) or seen.has(field): return _fail("守恒项无效或重复 · " + str(ref))
			seen[field] = true
			fields[field] = true
		plan.guards[key] = _ids(seen)
		plan.registry.get_or_add(obj.kind,{})[obj.id] = true
		graph.templates[key] = {}
		plan.refs[key] = ref
		if obj.get("start",true): active[key] = true
	graph.conserved = _ids(fields)
	for row in pack.links:
		if not _shape(row,["name","from","to"],["start"]) or not row.get("start",true) is bool:
			return _fail("关系必须有名称、两端和有效的开局标记")
		var ref = [row.name,row.from,row.to]
		var edge = _link(ref)
		if not edge or not graph.templates.has_all([edge.from,edge.to]):
			return _fail("关系需要两个不同且已登记的端点 · " + str(ref))
		var key = Graph.key(edge)
		if graph.edges.has(key): return _fail("重复的有向关系 · " + str(ref))
		edge.start = row.get("start",true)
		if edge.start and not active.has_all([edge.from,edge.to]): return _fail("开局关系缺少在场端点 · " + str(ref))
		graph.register(edge)
		plan.refs[key] = ref.duplicate(true)
		plan.captions[Graph.caption(edge)] = key
	plan.initial = _frame(plan,0,active,graph.initial_links)
	return plan


static func registry(frame):
	var out = {}
	for ref in frame.objects: out.get_or_add(ref[0],{})[ref[1]] = true
	return out


static func _restore(graph,frame,active,links):
	if not _shape(frame,["tick","objects","links"]) or not frame.objects is Array or not frame.links is Array \
			or not (frame.tick is int or frame.tick is float) or not is_finite(frame.tick) \
			or frame.tick<0 or frame.tick>=9007199254740991 or frame.tick!=int(frame.tick):
		return "对象关系快照格式或期数无效"
	for ref in frame.objects:
		var key = _object(ref)
		if not graph.templates.has(key) or active.has(key): return "快照含未定义或重复的对象"
		active[key] = {}
	for ref in frame.links:
		var edge = _link(ref)
		if not edge or not active.has_all([edge.from,edge.to]): return "快照含悬空关系"
		var id = Graph.key(edge)
		if not graph.edges.has(id) or links.has(id): return "快照含未定义或重复的关系"
		links[id] = true
	return ""


static func _queue(graph,requests,pending):
	if not requests is Array: return "结构请求应为数组"
	for row in requests:
		if not _shape(row,["source","op","target"]) or row.op not in Graph.OPS \
				or not row.source is String or row.source.strip_edges().is_empty():
			return "结构请求需要来源编号、操作和目标"
		var effect = {"op":row.op}
		if row.op in ["产生","消亡"]:
			effect.target = _object(row.target)
			if not graph.templates.has(effect.target): return "目标对象未定义 · " + row.source
		else:
			effect.edge = _link(row.target)
			if not effect.edge or not graph.edges.has(Graph.key(effect.edge)): return "目标关系未定义 · " + row.source
		Graph.request(pending,{"rule":{"name":row.source}},effect)
	for op in Graph.OPS:
		var sorted = {}
		for key in _ids(pending[op]):
			sorted[key] = pending[op][key]
			sorted[key].sort()
		pending[op] = sorted
	return ""


# 仅向对象所有者索取本批待消亡对象的结算后余额，不在快照中另存资源。
static func _guard(plan,active,deaths,balances):
	if not balances is Dictionary: return "余额应按类别与编号提供"
	for key in deaths:
		if not active.has(key) or not plan.guards[key]: continue
		var ref = plan.refs[key]
		var group = balances.get(ref[0])
		if not group is Dictionary or not group.get(ref[1]) is Dictionary:
			return "消亡前缺少守恒余额 · " + str(ref)
		for field in plan.guards[key]:
			var n = group[ref[1]].get(field)
			if not (n is int or n is float) or not is_finite(n) or n<0:
				return "消亡前守恒余额缺失或无效 · %s / %s" % [ref,field]
			active[key][field] = n
	return ""


static func _receipts(plan,tick,pending,raw):
	var result = []
	var recorded = {}
	var removed = {}
	for row in raw:
		var key = plan.captions[row.target] if row.op in ["建立","断开"] else row.target
		recorded[[row.op,key]] = true
		var implicit = not pending[row.op].has(key)
		var sources = row.rules
		if row.op=="消亡" and row.reason.is_empty(): removed[key] = row.rules
		if row.op=="断开" and implicit:
			# 两端都消亡时保留两笔依据。同一边仍只断开一次。
			var edge = plan.graph.edges[key]
			if removed.has_all([edge.from,edge.to]):
				var all = {}
				for source in removed[edge.from]+removed[edge.to]: all[source] = true
				sources = _ids(all)
		result.append({"tick":tick,"op":row.op,"target":plan.refs[key].duplicate(true),
			"sources":sources,"implicit":implicit,"reason":row.reason,
			"requested":1,"actual":1 if row.reason.is_empty() else 0})
	# 原图省略已满足的请求。这里给每个目标返回一份回执。
	for op in Graph.OPS:
		for key in pending[op]:
			if recorded.has([op,key]): continue
			result.append({"tick":tick,"op":op,"target":plan.refs[key].duplicate(true),
				"sources":pending[op][key],"implicit":false,"reason":"原状已满足",
				"requested":1,"actual":0})
	return result


static func step(plan,frame,requests,balances={}):
	if not plan is Dictionary or not plan.get("ok") is bool: return _fail("请先准备对象关系方案",frame)
	if not plan.ok: return _fail(plan.get("error","对象关系方案无效"),frame)
	if not plan.get("graph") is Graph: return _fail("请用封存定义重新准备对象关系方案",frame)
	var active = {}
	var links = {}
	var issue = _restore(plan.graph,frame,active,links)
	if issue: return _fail(issue,frame)
	var pending = {"产生":{},"消亡":{},"建立":{},"断开":{}}
	issue = _queue(plan.graph,requests,pending)
	if issue: return _fail(issue,frame)
	issue = _guard(plan,active,pending["消亡"],balances)
	if issue: return _fail(issue,frame)
	var raw = []
	var after = plan.graph.resolve({"links":links},active,pending,raw)
	var tick = int(frame.tick)+1
	return {"ok":true,"frame":_frame(plan,tick,active,after),"events":_receipts(plan,tick,pending,raw)}
