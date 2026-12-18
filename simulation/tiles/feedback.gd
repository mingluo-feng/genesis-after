extends RefCounted
## 种族、国家和地区实体只提交申请。每年地表与经济结清后，按地区统一分配。
const World = preload("laws/world.gd")
const Links = preload("habitat/resource_links.gd")
const OPS = ["增加属性","减少属性","转移资源","产生实体"]
const INPUTS = {"种族":["本族人口"],"国家":["收获","道路","开垦"],"实体":["遗留量","活动强度","能量"]}
const WATER = ["地下水","土壤水"]
const LIMIT = 8
var plans = {"种族":{},"国家":{},"实体":{}}
var events = {}


static func fields(kind):
	return ["年份","人口"]+INPUTS[kind]


static func _compile(r,kind):
	var refs = fields(kind).map(func(k): return "A."+k)
	var reads = []
	for value in [r.condition,r.amount]:
		var keys = {}
		if not value is String or value.length()>240: return {}
		for token in World.Formula.references().search_all(value):
			var name = token.get_string()
			if name.begins_with("B.") and name.length()<=14:
				keys[name.substr(2)] = true
				refs.append(name)
		reads.append(keys.keys())
	var condition = World.Formula.compile(r.condition,refs)
	var amount = World.Formula.compile(r.amount,refs)
	if not condition or not amount: return {}
	return {"test":condition,"quantity":amount,"reads":reads,"rule":r}


static func problem(rows,kind):
	if not rows is Array or rows.size()>LIMIT: return "每个来源最多 8 条地块影响"
	var names = {}
	var valid = RegEx.create_from_string("^"+World.Formula.IDENT+"$")
	for r in rows:
		if not World._shape(r,["name","enabled","every","until","condition","op","field","to","amount"]):
			return "地块影响字段不完整"
		if not World._text(r.name) or names.has(r.name): return "地块影响需填写不重复的名称（最多 24 字）"
		names[r.name] = true
		if not r.enabled is bool or r.op not in OPS: return r.name+" · 请检查操作与开关"
		for key in ["every","until"]:
			var n = r[key]
			if not World._number(n) or n!=floorf(n) or n<int(key=="every") or n>9999:
				return r.name+" · 周期应为 1～9999 年，截止年填 0 表示不限"
		if r.until and r.until<r.every: return r.name+" · 截止年早于首次执行"
		if r.op=="产生实体":
			if not World._text(r.field,40) or not r.field.is_valid_ascii_identifier(): return r.name+" · 请填写自然实体编号"
		elif not World._text(r.field,12) or not valid.search(r.field):
			return r.name+" · 请检查地块属性名"
		if r.op=="转移资源":
			if not World._text(r.to,12) or not valid.search(r.to) or r.field==r.to:
				return r.name+" · 需要两项不同的库存"
		elif r.to!="": return r.name+" · 仅转移资源需要去向"
		if not _compile(r,kind): return r.name+" · 条件或数量公式无效"
	return ""


func register(kind,id,title,source):
	var rows = source.get("feedback",[]).filter(func(r): return r.enabled)
	if not rows: return
	rows.sort_custom(func(a,b): return a.name<b.name)
	plans[kind][id] = {"title":title,"rules":rows.map(func(r):return _compile(r,kind))}


# 地块角色以法则包输出为准。普通属性沿用地图同名属性优先的查找次序。
static func _stock(laws,t,key):
	var field = laws.roles.get(key,Links.field(laws.model.modes,key))
	var owner = ""
	for obj in laws.sources[t]:
		if not laws.current.state.get(obj,{}).has(field): continue
		if owner: return {"issue":"多个对象持有 "+key}
		owner = obj
	if not owner:
		var env = laws.cells.get(t,{}).get("environment",{})
		if env.has(key): return {"issue":"","blocked":"环境读数不可改写","value":env[key]}
		return {"issue":"当地缺少 "+key}
	var role = laws.roles.find_key(field)
	var value = laws.current.state[owner][field]
	var info = {"issue":"","field":field,"value":value,"owner":owner,"role":role,
		"scale":1.0,"cap":World.MAX_VALUE,"whole":false,"blocked":""}
	if laws.targets[owner].size()!=1:
		info.blocked = "跨区共享库存不可改写"
	elif laws.model.modes[field]!="存量" or field in laws.model.resets or field in laws.model.discrete or field=="工坊地类":
		info.blocked = "仅能改变连续存量"
	elif role!=null:
		if not laws.areas.has(t) or (role not in WATER and role not in ["植被","地力"]):
			info.blocked = "该环境读数不可改写"
		elif role in WATER:
			if not laws.totals_by_area.has(field): info.blocked = "水量须按总量记录"
			info.whole = true
		else:
			if laws.totals_by_area.has(field): info.blocked = "植被和地力须按强度记录"
			info.whole = true
			info.scale = 10.0 if role=="植被" else 100.0*laws.areas[t]
			info.cap = 100.0
	return info


