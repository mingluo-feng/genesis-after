extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Map = preload("res://map/region_world.gd")
const Workshop = preload("res://game/world/workshop_map.gd")
const Records = preload("res://game/history/records.gd")


func effect(op,target="本地",amount=1000):
	return {"enabled":true,"every":1,"when":"灵脉","sign":"=","threshold":1,"target":target,"op":op,"amount":amount}


func _order(base):
	var t = base.land.keys()[0]
	var rules = [effect("抬升地表"),effect("降低地表","本地",750),effect("增加属性","本地",3),effect("减少属性","本地",5)]
	for r in rules.slice(2): r.field = "灵脉"
	var disabled = effect("禁止通行")
	disabled.enabled = false
	rules.append(disabled)
	var bindings = {t:{"name":t,"rules":rules}}
	var frame = {"state":{t:{"图_灵脉":1}}}
	var before = Map.Types.Impacts.collect(1,base,{},frame,bindings,{}, {t:t})
	rules.reverse()
	var after = Map.Types.Impacts.collect(1,base,{},frame,bindings,{}, {t:t})
	assert(before.shifts==after.shifts and before.shifts[t]==250 and not after.closed)
	assert(before.changes==after.changes and after.changes[t]["图_灵脉"]==-2)
	assert(frame.state[t]["图_灵脉"]==1)
	assert(Map.Types.Impacts.problem([effect("增加属性")],["灵脉"]))


func _init():
	var w = Sim.new(false)
	var base = Map.new()
	base.build_tiles("云海",0,58,80,w.cfg.world_maps.regional)
	_order(base)
	var template = Map.Types.tidal_example()
	template.erase("drawing")
	template.attributes = {"灵脉":0}
	template.rules = [{"enabled":true,"every":1,"when":"","sign":"=","threshold":0,"target":"灵脉","op":"增加","amount":1}]
	template.impacts = [effect("抬升地表"),effect("禁止通行","共边邻地"),effect("增加降雨","下游",40)]
	var spread = effect("增加属性","共边邻地",9)
	spread.field = "灵脉"
	template.impacts.append(spread)
	var undo = effect("降低地表")
	undo.threshold = 2
	template.impacts.append(undo)
	var river = ""
	var initial = Workshop.Native.initial(base)
	for t in initial.tiles:
		if initial.tiles[t].nature.channels.values().any(func(edge):return edge.to!=""):
			river = t
			break
	var high = Sim.TerrainCycle.Terrain.build(base,{river:1000},{})
	assert(high.routes[river].size()<base.near[river].size())
	var sea = base.deep.keys()[0]
	var sink = base.frozen.locations[-1][0]
	var low = template.duplicate(true)
	low.name = "流沙"
	low.id = Map.Types.identity(low.name)
	low.impacts = [effect("降低地表"),effect("抬升地表")]
	low.impacts.back().threshold = 2
	var biomes = {"types":{template.id:template,low.id:low},"sites":{river:template.id,sea:template.id,sink:low.id}}
	var map = base.with_distribution({"biomes":biomes,"terrain":{}})
	var neighbor = base.near[river].filter(func(n):return n not in biomes.sites).front()
	var laws = Workshop.bind_fields({},map,Map.Types.initial_fields(biomes,{"灵脉":{neighbor:2}}))
	assert(not Map.Types.attach(laws,biomes))
	assert(w.set_world({"regions":map,"tile_laws":laws,"habitat":Sim.Habitat.defaults(),"entities":Sim.EntityCatalog.defaults()}))
	assert(w.configure_templates(w.catalog.initial))
	w.start("云海")
	var flows = w.surface_cycle.law_system.current.links.duplicate()
	var start = w.geography
	w.step()
	var m = w.geography
	assert(w.history.size()==2 and not w.history.back().tile_laws.error)
	assert(m!=start and m.district_ids==start.district_ids and m.near==start.near)
	assert(m.downstream!=start.downstream and m.flow!=start.flow and m.terrain_image.get_data()!=start.terrain_image.get_data())
	assert(w.land[river]==template.name and m.shifts[river]==1000 and w.land[sea]!="水域" and w.land[sink]=="水域")
	assert(w.surface_cycle.state.tiles.has(sea) and not w.surface_cycle.state.tiles.has(sink))
	assert(w.habitat.current[sink].sea and not w.habitat.current[sea].sea)
	assert(w.near[river].is_empty() and not w.geography.near[river].is_empty())
	var law = w.surface_cycle.law_system
	assert(law.current.state[neighbor]["图_灵脉"]>=11 and law.current.state[neighbor]["图_灵脉"]==2+w.history.back().terrain.changes[neighbor]["图_灵脉"])
	assert(w.history[0].tile_laws.state[neighbor]["图_灵脉"]==2)
	assert(law.current.links!=flows and w.history.back().terrain.rain)
	assert(law.current.state[sink]["水面"]==100 and law.current.state[sea]["水面"]<100)
	var rivers = {}
	for t in w.surface_cycle.state.tiles:
		for edge in w.surface_cycle.state.tiles[t].nature.channels.values():
			if edge.to: rivers[JSON.stringify(["流向",t,edge.to])] = true
	for key in law.current.links:
		if JSON.parse_string(key)[0]=="流向": assert(rivers.erase(key))
	assert(not rivers)
	var weather = law.weather
	var pending = law.pending
	var rain = law.rain_delta
	law.rain_delta = {}
	var control = law.forecast(w.surface_cycle.state)
	for t in rain:
		assert(pending.state[t]["种子降雨"]-law.pending.state[t]["种子降雨"]==rain[t])
	law.rain_delta = rain
	law.pending = pending
	law.weather = weather
	assert(control.ok)
	for t in w.near:
		assert(w.near[t]==w.local_state.tiles[t].near)
		for n in w.near[t]: assert(t in w.near[n])
	w.step()
	assert(not w.history.back().tile_laws.error and w.geography==start and w.near==map.near)
	assert(w.surface_cycle.law_system.current.links==flows)
	w.step()
	assert(w.turn==4 and not w.history.back().tile_laws.error)
	var fingerprint = Records.fingerprint(w)
	var saved = Records.restore(Records.store(w))
	assert(saved and Records.fingerprint(saved)==fingerprint)
	var fork = Records.branch(w,1)
	assert(fork and fork.geography.elevation==m.elevation and fork.near==m.routes)
	assert(Records.fingerprint(w)==fingerprint)
	print("TERRAIN CYCLE PASS")
	quit()
