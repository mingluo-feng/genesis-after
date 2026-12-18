extends RefCounted
## 将国家特性的逐日变化接入年度人口账。预估和实算各自创建临时场景。
const Instance = preload("instance.gd")
const Rules = Instance.Behavior
const Refuge = preload("../populations/refuge.gd")
const DAYS = 365


static func origin(map,cid):
	var places = map.land.keys()
	places.sort()
	return places[(map.key+"/"+cid).hash()%places.size()]


static func valid(entries,map):
	if not entries is Array: return false
	var seen = {}
	for entry in entries:
		if not Rules._fields(entry,["rules","place","units"],["entity","template","bodiless","immune_profiles"]) or not entry.place is String or not map.land.has(entry.place): return false
		if Rules.problem(entry.rules) or not Rules._number(entry.units,0): return false
		for field in ["bodiless","immune_profiles"]:
			if not entry.has(field): continue
			if not entry.rules.has("contact") or not entry[field] is Array: return false
			for id in entry[field]:
				if not id is String or id.is_empty(): return false
		if entry.has("entity"):
			var skill = Rules.entity_trait(entry.rules)
			if not entry.entity is Dictionary or entry.entity.get("id") != skill.get("id"): return false
			if entry.entity and not Rules.Traits.Entity.valid(entry.entity): return false
		if entry.units and not entry.rules.has("deposit"): return false
		if entry.rules.get("deposit",{}).get("population") and entry.units != entry.rules.stats.pop: return false
		var sid = entry.rules.country.id
		if seen.has(sid): return false
		seen[sid] = true
	return true


static func freeze(entries):
	var copy = JSON.parse_string(JSON.stringify(entries))
	for entry in copy:
		if not entry.has("entity"): entry.entity = Rules.entity_trait(entry.rules).duplicate(true)
	return copy


static func _board(w,state,opening):
	var map = w.geography
	var areas = {}
	for id in map.district_ids:
		if id: areas[id] = areas.get(id,0)+1
	var weather = {}
	if w.habitat:
		weather = w.history[0].habitat.conditions if opening else w.habitat.current
	var board = {}
	for t in state.tiles:
		var id = map.index[t]
		var tile = state.tiles[t]
		if map.cells.get(t,{}).has("zone_id"): areas[id] = map.district_area(t)
		board[t] = {"area":areas[id],"center":map.regions[id].center,"near":w.near[t],
			"wind":weather.get(t,{}).get("wind",50),"terrain":w.site_label(t),"owner":tile.owner,
			"people":tile.people.duplicate(),"buildings":{}}
		if map.independent(): board[t].mountain = map.mountainous(t)
	return board


static func _frame(model,previous):
	var r = model.rules
	var skill = Rules.entity_trait(r)
	var row = {"id":r.country.id,"name":r.country.name,"stats":r.stats,"sid":Rules.Species.key(r.profile),"species":r.profile.name,"sites":{},"day":model.day,
		"entity":skill.get("name",""),"deposit":r.get("deposit",{}).get("name",""),"collection":r.get("archive",""),
		"destroy":model.body.get("destroy",[]),"hits":model.hits,"losses":[],"births":model.births,
		"conversions":model.conversions,"inside":previous.get("inside",0),"archive":previous.get("archive",[]).duplicate()}
	row.brush = r.get("deposit",{}).get("brush","")
	var counted = r.get("deposit",{}).get("population",false)
	var landless = Rules.LANDLESS in r.country.traits
	row.pop = 0 if counted or landless else int(r.stats.pop)
	row.counted = counted
	for fact in model.archive:
		row.inside += fact.count
		row.archive.append(fact)
	for t in model.sites:
		var s = model.sites[t]
		if counted: row.pop += s.units
		elif landless and s.owner == row.id:
			for n in s.people.values(): row.pop += n
		if s.units or s.energy or s.due or s.activity or s.exposed or s.has("attributes"):
			row.sites[t] = {"units":s.units,"extra_area":s.extra_area,"energy":s.energy,"due":s.due,"exposed":s.exposed,
				"activity":s.activity,"density":model.density(s),"strength":Instance.strength(s)}
			if s.has("attributes"): row.sites[t].attributes = s.attributes.duplicate()
			if s.has("pending"): row.sites[t].pending = s.pending.duplicate()
	if model.cycle.explicit: row.entity_log = model.cycle.audit.duplicate(true)
	if Rules.Base.REALM.any(func(key):return model.cycle.plan.ports.has(key)):
		row.realm = preload("realm.gd").start(model,previous)
	# 依靠居民或遗留物人口的国家沿用人口模型的判定。无人口的实体看实际活动和遗留物。
	if landless and (counted or r.stats.pop > 0 or not model.totals().present):
		var cause = Refuge.failure({},{"total":row.pop})
		if cause:
			row.fell = previous.get("fell",int(model.day/DAYS))
			row.failure = cause
	return row


