extends RefCounted
const A = preload("attributes.gd")
const Automatic = preload("res://simulation/core/automatic.gd")
const F = preload("formula.gd")
const KINDS = ["world","tile","country","species","entity","relation"]
const PORTS = {"yield_percent":"产出率（百分点）","food_capacity":"产粮上限","need_percent":"需粮（百分点）","work_percent":"劳动效率（百分点）","birth":"出生倍率（百分点）","mortality":"死亡率（千分点）"}
const FACTS = {"people":"人口","residents":"当地本族人数","food":"存粮","materials":"物料","soil":"地力","road":"道路","area":"地区面积","owner":"所属国家","rain":"降雨","water":"土壤水","heat":"温度","tech":"技术","year":"年份"}
const TABLES = ["defs","rules","traits","templates","objects"]

static func blank():
	return {"units":{"year":1},"defs":{},"rules":{},"traits":{},"templates":{},"objects":{}}

static func positive(v):
	return A.accepts("int",v) and v>0

static func references(ids,table):
	return ids is Array and ids.all(func(id):return id is String and table.has(id) and ids.count(id)==1)

static func expression(x,p,depth=0):
	if depth>48: return false
	if not x is Array: return x==null or x is String or x is bool or A.numeric(x)
	if not x or not x[0] is String: return false
	var op = x[0]
	if op=="fact": return x.size() in [2,3] and FACTS.has(x[1]) and (x.size()==2 or x[2] in ["self","target"])
	if op=="read": return x.size() in [2,3] and p.defs.has(x[1]) and (x.size()==2 or x[2] in ["self","target"])
	if op=="actual":
		if x.size()==3 and p.rules.has(x[1]):
			var source = p.rules[x[1]]
			if not x[2] is String or not x[2]: return false
			for branch in [source.get("actions",[]),source.get("otherwise",[])]:
				if branch is Array and branch.any(func(a):return a is Dictionary and a.get("id")==x[2] and a.get("op")=="consume"): return true
			return false
		return x.size()==2 and x[1] is String
	if not ((op in F.BINARY and x.size()==3) or (op in F.UNARY and x.size()==2) or op in F.GROUP): return false
	return x.slice(1).all(func(v):return expression(v,p,depth+1))

# 在编辑、导入与开局使用同一份检查。无可以出现在任意类型的位置。
static func domain(t):
	if t in A.NUMBER: return "数值"
	if t is String and t=="bool": return "布尔"
	return "文本"

static func infer(x,p):
	if x==null: return ""
	if x is String: return "文本"
	if x is bool: return "布尔"
	if A.numeric(x): return "数值"
	var op = x[0]
	if op=="read": return domain(p.defs[x[1]].type)
	if op=="fact": return "文本" if x[1]=="owner" else "数值"
	if op=="actual": return "数值"
	var needed = "数值"
	if op in ["and","or","not"]: needed = "布尔"
	elif op=="concat": needed = "文本"
	elif op in ["==","!="]: needed = ""
	for part in x.slice(1):
		var got = infer(part,p)
		if not got: continue
		if got.begins_with("!"): return got
		if not needed: needed = got
		if got!=needed: return "!"+op+" 需要"+needed+"，收到"+got
	return "布尔" if op in ["==","!=",">","<",">=","<="] else needed

static func claims(x):
	if not x is Array: return []
	if x[0]=="actual": return [x.slice(1)]
	var found = []
	for part in x.slice(1): found.append_array(claims(part))
	return found

static func source_of(p,claim):
	if claim.size()==2: return claim[0]
	var found = ""
	for id in p.rules:
		for branch in [p.rules[id].get("actions",[]),p.rules[id].get("otherwise",[])]:
			if not branch is Array: continue
			for a in branch:
				if not a is Dictionary or a.get("op")!="consume" or a.get("id")!=claim[0]: continue
				if found and found!=id: return ""
				found = id
	return found

static func formula_problem(x,p,expected,stage):
	if not expression(x,p): return "公式结构、引用或嵌套深度无效"
	var got = infer(x,p)
	if got.begins_with("!"): return got.substr(1)
	if got and got!=domain(expected): return "需要"+domain(expected)+"，公式返回"+got
	for claim in claims(x):
		var rid = source_of(p,claim)
		if not rid: return "找不到唯一的消耗来源"
		var prior = p.rules[rid].get("stage",1)
		if not positive(prior) or stage<=prior: return "使用实耗的阶段必须晚于消耗阶段"
	return ""

