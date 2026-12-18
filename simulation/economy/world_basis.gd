extends RefCounted
## 世界持有资源与加点规则。公式只读取当前阶段的快照，国库和地方账各自提交实际变化。
const Formula = preload("../tiles/laws/formula.gd")
const Economy = preload("economy.gd")
const Effects = preload("../growth/ability_effects.gd")
const STOCK = {"food":"foodPerPop","ore":"ore","beast":"beast"}
const STORES = {"food":"粮食","ore":"矿产","beast":"驼兽","research":"研究","points":"成长点"}
const SKILLS = {"rule":"统治","tech":"科技","culture":"文化","pop":"住房"}
const Templates = preload("../core/action_templates.gd")
const Supply = preload("supply.gd")
var decision = {}
var templates
var metrics
var fields
var custom_actions
const EXTRA = ["人口","领地","行动力","物料","需粮"]
const LIMIT = 12
const LOCAL = {
	"food":{"ration":100.0,"reserve":2.0,"old_loss":20.0,"fresh_loss":5.0},
	"ore":{"tools":0.5,"study":0.5}}
var terms
var effect_rows
var annual = {}
var effects
var programs = {}
var stores
var skills
var code = {}
var standard
var custom_growth
var custom_goods = false
var product_ids = {}
var product_labels = {}
var weighted = false


static func store_row(title):
	return {"name":title,"start":0.0,"change":"0","cap":0.0}


static func skill_row(title):
	return {"name":title,"start":0.0,"change":"0","cap":10.0,"cost":1.0,"enabled":true,"priority":""}


static func defaults():
	var pack = {"templates":Templates.defaults(),"metrics":{},"effects":Effects.catalog(),"stores":{},"skills":{},"weights":{},"actions":{}}
	for id in STORES:
		var row = store_row(STORES[id])
		if id in STOCK: row.erase("start")
		row.merge(LOCAL.get(id,{}))
		pack.stores[id] = row
	pack.stores.points.merge({"start":1.0,"change":"1","cap":3.0},true)
	for id in SKILLS:
		var row = skill_row(SKILLS[id])
		row.erase("start")
		pack.skills[id] = row
	return pack


static func _whole(n,low,high):
	return (n is int or n is float) and is_finite(n) and n>=low and n<=high and int(n)==n


static func _valid_id(id):
	return (id is String or id is StringName) and str(id).length()<=48 and str(id).is_valid_ascii_identifier()


static func upgrade(pack):
	if not pack is Dictionary: return pack
	if not pack.has("templates"): pack = pack.merged({"templates":Templates.defaults()})
	if not pack.has("metrics"): pack = pack.merged({"metrics":{}})
	if not pack.has("effects"): return pack.merged({"effects":Effects.catalog()})
	if not pack.effects is Dictionary: return pack
	var rows = pack.effects.duplicate()
	for id in rows:
		if rows[id] is String and id in Effects.DEFAULTS:
			rows[id] = Effects.row(Effects.LABELS[id][0],id,rows[id])
	return pack.merged({"effects":rows},true)


# 旧局只记录了公式。仅在完全等价时还原旧指纹，明确删除的效果不能补回。
static func for_hash(setup):
	if not setup.has("basis"): return setup
	var pack = setup.basis
	if pack.get("metrics",{}) or pack.get("templates",Templates.defaults())!=Templates.defaults(): return setup
	setup = setup.duplicate()
	pack = pack.duplicate()
	pack.erase("templates")
	pack.erase("metrics")
	setup.basis = pack
	if not pack.has("effects"): return setup
	var rows = upgrade(pack).effects
	var prior = {}
	if rows.size()!=Effects.DEFAULTS.size(): return setup
	for id in Effects.DEFAULTS:
		if not rows.has(id) or rows[id]!=Effects.row(Effects.LABELS[id][0],id,rows[id].formula): return setup
		prior[id] = rows[id].formula
	var result = setup.duplicate()
	result.basis = pack.duplicate()
	if prior!=Effects.DEFAULTS: result.basis.effects = prior
	elif upgrade(pack)==defaults(): result.erase("basis")
	else: result.basis.erase("effects")
	return result


