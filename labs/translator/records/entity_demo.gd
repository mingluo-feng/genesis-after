extends RefCounted
## 同一幅图上的两个实体国家与五个常规国家。用托码头的开局居民核对接触和转化。
const Scenario = preload("res://labs/civilization/originium/scenario.gd")


static func world():
	var base = Scenario.world()
	var setup = base.world_setup.duplicate(true)
	var roster = base.races.duplicate(true)
	roster.merge(Scenario.Sim.Packs.with_entities())
	setup.entity_countries = []
	for i in 2:
		var rules = Scenario.example(i)
		var place = base.capital_site("tuomatou" if i==0 else "mingmingming")
		var area = base.geography.district_ids.count(base.geography.index[place])
		setup.entity_countries.append({"rules":rules,"place":place,"template":roster[rules.country.id],
			"units":Scenario.Trial.Behavior.starting_units(rules,area)})
	var w = Scenario.Sim.new(false)
	if not w.set_world(setup) or not w.configure(roster): return null
	w.start(base.master)
	return w
