extends RefCounted
## 世界法则试验。编译后只读规则，step 不修改输入帧，失败时可保留最后一次成功的结果。
const Presets = preload("presets.gd")
const Formula = preload("formula.gd")
const Graph = preload("graph.gd")
const Calendar = preload("calendar.gd")
const MODES = ["存量","守恒量","指数"]
const OPS = ["转移","增加","减少","转化"] + Graph.OPS
const SIGNS = [">",">=","<","<=","=","!="]
const LIMITS = {"actions":64,"fields":72,"objects":640,"links":2400,"rules":96,"species":16,"groups":48,"views":32}
const MAX_VALUE = 1.0e12
var modes = {}
var discrete = {}
var resets = []
var initial = {}
var matches = []
var flow_rules = {}
var formulas = {}
var graph
var profiles = {}
var groups = {}
var rule_groups = {}
var time_unit


static func _text(value,limit=24):
	return value is String and not value.is_empty() and value.length() <= limit and value.strip_edges() == value and "\n" not in value and "\r" not in value


static func _number(value):
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(value) and absf(value) <= MAX_VALUE


static func _shape(value,keys):
	return value is Dictionary and value.size() == keys.size() and value.has_all(keys)


static func _optional(value,keys,extra):
	if not value is Dictionary or not value.has_all(keys): return false
	for k in value:
		if k not in keys and k not in extra: return false
	return true


func _formula(text,refs):
	var code = Formula.compile(text,refs)
	if not code: return false
	formulas[text] = code
	return true


