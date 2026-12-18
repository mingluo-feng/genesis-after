extends SceneTree
const Scenario = preload("res://labs/civilization/originium/scenario.gd")
const Sim = Scenario.Sim
const Records = preload("res://game/history/records.gd")


func _init():
	var ordinary = Scenario.world()
	assert(not ordinary.snapshot().has("entity_countries"))
	_territory(ordinary)
	_bodiless(ordinary)
	var t = ordinary.capital_site("tuomatou")
	var setup = ordinary.world_setup.duplicate(true)
	var rock = {"rules":Scenario.example(),"place":t,"units":1}
	var frost = {"rules":Scenario.example(1),"place":t,"units":1}
	setup.entity_countries = [rock,rock]
	assert(not Sim.new(false).set_world(setup))
	setup.entity_countries = [rock,frost]
	var w = Sim.new(false)
	assert(w.set_world(setup) and w.configure_templates(w.catalog.initial))
	w.start(ordinary.master)
	rock.rules.stats.rule = 0
	assert(w.world_setup.entity_countries[0].rules.stats.rule == 10)
	var initial = w.snapshot()
	var opening = w.history[0].duplicate(true)
	assert(initial.entity_countries[0].sites[t].units == 1 and not initial.entity_countries[0].sites[t].strength)
	assert(initial.entity_countries[0].pop == 1 and not initial.entity_countries[0].sites[t].energy)
	var preview = w.Regional.run(w,"tuomatou",w.nations.tuomatou.shares)
	assert(preview.ok and w.snapshot() == initial)
	w.step()
	var row = w.entity_countries[0]
	assert(row.pop == row.sites.values().reduce(func(n,s): return n+s.units,0))
	print("year ",row.day," inside ",row.inside," storms ",row.births.size()," losses ",row.losses.size())
	assert(row.inside > 0 and not row.births and not row.losses and row.day == 365)
	assert(row.archive[0].day == 4 and row.sites.values().all(func(s):return not s.activity))
	for entry in row.archive: assert(entry.species != "human")
	assert(w.history[0] == opening and w.history[1].tiles[t].people.human > 0)
	assert(w.entity_countries[1].sites[t].units == 1 and not w.entity_countries[1].births)
	w.step()
	var saved = Records.store(w)
	var restored = Records.restore(saved)
	assert(restored and restored.history == w.history)
	var branch = Records.branch(w,1)
	assert(branch and branch.history[1] == w.history[1])
	branch.step()
	assert(w.entity_countries[0].day == 730 and branch.entity_countries[0].day == 730)
	var combined = Sim.new(false)
	var roster = ordinary.races.duplicate(true)
	roster["originium"] = Sim.Packs.with_entities().originium
	roster.tuomatou.entity_rules = Sim.Packs.Behavior.component(Scenario.example(1))
	roster.tuomatou.entity_rules.traits.erase("landless")
	assert(combined.set_world(ordinary.world_setup))
	for country in roster.values():
		var issue = Sim.Packs.problem(country,combined.catalog.templates.keys())
		assert(not issue,country.name+" "+issue+" "+str(country.stats))
	assert(combined.configure(roster))
	combined.start(ordinary.master)
	assert(combined.country_templates.size() == 6 and combined.entity_countries.size() == 2)
	assert(combined.nations.tuomatou.pop == ordinary.nations.tuomatou.pop)
	assert(combined.entity_countries[0].sites.has(t) and combined.entity_countries[1].pop == 1)
	combined.step()
	var same = Records.restore(Records.store(combined))
	assert(same and same.history == combined.history and same.country_templates.has("originium"))
	print("BEHAVIOR WORLD PASS")
	quit()


