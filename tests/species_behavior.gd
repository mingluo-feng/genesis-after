extends SceneTree
const Scenario = preload("res://labs/civilization/originium/scenario.gd")
const Behavior = Scenario.Trial.Behavior


func _init():
	var pack = Scenario.example()
	assert(pack.stats == {"pop":1.0,"tech":1.0,"rule":10.0,"culture":1.0})
	assert(not Behavior.entity_trait(pack) and not pack.has("birth") and "entity_narrative" in pack.country.traits)
	assert(pack.profile.traits.is_empty() and not Behavior.Species.available().has("objective_record"))
	assert("objective_record" in pack.country.traits and Behavior.library.objective_record.name=="客观记录")
	assert(Behavior.library.entity_narrative.name=="实体叙事" and not Behavior.Species.available().has("entity_narrative"))
	assert(not Behavior.library.has("originium_storm") and not Behavior.Species.library.has("originium_storm"))
	assert(Behavior.library.landless.family == "特殊" and not Behavior.Species.library.has("landless"))
	var reordered = pack.duplicate(true)
	reordered.country.traits.reverse()
	assert(not Behavior.problem(reordered) and not Behavior.entity_trait(reordered))
	reordered.country.traits.append("landless")
	assert(Behavior.problem(reordered))
	var frozen = Behavior.freeze(pack)
	assert(frozen.ok and frozen.fingerprint == Behavior.freeze(frozen.rules).fingerprint)
	for field in pack.stats:
		for bad in [-1,11,0.5,true,"0"]:
			var invalid = pack.duplicate(true)
			invalid.stats[field] = bad
			assert(Behavior.problem(invalid))
	var invalid = pack.duplicate(true)
	invalid.birth = {"min_percent":30,"cost":1000,"daily_at_full":100}
	assert(Behavior.problem(invalid))
	invalid.erase("birth")
	invalid.erase("deposit")
	assert(Behavior.problem(invalid))
	var w = Scenario.world()
	var before = w.history[0].duplicate(true)
	var terrain = Scenario.board(w)
	var t = w.capital_site("tuomatou")
	var saved = terrain.duplicate(true)
	var units = Behavior.starting_units(pack,terrain[t].area)
	var trial = Scenario.begin(pack,terrain,t,units,w.master).trial
	assert(not trial.totals().active and not trial.births and not trial.sites[t].energy)
	assert(not trial.body and trial.rules.stats.pop == 1 and units == 1)
	assert(not trial.sites[t].activity and not trial.sites[t].energy)
	assert(trial.totals().living == 1800 and trial.totals().units == units)
	trial.advance()
	assert(trial.sites[t].due == 4 and trial.totals().pending == 45)
	for i in 2: trial.advance()
	assert(trial.totals().inside == 0 and trial.sites[t].due == 4)
	trial.advance()
	assert(trial.sites[t].people == {terrain[t].people.find_key(255):255} and trial.totals().inside == 45)
	assert(trial.sites[t].units == units+45 and trial.sites[t].buildings)
	var replay = Scenario.begin(frozen.rules,terrain,t,units,w.master).trial
	var off = pack.duplicate(true)
	off.erase("archive")
	var neutral = Scenario.begin(off,terrain,t,units,w.master).trial
	for i in 80:
		if i >= 4: trial.advance()
		replay.advance()
		neutral.advance()
		if i >= 4:
			assert(trial.sites == replay.sites)
			assert(trial.sites == neutral.sites)
			assert(trial.totals().living + trial.totals().inside == 1800)
	assert(not trial.births and not trial.losses and neutral.archive.is_empty())
	assert(trial.sites[t].units==units+45 and trial.sites[t].buildings)
	assert(w.history[0] == before and terrain == saved)
	var drifting = _drifting_sample()
	_threshold(drifting)
	_contact(pack)
	_bodiless(pack)
	_aggregate(drifting)
	print("SPECIES BEHAVIOR PASS")
	quit()


func _site(neighbors):
	return {"area":400,"center":Vector2.ZERO,"near":neighbors,"wind":0,"terrain":"平原",
		"owner":"","people":{},"buildings":{}}


# 通用活动的密度门槛、批次合并和损毁用独立试样验证。
func _drifting_sample():
	var p = Scenario.example(1)
	p.country.traits = [Behavior.activity({"name":"流沙","entity":{"initial":0,"days":6,"motion":"wind","per_visit":2,"destroy":["settlement","facility"]}})]
	p.deposit = {"name":"沙丘","area":4,"initial_threshold":true}
	p.birth = {"min_percent":30,"cost":1000,"daily_at_full":100}
	p.erase("entity_base")
	return p


