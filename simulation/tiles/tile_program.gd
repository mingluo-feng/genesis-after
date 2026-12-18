extends RefCounted
## 地块自身与特性共享本地规律。来源只决定挂载、追溯、叠绘和外部接收地址。
const Evolution = preload("../evolution/rules.gd")
const Stocks = preload("laws/world.gd")
const LOCAL = "tile-local-1"
const TRAIT = Evolution.TRAIT
const Formula = preload("laws/formula.gd")
const P = preload("laws/presets.gd")
const FORMAT = "surface-feature-1"
const LIMIT = 1000000000000
const PATTERNS = ["晶面","苔斑","砂纹","黑晶"]
const MAX_LAYERS = 4
const PREFIX = "图_"


static func examples():
	return [
		{"format":FORMAT,"id":"originium","name":"源石",
		"attributes":{"源石数量":0,"单位面积":4,"孕育能量":0,"源石粉尘":0},
		"derived":{"源石覆盖千分比":"min(1000,floor(1000*A.源石数量*A.单位面积/max(1,B.面积)))"},
		"rules":[{"name":"覆盖积能","enabled":true,"unit":"日","every":1,"when":"min(A.源石数量,max(A.源石覆盖千分比,A.源石粉尘)-299)",
			"target":"孕育能量","amount":"floor(max(A.源石覆盖千分比,A.源石粉尘)/10)"}],
		"spawn":{"entity":"originium_storm","field":"孕育能量","cost":10950,"when":"min(A.源石数量,max(A.源石覆盖千分比,A.源石粉尘)-299)"},
		"layer":{"pattern":"黑晶","color":"483b62","density":"A.源石覆盖千分比/1000","glow":"min(1,A.孕育能量/10950)"}},
		{"format":FORMAT,"id":"moss","name":"雨苔","attributes":{"苔被":15},"derived":{},
		"rules":[{"name":"随湿度生退","enabled":true,"unit":"年","every":1,"when":"1",
			"target":"苔被","amount":"min(100-A.苔被,floor((B.湿度-40)/4))"}],
		"layer":{"pattern":"苔斑","color":"6bac60","density":"A.苔被/100","glow":"0"}}]


static func _valid_id(key):
	return key is String and key.length()<=24 and RegEx.create_from_string("^"+Formula.IDENT+"\\z").search(key)!=null


static func _shape(d,keys):
	return d is Dictionary and d.size()==keys.size() and d.has_all(keys)


static func _integer(n,low,high):
	return (n is float or n is int) and n>=low and n<=high and n==floorf(n)


static func _fail(message):
	return {"error":"地块特性 · "+message}


# 只转换副本。旧模板的散列、规则标识、历史帧和外部沉积地址保持不变。
static func upgraded(item):
	var f = item.duplicate(true)
	if f.format==FORMAT:
		f.format = TRAIT
		f.kind = "tile"
	return f


static func local(title):
	return {"format":LOCAL,"kind":"tile","id":"local_"+title.sha256_text().left(16),
		"name":title,"attributes":{},"derived":{},"rules":[]}


static func switch_kind(item):
	var f = upgraded(item)
	if f.format==LOCAL:
		f.format = TRAIT
	else:
		f.format = LOCAL
		f.erase("exclusive")
		if not f.get("enabled",true): return item.duplicate(true)
		f.erase("enabled")
	return f


# 打包的普通规律仍由年度地块法则执行，保留它与自然规律的先后顺序。
static func annual_problem(rows,attributes):
	if not rows is Array or rows.size()>8: return "最多 8 条规律"
	for r in rows:
		if not _shape(r,["every","when","sign","threshold","target","op","amount","enabled"]): return "规律格式不完整"
		if not r.enabled is bool or not _integer(r.every,1,999) or not _integer(r.amount,1,1000000) or not _integer(r.threshold,0,1000000): return "请检查规律的周期和数值"
		if r.target not in attributes or (r.when!="" and r.when not in attributes and r.when not in P.ENVIRONMENT.map(func(k):return "环境·"+k)): return "规律引用了不存在的属性"
		if r.sign not in ["<","<=","=",">=",">"] or r.op not in ["增加","减少"]: return "请检查条件和作用"
	return ""


static func summary(d):
	var keys = d.attributes.keys()
	var count = d.rules.size()
	var traits = []
	for f in d.get("features",[]):
		keys.append_array(f.attributes.keys()+f.derived.keys())
		count += f.rules.size()+f.get("annual",[]).size()+int(f.has("spawn"))
		if f.format!=LOCAL: traits.append(f.name)
	return {"fields":keys,"rules":count,"traits":traits}


