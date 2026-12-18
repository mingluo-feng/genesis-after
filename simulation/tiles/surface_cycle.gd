extends RefCounted
## 预先计算当年的自然过程。预览共用同一份结果，经济结算成功后才扣采集量并换年。
const Watershed = preload("watershed.gd")
const Nature = preload("nature.gd")
const Tiles = preload("model.gd")
const Entities = preload("entities/cycle.gd")
const Drought = preload("drought.gd")
const Laws = preload("laws/regional.gd")
const SurfaceWorld = preload("laws/surface_world.gd")
var law_system
var features = preload("surface_features.gd").new()
var feedback
var entities
var climate
const VERSION = "surface-5"
const BIOMASS_PER_MATERIAL = 1600
var state: Dictionary
var totals = {}
var forecast = {}
var effects = {}
var opening_effects = {}
var logging_bans = {}
var realm_plans = {}
const Ecology = preload("../entities/ecology.gd")


func _init(geography,local,pack={},version=VERSION,laws={},countries=[]):
	state = {"seed":geography.key,"year":1,"tiles":{}}
	for t in local.tiles:
		if geography.land[t] == "水域": continue
		var tile = local.tiles[t]
		var neighbors = geography.natural_neighbors(t)
		state.tiles[t] = {"near":neighbors,"land_state":{"soil":tile.land_state.soil},
			"fields":0,"vacant":0,"settled":_population(tile)>0}
	Watershed.attach(geography,state.tiles)
	if pack: entities = Entities.new(geography,local,state,pack)
	assert(version==VERSION)
	climate = Drought.new(geography,state.tiles,entities)
	var rules = laws if laws else SurfaceWorld.Native.build(geography)
	law_system = SurfaceWorld.new(rules,geography,state,climate)
	features.bind(geography,rules)
	features.bind_countries(law_system.current,countries)
	for entry in countries:
		if entry.rules.has("entity_base"):
			realm_plans[entry.rules.country.id] = Ecology.Base.compile_pack(entry.rules.entity_base)
	for t in state.tiles: local.tiles[t].land_state.soil=state.tiles[t].land_state.soil
	_forecast()
	opening_effects = effects


# 经济只消费本年规则包已经结算的结果。重复预报从同一封页开始。
func _forecast(rain_percent=100):
	forecast = law_system.forecast(state,rain_percent)
	effects = {}
	for t in state.tiles:
		var place = forecast.state.tiles[t]
		var n = place.nature
		var row = forecast.local[t]
		effects[t] = {"soil":place.land_state.soil,"natural_soil_delta":place.land_state.soil-state.tiles[t].land_state.soil,
			"drought":row.drought,"flood":row.flood,"percent":100-maxi(row.drought,row.flood),
			"stock":floori(n.get("trees",n.cover*n.area)/float(BIOMASS_PER_MATERIAL))}
		if place.has("basin"):
			effects[t].basin = place.basin
			effects[t].flood = maxi(row.flood,100-place.basin.arable)
			effects[t].percent = mini(effects[t].percent,place.basin.arable)
			if place.basin.closed: effects[t].stock = 0
		if n.has("trees"):
			effects[t].canopy = n.canopy
			effects[t].grass_cover = n.grass_cover
			effects[t].banned = logging_bans.has(t)
			if effects[t].banned: effects[t].stock = 0


func _harvest(orders):
	# 水、泥沙、自然生长已经计算过一次。只补扣刚结算的物料和开垦。
	var biomass = {}
	for key in Nature.BIOMASS: biomass[key] = 0
	for t in state.tiles:
		var row = forecast.local[t]
		var n = forecast.state.tiles[t].nature
		if n.has("trees"):
			var order = orders.get(t,{})
			var wood = order.get("wood",0)
			assert(wood<=n.trees)
			var clearing = mini(n.trees-wood,order.get("clearing",0))
			var harvested = wood+clearing
			var old = state.tiles[t].nature
			var change = n.trees-old.trees
			n.trees -= harvested
			SurfaceWorld.project_cover(n)
			row.cover = n.cover
			row.biomass = {"opening":old.trees,"growth":maxi(0,change),"loss":maxi(0,-change),
				"requested":wood+order.get("clearing",0),"taken":harvested,
				"unfilled":order.get("clearing",0)-clearing,"closing":n.trees,"reserve":0}
			for key in biomass: biomass[key]+=row.biomass[key]
			row.biomass.merge({"wood":wood,"clearing":clearing,"banned":logging_bans.has(t),
				"materials":int(wood/BIOMASS_PER_MATERIAL)})
			continue
		Nature._gather(state.tiles[t].nature,row,orders.get(t,{}),biomass)
		forecast.state.tiles[t].nature.cover = row.cover
	forecast.world.biomass = biomass
	return forecast


static func _population(tile):
	var count = 0
	for n in tile.people.values():
		count += int(n)
	return count


# fields 是田地在图上的千分比估计。收粮和开垦扩大田界，停耕后每年退去四分之一。
static func _fields(tile,previous):
	var unit = tile.land.development.food_unit
	var capacity = maxi(1,tile.land.food_capacity+tile.land_state.cleared*unit)
	var active = roundi(450.0*tile.harvest/capacity) + 30*tile.land_state.cleared
	return mini(650,maxi(active,floori(previous*.75)))