static func holder_problem(p,h):
	if not h is Dictionary or h.has("values") or h.has("removed") or h.get("kind") not in KINDS: return "对象类别无效"
	if not h.get("name","") is String or (h.has("template") and not p.templates.has(h.template)): return "对象定义无效"
	if not references(h.get("rules",[]),p.rules) or not references(h.get("traits",[]),p.traits): return "对象引用无效或重复"
	for tid in h.get("traits",[]):
		if not permits(p.traits[tid],h.kind): return "特性不适用"
	if not h.get("initial",{}) is Dictionary: return "初值表无效"
	for id in h.get("initial",{}):
		if not p.defs.has(id) or not A.accepts(p.defs[id].type,h.initial[id]): return "属性初值无效"
	if h.kind=="relation":
		if not h.get("edge") is String or not h.edge: return "关系类型无效"
		for key in ["from","to"]:
			if not h.get(key) is String or not h[key]: return "关系缺少端点"
	return ""

static func permits(trait_def,kind):
	return not trait_def.get("kinds",[]) or kind in trait_def.kinds

static func problem(p):
	if not p is Dictionary or not p.get("units") is Dictionary or not p.units.has("year"): return "时间单位无效"
	for k in p.units:
		if not k is String or not k or not positive(p.units[k]): return "时间换算无效"
	for table in TABLES:
		if not p.get(table) is Dictionary: return "缺少 "+table
		for id in p[table]:
			if not id is String or not id or not p[table][id] is Dictionary: return "作品编号无效"
			if table in ["defs","rules","traits"] and not A.valid_id(id): return "UUID 无效"
	if not p.get("tile_types",{}) is Dictionary: return "地块挂载无效"
	if not references(p.get("mounts",[]),p.traits): return "装配引用无效"
	for d in p.defs.values():
		if not A.valid(d): return "属性定义无效"
	for t in p.traits.values():
		if t.has("auto_policy"):
			if not t.get("kinds") is Array or t.kinds!=["world"]: return "自动偏好只能装配给世界"
			var problem_text = Automatic.problem(t.auto_policy)
			if problem_text: return problem_text
		if not t.get("name","") is String: return "特性名称无效"
		if not references(t.get("rules",[]),p.rules) or not references(t.get("attrs",[]),p.defs): return "特性引用无效"
		if not t.get("kinds",[]) is Array or not t.get("kinds",[]).all(func(k):return k in KINDS): return "宿主类型无效"
	for id in p.get("tile_types",{}):
		var tile = p.tile_types[id]
		if not id is String or not tile is Dictionary or tile.get("kind")!="tile": return "地块挂载无效"
		var issue = holder_problem(p,tile)
		if issue: return issue
	for h in p.templates.values()+p.objects.values():
		var issue = holder_problem(p,h)
		if issue: return issue
	var policy = {}
	for id in p.objects.get("world",{}).get("traits",[]):
		var next = p.traits[id].get("auto_policy",{})
		if not next: continue
		if policy and _json_value(policy)!=_json_value(next): return "世界已装配其他自动偏好，请先卸载原特性"
		policy = next
	for h in p.objects.values():
		if h.kind=="relation":
			for end in [h.from,h.to]:
				if not p.objects.has(end): return "关系端点不存在"
	for r in p.rules.values():
		if not r.get("name","") is String: return "规律名称无效"
		if not r.get("enabled",true) is bool or r.get("on","tick") not in ["tick","birth","death","attach","detach"]: return "触发方式无效"
		if not positive(r.get("every",1)) or not p.units.has(r.get("unit","year")): return "周期无效"
		if r.get("every",1)*float(p.units[r.get("unit","year")])>9007199254740991: return "周期超过可表示范围"
		if not positive(r.get("stage",1)) or not expression(r.get("when"),p): return "条件或阶段无效"
		var q = r.get("select",{})
		if not q is Dictionary or not q.get("path",[]) is Array or not q.get("path",[]).all(func(k):return k is String): return "查找路径无效"
		if q.has("receipt"):
			if q.has("id") or q.get("path",[]) or not q.receipt is Array or q.receipt.size()!=2 or not expression(["actual"]+q.receipt,p): return "实耗目标无效"
			var prior = p.rules[q.receipt[0]].get("stage",1)
			if not positive(prior) or r.get("stage",1)<=prior: return "实耗目标只能在后续阶段使用"
		if q.has("kind") and q.kind not in KINDS: return "筛选类型无效"
		if q.has("trait") and not p.traits.has(q.trait): return "筛选特性不存在"
		if q.has("id") and (not q.id is String or not q.id): return "筛选编号无效"
		if not expression(q.get("where"),p) or not positive(q.get("limit",1)) or not positive(q.get("distance",1)): return "筛选条件无效"
		if q.get("order","all") not in ["all","nearest","random"] and not p.defs.has(q.order): return "排序属性不存在"
		if not q.get("desc",false) is bool: return "排序方向无效"
		for test in [r.get("when"),q.get("where")]:
			var problem_text = formula_problem(test,p,"bool",r.get("stage",1))
			if problem_text: return problem_text
		if r.get("mode","independent") not in ["independent","full","ratio"]: return "消耗方式无效"
		if not r.get("actions") is Array or not r.get("otherwise",[]) is Array: return "动作列表无效"
		for branch in [r.actions,r.get("otherwise",[])]:
			var names = {}
			for a in branch:
				if not a is Dictionary or a.get("to","target") not in ["target","self"]: return "动作目标无效"
				if a.has("id"):
					if not a.id is String or not a.id or names.has(a.id): return "动作编号无效"
					names[a.id] = true
				if a.has("attr") and a.get("op") not in ["add","set","mul","consume","remove"]: return "对象操作不能带属性目标"
				match a.get("op"):
					"request":
						if not PORTS.has(a.get("port")) or not a.has("expr") or not expression(a.expr,p): return "地区请求无效"
					"add","mul","set","consume","remove":
						if not p.defs.has(a.get("attr")): return "动作属性不存在"
						var amount = a.get("expr")
						if amount!=null and not amount is Array:
							if not A.accepts("real" if a.op=="mul" else p.defs[a.attr].type,amount): return "动作数值类型不符"
							if a.op=="consume" and (not A.numeric(amount) or amount<0): return "消耗量不能为负"
						if a.op not in ["set","remove"] and p.defs[a.attr].type not in A.NUMBER: return "非数值属性只能赋值"
						if a.op!="remove" and (not a.has("expr") or not expression(a.expr,p)): return "动作表达式无效"
					"attach","detach":
						if not p.traits.has(a.get("trait")): return "未定义的特性"
					"create":
						if not p.templates.has(a.get("template")): return "对象模板不存在"
					"die": pass
					_: return "未知操作"
				if a.op in ["request","add","mul","set","consume"]:
					var expected = "real" if a.op in ["mul","request"] else p.defs[a.attr].type
					var problem_text = formula_problem(a.expr,p,expected,r.get("stage",1))
					if problem_text: return problem_text
	return ""