static func annual(d):
	var rows = d.rules.duplicate()
	var extras = d.get("features",[]).filter(func(f):return f.get("annual",[]) and f.get("enabled",true))
	extras.sort_custom(func(a,b):return a.id<b.id)
	for f in extras: rows.append_array(f.annual)
	return rows


static func initial(d):
	var values = d.attributes.duplicate()
	for f in d.get("features",[]): values.merge(f.attributes)
	return values


# 单独入库时允许声明尚未提供的依赖，装配时必须在目标上逐项解析。
static func portable(item):
	if not item is Dictionary or item.get("format") not in [FORMAT,TRAIT]: return _fail("请选择地块特性")
	var required = item.get("requires",[])
	if not required is Array or not required.all(_valid_id): return _fail("依赖属性无效")
	return prepare([item],required)


static func prepare(items,existing=[],host_id="template"):
	if not items is Array or items.size()>16: return _fail("每块地最多 16 组本地规律与特性")
	var sources = []
	var layers = 0
	var stocks = existing.duplicate()
	var derived = []
	for row in items:
		if not row is Dictionary: return _fail("预设须为字典")
		var required = ["format","id","name","attributes","derived","rules"]
		var optional = ["spawn"]
		if row.get("format")==FORMAT:
			required.append("layer")
		elif row.get("format") in [TRAIT,LOCAL]:
			required.append("kind")
			optional.append_array(["requires","layer","annual"])
			if row.format==TRAIT: optional.append_array(["exclusive","enabled"])
		else: return _fail("未知的地块特性版本")
		if not Evolution._shape(row,required,optional) or not _valid_id(row.id) or not Evolution._id(row.name) or row.name.length()>12 or (row.format!=FORMAT and row.name!=row.name.strip_escapes()):
			return _fail("请检查名称、编号与特性字段")
		if not row.attributes is Dictionary or not row.derived is Dictionary or (row.format==FORMAT and row.attributes.is_empty()):
			return _fail("请检查初值和派生属性")
		if row.attributes.size()+row.derived.size()>8: return _fail("每组最多 8 项属性")
		for k in row.attributes.keys()+row.derived.keys():
			if not _valid_id(k) or k.length()>10: return _fail("属性名称无效")
		for k in row.attributes:
			if not _integer(row.attributes[k],0,1000000): return _fail(k+" · 初值须为 0～1000000 的整数")
		if row.has("layer"): layers += 1
		stocks.append_array(row.attributes.keys())
		derived.append_array(row.derived.keys())
		sources.append(upgraded(row))
	if layers>MAX_LAYERS: return _fail("每块地最多叠绘四种纹样")
	var assembly = Evolution.compose("tile",host_id,sources,existing)
	if not assembly.ok: return _fail(assembly.error)
	var plans = {}
	for i in sources.size():
		var f = sources[i]
		var legacy = items[i].format==FORMAT
		var refs = ["B.面积","T.日","T.年"]
		for key in P.ENVIRONMENT: refs.append("B."+key)
		var writable = f.attributes.keys()
		var needs = f.get("requires",[])
		for k in needs:
			if k in stocks: writable.append(k)
		for k in writable: refs.append("A."+k)
		var plan = {"data":f,"legacy":legacy,"active":assembly.active[f.id],"derived":{},"rules":{},"layer":{}}
		for k in f.derived:
			var code = Formula.compile(f.derived[k],refs)
			if not code: return _fail(k+" · 派生公式仅可引用存量、环境与时间")
			plan.derived[k] = code
		for k in f.derived.keys()+needs:
			if k in derived: refs.append("A."+k)
		if f.has("annual"):
			var error = annual_problem(f.annual,f.attributes)
			if error: return _fail(error)
		if not f.rules is Array or f.rules.size()>8: return _fail("每组最多 8 条规律")
		for r in f.rules:
			if not Evolution._shape(r,["name","enabled","unit","every","when","target","amount"],[] if legacy else ["phase","op","source","ratio"]) or not _valid_id(r.name) or plan.rules.has(r.name):
				return _fail("规律格式或名称无效")
			if not r.enabled is bool or r.unit not in (["日","年"] if legacy else ["日","月","年"]) or not _integer(r.every,1,999) or r.target not in writable or not _integer(r.get("phase",1),1,99):
				return _fail(r.name+" · 请检查周期、阶段和目标存量")
			var op = r.get("op","增减")
			if op=="转化":
				if r.get("source") not in writable or r.source==r.target or not _integer(r.get("ratio",1),1,10000):
					return _fail(r.name+" · 转化需要不同的来源、目标和正整数倍率")
			elif op not in ["增减","消耗"] or r.has("source") or r.has("ratio"): return _fail("库存操作无效")
			var gate = Formula.compile(r.when,refs)
			var amount = Formula.compile(r.amount,refs)
			if not gate or not amount: return _fail(r.name+" · 公式无效，外部属性需先声明依赖")
			plan.rules[r.name] = {"gate":gate,"amount":amount,"data":r,"id":f.id}
		if f.has("layer"):
			var layer = f.layer
			if not _shape(layer,["pattern","color","density","glow"]) or layer.pattern not in PATTERNS or not layer.color is String or layer.color.length()!=6 or not Color.html_is_valid(layer.color):
				return _fail("纹样或颜色无效")
			for k in ["density","glow"]:
				plan.layer[k] = Formula.compile(layer[k],refs)
				if not plan.layer[k]: return _fail(f.name+" · 覆盖或发光公式无效")
		if f.has("spawn"):
			var s = f.spawn
			if not _shape(s,["entity","field","cost","when"]) or not _valid_id(s.entity) or not _integer(s.cost,1,1000000) or s.field not in f.attributes:
				return _fail("实体编号、消耗存量或数量无效")
			plan.spawn = Formula.compile(s.when,refs)
			if not plan.spawn: return _fail("孕育条件无效")
		plans[f.id] = plan
	return {"error":"","plans":plans,"owners":assembly.owners,"held":assembly.held}


