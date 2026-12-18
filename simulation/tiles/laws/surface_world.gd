extends RefCounted
## 地图采样与结果投影。所有作用均由 World 执行。
const P = preload("presets.gd")
const World = preload("world.gd")
const Basins = preload("basin_exchange.gd")
const Native = preload("landscape.gd")
const Nature = preload("../nature.gd")
const Climate = preload("../drought.gd")
const HabitatEnv = preload("../habitat/environment.gd")
const Calendar = preload("calendar.gd")
var model = World.new()
var roles
var targets = {}
var sources = {}
var inputs = {}
var totals_by_area = {}
var areas = {}
var oceans
var cells = {}
var climate
var current
var pending
var weather = {}
var rain_delta = {}
var outlets = {}
var basin_neighbors = {}
var preview_state


func _init(pack,map,state=null,climate_model=null):
	var issue = model.prepare(pack)
	assert(not issue,issue)
	if state==null:
		state = Native.initial(map)
		preview_state = state
	climate = climate_model if climate_model else Climate.new(map,state.tiles,null)
	roles = pack.outputs
	cells = map.cells
	oceans = HabitatEnv.sea_base(map)
	if roles.has("洼地底高"):
		basin_neighbors = map.near
		for t in oceans:
			if not map.lakes.has(t): outlets[t] = true
	for f in pack.fields:
		if f.get("total",false): totals_by_area[f.name]=true
		if f.has("input"): inputs[f.name]=f.input
	for t in map.land: sources[t]=[]
	for o in pack.objects:
		var scope = o.get("scope","")
		if not scope: continue
		targets[o.name]=[]
		for t in map.land:
			if scope in ["全图","@"+t,map.land[t]] or (scope=="陆地" and map.land[t]!="水域"):
				targets[o.name].append(t)
				sources[t].append(o.name)
	for names in sources.values(): names.sort()
	current = model.start()
	for t in state.tiles:
		var site = state.tiles[t]
		areas[t]=site.nature.area
		# 地形提供面积和高程，初始水量与植被由规则包给出。
		site.nature.water=0
		site.nature.cover=0
		_write(site,_values(current,t))
	if roles.has("树量"): _sync(current,state)
	if basin_neighbors:
		var opening = _basins(state,current,true)
		for t in opening:
			var n = state.tiles[t].nature
			var total = n.water+n.pool+state.tiles[t].get("groundwater",0)
			state.tiles[t].basin = opening[t].merged({"opening":total,"closing":total,"start_pool":n.pool,
				"evap":0,"pool_evap":0,"rain":0,"infiltration":0})
	_read_inputs(current,state,1,100)


# 地图只提供种子样本。是否降水、热量落在哪里均由包内规律决定。
func _read_inputs(frame,state,year,rain_percent):
	if not inputs: return
	var factors = climate.rain_factors(year)
	var rows = {}
	for t in sources:
		var land = state.tiles.has(t)
		var site = state.tiles[t] if land else state.get("marine",{}).get(t,{})
		var n = site.nature if land else oceans[t]
		var sample = Nature._weather(state.seed,year,t,n)
		var pct = rain_percent*factors.get(t,100)/100.0 if land else 100
		var row = {"种子降雨":maxi(0,roundi(sample.rain*pct/100.0)+rain_delta.get(t,0)),"种子热量":sample.heat,
			"年降雨":site.get("rain",0),"热量":site.get("actual_heat",n.heat)}
		if land:
			var neighbor=0
			for other in site.near: neighbor=maxi(neighbor,state.tiles[other].nature.cover)
			if n.has("trees"):
				var trees = 0
				var grass = 0
				for other in site.near:
					var adjacent = state.tiles[other].nature
					trees = maxi(trees,adjacent.get("canopy",0))
					grass = maxi(grass,adjacent.get("grass_cover",0))
				row.merge({"邻地林冠":trees,"邻地草被":grass})
			row.merge({"面积":n.area,"土壤容量":n.capacity,"洼地容量":n.pond_limit,"坡度":n.slope,
				"常年雨量":160+n.wet*0.95,"地下容量":climate.sites[t].capacity,"灌渠":int(climate.irrigated(t)),
				"海口":int(n.channels.values().any(func(edge):return not edge.to)),"邻地植被":neighbor/10.0,
				"高度":n.height,"地力":site.land_state.soil,"植被":n.cover/10.0,
				"土壤水":n.water/float(n.area),"地表水":n.pool/float(n.area)})
		if cells.has(t):
			var c = cells[t]
			row.merge(c.environment)
			if not land:
				row["面积"] = c.area
				row["高度"] = c.environment["海拔"]*10
		rows[t]=row
	for name in targets:
		if not frame.state.has(name): continue
		for field in inputs:
			var total = 0.0
			var count = 0
			for t in targets[name]:
				if rows[t].has(inputs[field]):
					total+=rows[t][inputs[field]]
					count+=1
			frame.state[name][field] = total/count if count else 0.0