# 在副本上补全定义。导入对象只携带定义与初值，禁止接收运行时库存。
static func _json_value(item):
	return JSON.parse_string(JSON.stringify(item,"",true,true))


static func merge_pack(base,incoming):
	var issue = problem(incoming)
	if issue: return {"error":issue}
	var result = base.duplicate(true)
	for table in TABLES:
		for id in incoming[table]:
			var item = incoming[table][id]
			if result[table].has(id):
				var old = result[table][id]
				if A.same(old,item) if table=="defs" else old==item or _json_value(old)==_json_value(item): continue
				return {"error":"编号冲突 · "+id}
			result[table][id] = item.duplicate(true)
	for id in incoming.get("tile_types",{}):
		var entries = result.get_or_add("tile_types",{})
		if entries.has(id) and _json_value(entries[id])!=_json_value(incoming.tile_types[id]): return {"error":"地块挂载冲突 · "+id}
		entries[id] = incoming.tile_types[id].duplicate(true)
	for r in incoming.rules.values():
		var unit = r.get("unit","year")
		if result.units.has(unit): continue
		var delta = incoming.units[unit]*float(result.units.year)/incoming.units.year
		if not positive(delta):
			if result.units.size()==1 and result.units.year==1:
				result.units = incoming.units.duplicate()
				continue
			return {"error":"目标世界无法整分时间单位 · "+unit}
		result.units[unit] = int(delta)
	return {"error":problem(result),"pack":result}

