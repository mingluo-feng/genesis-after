extends SceneTree

const Lab = preload("res://simulation/evolution/district.gd")
const Rules = Lab.Rules
const Population = Lab.Population
const Traits = preload("res://simulation/growth/traits.gd")
const BASE = "res://labs/civilization/"
var state = JSON.parse_string(FileAccess.get_file_as_string(BASE+"case.json"))
var pack = JSON.parse_string(FileAccess.get_file_as_string(BASE+"evolution/example.json"))


func _initialize():
	var before = state.duplicate(true)
	var original = pack.duplicate(true)
	var plan = Lab.prepare(state,pack)
	assert(plan.ok,str(plan))
	assert(_economy(plan))
	assert(_borders(plan))
	assert(_validation(plan))
	assert(_periods())
	assert(_combined())
	assert(_existing_skills())
	assert(state == before and pack == original)
	print("EVOLUTION PASS")
	quit()


func _economy(plan):
	var view = Lab.economy(state,plan,true)
	assert(view.ok,str(view.get("error","")))
	var result = Lab.economy(state,plan)
	assert(result.ok and result.requests == view.requests and result.requests.size() == 6)
	for tid in state.tiles:
		var row = result.tiles[tid]
		assert(row.harvest == view.tiles[tid].harvest and row.need == view.tiles[tid].need)
		assert(result.state.tiles[tid].people == state.tiles[tid].people)
	assert(result.tiles.a.harvest == 21 and result.tiles.a.need == 5)
	assert(result.tiles.b.need == 5 and result.tiles.c.need == 5)
	assert(result.state.tiles.a.harvest == 14 and result.world.pop_before == 20)
	var fresh = JSON.parse_string(JSON.stringify(pack))
	fresh.bindings.reverse()
	var second = Lab.economy(state,Lab.prepare(state,fresh))
	assert(second.requests == result.requests and second.state == result.state and second.events == result.events)
	var disabled = pack.duplicate(true)
	disabled.groups["国策"] = false
	var less = Lab.economy(state,Lab.prepare(state,disabled))
	assert(less.tiles.a.harvest == 17 and less.tiles.a.need == 5)
	for group in disabled.groups: disabled.groups[group] = false
	var plain = Lab.economy(state,Lab.prepare(state,disabled))
	var baseline = Lab.Tiles.economy(state,{})
	assert(not plain.requests and plain.state == baseline.state and plain.events == baseline.events)
	# 篡改返回的预览不影响原方案与下一次运行。
	view.requests[0].host.clear()
	view.tiles.a.people.clear()
	assert(Lab.economy(state,plan,true).requests == result.requests)
	print("a | baseline %d/%d | mixed %d/%d | policy off %d/%d (harvest/need)" % [
		plain.tiles.a.harvest,plain.tiles.a.need,result.tiles.a.harvest,result.tiles.a.need,
		less.tiles.a.harvest,less.tiles.a.need])
	return true


func _borders(plan):
	var old = {"kind":"ownership","tile":"a","from":"tuomatou","to":"leviathan"}
	var change = Population.run(state,{"changes":[old]})
	assert(change.ok and change.state.tiles.a.people == state.tiles.a.people)
	var result = Lab.economy(change.state,plan)
	assert(result.tiles.a.harvest == 17 and result.tiles.a.need == 5)
	old.to = ""
	var free = Population.run(state,{"changes":[old]})
	assert(free.ok and Lab.economy(free.state,plan).tiles.a.harvest == 17)
	var order = {"from":"b","to":"c","species":"group_a","count":2}
	var refused = Lab.move(state,plan,order)
	assert(not refused.ok and refused.requests.size() == 1 and refused.state == state and not refused.events)
	order.count = 1
	var moved = Lab.move(state,plan,order)
	assert(moved.ok and Population.census(moved.state).world.total == 20)
	assert(moved.state.tiles.b.people.group_a == 2 and moved.state.tiles.c.people.group_a == 3)
	order.count = 3
	var open = pack.duplicate(true)
	open.groups["准入"] = false
	var open_plan = Lab.prepare(state,open)
	moved = Lab.move(state,open_plan,order)
	assert(moved.ok)
	var after = Lab.economy(moved.state,open_plan)
	assert(after.tiles.b.need == 3 and after.tiles.c.need == 7)
	assert(after.requests.all(func(r): return r.target[0] != "b"))
	print("a | owner changed %d/%d | move 2 denied, 1 accepted | b,c after all move: %d,%d need" % [
		result.tiles.a.harvest,result.tiles.a.need,after.tiles.b.need,after.tiles.c.need])
	return true