# 任意属性留在对象上。只有其他系统要消费的量才需要约定单位。
func _values(frame,t):
	var values = {}
	var counts = {}
	for name in sources[t]:
		if not frame.state.has(name): continue
		var data = frame.state[name]
		for role in roles:
			if not data.has(roles[role]): continue
			values[role]=values.get(role,0.0)+data[roles[role]]
			counts[role]=counts.get(role,0)+1
	for role in values:
		values[role]/=float(counts[role])
		if totals_by_area.has(roles[role]): values[role]/=areas.get(t,1)
	return values


static func _write(site,values):
	var n = site.nature
	if values.has("土壤水"): n.water=roundi(clampf(values["土壤水"],0,1000000)*n.area)
	if values.has("地表水"):
		var pool = roundi(clampf(values["地表水"],0,1000000)*n.area)
		if pool<n.pool: n.transit={}
		n.pool=pool
	if values.has("地下水"): site.groundwater=roundi(clampf(values["地下水"],0,1000000)*n.area)
	if values.has("植被"): n.cover=roundi(clampf(values["植被"],0,100)*10)
	if values.has("树量"):
		n.trees = roundi(values["树量"])
		n.grass = roundi(values["草量"])
		project_cover(n)
	if values.has("地力"):
		n.topsoil=roundi(clampf(values["地力"],0,100)*100*n.area)
		site.land_state.soil=roundi(n.topsoil/(100.0*n.area))


# 树冠和草被可重叠，兼容植被按两者面积并集估计。
static func project_cover(n):
	n.canopy = clampi(roundi(n.trees/float(n.area)),0,1000)
	n.grass_cover = clampi(roundi(n.grass/float(n.area)),0,1000)
	n.cover = n.canopy+n.grass_cover-roundi(n.canopy*n.grass_cover*.001)


# 单区唯一持有者收回水量、耕作与采集后的实际存量。跨区对象保持自身状态。
func _sync(frame,surface):
	for t in surface.tiles:
		var site = surface.tiles[t]
		var n = site.nature
		var values = {"土壤水":n.water/float(n.area),"地表水":n.pool/float(n.area),
			"地下水":site.get("groundwater",0)/float(n.area),"地力":n.topsoil/(100.0*n.area),"植被":n.cover/10.0}
		if n.has("trees"): values.merge({"树量":n.trees,"草量":n.grass})
		if site.has("impact"):
			values["旱损"]=site.impact.drought
			values["涝损"]=site.impact.flood
		var holders = {}
		for name in sources[t]:
			if not frame.state.has(name): continue
			for role in values:
				if roles.has(role) and frame.state[name].has(roles[role]):
					holders[role]="" if holders.has(role) else name
		for role in holders:
			var name = holders[role]
			if name and targets[name].size()==1:
				var field=roles[role]
				var value=float(values[role])
				if totals_by_area.has(field):
					value*=n.area
					# 水账以整格毫米保存，除以面积再乘回会留下浮点尾差。
					if role in ["土壤水","地表水","地下水"]: value=roundf(value)
				frame.state[name][field]=value


