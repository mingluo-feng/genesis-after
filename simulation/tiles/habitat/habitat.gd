extends RefCounted
const AbilityEffects = preload("../../growth/ability_effects.gd")
const Supply = preload("resource_supply.gd")
const Links = preload("resource_links.gd")
const Responses = preload("responses.gd")
const Climate = preload("environment.gd")
const BREATH = {"air":"空气","water":"水中","amphibious":"两栖","none":"免呼吸"}
const FORMAT = "habitat-1"
const RESOURCE_MODES = ["zero","seed","skip"]
const LABELS = {"heat":"气温","oxygen":"可用氧","pressure":"气压","humidity":"湿度","wind":"风力",
	"height":"高度","slope":"坡降","waves":"风浪","depth":"水深","water_heat":"水温",
	"water_pressure":"水压","dissolved":"溶氧","salt":"盐度","medium":"呼吸介质"}
# 地块读数以来源和属性名标识，独立于同名的气象指数、资源需求与种族属性。
const TILE = "地块/"
const TILE_LIMIT = Responses.BOUND
const LARGE = ["height","slope","depth","heat","water_heat"]
const WATER = ["depth","water_pressure","water_heat","salt","dissolved"]
const AIR = ["oxygen","pressure","heat","humidity","wind"]
# 与种族编辑器共享同一份稀疏表。旧局只读当时封存的 profiles。
static var presets = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/species/species.json")).habitat
var profiles
var mode
var bindings
var allocation
var supply
var opening_supply
var tile_fields = {}
var resources = {}
var watched = {}
var fallback = {}
var policy = {}
var environment
var current
var opening
var last = {}


static func defaults():
	return {"format":FORMAT,"profiles":presets.duplicate(true)}


# profiles 是开局封存的稀疏表。读档时不向旧表补入后来新增的能力。
static func effective(profiles_by_id,sid):
	return profiles_by_id["*"].merged(profiles_by_id.get(sid,{}),true).duplicate(true)


# 只判断进入深海生存环境时的硬条件。海面航行与舒适区评估不调用它。
static func can_live_deep(profiles_by_id,sid,pressure):
	return tolerates(effective(profiles_by_id,sid),pressure)


static func tolerates(p,pressure):
	var limit = p.get("pressure_limit",0)
	return p.get("deep",false) and p.get("breath","air") in ["water","amphibious","none"] \
		and limit>0 and pressure>=0 and pressure<=limit


static func tile_keys(profile):
	var keys = []
	for key in profile:
		if key.begins_with(TILE) and profile[key] is Array: keys.append(key)
	keys.sort()
	return keys


static func band_text(key,band):
	var title = LABELS.get(key,key.trim_prefix(TILE))
	return "%s %d – %d" % [title,band[0],band[1]] if band is Array else title+"不限"


static func bounds(key):
	if key.begins_with(TILE): return [-TILE_LIMIT,TILE_LIMIT]
	return [0,1000 if key in LARGE else 100]


static func problem(pack,limit=128):
	if not pack is Dictionary or pack.size()!=2 or pack.get("format")!=FORMAT or not pack.get("profiles") is Dictionary:
		return "需要 habitat-1 格式与 profiles 种族表"
	if not pack.profiles.has("*") or pack.profiles.size()>limit: return "需要 * 默认项，最多 %d 项" % limit
	if not pack.profiles["*"] is Dictionary: return "默认种族配置无效"
	for sid in pack.profiles:
		var d = pack.profiles[sid]
		if not sid is String or sid.strip_edges().is_empty() or sid.length()>100 or not d is Dictionary:
			return "种族编号或配置无效"
		if d.get("breath","air") not in BREATH: return sid+" 的呼吸方式无效"
		var issue = resource_problem(d)
		if issue: return sid+" · "+issue
		var effective_row = effective(pack.profiles,sid)
		issue = Responses.problem(effective_row.get("responses",[]),effective_row.get("attributes",{}))
		if issue: return sid+" · "+issue
		# 编辑器的点号赋值会产生 StringName，存档 JSON 读回则是 String。
		for raw_key in d:
			if not (raw_key is String or raw_key is StringName): return sid+" 的环境属性名无效"
			var key = str(raw_key)
			if key in ["minimums","consumption","absorption","responses","attributes"]: continue
			if key=="breath": continue
			if key=="deep":
				if not d[key] is bool: return sid+" 的深海适应必须为布尔值"
				continue
			if key=="pressure_limit":
				var limit_value = d[key]
				if typeof(limit_value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(limit_value) or limit_value!=floor(limit_value) or limit_value<0 or limit_value>100:
					return sid+" 的耐压上限须为 0 至 100 的整数"
				continue
			if key.begins_with(TILE):
				var field = key.trim_prefix(TILE)
				if field.length()>12 or not RegEx.create_from_string("^"+Links.Formula.IDENT+"$").search(field):
					return sid+" 的耐受项目需要有效的地块属性名"
			elif key not in LABELS or key=="medium":
				return sid+" 未知条件 "+key
			var v = d[key]
			if v is bool and not v: continue # 显式忽略，缺项仍继承。
			var limits = bounds(key)
			if not v is Array or v.size()!=2: return sid+" 的 "+key+" 需要上下限"
			for x in v:
				if typeof(x) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(x) or floor(x)!=x or x<limits[0] or x>limits[1]:
					return sid+" 的 "+key+" 超出范围"
			if v[0]>v[1]: return sid+" 的 "+key+" 上下限颠倒"
	return ""


static func resource_problem(profile):
	var minimums = profile.get("minimums",{})
	var rates = profile.get("consumption",{})
	var issue = minimum_problem(minimums)
	if issue: return issue
	issue = minimum_problem(rates)
	if issue: return issue.replace("资源下限","每百人年耗")
	var levels = profile.get("absorption",{})
	if not levels is Dictionary: return "吸收能力应按需求名称保存"
	for key in levels:
		if not rates.has(key): return "吸收能力需要对应的年耗"
		var n = levels[key]
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n) or n<0 or n>1000000 \
			or (n>0 and (n<0.001 or absf(n*1000-roundf(n*1000))>0.000001)):
			return "吸收能力应为 0～1000000，最多三位小数"
	return ""