static func _scope(plans,values,env,year):
	var a = {}
	for plan in plans.values():
		for k in plan.data.attributes: a[k] = values.get(PREFIX+k,plan.data.attributes[k])
		for k in plan.data.get("requires",[]):
			if values.has(PREFIX+k): a[k] = values[PREFIX+k]
	return {"A":a,"B":env,"T":{"日":365*year,"年":year}}


static func _derive(plans,scope,due=[]):
	for plan in plans.values():
		# 旧预设的日期公式只在自身到期时求值，其他来源的时钟不能触发它。
		if due and plan.legacy and not due.any(func(job):
			return job.law.id==plan.data.id or plans[job.law.id].data.get("requires",[]).any(func(k):return plan.derived.has(k))):
			continue
		for k in plan.derived:
			var n = Formula.calc(plan.derived[k],scope)
			if not is_finite(n) or absf(n)>LIMIT: return "派生量无效 · "+k
			scope.A[k] = n
	return ""


# 失败原因也会写入旧存档的年末记录。
static func _runtime_failure(plans,message):
	if plans.values().all(func(p):return p.legacy): return {"error":"地表要素 · "+message}
	return _fail(message)


static func read(plans,values,env,year):
	var scope = _scope(plans,values,env,year)
	var issue = _derive(plans,scope)
	if issue: return _runtime_failure(plans,issue)
	var fields = {}
	var layers = []
	var painted = []
	for id in plans:
		var plan = plans[id]
		for k in plan.data.attributes.keys()+plan.derived.keys(): fields[k] = scope.A[k]
		if not plan.layer: continue
		var layer = plan.data.layer
		var density = Formula.calc(plan.layer.density,scope)
		var glow = Formula.calc(plan.layer.glow,scope)
		if not is_finite(density) or not is_finite(glow): return _runtime_failure(plans,"绘制公式无效 · "+plan.data.name)
		painted.append(id)
		layers.append([Color(layer.color),Color(PATTERNS.find(layer.pattern)+1,clampf(density,0,1),clampf(glow,0,1))])
	return {"error":"","fields":fields,"layers":layers,"painted":painted}


# 区内日历与世界时钟分开。月末取本年十二等分的最后一天。
static func _days(r,year):
	var interval = int(r.every)
	if r.unit=="年": return [year*365] if year%interval==0 else []
	if r.unit=="月":
		var days = []
		for month in range(1,13):
			if ((year-1)*12+month)%interval==0: days.append((year-1)*365+floori(month*365./12))
		return days
	var start = (year-1)*365
	return range(start+interval-start%interval,year*365+1,interval)


# 只有不依赖日期与自身结果、且无其他组交叉读写的恒定净变化才可合并。
static func _repeatable(plan,law):
	if plan.rules.size()!=1 or law.data.get("op","增减")!="增减": return false
	for code in plan.derived.values()+[law.gate,law.amount]:
		for token in code:
			if token is Array and (token==["T","日"] or token==["A",law.data.target]): return false
	return true