func _tick(frame,state,rain_percent):
	var at = Calendar.date(frame.tick+1,model.time_unit)
	var open = frame.duplicate()
	open.state=frame.state.duplicate(true)
	if at["月份"]==1 or model.time_unit=="年":
		_sync(open,state)
	_read_inputs(open,state,at["年份"],rain_percent)
	return model.step(open)


func forecast(state,rain_percent=100):
	var frame = current
	var events = []
	if not current.error:
		for step in (12 if model.time_unit=="月" else 1):
			var next = _tick(frame,state,rain_percent)
			if next.error:
				var date = Calendar.date(frame.tick+1,model.time_unit)
				frame=current.merged({"error":Calendar.label(date)+" · "+next.error,"events":[]},true)
				events.clear()
				break
			events.append_array(next.events)
			frame=next
	pending=frame.duplicate()
	pending.events=events
	return _settle(state,pending)


# 大地图每年有数千条基本操作。封页压缩明细，仅在查看历史时展开，不丢精度。
func snapshot():
	if current.events.size()<512: return current.duplicate(true)
	var page=current.duplicate()
	page.events=[]
	var raw=var_to_bytes(current.events)
	page.events_size=raw.size()
	page.events_data=Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return page.duplicate(true)


static func read_page(page):
	var copy=page.duplicate(true)
	if copy.has("events_data"):
		var raw=Marshalls.base64_to_raw(copy.events_data)
		copy.events=bytes_to_var(raw.decompress(copy.events_size,FileAccess.COMPRESSION_ZSTD))
		copy.erase("events_size")
		copy.erase("events_data")
	return copy


func commit(state):
	current=pending
	if not current.error: _sync(current,state)


# 地块实验使用相同的规则和自然过程，无国家采集。历史帧连同水账一起回退。
func trial(frame):
	var state = frame.get("environment",preview_state)
	var next = _tick(frame,state,100)
	if next.error: return next
	if next.time["月份"]==12:
		var annual = _settle(state,next)
		state = annual.state
		state.year+=1
		_sync(next,state)
	next.environment=state
	return next


func _settle(state,frame):
	frame.processes={}
	for e in frame.events:
		if not e.has("from"): continue
		for name in [e.from,e.to]:
			for t in targets.get(name,[]):
				frame.processes.get_or_add(t,{"触发":{}})["触发"][e.rule]=model.rule_groups[e.rule]
	var uptake = {}
	if roles.has("树量"):
		for e in frame.events:
			if e.get("record","") not in [roles["树耗水"],roles["草耗水"]]: continue
			var kind = "树" if e.record==roles["树耗水"] else "草"
			uptake.get_or_add(e.from,[]).append({"kind":kind,"rule":e.rule,"requested":e.requested,
				"actual":e.actual,"reason":"土壤水不足" if e.actual<e.requested else "足额"})
	weather={}
	var after=state.duplicate(true)
	after.marine={}
	var rows={}
	var totals={}
	for key in Nature.SUMS: totals[key]=0
	for t in sources:
		if not frame.error and after.tiles.has(t) and (basin_neighbors or roles.has("树量")) and not frame.state.has(t):
			frame.error = t+" · 地区库存对象不能消亡"
			frame.events = []
			frame.state = current.state.duplicate(true)
			return _settle(state,frame)
		var values = {} if frame.error else _values(frame,t)
		var obs = {"rain":roundi(clampf(values.get("年降雨",0),0,1000000)),
			"heat":roundi(clampf(values.get("热量",0),0,1000))}
		weather[t]=obs
		if not after.tiles.has(t):
			after.marine[t]={"rain":obs.rain,"actual_heat":obs.heat}
			continue
		var site=after.tiles[t]
		var n=site.nature
		var before=n.water+n.pool+site.get("groundwater",0)
		_write(site,values)
		site.groundwater=site.get("groundwater",0)
		if n.has("trees"):
			if not frame.error: frame.state[t][roles["植被"]] = n.cover*.1
			site.uptake=uptake.get(t,[])
			var data = frame.state.get(t,{})
			for kind in ["树","草"]:
				if site.uptake.any(func(e):return e.kind==kind): continue
				var reason = "规律未触发"
				if not data.get("图_"+kind+"耗水率",0): reason = "过程停用"
				elif not data.get(roles[kind+"量"],0) and not data.get("邻地林冠" if kind=="树" else "邻地草被",0):
					reason = "等待种源"
				site.uptake.append({"kind":kind,"rule":kind+"吸水","requested":0,"actual":0,"reason":reason})
		site.rain=obs.rain
		site.actual_heat=obs.heat
		site.dry_years=roundi(values.get("连续干旱",0))
		site.damage=roundi(values.get("损伤",0))
		site.deficit=roundi(values.get("缺水积累",0))
		var row={"before":before,"after":n.water+n.pool+site.groundwater,"heat":obs.heat,
			"rain":obs.rain*n.area,"water":n.water,"cover":n.cover,"groundwater":site.groundwater,
			"drought":roundi(clampf(values.get("旱损",0),0,100)),"flood":roundi(clampf(values.get("涝损",0),0,100)),
			"buried":roundi(maxf(0,values.get("地力",0)-100)*100*n.area)}
		for key in READOUTS: row[key]=roundi(values.get(READOUTS[key],0))
		row.pool=maxi(0,n.pool-row.incoming)
		site.impact={"drought":row.drought,"flood":row.flood}
		rows[t]=row
		for key in Nature.SUMS: totals[key]+=row[key]
	if basin_neighbors:
		var error = _exchange(state,after,frame,rows,totals)
		if error and not frame.error:
			# 与公式失败一致，冻结上一封页，不把不平衡的库存留给经济。
			frame.error = error
			frame.events = []
			frame.state = current.state.duplicate(true)
			return _settle(state,frame)
	return {"ok":true,"state":after,"local":rows,"world":totals}