static func minimum_problem(values):
	if not values is Dictionary: return "资源需求应按属性名保存"
	var identifier = RegEx.create_from_string("^"+preload("../laws/formula.gd").IDENT+"$")
	for key in values:
		if not key is String or key.length()>12 or not identifier.search(key): return "请使用地块属性名"
		var n = values[key]
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n) or n<1 or n>1000000 or n!=floor(n):
			return "资源下限应为 1～1000000 的整数"
	return ""


func _init(map,surface,pack,auto_policy={},resource_mode="skip",links={},state={},rules={}):
	policy = auto_policy
	var fields = surface.law_system.model.modes
	for spec in pack.profiles.values():
		for key in tile_keys(spec):
			var field = key.trim_prefix(TILE)
			var source = Links.field(fields,field)
			if not source: source = surface.law_system.roles.get(field,"")
			if source: tile_fields[key] = source
		var required = spec.get("minimums",{})
		var keys = required.duplicate()
		for rule in spec.get("responses",[]):
			for c in Responses.conditions(rule):
				if Responses.is_species(c): continue
				keys[c.field] = true
				watched[c.field] = true
		for key in keys:
			var direct = Links.field(fields,key)
			if links.has(key):
				var link = links[key]
				var source = Links.field(fields,link.source)
				if source: fallback[key] = {"field":source,"source":link.source,"ratio":link.ratio}
			if direct or fallback.has(key) or (resource_mode=="zero" and required.has(key)): resources[key] = direct
	profiles = pack.profiles.duplicate(true)
	environment = Climate.new(map,surface)
	if profiles.values().any(func(p):return not p.get("consumption",{}).is_empty()):
		supply = Supply.new(surface.law_system,profiles,resource_mode,links,rules)
		mode = resource_mode
		bindings = links
		allocation = rules
	_refresh(surface,state)
	opening_supply = supply
	opening = current


func _refresh(surface,state):
	current = _conditions(surface)
	# 仅在正式结算后结转仍在当地的居民。试算、预览和迁居候选不会生成新存量。
	for t in last.get("regions",{}):
		if not current.has(t) or not state.tiles.has(t): continue
		var groups = last.regions[t].groups
		for sid in groups:
			var q = groups[sid]
			if not q.has("attributes") or q.count<=0 or state.tiles[t].people.get(sid,0)<=0: continue
			var definitions = profiles.get(sid,{}).get("attributes",profiles["*"].get("attributes",{}))
			for id in q.attributes:
				if definitions[id].carry:
					current[t].get_or_add("prior_attributes",{}).get_or_add(sid,{})[id] = q.attributes[id].value
	if supply and state: current = supply.project(state,current).view


func settle(state,initial):
	var inventory = opening_supply if initial else supply
	var view = opening if initial else current
	return inventory.project(state,view) if inventory else {}