func _territory(ordinary):
	var packs = Sim.Packs.with_entities()
	for p in packs.values():
		assert("landless" in p.entity_rules.traits and not Sim.Packs.needs_capital(p))
		assert(Sim.Packs.Behavior.independent_start(p.entity_rules,p.stats.pop))
		p.entity_rules.traits.erase("landless")
		assert(not Sim.Packs.needs_capital(p))
	var cloud = Sim.Packs.builtin("tuomatou")
	cloud.id = Sim.Packs.new_id()
	cloud.name = "逐云"
	assert(Sim.Packs.needs_capital(cloud))
	cloud.entity_rules = {"traits":["landless"]}
	assert(not Sim.Packs.has_entities(cloud))
	assert(not Sim.Packs.Behavior.independent_start(cloud.entity_rules,cloud.stats.pop))
	assert(not Sim.Packs.Behavior.independent_start(packs.frost.entity_rules,cloud.stats.pop))
	assert(not Sim.Packs.Behavior.independent_start(packs.originium.entity_rules,0))
	assert(not Sim.Packs.Behavior.independent_start({"traits":["frost_bloom"]},0))
	var sim = Sim.new(false)
	assert(sim.set_world(ordinary.world_setup))
	assert(not sim.configure({cloud.id:cloud}))
	var frost = Sim.Packs.with_entities().frost
	var roster = ordinary.races.duplicate(true)
	roster[cloud.id] = cloud
	roster[frost.id] = frost
	for p in roster.values():
		var issue = Sim.Packs.problem(p,ordinary.catalog.templates.keys())
		assert(not issue,p.name+" "+issue)
	assert(sim.configure(roster))
	sim.start(ordinary.master)
	assert(sim.order == ordinary.order and sim.owners == ordinary.owners)
	var row = sim.entity_countries[0]
	assert(row.id == cloud.id and row.fell == 0 and row.failure.reason == "zero_population" and not row.pop)
	assert(sim.entity_countries[1].id == "frost" and not sim.entity_countries[1].has("fell"))
	assert(sim.history[0].tiles == ordinary.history[0].tiles)
	sim.step()
	for copy in [Records.restore(Records.store(sim)),Records.branch(sim,1)]:
		assert(copy and copy.history == sim.history and copy.order == ordinary.order)
		assert(copy.country_templates[cloud.id] == cloud and copy.entity_countries[0].fell == 0)
	print("TERRITORY PASS")


func _bodiless(ordinary):
	var t = ordinary.capital_site("mingmingming")
	var country = Sim.Packs.builtin("mingmingming")
	country.id = "user_1234567890abcdef12345678"
	var profile = {"name":"回声","description":"","traits":["concept"]}
	var sid = Sim.Packs.Species.key(profile)
	country.population_mix = {"sign":4000,sid:3000,"elf":3000}
	country.species_profiles = {sid:profile}
	var setup = ordinary.world_setup.duplicate(true)
	setup.capitals = {country.id:t}
	setup.entity_countries = [{"rules":Scenario.example(),"place":t,"units":1}]
	setup.entity_countries[0].rules.contact.affects_bodiless = false
	var w = Sim.new(false)
	assert(w.set_world(setup) and w.configure({country.id:country}))
	w.start(ordinary.master)
	var preview = w.Regional.run(w,country.id,w.nations[country.id].shares)
	assert(preview.ok and preview.entity_countries[0].archive.size() == 1)
	assert(preview.entity_countries[0].archive[0].species == "elf")
	w.step()
	var row = w.entity_countries[0]
	assert(row.sites[t].exposed and not row.sites[t].due and not row.births)
	assert(row.archive and row.archive.all(func(fact): return fact.species == "elf"),str(row.archive))
	assert(w.local_state.tiles[t].people.sign > 0 and w.local_state.tiles[t].people[sid] > 0)
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.history == w.history)
	var legacy = Sim.new(false)
	var prior = w.world_setup.duplicate(true)
	prior.entity_countries[0].erase("bodiless")
	assert(legacy.set_world(prior) and legacy.configure(w.races,w.order))
	legacy.start_recorded(w.master)
	legacy.step()
	var converted = legacy.entity_countries[0].archive.map(func(fact): return fact.species)
	assert("elf" in converted and "sign" in converted and sid in converted)
	print("BODILESS CONTACT PASS")