static func schedule(plans,year):
	var shared = plans.values().any(func(p):return not p.data.get("requires",[]).is_empty())
	var result = {}
	var ids = plans.keys()
	ids.sort()
	for id in ids:
		var plan = plans[id]
		if not plan.active: continue
		var names = plan.rules.keys()
		names.sort()
		for key in names:
			var law = plan.rules[key]
			var r = law.data
			if not r.enabled: continue
			var days = _days(r,year)
			var times = 1
			if days and not shared and _repeatable(plan,law):
				times = days.size()
				days = [days.front()]
			for day in days:
				var at = day*100+int(r.get("phase",1))
				result.get_or_add(at,[]).append({"law":law,"times":times})
	result.sort()
	return result


static func _step(plans,scope,due,log):
	var issue = _derive(plans,scope,due)
	if issue: return issue
	var changes = {}
	var orders = []
	var demand = {}
	var reserved = {}
	for job in due:
		var law = job.law
		var r = law.data
		var gate = Formula.calc(law.gate,scope)
		if not is_finite(gate): return r.name+" · 条件无效"
		if gate<=0: continue
		var n = Formula.calc(law.amount,scope)
		if not _integer(n,-LIMIT,LIMIT): return r.name+" · 增减量须为有效整数"
		n = int(n)
		var event = log.get_or_add(law.id,{}).get_or_add(r.name,{"field":r.target,"count":0,"requested":0,"actual":0,"reason":""})
		event.count += job.times
		event.requested += n*job.times
		if r.get("op","增减")=="增减":
			var c = changes.get_or_add(r.target,{"sum":0,"items":[]})
			c.sum += n*job.times
			c.items.append([event,n*job.times])
			continue
		if n<0: return "库存支出不能为负 · "+r.name
		var source = r.get("source",r.target)
		event.op = r.op
		event.field = source
		if n==0: continue
		var costs = demand.get_or_add("self",{})
		costs[source] = costs.get(source,0)+n
		reserved[source] = true
		reserved[r.target] = true
		orders.append({"from":"self","src":source,"to":"self" if r.op=="转化" else "",
			"dst":r.target,"ratio":r.get("ratio",1),"requested":n,"rule":r.name,"event":event})
	# 消耗按期初存量分摊。净增减先相抵，不能隐式参与同阶段的库存竞争。
	if orders:
		for field in reserved:
			if changes.has(field): return field+" · 请把净增减与库存支出分到不同阶段"
		issue = Stocks.settle_stock({"self":scope.A},orders,demand,{},reserved)
		if issue: return issue
		for o in orders:
			o.event.actual += o.actual
			if o.to:
				o.event.product = o.dst
				o.event.gain = o.event.get("gain",0)+o.gain
			if o.actual<o.requested: o.event.reason = "库存不足"
			if scope.A[o.dst]>LIMIT: return "转化超限 · "+o.rule
	for target in changes:
		var c = changes[target]
		var total = scope.A[target]+c.sum
		scope.A[target] = clampf(total,0,LIMIT)
		var excess = total-scope.A[target]
		for item in c.items:
			var cut = clampf(excess,mini(item[1],0),maxi(item[1],0))
			excess -= cut
			item[0].actual += item[1]-cut
			if cut: item[0].reason = "存量不足" if cut<0 else "超过上限"
	return ""


static func advance(plans,values,env,year,region,calendar):
	var result = {"error":"","log":{},"requests":[],"updates":{}}
	var scope = _scope(plans,values,env,year)
	for at in calendar:
		scope.T["日"] = floori(at/100.)
		var problem = _step(plans,scope,calendar[at],result.log)
		if problem: return _runtime_failure(plans,problem)
	scope.T["日"] = year*365
	var issue = _derive(plans,scope)
	if issue: return _runtime_failure(plans,issue)
	for id in plans:
		var plan = plans[id]
		for k in plan.data.attributes:
			result.updates[PREFIX+k] = scope.A[k]
		for k in plan.data.get("requires",[]):
			if values.has(PREFIX+k): result.updates[PREFIX+k] = scope.A[k]
		if not plan.active or not plan.has("spawn"): continue
		var gate = Formula.calc(plan.spawn,scope)
		if not is_finite(gate): return _runtime_failure(plans,"孕育条件无效")
		var s = plan.data.spawn
		var count = mini(1000000000,floori(scope.A[s.field]/s.cost))
		if gate>0 and count>0:
			result.requests.append({"region":region,"entity":s.entity,"source":id,"amount":count})
	var check = read(plans,values.merged(result.updates,true),env,year)
	return _runtime_failure(plans,check.error) if check.error else result