# 本年地表法则已统一预算。多个覆盖对象取均值，属性已定义但本区无存量时按零。
# 全图未声明时沿用本局缺失策略。零供应只用于评估，不创建库存。旧存档继续跳过。
func _conditions(surface):
	var view = environment.forecast(surface)
	if not resources and not tile_fields: return view
	var laws = surface.law_system
	for t in view:
		# 读取当期法则快照。面积总量换回单位面积读数，不走资源补给，也不扣库存。
		for key in tile_fields:
			var source = tile_fields[key]
			var n = Links.read(laws,t,source)
			if n==null: continue
			if laws.totals_by_area.has(source): n /= laws.areas.get(t,1)
			view[t][key] = n
		if not resources: continue
		var readings = {}
		for key in resources:
			var value = Links.read(laws,t,resources[key])
			if value==null and fallback.has(key):
				var link = fallback[key]
				var raw = Links.read(laws,t,link.field)
				if raw!=null: value = raw*link.ratio
				view[t].get_or_add("resource_sources",{})[key] = {"source":link.source,"raw":raw,"ratio":link.ratio}
			readings[key] = value if value!=null else 0.0
			if watched.has(key) and value!=null:
				view[t].get_or_add("observed",{})[key] = value
		view[t].resources = readings
	return view


# 同类约束取最大偏差，避免高度和空气、深度和水压等相关指标重复扣减。
func assess(sid,e,aid=0):
	var p = profiles["*"].merged(profiles.get(sid,{}),true)
	var breath = p.get("breath","air")
	var submerged = e.get("deep",false) or (e.sea and breath in ["water","amphibious"])
	var blocked = not e.sea and breath=="water"
	if e.get("deep",false): blocked = not tolerates(p,e.water_pressure)
	var worst = 100 if blocked else 0
	var cause = "medium" if blocked else ""
	# 保留已有指数的顺序。新增项目按稳定键排序，并列时不受编辑顺序影响。
	for k in LABELS.keys()+tile_keys(p):
		if not e.has(k) or not p.get(k) is Array: continue
		if k in WATER and not submerged: continue
		if k in AIR and submerged: continue
		if breath=="none" and (k=="oxygen" or (k=="dissolved" and e.get("deep",false))): continue
		var band = p[k]
		var diff = absf(e[k]-clampf(e[k],band[0],band[1]))
		var scale = .2 if k in LARGE else 2.0
		if k.begins_with(TILE): scale = 100.0/maxf(1,band[1]-band[0])
		var severity = mini(100,roundi(diff*scale))
		if severity > worst:
			worst = severity
			cause = k
	for key in p.get("minimums",{}):
		if not e.get("resources",{}).has(key): continue
		var limit = float(p.minimums[key])
		var severity = roundi(100.0*clampf(1.0-e.resources[key]/limit,0,1))
		if severity>worst:
			worst = severity
			cause = "资源/"+key
	var claims = e.get("consumption",{}).get(sid,{})
	for key in claims:
		var row = claims[key]
		var severity = roundi(100.0*clampf(1.0-row.gain/row.need,0,1))
		if severity>worst:
			worst = severity
			cause = "资源/"+key
	if e.get("inundated",false) and breath=="air":
		blocked = true
		worst = 100
		cause = "地块/积水深度"
	var stress = 100 if blocked else maxi(0,worst-aid)
	var result = {"stress":stress,"cause":cause,"aid":worst-stress,"settle":not blocked and stress<90,
		"work":-roundi(stress*.60),"birth":100-stress,"mortality":roundi(stress*stress*.003)}
	if p.has("attributes") or (p.has("responses") and not blocked):
		Responses.apply_to(result,[] if blocked else p.get("responses",[]),e.get("observed",{}),
			p.get("attributes",{}),e.get("prior_attributes",{}).get(sid,{}))
	return result


func sea_cost(e,people):
	var value = 0
	var n = 0
	for sid in people:
		if people[sid] <= 0: continue
		value += people[sid]*assess(sid,e).stress
		n += people[sid]
	return roundi(value*.60/maxi(n,1))


func eligible(state,cid,t,people):
	var aid = AbilityEffects.local(state,cid,"aid")
	var out = {}
	for sid in people:
		if people[sid]>0 and assess(sid,current[t],aid).settle: out[sid] = people[sid]
	return out


func ratings(state,t,people,view,entities=null,initial=false):
	var owner = state.tiles[t].owner
	var aid = AbilityEffects.local(state,owner,"aid")
	if entities:
		var places = entities.opening if initial else entities.places
		for id in places.get(t,{}).get("active",{}):
			if entities.defs[id].kind=="facility" and "shelter" in entities.defs[id].get("tags",[]):
				aid += 12
				break
	var out = {}
	for sid in people:
		if people[sid]>0: out[sid] = assess(sid,view[t],aid)
	return out