func prepare(pack) -> String:
	pack = Presets.upgrade(pack)
	graph = Graph.new()
	profiles.clear()
	groups.clear()
	rule_groups.clear()
	modes.clear()
	discrete.clear()
	resets.clear()
	matches.clear()
	flow_rules.clear()
	formulas.clear()
	initial = {}
	if not _shape(pack,["format","name","fields","objects","links","rules","species","time_unit","groups","views","space","outputs","actions"]) or pack.format!=Presets.FORMAT or not _text(pack.name,40):
		return "请检查规则包版本及世界名称（1～40 字）"
	if pack.time_unit not in Calendar.UNITS: return "时间尺度仅支持年或月"
	time_unit = pack.time_unit
	for key in LIMITS:
		if not pack[key] is Array or pack[key].size() > LIMITS[key]:
			return "%s 应为数组，最多 %d 项" % [key,LIMITS[key]]
	if not pack.groups: return "至少保留一个规则群"
	for group in pack.groups:
		if not _shape(group,["name","enabled"]) or not _text(group.name) or group.name=="全部" or groups.has(group.name) or not group.enabled is bool:
			return "请检查规则群名称和开关，名称不能重复或叫“全部”"
		groups[group.name] = group.enabled
	var identifier = RegEx.create_from_string("^"+Formula.IDENT+"$")
	for f in pack.fields:
		if not _optional(f,["name","unit","mode"],["input","reset","total","discrete","seed","per_area"]) or not _text(f.name,12) or not identifier.search(f.name):
			return "属性名限 1～12 个汉字、字母、数字或下划线，不能以数字开头"
		if modes.has(f.name) or f.mode not in MODES or not f.unit is String or f.unit.length() > 8:
			return "请检查属性重名、类型或单位 · "+f.name
		if f.has("seed") and (f.has("input") or not _text(f.seed,10) or not identifier.search(f.seed)):
			return f.name+" · 初值来源须为地块属性名，环境读数不可指定初值"
		if f.has("per_area") and (not f.has("seed") or not f.per_area is bool):
			return f.name+" · 按面积折算需指定初值来源"
		if not f.get("reset",false) is bool or (f.get("reset",false) and (f.mode=="守恒量" or f.has("input"))):
			return f.name+" · 只能重置自定义存量或指数"
		if f.has("input") and ((f.input not in Presets.INPUTS and f.input not in Presets.SAMPLES) or f.mode=="守恒量"):
			return f.name+" · 环境读数不允许用守恒量"
		if not f.get("total",false) is bool or not f.get("discrete",false) is bool: return f.name+" · 请检查计量方式"
		if f.get("discrete",false): discrete[f.name]=true
		if f.get("reset",false): resets.append(f.name)
		modes[f.name] = "只读" if f.has("input") else f.mode
		if f.mode=="守恒量": graph.conserved.append(f.name)
	if not pack.outputs is Dictionary: return "请检查地表属性"
	for role in pack.outputs:
		if role not in Presets.ROLES+Presets.REPORTS+Presets.PLANTS+Presets.BASIN or modes.get(pack.outputs[role]) not in ["存量","指数"]:
			return "地表属性须为可写的存量或指数 · "+str(role)
		if pack.outputs.values().count(pack.outputs[role])>1: return "同一属性不能同时表示两种地表量"
	if not pack.species: return "至少需要一个参考种族"
	for profile in pack.species:
		if not _shape(profile,["name","values"]) or not _text(profile.name) or profiles.has(profile.name) or not profile.values is Dictionary:
			return "参考种族需要不重复的名称和基准值"
		for field in profile.values:
			var v = profile.values[field]
			if not modes.has(field) or not _number(v) or (v<0 and modes[field]!="指数"):
				return profile.name+" 的基准值无效 · "+field
		profiles[profile.name] = profile.values.duplicate()
	var kinds = {}
	var targets = {"自身":[],"世界":[{"A":"","B":""}]}
	for o in pack.objects:
		if not _optional(o,["name","kind","values"],["start","scope"]) or not o.get("start",true) is bool or not _text(o.name) or not _text(o.kind,12) or o.kind == "全部" or not o.values is Dictionary:
			return "请填写对象名称和类别，类别不能叫“全部”"
		var scope = o.get("scope","")
		if not scope is String or (scope!="" and scope not in Presets.ZONES and not (scope.begins_with("@") and _text(scope.substr(1)))):
			return o.name+" 的地区范围无效"
		if kinds.has(o.name): return "对象重名 · "+o.name
		var values = {}
		for key in o.values:
			if not modes.has(key) or not _number(o.values[key]) or (o.values[key]<0 and modes[key]!="指数"):
				return "%s 的 %s 未定义、超限或不允许负数" % [o.name,key]
			if not o.get("start",true) and key in graph.conserved and o.values[key]!=0:
				return o.name+" 未在开局出现，守恒量「"+key+"」须为零"
			values[key] = float(o.values[key])
		graph.templates[o.name] = values
		if o.get("start",true): initial[o.name] = values
		kinds[o.name] = o.kind
		targets["自身"].append({"A":o.name,"B":o.name})
	for edge in pack.links:
		if not _optional(edge,["name","from","to"],["start"]) or not edge.get("start",true) is bool or not _text(edge.name,12) or edge.name in ["自身","世界"] or not kinds.has(edge.from) or not kinds.has(edge.to) or edge.from == edge.to:
			return "关系需要名称和两个不同的对象，“自身”和“世界”已保留"
		if edge.get("start",true) and (not initial.has(edge.from) or not initial.has(edge.to)):
			return edge.name+" 两端需要在开局存在，或取消开局建立"
		if graph.edges.has(Graph.key(edge)): return "重复关系 · "+edge.name+" · "+edge.from+" → "+edge.to
		graph.register(edge)
		if not targets.has(edge.name): targets[edge.name] = []
		var pair = {"A":edge.from,"B":edge.to}
		targets[edge.name].append(pair)
	var actions = {}
	for action in pack.actions:
		if not _shape(action,["name","effects"]) or not _text(action.name) or actions.has(action.name):
			return "组合动作需要不重复的名称（1～24 字）"
		# 独立检查未引用的定义，调用时再用实际的参与对象和关系检查一次。
		var probe = Presets.rule(action.name,"对象对","全部","全部",[],action.effects)
		probe.enabled=false
		var issue = _rule(probe,kinds,{"对象对":[]})
		if issue: return action.name+" · "+issue
		actions[action.name]=action.effects
	var titles = {}
	for r in pack.rules:
		if not _optional(r,["name","enabled","every","via","a","b","when","effects"],["reference","unlinked","unit","group","phase"]) or not _text(r.name) or titles.has(r.name):
			return "规律需有不重复的名称（1～24 字）和完整字段"
		titles[r.name] = true
		var group = r.get("group",pack.groups[0].name)
		if not groups.has(group): return r.name+" · 找不到所属规则群"
		rule_groups[r.name] = group
		var effective = r.duplicate()
		var phase = r.get("phase",1)
		if not _number(phase) or phase<1 or phase>99 or phase!=floorf(phase): return r.name+" · 阶段须是 1～99 的整数"
		effective.phase=int(phase)
		if not r.effects is Array or r.effects.size()>8: return r.name+" · 每条规律最多 8 项作用"
		effective.effects=[]
		for e in r.effects:
			if e is Dictionary and e.get("op")=="组合":
				if not _shape(e,["op","action"]) or not actions.has(e.action): return r.name+" · 找不到组合动作"
				effective.effects.append_array(actions[e.action])
			else:
				effective.effects.append(e)
		if not groups[group] and effective.enabled is bool: effective.enabled = false
		var issue = _rule(effective,kinds,targets)
		if issue: return r.name+" · "+issue
	# 不依赖用户的列表顺序，保持累计浮点量与逐项明细可复现。
	matches.sort_custom(func(x,y):return x.key<y.key if x.rule.phase==y.rule.phase else x.rule.phase<y.rule.phase)
	return ""


