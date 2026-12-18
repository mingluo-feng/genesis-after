extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Map = preload("res://map/region_world.gd")
const Workshop = preload("res://game/world/workshop_map.gd")


func _init():
	var w = Sim.new(false)
	var base = Map.new()
	base.build_tiles("云海",0,58,60,w.cfg.world_maps.regional)
	var d = Map.Types.island_example()
	d.impacts = []
	for row in [[10,"降低地表"],[30,"抬升地表"]]:
		d.impacts.append({"enabled":true,"every":1,"when":"浮力","sign":"=","threshold":row[0],
			"target":"本地","op":row[1],"amount":1000})
	var b = {"types":{d.id:d},"sites":{}}
	for t in base.land: b.sites[t] = d.id
	var map = base.with_distribution({"biomes":b,"terrain":{}})
	var laws = Workshop.bind_fields({},map,Map.Types.initial_fields(b,{}))
	assert(not Map.Types.attach(laws,b))
	assert(w.set_world({"regions":map,"tile_laws":laws,"entities":Sim.EntityCatalog.defaults(),"habitat":Sim.Habitat.defaults()}))
	assert(w.configure_templates(w.catalog.initial))
	w.start("云海")
	var flow = w.surface_cycle.law_system.current.links.duplicate()
	for year in range(1,5):
		w.step()
		assert(w.turn==year+1 and not w.history.back().tile_laws.error)
		assert(w.geography.district_ids==map.district_ids)
		if year<=2:
			assert(not w.surface_cycle.state.tiles and not w.geography.land_count)
			assert(w.land.values().count("水域")==w.land.size())
		else:
			assert(w.geography==map and w.surface_cycle.law_system.current.links==flow)
			assert(w.surface_cycle.state.tiles.size()==60)
	print("TERRAIN FLOOD PASS")
	quit()