static func start(w):
	var board = _board(w,w.local_state,false)
	var rows = []
	for entry in w.world_setup.entity_countries:
		var model = Instance.new(entry,board,entry.place,int(entry.units),w.master)
		_bind_surface(w,model,false)
		var row = _frame(model,{})
		if row.has("fell"): row.origin = entry.place
		rows.append(row)
	read_surface(w,rows)
	return rows


static func _bind_surface(w,model,opening):
	var id = model.rules.country.id
	var features = w.surface_cycle.features
	if not features.bindings.has(id): return
	var frame = w.history[0].tile_laws if opening else w.surface_cycle.law_system.current
	var stock = features.stocks(frame,id)
	model.surface_changes = {}
	for t in model.sites:
		var s = model.sites[t]
		s.units = stock.get(t,0)
		if model.cycle.plan.ports.has("接触人数"):
			var values = frame.state.get(features.bindings[id].targets.get(t,""),{})
			var link = features.bindings[id].link
			s.dust = int(values.get("图_"+Rules.channel(link,"air"),0))
			s.sediment = int(values.get("图_"+Rules.channel(link,"sediment"),0))
			if features.sites.has(t): s.area = features.sites[t].env["面积"]
			s.rain = w.history[0].surface.get(t,{}).get("rain",0) if opening else w.surface_cycle.state.tiles.get(t,{}).get("rain",0)


# 只投影封页当时的地表实收数。下一年接触重新取地块存量，不从国家快照补种。
static func read_surface(w,rows):
	var features = w.surface_cycle.features
	if not features.bindings: return
	var readings = w.surface_cycle.wonder_readings()
	for row in rows:
		if not features.bindings.has(row.id): continue
		var link = features.bindings[row.id].link
		row.surface = link.feature
		var amounts = features.stocks(w.surface_cycle.law_system.current,row.id)
		if row.counted: row.pop = 0
		for t in row.sites.keys():
			var s = row.sites[t]
			s.erase("dust")
			s.erase("sediment")
			s.units = 0
			s.density = 0
			if not (s.exposed or s.due or s.energy or s.activity or s.has("attributes")): row.sites.erase(t)
		for t in amounts:
			var s = row.sites.get_or_add(t,{"energy":0,"due":0,"extra_area":0,"activity":{},"strength":0,"exposed":false})
			s.units = amounts[t]
			s.density = readings.get(t,{}).get(link.coverage,0)
			if row.counted: row.pop += s.units
		if row.has("realm"):
			for t in features.bindings[row.id].targets:
				var obs = readings.get(t,{})
				if not obs.get(Rules.channel(link,"air"),0) and not obs.get(Rules.channel(link,"sediment"),0): continue
				var site = row.sites.get_or_add(t,empty_site())
				site.dust = int(obs.get(Rules.channel(link,"air"),0))
				site.sediment = int(obs.get(Rules.channel(link,"sediment"),0))


static func empty_site():
	return {"units":0,"density":0,"energy":0,"due":0,"extra_area":0,"activity":{},"strength":0,"exposed":false}