static func _lookup(laws,t,stocks,key):
	if not stocks.has(key): stocks[key] = _stock(laws,t,key)
	return stocks[key]


static func _read(keys,scope,laws,t,stocks):
	for key in keys:
		var info = _lookup(laws,t,stocks,key)
		if info.issue: return info.issue
		scope.B[key] = info.value
	return ""


func _collect(kind,id,facts,year,laws,t,stocks,rows):
	var plan = plans[kind][id]
	for spec in plan.rules:
		var r = spec.rule
		if year%int(r.every)!=0 or (r.until and year>r.until): continue
		var row = {"kind":kind,"id":id,"source":plan.title,"rule":r.name,"year":year,"until":int(r.until),
			"every":int(r.every),"op":r.op,"field":r.field,"to":r.to,"requested":0.0,"actual":0.0,"issue":""}
		var scope = {"A":facts,"B":{}}
		row.issue = _read(spec.reads[0],scope,laws,t,stocks)
		if not row.issue:
			var test = World.Formula.calc(spec.test,scope)
			if not is_finite(test): row.issue = "条件计算失败"
			elif test<=0: continue
			else: row.issue = _read(spec.reads[1],scope,laws,t,stocks)
		if not row.issue:
			var n = World.Formula.calc(spec.quantity,scope)
			if not World._number(n) or n<0: row.issue = "申请量无效"
			elif n==0: continue
			else: row.requested = n
		rows.append(row)


func advance(surface,result):
	events = {}
	var laws = surface.law_system
	if laws.current.error: return
	var year = result.year
	var visitors = {}
	for actor in result.get("entity_countries",[]):
		if not plans["实体"].has(actor.id) or actor.has("fell"): continue
		for t in actor.sites:
			var site = actor.sites[t]
			if site.units or site.strength:
				visitors.get_or_add(t,{})[actor.id] = site
	var planted = false
	for t in result.state.tiles:
		var tile = result.state.tiles[t]
		var residents = tile.people.keys().filter(func(sid): return tile.people[sid]>0 and plans["种族"].has(sid))
		if not residents and not plans["国家"].has(tile.owner) and not visitors.has(t): continue
		var facts = {"年份":year,"人口":tile.people.values().reduce(func(a,b):return a+b,0)}
		var rows = []
		var stocks = {}
		residents.sort()
		for sid in residents:
			_collect("种族",sid,facts.merged({"本族人口":tile.people[sid]}),year,laws,t,stocks,rows)
		if plans["国家"].has(tile.owner):
			var data = {"收获":result.tiles[t].economy.harvest,"道路":tile.land_state.road,"开垦":tile.land_state.cleared}
			_collect("国家",tile.owner,facts.merged(data),year,laws,t,stocks,rows)
		var ids = visitors.get(t,{}).keys()
		ids.sort()
		for id in ids:
			var site = visitors[t][id]
			var data = {"遗留量":site.units,"活动强度":site.strength,"能量":site.energy}
			_collect("实体",id,facts.merged(data),year,laws,t,stocks,rows)
		if not rows: continue
		events[t] = rows
		var growth = {}
		var requests = []
		for row in rows:
			if row.issue: continue
			if row.op=="产生实体":
				if not surface.entities: row.issue = "未启用地块实体"
				else: growth.get_or_add(row.field,[]).append(row)
				continue
			var a = _lookup(laws,t,stocks,row.field)
			var b = _lookup(laws,t,stocks,row.to) if row.to else a
			for info in [a,b]:
				if info.issue or info.blocked:
					row.issue = info.issue if info.issue else info.blocked
					break
			if row.issue: continue
			if row.to and a.field==b.field:
				row.issue = "来源与目标是同一库存"
			elif a.role in WATER or b.role in WATER:
				if not row.to or a.role not in WATER or b.role not in WATER: row.issue = "水只能在地下水与土壤水间转移"
			elif row.to and (a.role!=null or b.role!=null):
				row.issue = "植被、地力不能转为库存"
			if not row.issue: requests.append(row)
		if growth:
			surface.entities.plant(t,growth)
			planted = true
		if requests: _settle(surface,t,tile,stocks,requests)
	if planted: surface.entities._index()