static func problem(pack,production):
	pack = upgrade(pack)
	if not pack is Dictionary or pack.size()!=7+int(pack.has("decision")) or not pack.has("effects"): return "世界基底格式无效"
	for key in ["stores","skills","weights","actions"]:
		if not pack.get(key) is Dictionary: return "世界基底缺少 "+key
	if not pack.stores.has_all(STORES.keys()): return "缺少基础资源"
	var names = EXTRA.duplicate()
	var refs = names.map(func(k):return "A."+k)
	var expr = {}
	var pattern = RegEx.create_from_string("^"+Formula.IDENT+"$")
	for group in ["stores","skills"]:
		var leveling = group=="skills"
		var native = SKILLS if leveling else STORES
		if pack[group].size()>LIMIT: return "资源、能力各最多 %d 项"%LIMIT
		for id in pack[group]:
			var r = pack[group][id]
			if not _valid_id(id) or not r is Dictionary or not r.get("name") is String or pack.skills.has(id) and pack.stores.has(id):
				return "资源或能力编号无效 "+str(id)
			if (id not in native and not str(id).begins_with("custom_")) or r.name.length()>12 or not pattern.search(r.name):
				return "自定义名称请用 1 至 12 个汉字、字母、数字或下划线，首字不能是数字"
			if (not leveling and native.get(id,r.name)!=r.name) or r.name in names: return "名称重复或基础资源名被修改 · "+r.name
			names.append(r.name)
			refs.append("A."+r.name)
			var highest = 100 if leveling or id=="points" else 1000000
			if not _whole(r.get("cap"),int(leveling or id=="points"),highest): return r.name+"上限无效"
			var opening = id not in STOCK and id not in SKILLS
			var local = LOCAL.get(id,{})
			if r.size()!=(6 if leveling else 3)+int(opening)+local.size() or not r.has("change"): return r.name+"字段无效"
			for key in local:
				var n = r.get(key)
				if id=="food":
					var high = {"ration":200,"reserve":20,"old_loss":100,"fresh_loss":100}[key]
					if not _whole(n,0,high): return "口粮、储备年数或损耗比例无效"
				elif not (n is float or n is int) or not is_finite(n) or n<0 or n>1000 or not is_equal_approx(n*100,roundf(n*100)):
					return "每百人耗矿量须为 0 至 1000，最多两位小数"
			if opening and not _whole(r.get("start"),0,r.cap if r.cap else highest): return r.name+"初值超出上限"
			expr[r.name+"年变化"] = r.change
			if leveling:
				if not _whole(r.get("cost"),1,100) or not r.get("enabled") is bool or not r.get("priority") is String: return r.name+"投入设置无效"
				if r.priority: expr[r.name+"优先级"] = r.priority
	var issue = Templates.problem(pack)
	if issue: return issue
	for name in pack.metrics.values():
		if name in names or not pattern.search(name): return "指标名称无效或与已有属性重名 · "+name
		refs.append("A."+name)
	if pack.has("decision"):
		for industry in production.rows:
			for title in industry.outputs:
				if pack.stores.has(title) and title not in STORES and title!=pack.stores[title].name:
					return "旧产物名与资源编号冲突，请先核对并改名 · "+title
		issue = Supply.problem(pack)
		if issue: return issue
		for p in pack.decision.get("countries",{}).values():
			if p.has("shares") and (not p.shares is Dictionary or p.shares.size()!=production.rows.size() or not p.shares.has_all(production.rows.map(func(row):return row.id)) or not Economy.valid(p.shares.values(),production.rows.size())):
				return "国家产业指定须覆盖当前产业且合计 100"
	var checked = Effects.build(pack.effects,pack.skills,pack.stores,pack.metrics)
	if checked.error: return checked.error
	var ids = production.rows.map(func(r):return r.id)
	for id in pack.weights:
		if id not in ids: return "产业已移除，请更新自动分配"
		expr["产业权重 "+id] = pack.weights[id]
	for id in pack.actions:
		if id not in pack.templates: return "未知自动行动"
		expr["自动行动 "+pack.templates[id].name] = pack.actions[id]
	for title in expr:
		var compiled = Formula.compile(expr[title],refs)
		if not compiled or (not compiled.any(func(t):return t is Array) and not is_finite(Formula.calc(compiled,{}))):
			return title+"公式无效，请检查属性名和除数"
	return ""


