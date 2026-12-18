extends SceneTree

const Presets = preload("presets.gd")
const Growth = preload("res://simulation/growth/model.gd")
const Traits = preload("res://simulation/growth/traits.gd")
const Tiles = preload("res://simulation/tiles/model.gd")
const Population = preload("res://simulation/populations/model.gd")
const Scenarios = preload("res://simulation/populations/scenarios.gd")

var checks := 0
var failures := 0
var report := {}
var sample: Dictionary
var pack: Dictionary


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/" + path))


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _init() -> void:
	sample = _read("case.json")
	pack = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/growth/skills.json"))
	_check(_read("growth/embedded.json") == pack, "workshop matches catalog")
	if "--pack" in OS.get_cmdline_user_args():
		_import_trial()
	_compare()
	_handoff()
	_species()
	_countries()
	_combinations()
	_library()
	_narrative()
	_catalog()
	_originals()
	_limits()
	if failures > 0:
		quit(1)
		return
	var file := FileAccess.open("res://report.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print("GROWTH PASS ", checks)
	quit()


func _compare() -> void:
	var original := sample.duplicate(true)
	var cases := Growth.compare(sample)
	_check(original == sample, "input snapshot")
	_check(Growth.run(sample, {}) == cases.points.invest[0], "default")
	report.compare = cases
	for mode in ["points", "activity"]:
		var base: Array = cases[mode].control
		var alt: Array = cases[mode].invest
		_check(base[0].tiles == alt[0].tiles, "unchanged in year one")
		_check(base[1].tiles.a.capacity == 8 and alt[1].tiles.a.capacity == 9, "capacity")
		_check(base[1].tiles.a.birth_slots == 0 and alt[1].tiles.a.birth_slots == 1, "slots")
		_check(base[1].tiles.b.capacity == 8 and alt[1].tiles.b.capacity == 9, "second holding")
		_check(base[1].tiles.c == alt[1].tiles.c, "other country")
		_check(alt[1].state.tiles == sample.tiles and alt[1].state.year == 2, "caller clock and balances")
		_check(alt[1].world.research == (20 if mode == "points" else 22), "industry once")
		var matched := false
		for event in alt[1].events:
			if event.kind == "growth_effect" and event.data.stat == "rule":
				var order: Dictionary = alt[0].events.filter(func(e): return e.id == event.data.source)[0]
				matched = order.tiles == ["a"] and order.data.action == "rule" and event.tiles == ["a","b"]
		_check(matched, "linked cause")
		var options := {"mode":mode, "orders":alt[0].orders, "player":"tuomatou"}
		var manual := Growth.run(sample, options)
		_check(manual.state == alt[0].state, "same AI and manual")
		_check(Growth.undo(sample, options).state == base[0].state, "undo")
		_check(Growth.run(sample, options) == manual, "replay")
		var saved: Dictionary = JSON.parse_string(JSON.stringify(manual.state))
		saved.year += 1
		_check(JSON.parse_string(JSON.stringify(Growth.run(saved, {}))) == JSON.parse_string(JSON.stringify(alt[1])), "json replay")
		print(mode, " year2 capacity ", base[1].tiles.a.capacity, " -> ", alt[1].tiles.a.capacity,
			" study total ", alt[1].world.research)


func _handoff() -> void:
	var original := sample.duplicate(true)
	var start := Growth.prepare(sample)
	_check(start.ok and start.version == 1 and start.year == 1 and start.orders.is_empty(), "port defaults")
	_check(sample == original and start.modifiers.is_empty() and start.world.research == 0, "no implicit trial")
	var shared := Tiles.economy(start.state, {"modifiers":start.modifiers})
	_check(shared.ok and shared.tiles.a.sent == 4 and shared.world.food_after == 9, "shared baseline")
	_check(not Growth.prepare(start.state).ok, "no double issue")
	var given := [{"country":"tuomatou","tile":"a","action":"rule"}]
	var picked := Growth.prepare(sample, {"orders":given})
	_check(picked.orders == given and picked.state.growth.pending.size() == 1, "explicit policy")
	var scene: Dictionary = Presets.create("ruling").state
	scene.tiles.home_tuomatou.land = {"terrain":"bay","food_capacity":2000,"yield_percent":300}
	var first := Growth.prepare(scene)
	var opts := {"modifiers":first.modifiers}
	var view := Tiles.preview(first.state, opts)
	var settled := Tiles.economy(first.state, opts)
	_check(view.ok and settled.ok and settled.world.need == 1440, "five countries net demand")
	for tid in first.tiles:
		_check(first.tiles[tid].food_need == view.tiles[tid].need and view.tiles[tid].need == settled.tiles[tid].need, "same need " + tid)
		_check(view.tiles[tid].harvest == settled.tiles[tid].harvest, "same harvest " + tid)
	_check(settled.tiles.home_tuomatou.harvest == 1192 and settled.state.tiles.home_tuomatou.land.yield_percent == 300, "production applied once")
	_check(settled.tiles.home_mingmingming.need == 0 and settled.tiles.home_mingmingming.shortage == 0, "exemption before relief")
	_check(settled.tiles.home_mingmingming.production.modifiers.has("growth/home_mingmingming/group/sign"), "traceable exemption")
	_check(settled.state.growth == first.state.growth and first.state.tiles == scene.tiles, "port isolation")
	var next: Dictionary = JSON.parse_string(JSON.stringify(settled.state))
	next.year += 1
	var second := Growth.prepare(next)
	var again := Tiles.preview(second.state, {"modifiers":second.modifiers})
	_check(again.tiles.home_tuomatou.need == 306 and again.tiles.home_tuomatou.harvest == 1192, "year two recompute")
	var mixed := {"year":1,"countries":{},"species":Scenarios.basic_species(),
		"tiles":{"free":{"near":[],"people":{"elf":1,"orc":1,"sign":1},"food":0,
			"land":{"terrain":"forest","food_capacity":20}}}}
	var free := Growth.prepare(Traits.attach(mixed,pack))
	var local := Tiles.preview(free.state, {"modifiers":free.modifiers})
	_check(free.ok and free.events.is_empty() and free.world.food_need == 2 and local.tiles.free.need == 2, "ownerless 0.6 + 1.4 + 0")
	_check(free.tiles.free.groups.elf.food_need == 1 and free.tiles.free.groups.orc.food_need == 1 and free.tiles.free.groups.sign.food_need == 0, "whole allocation")
	report.handoff = {"version":first.version,"modifiers":first.modifiers,"year_one_need":settled.world.need,
		"year_two_port_need":again.tiles.home_tuomatou.need,"shared_food_after":shared.world.food_after}
	print("growth port v1 food ", shared.world.food_after, " five-country need ", settled.world.need)


func _species() -> void:
	var scene := _read("populations/eight_world.json")
	var founded := Population.create_from_packs(scene.layout, scene.packs + [{"species":Scenarios.basic_species()}])
	var state := Traits.attach(founded.state, pack)
	state.tiles.hill.land = {"terrain":"hill","food_capacity":30}
	state.tiles.bay.land = {"terrain":"bay","food_capacity":30}
	var plain := Tiles.run(state, {})
	var skilled := Tiles.run(state, Traits.terrain_options(state))
	_check(plain.tiles.hill.harvest == 12 and skilled.tiles.hill.harvest == 13, "dwarf output")
	_check(plain.tiles.bay.harvest == 10 and skilled.tiles.bay.harvest == 11, "merfolk output")
	report.terrain = {"base":plain.world.harvest, "with_skills":skilled.world.harvest}
	print("tile harvest ", report.terrain)
	var before := Growth.run(state, {"orders":[]})
	var moved := Population.run(before.state, scene.options)
	_check(moved.ok, "population move")
	moved.state.year += 1
	var after := Growth.run(moved.state, {"orders":[]})
	_check(before.state.species == after.state.species, "fixed points")
	_check(before.world.people == 22 and before.world.food_need == 19 and after.world.food_need == 19, "no food")
	_check(before.tiles.hill.food_need == 12 and after.tiles.hill.food_need == 10, "migration ration")
	_check(before.tiles.hill.groups.newt.pairs == 2 and after.tiles.hill.groups.newt.pairs == 0, "hill ratio")
	_check(before.tiles.bay.groups.newt.pairs == 0 and after.tiles.bay.groups.newt.pairs == 2, "bay ratio")
	_check(before.tiles.hill.groups.dwarf.work_pct == 150 and before.tiles.bay.groups.merfolk.work_pct == 175, "terrain")
	_check(before.tiles.hill.study_yield == 4, "human mixed")
	var local := state.duplicate(true)
	local.tiles.hill.land.terrain = "forest"
	local.tiles.hill.people.swarm = 3
	local.tiles.bay.people = {"orc":2}
	local.tiles.bay.erase("mix")
	var changed := Growth.run(local, {})
	_check(changed.tiles.hill.capacity == 11 and changed.tiles.bay.work == 3, "forest colony pioneer")
	after.state.year += 1
	after.state.species.newt.growth_skills[1].points = 2
	_check(Growth.run(after.state, {}).error == "species_skills_changed", "locked")
	var skew := state.duplicate(true)
	skew.tiles.hill.mix.newt = {"male":3,"female":1}
	var ratio := Growth.run(skew, {"orders":[]})
	_check(ratio.tiles.hill.groups.newt.natural_per_1000 == 100 and before.tiles.hill.groups.newt.natural_per_1000 == 200, "same count different ratio")
	skew.tiles.hill.mix.newt.male = 4
	_check(Growth.run(skew, {}).error == "invalid_mix", "illegal ratio")
	report.eight = {"before":before.tiles, "after":after.tiles, "moves":moved.events}
	print("eight peoples food ", before.world.food_need, " hill ", before.tiles.hill.food_need, " -> ", after.tiles.hill.food_need)


func _countries() -> void:
	for mode in ["single","ruling"]:
		var founded := Presets.create(mode)
		_check(founded.ok, "five founding " + mode)
		var draft: Dictionary = founded.state
		for cid in draft.countries:
			for stat in pack.initial_stats[cid]:
				_check(draft.countries[cid][stat] == pack.initial_stats[cid][stat], "initial " + cid + "." + stat)
			_check(draft.countries[cid].growth_skills.size() == pack.countries[cid].size(), "country skills " + cid)
		for sid in draft.species:
			_check(draft.species[sid].growth_skills.size() == pack.species[sid].size(), "species skills " + sid)
		var first := Growth.run(draft, {})
		var activity := Growth.run(draft, {"mode":"activity"})
		_check(activity.ok and activity.tiles == first.tiles, "same initial skills")
		_check(activity.reports.tuomatou.account.xp.tech == 3 and activity.reports.leviathan.account.xp.tech == 2, "population scale")
		for cid in draft.countries:
			_check(first.state.countries[cid].ap == draft.countries[cid].ap, "fixed action points")
		var places: Dictionary = first.tiles
		_check(first.world.people == 1800 and first.world.food_need == (1400 if mode == "single" else 1440), "five nations")
		_check(places.home_tuomatou.study_yield == 9 and places.home_leviathan.study_yield == 7, "different ports")
		_check(places.home_mingmingming.food_need == 0 and places.home_mingmingming.study_yield == 7, "concept")
		_check(places.home_niciyuan.national.rite.active, "populated")
		_check(places.home_niciyuan.groups.newt.unknown == (300 if mode == "single" else 200), "missing group data")
		_check(places.home_chong.capacity == 1400, "base swarm")
		var orders := [{"country":"chong", "tile":"home_chong", "action":"housing"}]
		var funded := Growth.run(draft, {"orders":orders})
		var next: Dictionary = funded.state.duplicate(true)
		next.year += 1
		next.tiles.home_tuomatou.owner = "leviathan"
		var linked := Growth.run(next, {})
		_check(linked.tiles.home_chong.capacity == 1600, "tower growth")
		_check(linked.tiles.home_leviathan.capacity == 1000, "links")
		_check(linked.tiles.home_tuomatou.study_yield == 7, "national ownership")
		_check(linked.tiles.home_mingmingming.study_yield == 6, "alternate year")
		_check(first.state.countries.tuomatou.pen == draft.countries.tuomatou.pen, "pen")
		report[mode] = places
		print(mode, " five nations ", first.world.people, " food ", first.world.food_need,
			" rite ", places.home_niciyuan.national.rite.active)
	var custom := sample.duplicate(true)
	custom.species.group_b.growth_skill = {"name":"雾生","effect":"no_food","points":1}
	custom.countries.leviathan.growth_skills = [{"id":"exchange","name":"共学会","when":"mixed","stat":"culture","per_rank":{"study_yield":1}}]
	var trial := Growth.run(custom, {})
	_check(trial.world.food_need == 11 and trial.tiles.c.study_yield == 7, "custom package")


func _limits() -> void:
	var order := {"country":"tuomatou", "tile":"a", "action":"rule"}
	for mode in ["points", "activity"]:
		for player in ["tuomatou","leviathan"]:
			var options := {"mode":mode, "player":player, "orders":[order, order, order]}
			var rejected := Growth.run(sample, options)
			_check(not rejected.ok and rejected.state == sample and rejected.events.is_empty(), "no overspend")
			options.orders = [{"country":"tuomatou", "tile":"a", "action":"ap"}]
			_check(not Growth.run(sample, options).ok, "no AP")
			options.orders[0].action = "species"
			_check(not Growth.run(sample, options).ok, "no mutable species")
			options.orders[0].action = "culture"
			options.orders[0].tile = "c"
			_check(not Growth.run(sample, options).ok, "foreign site")
		var snapshot := sample.duplicate(true)
		for year in range(1, 16):
			snapshot.year = year
			var step := Growth.run(snapshot, {"mode":mode})
			_check(step.ok and step.state.countries.tuomatou.ap == 2 and step.state.countries.leviathan.ap == 3, "fixed AP")
			_check(not Growth.run(step.state, {}).ok, "duplicate year")
			snapshot = step.state
		_check(snapshot.countries.tuomatou.tech == (4 if mode == "points" else 10), "tech limit")
		_check(snapshot.growth.accounts.tuomatou.points == (3 if mode == "points" else 0), "bank")
		var full := sample.duplicate(true)
		full.countries.tuomatou.rule = 10
		_check(Growth.run(full, {"mode":mode, "orders":[order]}).error == "at_limit", "reject cap")
		var idle := Growth.run(sample, {"mode":mode, "orders":[]})
		_check(idle.world.research == 0 and idle.state.growth.pending.is_empty(), "no passive")
		idle.state.year += 1
		_check(not Growth.run(idle.state, {"mode":"activity" if mode == "points" else "points"}).ok, "mode locked")
	var duplicate := {"country":"tuomatou", "tile":"a", "action":"study"}
	_check(Growth.run(sample, {"orders":[duplicate,duplicate]}).error == "repeated_job", "study twice")
	var full_plan := Growth.run(sample, {"mode":"activity",
		"orders":[duplicate,order,{"country":"tuomatou", "tile":"a", "action":"housing"}]})
	_check(full_plan.error == "no_work", "work budget")
	var tech := {"country":"tuomatou","tile":"a","action":"tech"}
	_check(Growth.run(sample, {"mode":"activity","orders":[tech]}).error == "study_required", "no free tech")
	var funded := Growth.run(sample, {"orders":[tech,duplicate]})
	_check(funded.world.research == 5, "study before upgrade")
	funded.state.year += 1
	_check(Growth.run(funded.state, {"orders":[duplicate]}).world.research == 11, "next study")
	var banked := Growth.run(sample, {"orders":[]})
	banked.state.year += 1
	banked.state.countries.tuomatou.rule = 9
	_check(Growth.run(banked.state, {"orders":[order,order]}).error == "at_limit", "pending cap")
	var small := sample.duplicate(true)
	small.tiles.a.people = {"group_a":3}
	var a := Growth.run(small, {"mode":"activity", "orders":[order]})
	_check(a.state.growth.pending.is_empty() and a.reports.tuomatou.account.xp.rule == 3, "partial")
	a.state.year += 1
	var b := Growth.run(a.state, {"orders":[order]})
	_check(b.state.growth.pending.size() == 1 and b.reports.tuomatou.account.xp.rule == 0, "carry")
	var reverse := sample.duplicate(true)
	reverse.tiles = {"c":sample.tiles.c,"b":sample.tiles.b,"a":sample.tiles.a}
	_check(Growth.run(sample, {}) == Growth.run(reverse, {}), "order invariant")
	var dead := sample.duplicate(true)
	dead.countries.tuomatou.fallen_year = 1
	dead.tiles.a.owner = null
	dead.tiles.b.owner = ""
	_check(Growth.run(dead, {}).reports.tuomatou.account.points == 0, "fallen")


func _combinations() -> void:
	var state: Dictionary = Presets.create("ruling").state
	var tiles: Dictionary = state.tiles
	tiles.home_tuomatou.land = {"terrain":"bay","food_capacity":2000,"yield_percent":300}
	tiles.home_leviathan.land = {"terrain":"bay","food_capacity":2000}
	tiles.home_mingmingming.land = {"terrain":"ridge","food_capacity":2000}
	var first := Growth.run(state, {})
	var t: Dictionary = first.tiles.home_tuomatou
	_check(t.national.size() == 8 and t.capacity == 1300 and t.study_yield == 11 and t.production_pct == 125, "port combination")
	_check(t.national.scarcity.delta.production_pct == 15 and t.national.dock.rank == 1, "source breakdown")
	var production := Traits.harvest_trial(first, Tiles)
	_check(production.harvest.home_tuomatou == 1192 and production.harvest.home_mingmingming == 300, "national production")
	_check(production == Traits.harvest_trial(first, Tiles) and tiles.home_tuomatou.land.yield_percent == 300, "no compounding")
	var l: Dictionary = first.tiles.home_leviathan
	_check(l.study_yield == 11 and l.production_pct == 110 and l.natural_per_1000 == 15000, "federation tradeoff")
	var c: Dictionary = first.tiles.home_chong
	_check(c.work == 4 and c.retreat_reduction_pct == 15 and not c.national.outpost.active, "command and assembly")
	var m: Dictionary = first.tiles.home_mingmingming
	_check(m.capacity == 900 and m.production_pct == 75 and not m.national.consensus.active, "cycle")
	var n: Dictionary = first.tiles.home_niciyuan
	_check(n.study_yield == 4 and n.production_pct == 85 and n.retreat_reduction_pct == 50, "mixed population")
	var next: Dictionary = first.state.duplicate(true)
	next.year += 1
	next.tiles.home_chong.people.swarm = 200
	next.tiles.home_niciyuan.people = {"newt":300}
	var second := Growth.run(next, {})
	_check(second.tiles.home_chong.study_yield == 1 and second.tiles.home_chong.work == 2, "dispersal")
	_check(second.tiles.home_niciyuan.production_pct == 100 and second.tiles.home_niciyuan.study_yield == 4, "single species")
	_check(second.tiles.home_mingmingming.retreat_reduction_pct == 20, "even year")
	var replay := Growth.run(JSON.parse_string(JSON.stringify(next)), {})
	_check(JSON.parse_string(JSON.stringify(replay)) == JSON.parse_string(JSON.stringify(second)), "combination replay")
	var rev := state.duplicate(true)
	for nation in rev.countries.values():
		nation.growth_skills.reverse()
	var reversed := Growth.run(rev, {})
	_check(reversed.tiles == first.tiles and reversed.events == first.events, "stable stacking")
	var legacy := sample.duplicate(true)
	legacy.countries.tuomatou.growth_skill = {"name":"诸港译馆", "stat":"culture", "effect":"mixed_study"}
	var old := Growth.run(Traits.attach(legacy, pack), {})
	_check(old.tiles.a.study_yield == 6 and old.tiles.a.national.size() == 1, "legacy single slot")
	var custom := sample.duplicate(true)
	var skills := [
		{"id":"library","name":"藏书","when":"always","base":{"study_yield":5}},
		{"id":"market","name":"集市","when":"mixed","base":{"study_yield":4}},
		{"id":"toll","name":"税负","when":"always","base":{"study_yield":-1}}]
	custom.countries.tuomatou.growth_skills = skills
	var stacked := Growth.run(custom, {})
	_check(stacked.tiles.a.national_totals.study_yield == {"before":5,"raw":13,"after":11}, "sum then cap")
	_check(stacked.reports.tuomatou.account.research == 11, "paid activity once")
	skills.append(skills[0])
	var invalid := Growth.run(custom, {})
	_check(not invalid.ok and invalid.state == custom and invalid.events.is_empty(), "duplicate rejection")
	skills.pop_back()
	skills[0].base.ap = 1
	_check(not Growth.run(custom, {}).ok, "no AP from trait")
	skills.clear()
	_check(Growth.run(Traits.attach(custom,pack), {}).tiles.a.national.is_empty(), "explicit empty list")
	var upgrade := Growth.run(state, {"orders":[{"country":"tuomatou","tile":"home_tuomatou","action":"tech"}]})
	var future: Dictionary = upgrade.state.duplicate(true)
	future.year += 1
	var after := Growth.run(future, {})
	_check(upgrade.tiles.home_tuomatou.production_pct == 125 and after.tiles.home_tuomatou.production_pct == 135, "technology next year")
	future.countries.tuomatou.tech = 9
	future.growth.pending.clear()
	_check(Growth.run(future, {}).tiles.home_tuomatou.production_pct == 135, "scarcity cap")
	report.combinations = {"first":first.tiles, "second":second.tiles, "harvest":production.harvest}
	print("national skills port ", t.study_yield, " / ", t.capacity, " / ", t.production_pct, "%")


func _library() -> void:
	var scene := sample.duplicate(true)
	scene.species = Scenarios.basic_species()
	scene.tiles.a.people = {"human":6, "orc":2}
	scene.tiles.b.people = {"human":3, "orc":3}
	scene.tiles.c.people = {"human":2, "orc":4}
	scene.tiles.a.land = {"terrain":"plain","food_capacity":20}
	scene.tiles.b.land = {"terrain":"bay","food_capacity":20}
	scene.tiles.c.land = {"terrain":"bay","food_capacity":20}
	scene.countries.tuomatou.housing = 1
	scene.countries.leviathan.housing = 4
	var world := Traits.attach(scene, pack)
	var first := Growth.run(world, {})
	var a: Dictionary = first.tiles.a.groups
	_check(a.human.work_pct == 125 and a.orc.work_pct == 125, "shared species skill")
	_check(a.human.skills.learning.active and not a.orc.skills.camp.active, "distinct special skills")
	_check(a.human.skills.farming.skill.scope == "common" and a.orc.skills.camp.skill.scope == "common", "species evidence")
	_check(first.tiles.b.national.dock.delta.capacity == 1 and first.tiles.c.national.dock.delta.capacity == 2, "shared national growth")
	_check(first.tiles.b.national.has("translation") and not first.tiles.c.national.has("translation"), "distinct country skill")
	_check(Traits.available(pack,"species","custom").size() == 88, "custom species pool")
	var national_pool = Traits.available(pack,"countries","custom")
	_check(national_pool.size() == 65 and ["landless","entity_narrative","objective_record","port_voice"].all(func(id): return id in national_pool), "custom country pool")
	_check("concept" in Traits.available(pack,"species","elf") and "grudge_book" not in Traits.available(pack,"species","elf"), "species selection")
	_check("chart" in Traits.available(pack,"countries","leviathan") and "chart" not in Traits.available(pack,"countries","tuomatou"), "country selection")
	var branch: Dictionary = first.state.duplicate(true)
	branch.year += 1
	branch.species.human.growth_skills.reverse()
	_check(Growth.run(branch, {}).ok, "reorder fixed skills")
	branch.species.human.growth_skills[1].points = 2
	_check(Growth.run(branch, {}).error == "species_skills_changed", "lock common skill")
	var cross := pack.duplicate(true)
	cross.species.human.append("concept")
	_check(Growth.run(Traits.attach(scene, cross), {}).tiles.a.food_need == 3, "shared no-food trait")
	cross.species.human.append("grudge_book")
	_check(not Growth.run(Traits.attach(scene, cross), {}).ok, "reject foreign species special")
	cross.catalog.species.grudge_book.owners.append("human")
	_check(Growth.run(Traits.attach(scene, cross), {}).ok, "multi-owner special")
	_check(first.tiles.a.food_need == 9, "template edit isolated")
	cross.countries.leviathan.append("translation")
	_check(Growth.run(Traits.attach(scene, cross), {}).error == "invalid_country_owner", "reject foreign national special")
	for ref in ["farming","dock","undefined"]:
		var invalid := pack.duplicate(true)
		invalid.species.human.append(ref)
		var refused := Growth.run(Traits.attach(scene, invalid), {})
		_check(not refused.ok and refused.events.is_empty(), "duplicate or invalid skill " + ref)
	var trial := pack.duplicate(true)
	trial.species.dwarf.append("trail")
	trial.catalog.species.trail.points = 3
	scene.tiles.a.people = {"dwarf":8}
	scene.tiles.a.land.terrain = "ridge"
	var combined := Growth.run(Traits.attach(scene,trial), {})
	_check(combined.tiles.a.groups.dwarf.work_pct == 200 and Traits.terrain_options(combined.state).work_by_terrain.ridge.dwarf == 200, "terrain cap")
	var legacy := sample.duplicate(true)
	legacy.species.group_a.growth_skill = {"name":"旧制","effect":"mixed_study","points":1}
	var old := Growth.run(legacy, {})
	old.state.year += 1
	_check(Growth.run(old.state, {}).tiles.a.study_yield == 6, "legacy species")
	report.library = first.tiles
	print("shared farming ", a.human.work_pct, " / ", a.orc.work_pct, " dock ", first.tiles.b.national.dock.rank, " / ", first.tiles.c.national.dock.rank)


func _metrics(row: Dictionary, sid: String) -> Array:
	return [row.capacity, row.food_need, row.natural_per_1000, row.work, row.study_yield,
		row.retreat_reduction_pct, row.production_pct, row.groups[sid].work_pct]


func _narrative() -> void:
	var scene := sample.duplicate(true)
	scene.species = Scenarios.basic_species()
	for tile in scene.tiles.values():
		tile.people = {"dwarf":6, "human":2}
	var plain := pack.duplicate(true)
	var count := 0
	for table in ["species","countries"]:
		for key in pack.catalog[table]:
			var entry: Dictionary = pack.catalog[table][key]
			if Traits.nature(entry) == "叙事":
				count += 1
				_check(Growth.Narrative.valid(entry), "narrative definition " + key)
				for selection in plain[table].values():
					selection.erase(key)
	_check(count == 24, "narrative coverage")
	var opts := {"facts":[{"id":"loss-1","year":1,"kind":"loss","from":"a","species":"dwarf","count":1}]}
	var world := Traits.attach(scene,pack)
	var active := Growth.run(world, opts)
	var base := Growth.run(Traits.attach(scene,plain), opts)
	_check(active.ok and base.ok, "narrative runs")
	for field in ["tiles","world","events","reports","jobs","orders","work_left"]:
		_check(active[field] == base[field], "narrative inert " + field)
	_check(active.state.growth.accounts == base.state.growth.accounts, "no narrative income")
	var notes := Growth.Narrative.lookup(world,"tuomatou","dwarf","loss")
	_check(notes.size() == 1 and notes[0].skill.id == "grudge_book" and notes[0].skill.points == 0, "dwarf grudge")
	_check(Growth.Narrative.lookup(world,"leviathan","dwarf","loss") == notes, "species across nations")
	_check(Growth.Narrative.lookup(world,"tuomatou","","loss").is_empty(), "no inferred ethnicity")
	_check(Growth.Narrative.lookup(world,"tuomatou","dwarf","trade")[0].skill.id == "ledger_notes", "country only")
	notes[0].skill.hint = "changed"
	_check(Growth.Narrative.lookup(world,"tuomatou","dwarf","loss") != notes, "detached result")
	for table in ["species","countries"]:
		var invalid := world.duplicate(true)
		var who := "dwarf" if table == "species" else "tuomatou"
		invalid[table][who].growth_skills.back().base = {"work":3}
		_check(not Growth.run(invalid,{}).ok, "no hidden modifiers " + table)


# 为每个词条搭建满足其条件的地块。唯一变量是给目标装上这一条技能。
func _catalog() -> void:
	var verified := 0
	for table in ["species","countries"]:
		for key in pack.catalog[table]:
			var item: Dictionary = pack.catalog[table][key]
			if item.get("effect") == "bodiless":
				_check(preload("res://simulation/populations/founding_population.gd")._bodiless({"traits":[key]}),"bodiless definition")
				continue
			if item.get("effect") == "landless":
				_check(table == "countries" and Traits.National.valid({"growth_skills":Traits._resolve(pack,table,[key])}) and Traits.nature(item) == "规则改写","landless definition")
				continue
			if item.get("effect") == "entity":
				_check(table == "countries" and Traits.Entity.valid(item) and Traits.nature(item) == "实体特性","entity definition " + key)
				continue
			if item.has("hook") or item.get("effect") == "narrative":
				continue
			var owner: String = item.get("owners",["free"])[0]
			var sid := owner if table == "species" else "resident"
			var cid := owner if table == "countries" else "polity"
			var cond = item.get("when","always")
			var mixed: bool = cond in ["mixed","few"] or item.get("effect") == "mixed_study"
			var n := 2 if cond == "sparse" or item.get("effect") == "pioneer" else 8
			var tile := {"owner":cid, "near":["b"], "people":{sid:n}, "food":20 if cond == "stocked" else 0,
				"land":{"terrain":item.get("terrain",["plain"])[0]}, "land_state":{"soil":70,"road":1},
				"mix":{sid:{"male":n-1,"female":1}}}
			if mixed:
				tile.people.guest = n + 1
			var other: String = "abroad" if cond in ["isolated","border"] else cid
			var neighbor := {"owner":other, "near":["a"], "people":{} if cond == "far_kin" else {sid:2}}
			var state := {"year":2 if cond == "even" else 1, "tiles":{"a":tile,"b":neighbor},
				"species":{sid:{"name":"本族"},"guest":{"name":"客族"}},
				"countries":{cid:{"ap":3,"rule":4,"tech":4,"housing":4,"culture":4},"abroad":{"ap":2}}}
			var plan := {"catalog":pack.catalog,table:{owner:[key]}}
			var baseline := Growth.run(state, {"orders":[]})
			var case_result := Growth.run(Traits.attach(state,plan), {"orders":[]})
			var changed: bool = case_result.ok and baseline.ok and _metrics(case_result.tiles.a,sid) != _metrics(baseline.tiles.a,sid)
			_check(changed, "no measurable effect " + table + "." + key)
			verified += int(changed)
			if case_result.ok:
				_check(case_result.state.countries[cid].ap == 3 and case_result.state.tiles == state.tiles, "unchanged balances " + key)
	_check(verified == 145, "catalog coverage")
	for table in ["species","countries"]:
		var bad := {"catalog":pack.catalog}
		if table == "species":
			bad.species = {"group_a":["appetite","thrift"]}
		else:
			bad.countries = {"tuomatou":["open","closed"]}
		var refusal := Growth.run(Traits.attach(sample,bad), {})
		_check(not refusal.ok and refusal.events.is_empty(), "exclusive " + table)
	report.verified = verified
	print("catalog effects ",verified)


func _import_trial() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/growth/trial.json"))
	if not data is Dictionary or not data.get("species") is Dictionary or not data.get("countries") is Dictionary or not data.get("catalog") is Dictionary:
		_check(false, "expected a workshop export")
		return
	var scene := {"year":1, "countries":{}, "species":{}, "tiles":{}}
	var people := {}
	for sid in data.species:
		scene.species[sid] = {"name":sid}
		people[sid] = 4
	if people.is_empty():
		scene.species.resident = {"name":"试验居民"}
		people.resident = 4
	var cids: Array = data.countries.keys()
	if cids.is_empty():
		cids.append("trial")
	for cid in cids:
		scene.countries[cid] = {"name":cid,"ap":2}
		if not data.get("initial_stats", {}).has(cid):
			scene.countries[cid].merge({"culture":3,"housing":3,"tech":3,"rule":3})
		scene.tiles[cid] = {"owner":cid, "near":[], "people":people.duplicate(), "food":4, "land":{"terrain":"plain","food_capacity":30}}
	var imported := Growth.run(Traits.attach(scene,data), {})
	_check(imported.ok, "workshop import " + imported.get("error",""))
	report.workshop = imported
	print("workshop trial ", imported.world if imported.ok else imported.error)


func _originals() -> void:
	var start: Dictionary = Presets.create("single").state
	start.tiles.home_leviathan.land = {"terrain":"bay"}
	var facts := [
		{"id":"route-1","year":1,"kind":"trade","from":"home_leviathan","to":"home_niciyuan"},
		{"id":"route-2","year":1,"kind":"trade","from":"home_niciyuan","to":"home_chong"},
		{"id":"exchange-1","year":1,"kind":"shock","from":"home_niciyuan","to":"home_tuomatou"},
		{"id":"exchange-2","year":1,"kind":"shock","from":"home_chong","to":"home_tuomatou"},
		{"id":"growth-1","year":1,"kind":"birth","from":"home_niciyuan","species":"newt","count":10},
		{"id":"loss-1","year":1,"kind":"loss","from":"home_mingmingming","species":"sign","count":12},
		{"id":"tower-1","year":1,"kind":"tower_fall","from":"home_chong","species":"swarm"}]
	var opts := {"mode":"activity","facts":facts}
	var first := Growth.run(start,opts)
	_check(first.ok and first.state.tiles == start.tiles, "original facts read only")
	_check(first == Growth.run(start,opts), "repeatable facts")
	_check(first.reports.mingmingming.account.xp.tech == 5, "rapid learning with work")
	var records := {}
	for event in first.events:
		if event.kind == "growth_fact":
			records[event.data.fact.id] = event.data
			for cid in event.countries:
				_check(event.id in first.reports[cid].events, "shared event id")
	var route: Dictionary = records["route-1"]
	_check(route.effects.kraken.speed_delta == 1 and first.state.countries.leviathan.ap == start.countries.leviathan.ap, "water route")
	_check(route.gain_percent.leviathan == 110 and route.gain_percent.niciyuan == 100, "partner gets proceeds")
	_check(route.immune.newt.ignored == (route.immune.newt.roll <= 20), "ignore roll")
	var other: Dictionary = records["route-2"]
	_check(other.outward_culture == 6, "outward rounding")
	var chaos: Dictionary = other.trade_effects[1]
	_check(chaos.recipient == ("niciyuan" if chaos.roll <= 60 else "chong"), "chaos beneficiary")
	_check(other.gain_percent.chong + other.gain_percent.niciyuan == 230, "two separate modifiers")
	_check(records["exchange-1"].resistance_milli == 3000 and records["exchange-2"].resistance_milli == 3250, "heritage after contact")
	var repeated := []
	for i in 12:
		repeated.append({"id":"shock-%d"%i, "kind":"shock", "year":1, "from":"home_chong", "to":"home_tuomatou"})
	var capped := Growth.run(start,{"facts":repeated})
	_check(capped.reports.tuomatou.account.heritage_milli == 2000, "heritage ceiling")
	var birth: Dictionary = records["growth-1"].effects.abandon
	_check(birth.accepted == (0 if birth.roll <= 30 else 10), "birth check")
	_check(records["loss-1"].effects.recover.recoverable == 3, "recovery potential")
	_check(records["tower-1"].effects.succession.successor == "home_chong", "new tower")
	var again := Growth.run(start,{"facts":[facts[0],facts[0]]})
	_check(not again.ok and again.events.is_empty() and again.state == start, "no double trade")
	var next: Dictionary = JSON.parse_string(JSON.stringify(first.state))
	next.year = 2
	next.tiles.home_leviathan.land.terrain = "plain"
	var year2 := Growth.run(next, {"facts":[{"id":"scout","year":2,"kind":"explore","from":"home_leviathan"}]})
	_check(year2.events.any(func(e): return e.kind == "growth_fact" and e.data.effects.kraken.speed_delta == -1), "land route")
	_check(year2.tiles.home_tuomatou.food_need == 306, "second year demand")
	var meals := 0
	for group in year2.tiles.home_tuomatou.groups.values():
		meals += int(group.food_need)
	_check(meals == 306, "single rounding for port")
	_check(year2.reports.tuomatou.account.heritage_milli == 500, "save contact resistance")
	var port: Dictionary = start.countries.tuomatou
	port.growth_skills = port.growth_skills.filter(func(s): return s.id != "scarcity")
	var stock: Dictionary = pack.catalog.countries.scarcity_text.duplicate(true)
	stock.id = "scarcity_text"
	port.growth_skills.append(stock)
	start.tiles.home_tuomatou.food = 101
	var original := Growth.run(start, {})
	_check(original.tiles.home_tuomatou.national.scarcity_text.delta.starting_food == 60 and original.tiles.home_tuomatou.production_pct == 120, "original scarcity")
	var world: Dictionary = start.duplicate(true)
	var receipt := {}
	for year in range(1,23):
		world.year = year
		var action := "rule" if year <= 7 else "tech"
		var orders := [{"country":"tuomatou","tile":"home_tuomatou","action":action}] if year <= 10 else []
		var current := Growth.run(world, {"orders":orders})
		if year == 10:
			receipt = current.reports.tuomatou.account
		if year == 22:
			_check(current.tiles.home_tuomatou.food_need == 390, "demand cap")
		world = current.state
	_check(receipt.issued == 10 and receipt.innovation == 1 and receipt.points == 1, "ten base grants")
	_check(world.growth.accounts.tuomatou.innovation == 1, "no bonus feedback")
	report.originals = {"contacts":records, "innovation":receipt, "stock":original.tiles.home_tuomatou.national.scarcity_text}
	print("original skills 13 | heritage ",year2.reports.tuomatou.account.heritage_milli," | demand ",year2.tiles.home_tuomatou.food_need)
