extends "kernel.gd"
## 地区模块只提供空间、居民和归属。UUID 库存只在演化阶段写入。
var interventions = []
var opening_events = []

func snapshot():
	var frame = super.snapshot()
	if opening_events: frame.opening_events = opening_events.duplicate(true)
	if interventions: frame.interventions = interventions.duplicate(true)
	return frame

func found(world):
	interventions.clear()
	var p = world.world_setup.genesis.duplicate(true)
	p.objects.get_or_add("world",{"kind":"world"})
	var sites = world.geography.frozen.get("biomes",{}).get("sites",{})
	for tid in world.land:
		var instance = p.objects.get_or_add("tile/"+tid,{"kind":"tile"})
		var base = p.get("tile_types",{}).get(sites.get(tid,""))
		if not base: continue
		for field in ["traits","rules"]:
			for id in base.get(field,[]):
				if id not in instance.get_or_add(field,[]): instance[field].append(id)
		instance.get_or_add("initial",{}).merge(base.get("initial",{}))
	for cid in world.order: p.objects.get_or_add("country/"+cid,{"kind":"country"})
	for sid in world.local_state.species: p.objects.get_or_add("species/"+sid,{"kind":"species"})
	# 草稿可以保留候选阵容，未参演的持有者与悬空关系不能参加当局调度。
	for key in p.objects.keys():
		match p.objects[key].kind:
			"country":
				if key.trim_prefix("country/") not in world.order: p.objects.erase(key)
			"species":
				if not world.local_state.species.has(key.trim_prefix("species/")): p.objects.erase(key)
			"tile":
				if not world.land.has(key.trim_prefix("tile/")): p.objects.erase(key)
	var removed = true
	while removed:
		removed = false
		for key in p.objects.keys():
			var h = p.objects[key]
			if h.kind=="relation" and not p.objects.has_all([h.from,h.to]):
				p.objects.erase(key)
				removed = true
	var prepare = Callable()
	if world.local_state.has("tiles"):
		prepare = observe_business.bind(world.local_state,world.geography,{})
	var issue = start(p,world.master,prepare)
	opening_events = trace.duplicate(true) if not issue else []
	return issue

# 一年内的业务读数由经济模块给定，同刻内核阶段可读取前一步已兑现的 UUID 库存。
func membership(map):
	if not map: return
	var sites = map.frozen.get("biomes",{}).get("sites",{})
	for tid in map.land:
		var site = "tile/"+tid
		if sites.has(tid): links.get_or_add("type/"+sites[tid],{}).get_or_add("members",[]).append(site)
		var cell = map.cells.get(tid,{})
		if cell.has("group_id"): links.get_or_add("group/"+cell.group_id,{}).get_or_add("members",[]).append(site)


func observe_business(state,map,surface):
	links.clear()
	membership(map)
	facts.clear()
	facts["world"] = {"year":state.year,"people":0,"food":0,"materials":0}
	for cid in state.countries:
		facts["country/"+cid] = {"year":state.year,"people":0,"food":0,"materials":0,"tech":state.countries[cid].get("tech")}
	for sid in state.species: facts["species/"+sid] = {"year":state.year,"people":0}
	for tid in state.tiles:
		var tile = state.tiles[tid]
		var site = "tile/"+tid
		var index = {"near":[],"residents":[],"owner":[]}
		var row = {"people":0,"food":tile.food,"materials":tile.materials,"groups":tile.people,
			"soil":tile.get("land_state",{}).get("soil"),"road":tile.get("land_state",{}).get("road"),
			"owner":tile.owner,"year":state.year}
		if map and map.index.has(tid): row.area = map.district_area(tid)
		for field in ["rain","water","heat"]: row[field] = surface.get(tid,{}).get(field)
		facts[site] = row
		for other in tile.near: index.near.append("tile/"+other)
		for sid in tile.people:
			if tile.people[sid]<=0: continue
			var resident = "species/"+sid
			row.people += tile.people[sid]
			facts[resident].people += tile.people[sid]
			index.residents.append(resident)
			links.get_or_add(resident,{}).get_or_add("location",[]).append(site)
		var country = "country/"+tile.owner
		if tile.owner:
			index.owner.append(country)
			links.get_or_add(country,{}).get_or_add("territory",[]).append(site)
		for field in ["people","food","materials"]:
			facts.world[field] += row[field]
			if facts.has(country): facts[country][field] += row[field]
		links[site] = index