func _init(pack=defaults()):
	pack = upgrade(pack)
	decision = pack.get("decision",{})
	templates = pack.templates
	metrics = pack.metrics
	fields = Templates.readings(pack)
	custom_actions = decision.get("mode","")=="apply" or not decision.get("operations",{}).is_empty() or templates!=Templates.defaults()
	var compiled = Effects.build(pack.effects,pack.skills,pack.stores,metrics)
	effect_rows = pack.effects
	terms = compiled.terms
	effects = compiled.descriptions
	programs = compiled.programs
	annual = compiled.annual
	stores = pack.stores
	skills = pack.skills
	var base = defaults()
	var economy_pack = pack.duplicate()
	economy_pack.erase("decision")
	standard = economy_pack==base
	custom_growth = skills!=base.skills
	custom_goods = stores.size()>STORES.size()
	if decision:
		for id in stores:
			if id not in STORES:
				product_ids[stores[id].name] = id
				product_labels[id] = stores[id].name
	weighted = not pack.weights.is_empty()
	if standard: return
	var refs = EXTRA.map(func(k):return "A."+k)
	for title in metrics.values(): refs.append("A."+title)
	for group in [stores,skills]:
		for r in group.values(): refs.append("A."+r.name)
	for group in [stores,skills]:
		for id in group:
			var row = group[id]
			if row.change!="0": code[id] = Formula.compile(row.change,refs)
			if row.get("priority",""): code["invest/"+id] = Formula.compile(row.priority,refs)
	for id in pack.weights: code["work/"+id] = Formula.compile(pack.weights[id],refs)
	for id in pack.actions: code["act/"+id] = Formula.compile(pack.actions[id],refs)


func effect(c,id):
	if metrics.has(id): return clampf(Effects.total(c,terms.get(id,[])),-1000000,1000000)
	return Effects.value(c,id,programs)


func contributions(c):
	var trace = {}
	for target in terms: Effects.total(c,terms[target],trace)
	return trace


func inputs(c,id):
	var values = {}
	var program = programs[id]
	var parts = program.terms if program is Dictionary else [{"gate":[],"code":program}]
	for part in parts:
		for token in part.code+part.gate:
			if token is Array:
				var key = token[1]
				values[key] = c[key] if token[0]=="A" else c.abilities[key]
	return values


func initial(country,id):
	var value = skills[id].get("start",0)
	if id=="pop":
		value = country.get("country_base",{}).get("属性",{}).get("住房",{}).get("初值",value)
	elif id in SKILLS: value = country.stats[id]
	return clampi(country.get("initial_skills",{}).get(id,value),0,skills[id].cap)


func product_key(id):
	return id if decision else stores[id].name


func initialize(c,country):
	for id in stores:
		if id not in STORES: c.get_or_add("goods",{})[product_key(id)] = int(stores[id].start)
	c.research = int(stores.research.start)
	for id in skills:
		if id not in SKILLS: c.get_or_add("abilities",{})[id] = initial(country,id)


func ordered():
	var keys = SKILLS.keys().filter(func(id):return skills.has(id))
	for id in skills:
		if id not in SKILLS: keys.append(id)
	return keys


func enabled():
	return ordered().filter(func(id):return skills[id].enabled)


func favorite(policy):
	return policy[2] if policy[2] in enabled() else ""


func policy_summary(policy):
	var id = favorite(policy)
	return "偏好"+policy[1]+(" · "+skills[id].name+"优先" if id else " · 自主投入")


func level(c,id):
	if id=="pop": return c.get("housing",0)
	return c[id] if id in SKILLS else c.get("abilities",{}).get(id,0)


func scope(c):
	var values = {"人口":c.pop,"领地":c.land.size(),"行动力":c.moves,"物料":c.get("materials",0),"需粮":c.get("need",0)}
	for id in stores:
		values[stores[id].name] = c[id] if id in STORES else c.goods[product_key(id)]
	for id in skills: values[skills[id].name] = level(c,id)
	for id in metrics: values[metrics[id]] = effect(c,id)
	return {"A":values}


func _calc(key,snapshot,fallback=0):
	if not code.has(key): return fallback
	var n = Formula.calc(code[key],snapshot)
	return clampf(n,-1000000,1000000) if is_finite(n) else 0


func permits(c,action):
	var key = "act/"+action
	return not code.has(key) or _calc(key,scope(c))>0


func distribution(w,c):
	var model = w.production
	var snapshot = scope(c)
	var weights = []
	for i in model.ids.size():
		weights.append(roundi(maxf(0,_calc("work/"+model.ids[i],snapshot,c.target[i]))*1000))
	return {"shares":model.split(weights,100) if weights.max()>0 else c.target.duplicate(),"weights":weights,"snapshot":snapshot}


func plan(w,c):
	if not weighted: return false
	var model = w.production
	var proposal = distribution(w,c)
	var weights = proposal.weights
	var snapshot = proposal.snapshot
	var prior = c.shares
	c.shares = proposal.shares
	c.decision = "世界产业权重"
	w.journal.plan(c,prior,{"capacity":w.economy.capacity(c.land,w.land),"law":c.decision,
		"chosen":c.shares,"weights":model.preferences(weights.map(func(n):return n/1000.0)),
		"names":model.names.duplicate(),"ids":model.ids.duplicate(),"inputs":snapshot.A})
	return true