func prepare(state,options,entities,initial,bill={},decision=null):
	var active = decision if decision!=null else policy
	var view = bill.get("view",opening if initial else current)
	var rows = {}
	for t in state.tiles:
		var tile = state.tiles[t]
		var candidates = tile.people.duplicate()
		if tile.owner:
			for other in tile.near:
				for sid in state.tiles[other].people:
					if state.tiles[other].people[sid]>0: candidates[sid] = 1
		if not candidates: continue
		var groups = ratings(state,t,candidates,view,entities,initial)
		var burden = 0
		var total = 0
		for sid in groups:
			var n = tile.people.get(sid,0)
			groups[sid].count = n
			if n<=0: continue
			var q = groups[sid]
			if active and active.migration_pct and q.stress>=active.stress:
				q.seek_pct = int(active.migration_pct)
			burden += n*q.stress
			total += n
			if q.work:
				options.modifiers["habitat/"+t.uri_encode()+"/"+sid] = {"tile":t,"group":sid,"add":{"work_percent":q.work}}
		var cost = roundi(burden*.5/maxi(1,total))
		if cost: options.get_or_add("construction_cost",{})[t] = cost
		rows[t] = {"groups":groups,"construction":cost}
		for job in options.get("facility_orders",{}).get(t,{}).values():
			if not job.maintain: job.workers = workers(job.workers,cost)
	return rows


static func workers(count,cost):
	return count+roundi(count*cost/100.0)


func advance(surface,result):
	var conditions = result.get("resource_bill",{}).get("view",current)
	last = {"year":surface.state.year-1,"conditions":conditions,"regions":result.habitat}
	if supply: supply = Supply.new(surface.law_system,profiles,mode,bindings,allocation)
	_refresh(surface,result.state)


func snapshot():
	if last: return last.duplicate(true)
	return {"year":1,"conditions":current.duplicate(true),"regions":{}}


static func read(frame,t):
	var data = frame.get("habitat",{})
	if not data.get("conditions",{}).has(t): return {}
	return {"year":data.year,"conditions":data.conditions[t].duplicate(true),
		"assessment":data.regions.get(t,{}).duplicate(true)}


static func describe(e,groups,species):
	var lines = []
	if e.sea:
		lines.append("水深 %d　水压 %d　水温 %d" % [e.depth,e.water_pressure,e.water_heat])
		lines.append("盐度 %d　溶氧 %d　风浪 %d" % [e.salt,e.dissolved,e.waves])
	else:
		lines.append("高度 %d　坡降 %d　可用氧 %d" % [e.height,e.slope,e.oxygen])
	lines.append("气温 %d　气压 %d　湿度 %d　风力 %d" % [e.heat,e.pressure,e.humidity,e.wind])
	for key in e:
		if key.begins_with(TILE): lines.append("地块 · "+key.trim_prefix(TILE)+" "+Links.number(e[key]))
	for key in e.get("resources",{}):
		lines.append(Links.describe(key,e.resources[key],e.get("resource_sources",{}).get(key,{})))
	lines.append_array(Supply.ledger(e))
	for sid in e.get("consumption",{}):
		for key in e.consumption[sid]:
			lines.append(species[sid].name+" · "+Supply.describe(key,e.consumption[sid][key]))
	for sid in groups:
		var q = groups[sid]
		if not q.get("count",1): continue
		var cause = LABELS.get(q.cause,q.cause.trim_prefix("资源/").trim_prefix(TILE)) if q.stress else "适宜"
		lines.append("%s　%s　负担 %d / 100%s" % [species[sid].name,cause,q.stress,"" if q.settle else "　不宜迁入"])
		for trigger in q.get("responses",[]):
			var values = trigger.values if trigger.has("values") else [trigger.value]
			var attributes = q.get("attributes",{})
			lines.append("响应 · "+Responses.describe(trigger.rule,attributes)+"（读数 "+Responses.reading_text(trigger.rule,values,attributes)+"）")
		for a in q.get("attributes",{}).values():
			var change = "%s　%d" % [a.name,a.before]
			var before = a.before
			var requested = a.requested
			if a.has("after_tile"):
				change += " → 地块 %d" % a.after_tile
				if before+a.tile_requested!=a.after_tile: change += "（触及界限，申请 %+d）" % a.tile_requested
				before = a.after_tile
				requested -= a.tile_requested
				change += " → 本族 %d" % a.value
			else: change += " → %d" % a.value
			if before+requested!=a.value: change += "　触及界限（申请 %+d）" % requested
			lines.append(change)
		if q.stress or q.has("responses"): lines.append("劳动 %+d 点　生育潜力 %d%%　额外死亡 %d‰" % [q.work,q.birth,q.mortality])
	return lines