func _rule(r,kinds,targets):
	if not r.enabled is bool or not _number(r.every) or r.every < 1 or r.every > 999 or r.every != floorf(r.every):
		return "周期须是 1～999 的整数"
	var timing = Calendar.problem(r,time_unit)
	if timing: return timing
	if not targets.has(r.via): return "找不到关系，请重新选择"
	if not profiles.has(r.get("reference",profiles.keys()[0])): return "找不到参考种族"
	if not r.get("unlinked",false) is bool or (r.get("unlinked",false) and r.via in ["自身","世界"]): return "请检查关系匹配方式"
	if r.via=="世界" and (r.a!="全部" or r.b!="全部"): return "世界规律不选择对象类别"
	for kind in [r.a,r.b]:
		if kind != "全部" and kind not in kinds.values(): return "请重新选择对象类别"
	var refs = {}
	for key in modes:
		if r.via!="世界": refs["A."+key] = modes[key]
		if r.via not in ["自身","世界"]: refs["B."+key] = modes[key]
	var inputs = refs.duplicate()
	for key in modes: inputs["R."+key] = modes[key]
	for ref in Calendar.REFS: inputs[ref] = "时间"
	if not r.when is Array or r.when.size()>8 or not r.effects is Array or not r.effects.size() or r.effects.size()>(64 if r.has("phase") else 8):
		return "最多 8 个条件，需要 1～8 项作用"
	for c in r.when:
		if not _shape(c,["left","op","right"]) or not inputs.has(c.left) or c.op not in SIGNS or not _formula(c.right,inputs):
			return "请检查条件的属性、比较符和公式"
	for e in r.effects:
		if e is Dictionary and e.get("op") in Graph.OPS:
			var issue = graph.problem(e,r)
			if issue: return issue
			continue
		if not _optional(e,["op","src","dst","amount","ratio"],["record"]) or e.op not in OPS or not _number(e.ratio) or e.ratio <= 0 or e.ratio>10000:
			return "请检查作用类型及转化倍率（大于 0 且不超过 10000）"
		if (e.src!="" if e.op=="增加" else not refs.has(e.src)) or (e.dst!="" if e.op=="减少" else not refs.has(e.dst)):
			return "请重新选择作用的来源或目标属性"
		if refs.get(e.src)=="只读" or refs.get(e.dst)=="只读": return "环境读数只能用于条件或公式"
		if e.has("record") and (not e.src or modes.get(e.record)!="存量" or e.src.substr(2)==e.record):
			return "实际用量只能记录到来源对象的另一项存量"
		if e.op == "转移":
			if e.src==e.dst or e.src.substr(2)!=e.dst.substr(2) or refs[e.src]=="指数":
				return "转移需要不同对象的同一项存量或守恒量"
		elif refs.get(e.src)=="守恒量" or refs.get(e.dst)=="守恒量":
			return "守恒量只能在对象间转移"
		if e.op == "转化" and (e.src.substr(2)==e.dst.substr(2) or refs[e.src]=="指数" or refs[e.dst]=="指数"):
			return "转化需要两项不同的存量"
		if not _formula(e.amount,inputs): return "作用公式无效，请使用已有属性、数字、四则运算或数值函数"
	var count = 0
	var frozen = r.duplicate(true)
	frozen.period = Calendar.period(r,time_unit)
	frozen.reference = r.get("reference",profiles.keys()[0])
	for pair in targets[r.via]:
		if r.a != "全部" and kinds[pair.A]!=r.a: continue
		if r.via!="自身" and r.b!="全部" and kinds[pair.B]!=r.b: continue
		count += 1
		if r.enabled: matches.append({"rule":frozen,"pair":pair,"key":JSON.stringify([r.name,pair.A,pair.B]),
			"edge":Graph.key(Presets.link(r.via,pair.A,pair.B))})
	if not count and r.enabled: return "当前没有匹配的对象，请检查类别和关系方向"
	return ""


