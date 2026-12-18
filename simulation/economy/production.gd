extends RefCounted
## 世界拥有产业和工艺。国家只存编号到权重的映射，运行时才按本局名录展开。
const Economy = preload("economy.gd")
const LIMIT = 12
const WORK = {"direct":"定额生产","field":"耕种与放牧","mine":"采矿与制材","lab":"耗矿研究"}
const RESOURCES = ["粮食","矿产","物料","研究","驼兽"]
const BASE = [
	{"id":"farm","name":"农业","work":"field","outputs":{}},
	{"id":"mine","name":"工业","work":"mine","outputs":{}},
	{"id":"lab","name":"科研","work":"lab","outputs":{}}]
const ROLES = ["field","mine","lab"]
var rows
var names = []
var ids = []
var roles = []
var canonical = []
var standard
var all_terrain
var food = []


static func defaults():
	return {"rows":BASE.duplicate(true)}


static func _name(s):
	return s is String and s.length() in range(1,13) and s==s.strip_edges().strip_escapes() and not s.contains("〔") and not s.contains("〕")


static func problem(pack):
	if not pack is Dictionary or pack.size()!=1 or not pack.get("rows") is Array or pack.rows.size() not in range(1,LIMIT+1):
		return "世界需要 1 至 %d 项产业" % LIMIT
	var keys = {}
	var titles = {}
	for r in pack.rows:
		if not r is Dictionary or r.size()!=4 or not r.get("id") is String or not r.id.is_valid_ascii_identifier() or r.id.length()>48 or keys.has(r.id):
			return "产业编号无效或重复"
		if not _name(r.get("name")) or titles.has(r.name): return "产业名称须为 1 至 12 字且不重复"
		keys[r.id] = true
		titles[r.name] = true
		if not r.get("work") in WORK or not r.get("outputs") is Dictionary or r.outputs.size()>12: return r.name+"的生产方式或产出无效"
		if r.work=="direct" and not r.outputs: return r.name+"需要至少一种产出"
		for k in r.outputs:
			var n = r.outputs[k]
			if not _name(k) or not (n is int or n is float) or not is_finite(n) or n<=0 or n>10000 or n!=int(n):
				return r.name+"的产物名须为 1 至 12 字，每百人年产量须为 1 至 10000 的整数"
	return ""


static func valid_preferences(data):
	if data is Array: return Economy.valid(data)
	if not data is Dictionary or not data or data.size()>LIMIT: return false
	for k in data:
		if not k is String or k.length()>48 or not k.is_valid_ascii_identifier(): return false
	return Economy.valid(data.values(),data.size())


func _init(pack=defaults()):
	rows = pack.rows
	standard = rows==BASE
	for i in rows.size():
		var r = rows[i]
		names.append(r.name)
		ids.append(r.id)
		roles.append(ROLES.find(r.work))
		if r.work=="field" or r.outputs.has("粮食"): food.append(i)
		canonical.append(i)
	canonical.sort_custom(func(a,b): return ids[a]<ids[b])
	all_terrain = roles.size()==3 and roles.has(0) and roles.has(1) and roles.has(2)


# 按最大余数分配整数。相同余数按稳定编号，调整显示顺序不改变结果。
func split(weights,n):
	var total = weights.reduce(func(a,b):return a+b,0)
	var amounts = []
	var order = canonical.duplicate()
	var left = n
	for x in weights:
		var part = floori(x*n/float(total)) if total else floori(float(n)/weights.size())
		amounts.append(part)
		left -= part
	if total:
		order.sort_custom(func(a,b):
			var d = (int(weights[a])*n)%int(total)-(int(weights[b])*n)%int(total)
			return d>0 if d else ids[a]<ids[b])
	for i in left: amounts[order[i]]+=1
	return amounts


func preferences(values):
	var result = {}
	for i in ids.size(): result[ids[i]] = float(values[i])
	return result


func target(data):
	var weights = {}
	if data is Array:
		for i in BASE.size(): weights[BASE[i].id] = data[i]
	else: weights = data
	return split(ids.map(func(id):return int(weights.get(id,0))),100)


func adjust(prev,i,value):
	if prev.size()==1: return [100]
	var weights = prev.duplicate()
	weights[i] = 0
	if weights.max()==0:
		weights.fill(1)
		weights[i] = 0
	var next = split(weights,100-int(value))
	next[i] = int(value)
	return next


# 旧定额工艺按唯一显示名引用国库，地形工艺使用业务模块的固定端口。
func outputs(i,stores):
	var result = ["food"] if i in food else []
	for title in rows[i].outputs:
		if stores.has(title) and stores[title] not in result: result.append(stores[title])
	return result