const READOUTS={"evap":"蒸发量","sea":"出海量","runoff":"径流量","incoming":"来水量","soak":"入渗量",
	"draw":"提水量","diverted":"引水量","recharge":"补给量","eroded":"冲刷量","deposit":"沉积量",
	"sediment_sea":"入海沙","renewed":"再生量"}


# 降雨、入渗、蒸发已经由地块法则结算。只分配同一快照中的剩余水。
func _basins(after,frame,opening):
	var sites = {}
	for t in after.tiles:
		var n = after.tiles[t].nature
		var values = frame.state[t]
		sites[t] = {"area":n.area,"water":n.pool,"bottom":int(values[roles["洼地底高"]]),
			"sill":int(values[roles["溢流深度"]]),"capacity":int(values[roles["蓄水上限"]])*n.area,
			"channel":int(values[roles["通道能力"]]),"draw":int(values[roles["取水深度"]])}
	return Basins.settle(sites,basin_neighbors,outlets,opening)


func _exchange(state,after,frame,rows,totals):
	var ledger = _basins(after,frame,not frame.error.is_empty())
	totals.withdrawn = 0
	for t in ledger:
		var place = after.tiles[t]
		var row = rows[t]
		var bill = ledger[t]
		place.basin = bill
		place.nature.pool = bill.after
		row.pool = bill.after
		row.after += bill.after-bill.before
		row.sea+=bill.sea
		row.incoming+=bill.incoming
		row.runoff+=bill.outgoing+bill.sea
		totals.withdrawn+=bill.draw
		totals.sea+=bill.sea
		totals.after+=bill.after-bill.before
		totals.incoming+=bill.incoming
		totals.runoff+=bill.outgoing+bill.sea
		bill.merge({"opening":row.before,"rain":row.rain,"evap":row.evap,"closing":row.after,"infiltration":row.soak})
		bill.start_pool = state.tiles[t].nature.pool
		bill.pool_evap = 0 if frame.error else roundi(frame.state[t].get("水面蒸发量",0))
		var balance = bill.incoming-bill.outgoing-bill.sea-bill.draw+bill.rain
		if bill.start_pool+balance-bill.infiltration-bill.pool_evap!=bill.after or bill.opening+balance-bill.evap!=bill.closing:
			return t+" · 洼地水量不平衡，请检查降雨、入渗和蒸发记录"
		frame.state[t][roles["地表水"]] = float(bill.after)
	return ""