# 地形改变时仅重建地块之间的流向匹配。其他关系仍服从法则对象的建立与断开。
func replace_flows(frame,names,arcs):
	var patterns = flow_rules
	var keep = []
	for m in matches:
		if m.rule.via=="流向" and names.has(m.pair.A) and names.has(m.pair.B):
			patterns[m.rule.name] = m.rule
		else: keep.append(m)
	for key in graph.edges.keys():
		var edge = graph.edges[key]
		if edge.name=="流向" and names.has(edge.from) and names.has(edge.to):
			frame.links.erase(key)
			graph.edges.erase(key)
	for pair in arcs:
		var edge = Presets.link("流向",pair.A,pair.B)
		var key = Graph.key(edge)
		graph.edges[key] = edge
		if frame.state.has(pair.A) and frame.state.has(pair.B): frame.links[key] = true
		for r in patterns.values():
			keep.append({"rule":r,"pair":pair,"key":JSON.stringify([r.name,pair.A,pair.B]),"edge":key})
	matches = keep
	matches.sort_custom(func(x,y):return x.key<y.key if x.rule.phase==y.rule.phase else x.rule.phase<y.rule.phase)


func start():
	return {"tick":0,"time":Calendar.date(0,time_unit),"state":initial.duplicate(true),"links":graph.initial_links.duplicate(),"events":[],"error":""}


static func _compare(x,op,y):
	match op:
		">": return x>y
		">=": return x>=y
		"<": return x<y
		"<=": return x<=y
		"=": return is_equal_approx(x,y)
		_: return not is_equal_approx(x,y)