# 年末迁居携带同族中相应份额的潜伏者，保留绝对到期日。离开者不会在两区同时转化。
static func migrate(rows,events,tiles):
	for row in rows:
		if not row.sites.values().any(func(s):return s.has("pending")): continue
		for e in events:
			if e.kind!="migration": continue
			var d = e.data
			var src = row.sites.get(d.from,{})
			var n = src.get("pending",{}).get(d.species,0)
			if n<=0: continue
			var count = mini(d.count,roundi(n*d.count/float(maxi(1,d.from_before))))
			if not count: continue
			src.pending[d.species] -= count
			var dst = row.sites.get_or_add(d.to,empty_site())
			dst.due = mini(dst.due,src.due) if dst.due else src.due
			var new = dst.get_or_add("pending",{})
			new[d.species] = new.get(d.species,0)+count
		for t in row.sites:
			var s = row.sites[t]
			if not s.has("pending"): continue
			for sid in s.pending.keys():
				s.pending[sid] = mini(s.pending[sid],tiles[t].people.get(sid,0))
				if not s.pending[sid]: s.pending.erase(sid)
			if not s.pending:
				s.erase("pending")
				s.due = 0


static func evolve(state,annual,w,opening,output,traces,country_base={},feature_changes={}):
	var board = _board(w,state,opening)
	# 先扣除已列入年度账目的死者，新增居民同样受本地规则影响。
	for change in annual:
		var people = board[change.tile].people
		people[change.species] = int(people.get(change.species,0)) + (change.count if change.kind == "birth" else -change.count)
	var prior = w.history[0].entity_countries if opening else w.entity_countries
	var models = []
	for i in prior.size():
		if prior[i].has("fell"):
			models.append(null)
			continue
		var entry = w.world_setup.entity_countries[i]
		var model = Instance.new(entry,board,entry.place,0,w.master)
		model.apply_policy(country_base.get(prior[i].id,{}).get("policy",{}))
		model.trace = {"moves":{},"visits":{}}
		model.day = prior[i].day
		for t in board:
			var s = model.sites[t]
			s.people = board[t].people
			s.activity.clear()
			s.erase("attributes")
			if prior[i].sites.has(t): s.merge(prior[i].sites[t].duplicate(true),true)
		_bind_surface(w,model,opening)
		if not state.countries.has(prior[i].id):
			w.Packs.Base.Core.entity(model,prior[i],entry.place,country_base.get(prior[i].id,{}))
		models.append(model)
	# 同日按开局登记顺序共享地区人口，已转化的数量不会再被另一国家收纳。
	for day in DAYS:
		for model in models:
			if model: model.advance()
	for i in models.size():
		if not models[i]:
			var inactive = prior[i].duplicate(true)
			for field in ["hits","losses","births","conversions"]: inactive[field].clear()
			if inactive.has("realm"):
				inactive.realm.arrivals = 0
				inactive.realm.intake = []
			inactive.erase("entity_log")
			output.append(inactive)
			continue
		var row = _frame(models[i],prior[i])
		if models[i].surface_changes!=null:
			feature_changes[row.id] = models[i].surface_changes
		if row.has("fell"): row.origin = w.world_setup.entity_countries[i].place
		traces[row.id] = _routes(models[i],prior[i])
		for fact in row.conversions:
			annual.append({"kind":"death","tile":fact.place,"species":fact.species,"count":fact.count,
				"reason":"entity_country","source_id":row.id})
		output.append(row)


# 按封存强度批次追踪。合流后共用真实的下一跳，不从先后受灾的地名推测路线。
static func _routes(model,prior):
	var trace = model.trace
	var routes = []
	var launches = []
	var duration = int(model.body.get("days",0))
	for t in prior.sites:
		for days in prior.sites[t].activity:
			launches.append([prior.day+1,t,days,prior.sites[t].activity[days]])
	for birth in model.births:
		if birth.day<model.day: launches.append([birth.day+1,birth.place,duration,1])
	for batch in launches:
		var t = batch[1]
		var remaining = batch[2]
		var start = batch[0]
		var stop = mini(model.day,start+remaining-1)
		var via = [t]
		for day in range(start,stop+1):
			if day==start and remaining==duration: continue
			t = trace.moves[day][t]
			if via.back()!=t: via.append(t)
		routes.append({"day":start,"end":stop,"via":via,"strength":batch[3],
			"continued":remaining<duration,"done":stop==start+remaining-1})
	var owners = {}
	for t in model.sites:
		var s = model.sites[t]
		if s.units or s.exposed or t in trace.visits:
			owners[t] = s.owner
	return {"routes":routes,"visits":trace.visits,"owners":owners}
