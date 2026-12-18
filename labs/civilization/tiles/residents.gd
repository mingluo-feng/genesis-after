extends RefCounted
## 地块试验专用。主程序的产业分工决定产能，原料约束只限制可兑现的工程物料。
const Farm = preload("settlement_trial.gd")
const Regional = Farm.Sim.Regional
const World = Regional.World
const Nature = Farm.Nature
const RAW_PER_UNIT = 4000 # 覆盖率千分点 × 地图像素，实验系数


static func _reject(state, reason):
	return {"ok":false,"error":reason,"state":state.duplicate(true),"events":[]}


static func run(state, options, sim):
	var share = options.get("industry",0)
	var priority = options.get("priority","farm")
	var reserve = options.get("reserve",0)
	var raw = options.get("raw",true)
	var safeguard = options.get("food_first",false)
	var transport = options.get("transport",false)
	var migrate = options.get("migrate",false)
	if not transport is bool or not migrate is bool:
		return _reject(state,"调粮与自动迁移须为布尔值")
	if not share is int or share < 0 or share > 100 or priority not in ["farm","road","none"] \
			or not reserve is int or reserve < 0 or reserve > 1000 or not raw is bool or not safeguard is bool:
		return _reject(state,"用工、工程方针或采集设置无效")
	for key in options:
		if key not in ["industry","priority","reserve","raw","food_first","transport","migrate"]:
			return _reject(state,"未知居民试验设置 " + str(key))
	var jobs = {"industry_workers":{},"modifiers":{},"priority_by_country":{},"transport":transport}
	var groups = {}
	var local = {}
	var plans = {}
	var gather = {}
	var supply = {}
	# 国有矿石可用于本国平原农具。粮食可选择国内调拨，原料与工程物料留在当地。
	var ids = state.tiles.keys()
	ids.sort()
	for t in ids:
		var tile = state.tiles[t]
		var cid = tile.owner
		if not cid:
			continue
		var site = World.Growth.Traits.project(state,t)
		local[t] = site
		var c = groups.get_or_add(cid,{"land":[],"pop":0,"level":0,"research":0.0,"ore":state.resident_ore[cid]})
		c.land.append(t)
		c.pop += site.people
	for cid in groups:
		var c = groups[cid]
		# 产业比例按国设定。只看年初存粮和上年实需，不读取本年收成。
		var paused = safeguard and c.land.any(func(t):
			return local[t].people > 0 and state.tiles[t].food < state.tiles[t].get("last_need",0))
		var pct = 0 if paused else share
		var b = Regional.industry(sim,c,[100-pct,pct,0],local,false,state)
		plans[cid] = b
		jobs.industry_workers.merge(b.reserved)
		jobs.modifiers.merge(b.mods)
		if priority != "none":
			jobs.priority_by_country[cid] = priority
		for t in c.land:
			var tile = state.tiles[t]
			var opening = tile.get("raw_stock",0)
			var capacity = b.tools[t]
			if raw:
				var missing = maxi(0,capacity * RAW_PER_UNIT - opening)
				var quota = mini(1000,ceili(missing / float(tile.nature.area)))
				gather[t] = {"quota":quota,"reserve":reserve}
			supply[t] = {"capacity":capacity,"raw_before":opening,"workers":b.reserved[t],"paused":paused}
	var weather = Nature.run(state,{"ecology":true,"gather":gather})
	if not weather.ok:
		return weather
	for cid in plans:
		weather.state.resident_ore[cid] = plans[cid].ore
	for t in supply:
		var s = supply[t]
		var tile = weather.state.tiles[t]
		var row = weather.local[t]
		s.taken = row.biomass.taken * tile.nature.area
		var available = s.raw_before + s.taken
		s.made = mini(s.capacity,floori(available / float(RAW_PER_UNIT))) if raw else s.capacity
		s.raw_used = s.made * RAW_PER_UNIT if raw else 0
		tile.raw_stock = available - s.raw_used
		tile.materials += s.made
		jobs.modifiers["rain/"+t] = Farm._water_mod(t,tile,row)
	var result = World.run(weather.state,{"growth":{"orders":[]},"tiles":jobs,"population":{"auto_migrate":migrate}})
	if not result.ok:
		return _reject(state,result.get("error","居民结算失败"))
	# 无人地仅结转自然表土。居民地只叠加耕作、休耕和养地的净变化，保留小数余量。
	for t in ids:
		var tile = result.state.tiles[t]
		var prior = weather.state.tiles[t].land_state.soil
		if not supply.has(t):
			tile.land_state.soil = prior
			continue
		var n = tile.nature
		var delta = tile.land_state.soil - prior
		n.topsoil = clampi(n.topsoil + delta * 100 * n.area,0,10000 * n.area)
		var s = supply[t]
		tile.last_need = result.tiles[t].economy.need
		s.raw_after = tile.raw_stock
		s.materials_before = state.tiles[t].materials
		s.soil_delta = delta
		s.settlement = result.tiles[t].economy.settlement_id
		result.events.append({"id":"resident/%d/%s" % [state.year,t],"year":state.year,
			"kind":"resident_supply","tiles":[t],"countries":[tile.owner],"data":s.duplicate()})
		result.world.event_ids.append(result.events.back().id)
	result.supply = supply
	result.industry = plans
	result.water = weather.local
	result.nature = weather.world
	return result