# 预览和实结都用独立实例。仅在地区收支和人口校验通过后由世界接受 next。
func project_year(state,map,surface,opening_frame={}):
	var trial = get_script().new()
	trial.pack = pack
	trial.seed_key = state.seed
	trial.now = opening_frame.get("time",now)
	trial.objects = opening_frame.get("objects",objects).duplicate(true)
	trial.schedule()
	trial.observe_business(state,map,surface)
	var issue = trial.advance(pack.units.year)
	var batch = {"next":trial,"modifiers":{},"vitals":{},"report":{"requests":[],"receipts":{},"error":issue}}
	if not opening_frame and interventions: batch.report.interventions = interventions.duplicate(true)
	if issue:
		trial.objects = opening_frame.get("objects",objects).duplicate(true)
		trial.now = opening_frame.get("time",now)+int(pack.units.year)
		trial.error = ""
		trial.schedule()
		return batch
	# 开局装配和年内介入的属性写入已提交。只把当时尚未兑现的业务申请交给本年经济。
	var carried = opening_frame.get("opening_events",opening_events).duplicate(true)
	if not opening_frame:
		for change in interventions: carried.append_array(change.events.duplicate(true))
	for i in carried.size():
		var event = carried[i]
		if event.get("op")!="request": continue
		event.key = "event/"+str(i)+"/"+event.key
		batch.report.requests.append(event)
	batch.report.requests.append_array(trial.trace)
	for r in batch.report.requests:
		if r.op!="request" or r.amount==null: continue
		var tid = r.target.trim_prefix("tile/")
		if not r.target.begins_with("tile/") or not state.tiles.has(tid):
			r.reason = "没有对应地区"
			continue
		var group = r.host.trim_prefix("species/") if r.host.begins_with("species/") else ""
		var tile = state.tiles[tid]
		if group and tile.people.get(group,0)<=0:
			r.reason = "当地没有该族居民"
			continue
		var change = int(r.amount)
		if r.port in ["birth","mortality"]:
			var used = false
			for sid in tile.people:
				if tile.people[sid]<=0 or (group and group!=sid): continue
				var sums = batch.vitals.get_or_add(tid,{}).get_or_add(sid,{"birth":0,"mortality":0})
				sums[r.port] += change
				used = true
			if not used:
				r.reason = "无人居住"
				continue
		else:
			var modifier = {"tile":tid,"add":{r.port:change}}
			if group and r.port in ["work_percent","need_percent"]: modifier.group = group
			batch.modifiers["genesis/"+str(r.time)+"/"+str(r.stage)+"/"+r.key] = modifier
		r.actual = change
		batch.report.receipts[tid] = {}
	return batch

static func vital_requests(adaptation,batch,state):
	for tid in batch.vitals:
		var groups = adaptation.get_or_add(tid,{"groups":{},"construction":0}).groups
		for sid in batch.vitals[tid]:
			var sums = batch.vitals[tid][sid]
			var fit = groups.get_or_add(sid,{"count":state.tiles[tid].people[sid],"stress":0,"cause":"","work":0,"settle":true,"birth":100,"mortality":0})
			fit.birth = clampi(fit.birth+sums.birth,0,10000)
			fit.mortality = clampi(fit.mortality+sums.mortality,0,1000)

static func finish(batch,result):
	for tid in batch.report.receipts:
		var economy = result.tiles[tid].economy
		batch.report.receipts[tid] = {"harvest":economy.harvest,"need":economy.need,"consumed":economy.consumed,
			"settlement_id":economy.settlement_id,"people":result.state.tiles[tid].people.duplicate()}
	result.world.genesis = batch.report
	result.genesis_next = batch.next
