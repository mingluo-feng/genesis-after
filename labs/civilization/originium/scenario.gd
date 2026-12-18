extends RefCounted
const Sim = preload("res://simulation/core/simulation.gd")
const Trial = preload("res://simulation/entities/instance.gd")
const EXAMPLES = Trial.Behavior.EXAMPLES


static func example(index=0):
	return Trial.Behavior.examples()[index]


static func world(source=null):
	var w = Sim.new(false)
	var cfg = w.cfg.world_maps.regional
	var map = Sim.RegionWorld.new()
	if source == null:
		map.build("云海",int(cfg.sea),int(cfg.hills),int(cfg.default_count),cfg)
	elif not map.restore(source.frozen):
		return null
	map.enable_waters(map.Deep.VERSION)
	if not w.set_world({"regions":map,"entities":Sim.EntityCatalog.defaults(),"habitat":Sim.Habitat.defaults()}): return null
	if not w.configure_templates(w.catalog.initial): return null
	w.start(map.key)
	return w


static func board(w):
	var frame = w.history[0]
	var map = w.geography
	var terrain = {}
	var areas = {}
	for id in map.district_ids:
		if id: areas[id] = areas.get(id,0)+1
	for t in frame.tiles:
		var id = map.index[t]
		var tile = frame.tiles[t]
		var buildings = {}
		for item in frame.entities.places.get(t,{}).get("items",{}):
			var kind = frame.entities.types[item]
			if kind.layer in ["settlement","facility"] and frame.entities.places[t].items[item].status != "ruin":
				buildings[item] = {"name":kind.name,"layer":kind.layer}
		terrain[t] = {"area":areas[id],"center":map.regions[id].center,"near":w.near[t].duplicate(),
			"wind":frame.habitat.conditions[t].wind,"terrain":w.land[t],"owner":tile.owner,
			"people":tile.people.duplicate(),"buildings":buildings}
	return terrain


static func begin(pack,terrain,origin,units,key):
	var frozen = Trial.Behavior.freeze(pack)
	if not frozen.ok: return frozen
	if not terrain.has(origin) or not Trial.Behavior._number(units,0) or (units and not pack.has("deposit")):
		return {"ok":false,"error":"请检查起点与初始遗留物数量。"}
	return {"ok":true,"trial":Trial.new(frozen,terrain,origin,int(units),key),"fingerprint":frozen.fingerprint}