# 闭包提取仅追踪 UUID、模板及初值，永远不复制其他持有者或世界运行帧。
static func extract(p,host,include_holder=true):
	var result = blank()
	if not p: return result
	var holder = p.get("tile_types",{}).get(host.trim_prefix("type/")) if host.begins_with("type/") else p.objects.get(host)
	if not holder: return result
	var h = holder.duplicate(true)
	if include_holder:
		if host.begins_with("type/"): result.tile_types = {host.trim_prefix("type/"):h}
		else: result.objects[host] = h
	else: result.mounts = h.get("traits",[]).duplicate()
	result.units = p.units.duplicate()
	var queue = [["holder",h]]
	while queue:
		var item = queue.pop_back()
		var section = item[0]
		var row = item[1]
		if section=="expr":
			if not row is Array: continue
			if row[0]=="read": queue.append(["defs",row[1]])
			elif row[0]=="actual": queue.append(["rules",source_of(p,row.slice(1))])
			else:
				for part in row.slice(1): queue.append(["expr",part])
			continue
		if section!="holder":
			if result[section].has(row): continue
			result[section][row] = p[section][row].duplicate(true)
			row = result[section][row]
		match section:
			"holder","traits","templates":
				for id in row.get("rules",[]): queue.append(["rules",id])
				for id in row.get("traits",[]): queue.append(["traits",id])
				for id in row.get("attrs",[])+row.get("initial",{}).keys(): queue.append(["defs",id])
				if row.has("template"): queue.append(["templates",row.template])
			"rules":
				var q = row.get("select",{})
				if q.has("trait"): queue.append(["traits",q.trait])
				if q.has("receipt"): queue.append(["rules",q.receipt[0]])
				if p.defs.has(q.get("order","")): queue.append(["defs",q.order])
				queue.append(["expr",q.get("where")])
				queue.append(["expr",row.get("when")])
				for a in row.actions+row.get("otherwise",[]):
					if a.has("attr"): queue.append(["defs",a.attr])
					if a.op=="create": queue.append(["templates",a.template])
					if a.op in ["attach","detach"]: queue.append(["traits",a.trait])
					queue.append(["expr",a.get("expr")])
	if not include_holder and h.get("rules",[]):
		var direct = A.uuid()
		result.traits[direct] = {"rules":h.rules.duplicate()}
		result.mounts.append(direct)
	return result


static func extract_map(p,sites,with_locations=true):
	var out = blank()
	if not p: return out
	out.units = p.units.duplicate()
	var hosts = []
	for tid in sites:
		if with_locations and p.objects.has("tile/"+tid): hosts.append("tile/"+tid)
	for id in p.get("tile_types",{}):
		if id in sites.values(): hosts.append("type/"+id)
	for host in hosts:
		var partial = extract(p,host)
		for table in TABLES+["tile_types"]:
			if partial.has(table): out.get_or_add(table,{}).merge(partial[table])
	return out


static func rename_holder(p,old,key):
	if old==key: return ""
	if p.objects.has(key): return "持有者编号冲突"
	if p.objects.has(old):
		p.objects[key] = p.objects[old]
		p.objects.erase(old)
	for h in p.objects.values()+p.templates.values():
		if h.kind!="relation": continue
		for field in ["from","to"]:
			if h[field]==old: h[field] = key
	for r in p.rules.values():
		if r.get("select",{}).get("id")==old: r.select.id = key
	return ""



# 只处理有类型的引用，不能把恰好等于 UUID 的文本常量、名称或描述也改掉。
static func replace_rule_attribute(rule,old,key):
	var q = rule.get("select",{})
	if q.get("order")==old: q.order = key
	var queue = [q.get("where"),rule.get("when")]
	for a in rule.actions+rule.get("otherwise",[]):
		if a.get("attr")==old: a.attr = key
		queue.append(a.get("expr"))
	while queue:
		var x = queue.pop_back()
		if not x is Array: continue
		if x[0]=="read" and x[1]==old: x[1] = key
		queue.append_array(x.slice(1))