func _validation(plan):
	var bad = pack.duplicate(true)
	bad.bindings.append(bad.bindings[0])
	assert(not Lab.prepare(state,bad).ok)
	bad = pack.duplicate(true)
	bad.traits["另一国策"] = bad.traits["协作农庄"].duplicate(true)
	bad.bindings.append({"kind":"country","id":"tuomatou","trait_id":"另一国策"})
	assert(not Lab.prepare(state,bad).ok)
	bad = pack.duplicate(true)
	bad.bindings[0].id = "nobody"
	assert(not Lab.prepare(state,bad).ok)
	bad = pack.duplicate(true)
	var rule = bad.traits["沃土"].rules["增产"]
	rule.port = "deny_entry"
	assert(not Lab.prepare(state,bad).ok)
	rule.port = "yield_percent"
	rule.amount = "B.本族"
	assert(not Lab.prepare(state,bad).ok)
	for formula in ["1 / 0","0.5","101"]:
		rule.amount = formula
		var invalid = Lab.economy(state,Lab.prepare(state,bad))
		assert(not invalid.ok and invalid.state == state and not invalid.requests and not invalid.events)
	rule.amount = "B.人口"
	var row = {"host":["tile","a"],"port":"yield_percent","target":["a"]}
	var fresh = Lab.prepare(state,bad)
	assert(not Rules.collect(fresh,1,[row]).ok)
	row.B = {"人口":0}
	assert(Rules.collect(fresh,1,[row]).requests[0].requested == 0)
	assert(not Rules.collect(fresh,1,[row,row]).ok)
	assert(Lab.economy(state,plan,true).tiles.a.harvest == 21)
	return true


func _periods():
	var draft = pack.duplicate(true)
	var rule = draft.traits["沃土"].rules["增产"]
	rule.unit = "月"
	rule.every = 3
	assert(not Lab.prepare(state,draft).ok)
	var plan = Rules.prepare(draft,Lab.PORTS,{"tile":state.tiles,"country":state.countries,"species":state.species},"月")
	assert(plan.ok)
	assert(not Lab.economy(state,plan).ok)
	var row = {"host":["tile","a"],"port":"yield_percent","target":["a"]}
	assert(not Rules.collect(plan,2,[row]).requests)
	assert(Rules.collect(plan,3,[row]).requests[0].time["月份"] == 3)
	return true


# 同一国家特性可在经济与迁移两个阶段发请求，关闭同一群会同时关闭两项。
func _combined():
	var draft = pack.duplicate(true)
	var item = draft.traits["限额迁入"]
	item.rules["隔年增产"] = {"port":"yield_percent","amount":"B.人口 * 5","every":2}
	var plan = Lab.prepare(state,draft)
	var next = state.duplicate(true)
	next.year = 2
	var order = {"from":"b","to":"c","species":"group_a","count":2}
	assert(Lab.economy(state,plan,true).tiles.c.harvest == 6)
	draft.groups["准入"] = false
	var disabled = Lab.prepare(next,draft)
	assert(Lab.economy(next,plan,true).tiles.c.harvest == 7 and not Lab.move(next,plan,order).ok)
	assert(Lab.economy(next,disabled,true).tiles.c.harvest == 6 and Lab.move(next,disabled,order).ok)
	return true


# 对照固定收成下的两个经济字段。港口百业另有劳力收益，此处没有农业用工。
func _existing_skills():
	var skills = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/growth/skills.json"))
	skills.species = {"group_a":["thrift"],"group_b":[]}
	skills.countries = {"tuomatou":["port"],"leviathan":[]}
	var sample = Traits.attach(state,skills)
	for country in sample.countries.values(): country.housing = 0
	assert(Traits.valid_species(sample.species.group_a,"group_a"))
	assert(Traits.National.valid(sample.countries.tuomatou))
	var equivalent = {"format":Rules.FORMAT,"groups":{"经济":true},"traits":{
		"thrift":{"kind":"species","group":"经济","rules":{"口粮":{"port":"need_percent","amount":"-25"}}},
		"port":{"kind":"country","group":"经济","rules":{"产出":{"port":"yield_percent","when":"B.族数 - 1","amount":"10"}}}
	},"bindings":[{"kind":"species","id":"group_a","trait_id":"thrift"},
		{"kind":"country","id":"tuomatou","trait_id":"port"}]}
	var plan = Lab.prepare(sample,equivalent)
	var change = {"kind":"ownership","tile":"a","from":"tuomatou","to":"leviathan"}
	var move = {"from":"b","to":"c","species":"group_a","count":3}
	var changed = Population.run(sample,{"changes":[change]})
	var moved = Population.run(sample,{"moves":[move]})
	assert(changed.ok and moved.ok)
	for snapshot in [sample,changed.state,moved.state]:
		var growth = {"tiles":{},"state":snapshot}
		for tid in snapshot.tiles: growth.tiles[tid] = Traits.project(snapshot,tid)
		var prior = Lab.Tiles.economy(snapshot,{"modifiers":Traits.modifiers(growth)})
		var candidate = Lab.economy(snapshot,plan)
		assert(prior.ok and candidate.ok and prior.state == candidate.state)
		for tid in snapshot.tiles:
			var a = prior.tiles[tid]
			var b = candidate.tiles[tid]
			assert(a.need == b.need and a.harvest == b.harvest and a.consumed == b.consumed)
	print("THRIFT + PORT PASS | 3 snapshots x 3 tiles")
	return true