func _threshold(pack):
	var solo = Scenario.begin(pack,{"a":_site([])},"a",1,"empty").trial
	for i in 33: solo.advance()
	assert(not solo.births and solo.sites.a.units == 1 and solo.sites.a.energy == 990000)
	solo.advance()
	assert(solo.births == [{"place":"a","day":34}] and solo.deaths == 0)
	pack = pack.duplicate(true)
	pack.deposit.erase("initial_threshold")
	var board = {"a":_site([])}
	var low = Scenario.begin(pack,board,"a",29,"test").trial
	var exact = Scenario.begin(pack,board,"a",30,"test").trial
	for i in 100:
		low.advance()
		exact.advance()
		if i == 32: assert(not exact.births and exact.sites.a.energy == 990000)
		if i == 33:
			assert(exact.births.size() == 1 and exact.sites.a.units == 30)
			assert(exact.sites.a.energy == 20000 and exact.sites.a.activity == {6:1})
		if i == 39: assert(not exact.totals().active and exact.totals().present)
	assert(not low.births and not low.sites.a.energy and low.totals().present)
	assert(exact.births.size() >= 2)
	# 同一密度在两种面积上具有相同结果。把开局石堆翻倍，能量仍然从零起算。
	board.a.area *= 2
	var large = Scenario.begin(pack,board,"a",60,"test").trial
	for i in 34: large.advance()
	assert(large.births == [{"day":34,"place":"a"}] and large.sites.a.energy == 20000)
	board.a.area = 400
	var none = Scenario.begin(pack,board,"a",0,"test").trial
	none.advance()
	assert(not none.totals().present)
	var other = Scenario.begin(Scenario.example(1),board,"a",40,"test").trial
	for i in 21: other.advance()
	assert(other.births.size() == 1 and other.sites.a.units == 50 and not other.archive)
	assert(other.rules.stats.values().all(func(n): return n == 0))


func _contact(pack):
	var board = {"a":_site(["b"]),"b":_site(["a","c"]),"c":_site(["b"])}
	board.b.people = {"human":2,"elf":3}
	board.c.people = {"other":4}
	var demo = Scenario.begin(pack,board,"a",1,"test").trial
	for i in 3: demo.advance()
	assert(demo.sites.b.due == 4 and not demo.sites.c.due)
	demo.advance()
	assert(demo.sites.c.due == 7 and demo.sites.b.units == 3 and demo.sites.b.people == {"human":2})
	for i in 3: demo.advance()
	assert(demo.deaths == 7 and demo.totals().inside == 7 and demo.totals().living == 2)


func _bodiless(pack):
	assert(pack.contact.affects_bodiless)
	pack = pack.duplicate(true)
	pack.contact.erase("affects_bodiless")
	var board = {"a":_site(["b"]),"b":_site(["a"])}
	board.a.people = {"sign":12}
	board.b.people = {"sign":5,"elf":3,"human":2}
	var demo = Scenario.begin(pack,board,"a",1,"contact").trial
	demo.advance()
	assert(demo.sites.a.exposed and not demo.sites.a.due and demo.totals().pending == 3)
	for i in 3: demo.advance()
	assert(demo.sites.a.people == {"sign":12} and demo.sites.a.units == 1)
	assert(demo.sites.b.people == {"sign":5,"human":2} and demo.sites.b.units == 3)
	assert(demo.archive.size() == 1 and demo.archive[0].species == "elf" and demo.deaths == 3)
	assert(not demo.totals().pending and demo.totals().inside == 3)
	var special = pack.duplicate(true)
	special.contact.affects_bodiless = "true"
	assert(Behavior.problem(special))
	special.contact.affects_bodiless = true
	var exception = Scenario.begin(special,board,"a",1,"contact").trial
	for i in 4: exception.advance()
	assert(exception.deaths == 20 and exception.totals().living == 2)
	special.contact.immune.append("sign")
	var immune = Scenario.begin(special,board,"a",1,"contact").trial
	for i in 4: immune.advance()
	assert(immune.sites == demo.sites and immune.archive == demo.archive)


func _aggregate(pack):
	var board = {"a":_site(["c"]),"b":_site(["c"]),"c":_site(["a","b"])}
	var mixed = Scenario.begin(pack,board,"a",0,"test").trial
	mixed.sites.c.buildings = {"屋":{"layer":"settlement","name":"民居"}}
	mixed.sites.a.activity = {2:7,3:4}
	mixed.sites.b.activity = {2:3}
	mixed.advance()
	assert(mixed.losses.size()==1 and not mixed.sites.c.buildings)
	assert(mixed.sites.c.activity == {1:10,2:4} and mixed.totals().active == 14)
	assert(mixed.sites.c.units == 28 and mixed.sites.a.units == 0 and mixed.sites.b.units == 0)
	mixed.advance()
	assert(mixed.totals().active == 4)
	var passive = {"format":pack.format,"profile":pack.profile,"stats":pack.stats,
		"deposit":{"name":"遗迹","area":2}}
	passive.profile = {"name":"遗迹","description":"","traits":[]}
	passive.country = {"id":"relic","name":"遗迹","traits":[]}
	var still = Scenario.begin(passive,board,"b",120,"test").trial
	var before = still.sites.duplicate(true)
	for i in 100: still.advance()
	assert(still.sites == before and still.density(still.sites.b) == 600 and not still.births)