func grouped(values):
	var result = [0,0,0]
	for i in roles.size():
		if roles[i]>=0: result[roles[i]] += values[i]
	return result


func policy(target_values,priorities):
	var weights = target_values.duplicate()
	var base = grouped(target_values)
	for i in roles.size():
		var key = roles[i]
		if key<0: continue
		var count = roles.count(key)
		weights[i] = roundi(priorities[key]*float(target_values[i])/base[key]) if base[key] else roundi(float(priorities[key])/count)
	return split(weights,100) if weights.max()>0 else target_values.duplicate()


func plans(goal,has_mines):
	var result = [goal]
	var options = [[100,0,0],[80,20,0],[75,25,0],[60,20,20],[50,50,0]]
	if not has_mines:
		var totals = grouped(goal)
		options.append([totals[0]+totals[1],0,totals[2]])
	if all_terrain:
		for p in options: result.append(roles.map(func(i):return p[i]))
	else:
		for i in canonical:
			if i not in food: continue
			for percent in [100,80]:
				var p = adjust(goal,i,percent)
				if p not in result: result.append(p)
	return result


func workers(n,shares):
	# 三种地形工艺在同一地块依次取整，保持迁移前的用工和余数分配。
	if all_terrain:
		var farm = roundi(n*shares[roles.find(0)]/100.0)
		var mine = mini(n-farm,roundi(n*shares[roles.find(1)]/100.0))
		var parts = [farm,mine,n-farm-mine]
		return roles.map(func(i):return parts[i])
	return split(shares,n)


# 同一批劳动力先按产业分配，再汇总到地形工艺。定额联产不重复占用人手。
func allocate(n,shares,b,t):
	var counts = workers(n,shares)
	for i in canonical:
		b.crew[i] += counts[i]
		for k in rows[i].outputs:
			var v = counts[i]*int(rows[i].outputs[k])/100.0
			if k in ["粮食","物料"]: v = floori(v)
			b.products[k] = Economy.quant(b.products.get(k,0)+v)
			b.receipts[ids[i]][k] = Economy.quant(b.receipts[ids[i]].get(k,0)+v)
			if k=="粮食": b.extra_food[t] = b.extra_food.get(t,0)+int(v)
			if k=="物料": b.extra_materials[t] = b.extra_materials.get(t,0)+int(v)
	return grouped(counts)


func complete(b,c,product_ids={}):
	var effective = b.crew.duplicate()
	if all_terrain:
		for i in roles.size():
			if not rows[i].outputs: effective[i] = b.active[roles[i]]
	else: _effective_by_role(b,effective)
	b.active = effective
	b.idle = b.power-effective.reduce(func(a,x):return a+x,0)
	b.goods = c.get("goods",{}).duplicate()
	for k in b.products:
		if k not in RESOURCES:
			var key = product_ids.get(k,k)
			b.goods[key] = Economy.quant(b.goods.get(key,0)+b.products[k])


func _effective_by_role(b,effective):
	for role in 3:
		if not b.active[role]:
			for i in canonical:
				if roles[i]==role and not rows[i].outputs: effective[i] = 0
			continue
		var weights = b.crew.duplicate()
		for i in roles.size():
			if roles[i]!=role: weights[i]=0
		var worked = split(weights,b.active[role])
		for i in canonical:
			if roles[i]==role and not rows[i].outputs: effective[i] = worked[i]


func describe(values):
	var parts = []
	for i in ids.size(): parts.append("%s %d%%" % [names[i],values[i]])
	return "　".join(parts)


static func recipe(r):
	var parts = []
	if r.work!="direct": parts.append({"field":"按地力收粮、放牧得驼兽","mine":"按矿藏采矿，余工制材","lab":"消耗矿产换取研究"}[r.work])
	for k in r.outputs: parts.append("%s +%d" % [k,r.outputs[k]])
	return "，".join(parts)


# 转换草稿时只更换国家偏好字段，保留其它定义和作品编号。
static func convert(plan):
	var pack = plan.get_or_add("production",defaults())
	var error = problem(pack)
	if error: return error
	var catalog = new(pack)
	var roster = plan.get("bundled",{})
	if not roster is Dictionary: return "国家库格式无效"
	for cid in roster:
		var p = roster[cid]
		if not p is Dictionary or not valid_preferences(p.get("industries")): return "产业偏好无效 · "+str(cid)
		var prefs = catalog.preferences(catalog.target(p.industries))
		if p.industries is Array or p.industries!=prefs: roster[cid] = p.merged({"industries":prefs},true)
	return ""