# 冻结同一批支出与入账上限。当期收入不能再次支取，转移受限时未转出的部分留在原处。
static func _settle(surface,t,tile,stocks,rows):
	var laws = surface.law_system
	var balances = {}
	var demand = {}
	var whole = {}
	var incoming = {}
	var orders = []
	for row in rows:
		var a = stocks[row.field]
		var b = stocks[row.to] if row.to else a
		for item in [a,b]:
			if item.role in WATER:
				var n = surface.state.tiles[t].nature
				var capacity = laws.climate.sites[t].capacity if item.role=="地下水" else n.capacity+roundi(n.cover/10.0)
				item.cap = maxf(item.value,capacity*n.area)
			balances.get_or_add(item.owner,{})[item.field] = roundf(item.value*item.scale) if item.whole else item.value
			if item.whole: whole[item.field] = true
		var n = roundf(row.requested*a.scale) if a.whole else row.requested
		if n<=0:
			row.issue = "不足最小计量单位"
			continue
		var debit = row.op!="增加属性"
		var credit = row.op!="减少属性"
		var order = {"from":a.owner if debit else "","src":a.field,"to":"","requested":n,"ratio":1.0,"row":row}
		orders.append(order)
		if debit:
			var needs = demand.get_or_add(a.owner,{})
			needs[a.field] = needs.get(a.field,0.0)+n
		if credit: incoming.get_or_add(b.field,[]).append(order)
	World.settle_stock(balances,orders,demand,{},whole)
	for key in incoming:
		var group = incoming[key]
		var total = group.reduce(func(sum,o):return sum+o.actual,0.0)
		if not total: continue
		var first = group[0].row
		var target = stocks[first.to if first.to else first.field]
		var room = maxf(0,(target.cap-target.value)*target.scale)
		if target.whole: room = roundf(room)
		var ratio = minf(1,room/total)
		var paid = 0.0
		var cumulative = 0.0
		for o in group:
			cumulative += o.actual*ratio
			var gain = (roundf(cumulative) if target.whole else cumulative)-paid
			paid += gain
			if ratio<1:
				o.row.issue = "目标容量不足"
				if o.from: balances[o.from][o.src] += o.actual-gain
				o.actual = gain
		balances[target.owner][key] += paid
	var changed = {}
	for o in orders:
		var row = o.row
		var a = stocks[row.field]
		row.actual = o.actual/a.scale
		if not row.issue and o.actual<o.requested: row.issue = "库存不足，按比例分摊"
		elif not row.issue and not is_equal_approx(row.actual,row.requested): row.issue = "按地表精度取整"
		for item in [a,stocks[row.to] if row.to else a]:
			var value = clampf(balances[item.owner][item.field]/item.scale,0,item.cap)
			laws.current.state[item.owner][item.field] = value
			if item.role!=null: changed[item.role] = value
	if changed:
		var place = surface.state.tiles[t]
		for role in WATER:
			if changed.has(role): changed[role] /= place.nature.area
		laws._write(place,changed)
		tile.land_state.soil = place.land_state.soil
		if changed.has("地下水") and place.has("impact"): place.impact.groundwater = roundi(changed["地下水"])
		if surface.entities:
			var f = surface.entities.places[t].facts
			f.soil = tile.land_state.soil
			f.cover = place.nature.cover
			f.water = roundi(place.nature.water/float(place.nature.area))