# 每次投入后重算下一次的优先级。留空时沿用原国策或文明法则，显式公式按分值竞争。
func invest(w,c,favorite,limit,start,laws=null,done={}):
	var keys = enabled()
	keys.sort()
	var policy = {"tech":"投科技","rule":"投统治","culture":"投文化","pop":"投住房"}
	while c.points>0:
		var snapshot = scope(c)
		var best = ""
		var high = 0
		var scores = {}
		for id in keys:
			var row = skills[id]
			if c.points<row.cost or level(c,id)>=row.cap: continue
			var score = 1 if id==favorite else 0.5
			if laws!=null and policy.has(id):
				var k = policy.get(id,"")
				score = maxf(0,floorf(laws.get(k,0))-done.get(k,0))
			score = _calc("invest/"+id,snapshot,score)
			if w.directive.get("mode","")==id and w.Hand.mandate(w,c): score = 1000001
			scores[id] = score
			if score>high:
				high = score
				best = id
		if not best: break
		if not w._invest(c,best,1,{"scores":scores,"inputs":snapshot.A,"formula":skills[best].priority}): break
		var key = policy.get(best,"投"+skills[best].name)
		done[key] = done.get(key,0)+1
		if w.journal.serial-start==limit: break


# 地方产消、迁居、国家法则完成后读取同一份快照。库存按实扣减，能力变动下年在地方生效。
func close(w,c,b,result,base_row):
	var state = result.state
	var view = c.duplicate()
	for key in ["food","ore","research","materials","pop","need"]: view[key] = b[key]
	view.beast = Economy.quant(c.beast+b.herd)
	if b.has("goods"): view.goods = b.goods
	for label in w.Packs.Base.Core.LEVELS:
		if base_row.get("settled",{}).has(label): view[w.Packs.Base.Core.LEVELS[label]] = base_row.settled[label].after
	var snapshot = scope(view)
	var changes = {}
	var trace = {}
	var bonuses = {}
	for id in annual: bonuses[id] = clampf(Effects.total(view,annual[id],trace),-1000000,1000000)
	for id in stores:
		if id=="points": continue
		var row = stores[id]
		if not row.cap and not code.has(id) and not bonuses.has(id): continue
		var before = snapshot.A[row.name]
		var delta = _calc(id,snapshot)+bonuses.get(id,0)
		if id=="food": delta = int(delta)
		var after = Economy.quant(maxf(0,before+delta))
		if row.cap: after = minf(after,row.cap)
		var actual = Economy.quant(after-before)
		var key = id if id in STORES else "product/"+product_key(id)
		changes[key] = {"name":row.name,"request":delta,"actual":actual,"before":before,"after":after,"cap":row.cap}
		match id:
			"food":
				w.Regional.food(state,c,int(actual))
				b.food = int(after)
				result.world.food_after += int(actual)
				result.world.food_delta += int(actual)
				if actual: result.world.basis_food = result.world.get("basis_food",0)+int(actual)
			"beast": b.beast_delta = actual
			"ore","research": b[id] = after
			_: b.goods[product_key(id)] = after
	b.level = w.economy.p.discoveries.filter(func(n):return b.research>=n).size()
	for id in skills:
		if not code.has(id) and not bonuses.has(id): continue
		var row = skills[id]
		var before = level(view,id)
		var request = int(_calc(id,snapshot)+bonuses.get(id,0))
		var after = clampi(before+request,0,int(row.cap))
		var key = "housing" if id=="pop" else id
		changes[key] = {"name":row.name,"request":request,"actual":after-before,"before":before,"after":after,"cap":row.cap}
		if id in SKILLS and after!=before:
			state.growth.pending.append({"country":c.id,"stat":key,"from":before,"to":after,"source":"basis"})
		b.get_or_add("levels",{})[id] = after
	if programs and c.has("abilities"):
		var levels = c.abilities.duplicate()
		for key in levels: levels[key] = b.get("levels",{}).get(key,levels[key])
		state.countries[c.id].abilities = levels
	if programs.has("capacity"): b.capacity = w.Regional.totals(state,c.land).capacity
	var issue = maxi(0,int(_calc("points",snapshot)+bonuses.get("points",0)))
	b.basis = {"inputs":snapshot.A,"changes":changes,"issue":issue}
	if trace: b.basis.effects = trace
	return w.Regional.Growth.issue(state,c.id,issue,int(stores.points.cap))
