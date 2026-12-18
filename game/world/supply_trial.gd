extends RefCounted
## 可重放的单国试验。开局库存、产能、勘探均使用正式定义与手操指令。
const Sim = preload("res://simulation/core/simulation.gd")


static func create():
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	var rules = w.cfg.world_maps.regional
	map.build_tiles("渔港",int(rules.sea),int(rules.hills),60,rules)
	var home = "霜崖"
	var sites = map.natural_neighbors(home).slice(0,2)
	var policy = Sim.WorldBasis.defaults()
	policy.decision = Sim.WorldBasis.Supply.defaults()
	policy.templates.explore.mode = "always"
	policy.templates.explore.multiplier = 0
	policy.stores.food.cap = 3
	var setup = {"regions":map,"basis":policy,"capitals":{"tuomatou":home}}
	var traits = {"format":Sim.Evolution.Rules.FORMAT,"groups":{"产能":true},"traits":{},"bindings":[]}
	var state = map.tile_layout(100,24)
	for t in [home]+sites:
		var tile = state.tiles[t]
		var cap = tile.get("land",{}).get("food_capacity",state.templates[tile.land_template].food_capacity)
		var target = 180 if t==home else 500 if t==sites[0] else 10
		traits.traits[t] = {"kind":"tile","group":"产能","rules":{
			"上限":{"port":"food_capacity","amount":str(target-cap)},
			"增产":{"port":"yield_percent","amount":"100"}}}
		traits.bindings.append({"kind":"tile","id":t,"trait_id":t})
	setup.evolution_traits = traits
	if not w.set_world(setup) or not w.configure_templates(["tuomatou"]): return null
	w.start(map.key)
	if not w.take("tuomatou"): return null
	for t in sites:
		if not w.hand.act(w,["explore",t]): return null
	w.hand.finish(w)
	return w