func _collect(m,state,requests,demand,pending,at):
	var r = m.rule
	var pair = m.pair
	var scope = {"A":state.get(pair.A,{}),"B":state.get(pair.B,{}),"R":profiles[r.reference],"T":at}
	for c in r.when:
		var y = Formula.calc(formulas[c.right],scope)
		if not _number(y): return r.name+" · 条件除零或数值超限"
		if not _compare(float(scope[c.left[0]].get(c.left.substr(2),0)),c.op,y): return ""
	for e in r.effects:
		if e.op in Graph.OPS:
			Graph.request(pending,m,e)
			continue
		var amount = Formula.calc(formulas[e.amount],scope)
		if not _number(amount): return r.name+" · 作用除零或数值超限"
		if amount <= 0: continue
		var source = pair[e.src[0]] if e.src else ""
		var target = pair[e.dst[0]] if e.dst else ""
		var src = e.src.substr(2)
		var dst = e.dst.substr(2)
		if source and modes[src]!="指数":
			if not demand.has(source): demand[source] = {}
			demand[source][src] = demand[source].get(src,0.0)+amount
		requests.append({"rule":r.name,"phase":r.phase,"op":e.op,"from":source,"to":target,"src":src,"dst":dst,
			"requested":amount,"ratio":float(e.ratio) if e.op=="转化" else 1.0})
		if e.has("record"): requests.back().record=e.record
	return ""


# 先冻结本阶段的全部需求，再扣减、入账。离散库存按累计比例取整，尾差由最后一笔承担。
func _apply(after,requests,demand):
	return settle_stock(after,requests,demand,modes,discrete)


# 地块和其他模块共用同一份分摊算法。只处理调用方交来的库存副本。
static func settle_stock(after,requests,demand,field_modes={},whole={}):
	var splits = {}
	for source in demand:
		for field in demand[source]:
			var stock = after[source].get(field,0.0)
			var total = demand[source][field]
			var debit = minf(stock,total)
			if whole.has(field):
				debit=floorf(debit)
				if not splits.has(source): splits[source]={}
				splits[source][field]=[0.0,0.0]
			after[source][field] = stock-debit
			demand[source][field] = debit/total
	for row in requests:
		var used = row.requested
		if row.from:
			if field_modes.get(row.src,"存量")!="指数":
				used *= demand[row.from][row.src]
				if whole.has(row.src):
					var sums = splits[row.from][row.src]
					sums[0]+=used
					used=roundf(sums[0])-sums[1]
					sums[1]+=used
			else:
				after[row.from][row.src] = after[row.from].get(row.src,0.0)-used
				if not _number(after[row.from][row.src]): return row.rule+" · 数值超限"
			if row.has("record"):
				after[row.from][row.record]=after[row.from].get(row.record,0.0)+used
				if not _number(after[row.from][row.record]): return row.rule+" · 记录超限"
		row.actual = used
		row.gain = used * row.ratio
		if row.to:
			after[row.to][row.dst] = after[row.to].get(row.dst,0.0)+row.gain
			if not _number(after[row.to][row.dst]): return row.rule+" · 数值超限"
	return ""


func step(frame):
	var tick = frame.tick + 1
	var at = Calendar.date(tick,time_unit)
	var after = frame.state.duplicate(true)
	if resets and (at["月份"]==1 or time_unit=="年"):
		for name in after:
			for field in resets:
				if after[name].has(field): after[name][field]=graph.templates[name].get(field,0.0)
	var requests = []
	var demand = {}
	var pending = {"产生":{},"消亡":{},"建立":{},"断开":{}}
	var events = []
	var phase = 0
	for m in matches:
		if at["累计月"] % m.rule.period or not Graph.eligible(m,frame): continue
		if m.rule.phase!=phase:
			var problem = _apply(after,requests,demand)
			if problem: return {"error":problem}
			events.append_array(requests)
			requests.clear()
			demand.clear()
			phase=m.rule.phase
		var issue = _collect(m,after,requests,demand,pending,at)
		if issue: return {"error":issue}
	var issue = _apply(after,requests,demand)
	if issue: return {"error":issue}
	var links = graph.resolve(frame,after,pending,events)
	events.append_array(requests)
	for event in events:
		event.time = at
		event.groups = []
		for title in event.get("rules",[event.rule]):
			var group = rule_groups[title]
			if group not in event.groups: event.groups.append(group)
	return {"tick":tick,"time":at,"state":after,"links":links,"events":events,"error":""}