func advance(result,reshape=Callable()):
	assert(result.year == state.year)
	var orders = {}
	var fields = {}
	var areas = entities.advance(result,state) if entities else {}
	for t in state.tiles:
		var old = state.tiles[t]
		var tile = result.state.tiles[t]
		fields[t] = areas[t].fields if entities else _fields(tile,old.fields)
		# 制成物料优先扣除，开垦只对当年扩大的田界计一次。
		var demand = result.fabricated.get(t,0)*BIOMASS_PER_MATERIAL
		var expansion = areas[t].cut if entities else maxi(0,fields[t]-old.fields)
		var cut = ceili(demand/float(old.nature.area)) + expansion
		if old.nature.has("trees"):
			orders[t] = {"wood":demand,"clearing":expansion*old.nature.area}
		elif cut: orders[t] = {"quota":mini(1000,cut)}
	var next = _harvest(orders)
	assert(next.ok,str(next.get("error","")))
	for t in state.tiles:
		var tile = result.state.tiles[t]
		var old = state.tiles[t]
		var place = next.state.tiles[t]
		var row = next.local[t]
		var n = place.nature
		place.fields = fields[t]
		Ecology.cover(result,t,n)
		if entities:
			var location = entities.places[t]
			location.facts.cover = n.cover
			Ecology.land(result,t,location,entities.defs,entities.space.regions[t])
			place.fields = location.facts.get("fields",place.fields)
		place.rain = roundi(row.rain/float(n.area))
		place.actual_heat = row.heat
		# 邻地送来的过境水不能直接画成当地湖面。
		place.retained = roundi(row.pool/float(n.area))
		place.cut = row.biomass.taken
		if place.has("basin"):
			var bill = place.basin
			result.get_or_add("basins",{})[t] = {"depth":bill.depth,"closed":bill.closed,"arable":bill.arable,
				"opening":bill.start_pool,"closing":bill.after,"sea":bill.sea}
		if n.has("trees"):
			place.logging = row.biomass
			result.get_or_add("logging",{})[t] = place.logging
			place.logging.requested_materials = place.logging.materials+result.unmade.get(t,0)
			place.cut = roundi(row.biomass.taken/float(n.area))
		place.settled = _population(tile)>0
		place.vacant = 0 if place.settled else (old.vacant+1 if old.settled or old.vacant else 0)
		# 在自然过程之后只加一次耕作、养地和休耕的净变化。
		var delta = result.tiles[t].economy.development.soil_delta
		n.topsoil = clampi(n.topsoil+delta*100*n.area,0,10000*n.area)
		place.land_state.soil = roundi(n.topsoil/(100.0*n.area))
		assert(place.land_state.soil == tile.land_state.soil)
		var effect = effects[t]
		place.impact = {"drought":effect.drought,"flood":effect.flood,"percent":effect.percent,
			"natural_soil_delta":effect.natural_soil_delta,"unmade":result.unmade.get(t,0),
			"grain_lost":result.tiles[t].economy.production.weather_loss}
		var crop = result.tiles[t].economy.production
		place.impact.merge({"dry_years":place.dry_years,"damage":place.damage,
			"groundwater":roundi(place.groundwater/float(n.area)),
			"field_before":crop.before_weather,"field_after":Tiles.weather_yield(crop.before_weather,crop.get("weather_percent",effect.percent)),
			"draw":roundi(row.draw/float(n.area)),"diverted":roundi(row.diverted/float(n.area))})
	state = next.state
	if entities: entities.finish_nature(state)
	law_system.commit(state)
	# 只在经济结算成功后提交各库存的期末余额。先完成当年自然作用，再让下一期读取扣取后的状态。
	var balances = result.get("resource_bill",{}).get("after",{})
	for owner in balances:
		law_system.current.state[owner].merge(balances[owner],true)
	state.year += 1
	totals = next.world
	if reshape.is_valid(): reshape.call(result.state)
	features.apply_changes(law_system.current,result)
	if realm_plans: Ecology.settle(self,result)
	if feedback: feedback.advance(self,result)
	if features.sites or result.get("wonder_inputs",[]):
		var frame = law_system.current
		features.settle(frame,state.year-1,result.get("wonder_inputs",[]))
		result.wonder_outputs = frame.feature_requests.duplicate(true)
		result.wonder_receipts = frame.feature_receipts.duplicate(true)
	_forecast()


func wonder_readings():
	return features.readings(law_system.current,state.year-1)


func confirm_wonders(accepted):
	if not features.confirm(law_system.current,accepted): return false
	# advance 已计算下一年预报。实际生成才扣款并更新预报，不能让下一年重新取到旧余额。
	if accepted.any(func(n): return n>0): _forecast()
	return true


# 封页只留可显示的数值。河道、过境水和地形不在每年重复存储。
func snapshot():
	var result = {}
	for t in state.tiles:
		var place = state.tiles[t]
		var n = place.nature
		result[t] = {"rain":place.get("rain",-1),"water":roundi(n.water/float(n.area)),
			"pool":roundi(n.pool/float(n.area)),"cover":n.cover,"fields":place.fields,
			"vacant":place.vacant,"cut":place.get("cut",0),"retained":place.get("retained",0)}
		if n.has("trees"):
			result[t].merge({"trees":n.trees,"grass":n.grass,"canopy":n.canopy,"grass_cover":n.grass_cover,
				"timber":floori(n.trees/float(BIOMASS_PER_MATERIAL))})
			if place.has("logging"): result[t].logging = place.logging.duplicate()
			if place.has("uptake"): result[t].uptake = place.uptake.duplicate(true)
		if place.has("basin"):
			var basin = place.basin
			result[t].merge({"basin":basin.duplicate(true),"depth":basin.depth,"arable":basin.arable,"flooded":basin.flooded})
		if place.has("impact"): result[t].merge(place.impact)
	return result
