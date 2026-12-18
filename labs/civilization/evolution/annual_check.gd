extends SceneTree
const Annual = preload("annual.gd")
const Lab = Annual.Lab
const World = Annual.World
const Rules = Lab.Rules
const IO = preload("res://simulation/evolution/pack_io.gd")
const Relations = preload("res://simulation/evolution/relations.gd")
const ROOT = "res://labs/civilization/"
var state = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"case.json"))
var pack = IO.load_pack(ROOT+"evolution/example.json").pack


func _initialize():
	var before = state.duplicate(true)
	var source = pack.duplicate(true)
	assert(_round_trip())
	assert(_lifecycle())
	assert(_migration())
	assert(_status_and_territory())
	assert(_relations())
	assert(_invalid())
	assert(state == before and source == pack)
	print("ANNUAL PASS")
	quit()


func _round_trip():
	var frame = Annual.start(state,pack).frame
	var original = frame.duplicate(true)
	var external = {"tiles":{"modifiers":{"rain":{"tile":"b","add":{"yield_percent":10}}}}}
	var first = Annual.run(frame,external)
	assert(first.ok,str(first.get("error","")))
	assert(first.frame.state.year == 2 and first.evidence.a.harvest == 21 and first.evidence.a.need == 5)
	assert(first.transitions.size() == 4 and first.requests.size() == 6)
	var view = Annual.preview(frame,external)
	assert(view.ok and view.evidence == first.evidence and view.requests == first.requests)
	assert(not view.has("frame") and not view.has("events") and external.tiles.modifiers.size() == 1)
	view.requests.clear()
	assert(first.requests.size() == 6 and original == frame)
	var record = Annual.store(first.frame)
	assert(record.ok and not Annual.restore(record.text.replace('"payload":"','"payload":"x')).ok)
	var again = Annual.restore(record.text)
	assert(again.ok and again.frame == first.frame)
	var future = Annual.run(first.frame)
	var replay = Annual.run(again.frame)
	assert(future.ok and future == replay)
	var order = {"op":"group","group":"国策","enabled":false,"source":"分支/2/法令"}
	var fork = Annual.run(again.frame,{},[order])
	assert(fork.ok and fork.evidence.a.harvest == 17 and future.evidence.a.harvest == 21)
	assert(future == Annual.run(first.frame) and first.frame == again.frame)
	assert(not Annual.run(fork.frame,{},[order]).ok)
	var saved = Annual.restore(Annual.store(fork.frame).text)
	assert(saved.ok and not Annual.run(saved.frame,{},[order]).ok)
	var bad = {"population":{"moves":[{"from":"a","to":"c","species":"group_a","count":99}]}}
	var failed = Annual.run(frame,bad,[order])
	assert(not failed.ok and failed.frame == original and not failed.events and frame == original)
	return true


func _lifecycle():
	var draft = pack.duplicate(true)
	draft.traits["临时救济"] = {"kind":"cohort","group":"代谢","rules":{"减免":{"port":"need_percent","amount":"-50"}}}
	draft.traits["轮作"] = draft.traits["协作农庄"].duplicate(true)
	draft.bindings[1].until = 1
	draft.bindings.append({"kind":"country","id":"tuomatou","trait_id":"轮作","start":2,"until":3})
	var overlap = draft.duplicate(true)
	overlap.bindings[-1].start = 1
	assert(not Lab.prepare(state,overlap).ok)
	draft.bindings = draft.bindings.filter(func(row): return row.trait_id!="沃土")
	draft.bindings.append({"kind":"cohort","id":"a/group_a","trait_id":"临时救济","until":2})
	draft.bindings.reverse()
	var opening = Annual.start(state,draft)
	assert(opening.ok,str(opening.get("error","")))
	var first = Annual.run(opening.frame)
	assert(first.ok,str(first.get("error","")))
	draft.bindings.reverse()
	assert(first.evidence == Annual.run(Annual.start(state,draft).frame).evidence)
	assert(first.evidence.a.need == 2 and first.evidence.b.need == 5 and first.evidence.a.harvest == 17)
	var second = Annual.run(first.frame)
	assert(second.ok and second.evidence.a.need == 2 and second.evidence.a.harvest == 17)
	assert(second.transitions.size() == 2)
	var third = Annual.run(second.frame)
	assert(third.ok and third.evidence.a.need == 5 and third.transitions[0].action == "失去")
	var off = {"source":"试验","op":"group","group":"代谢","enabled":false}
	assert(not Annual.run(opening.frame,{},[off,off.merged({"source":"另一个"},true)]).ok)
	var bad = draft.duplicate(true)
	bad.bindings.front().id = "missing/group_a"
	assert(not Annual.start(state,bad).ok)
	return true


func _migration():
	var frame = Annual.start(state,pack).frame
	var move = {"from":"b","to":"c","species":"group_a","count":2}
	var manual = Annual.run(frame,{"population":{"moves":[move]}})
	assert(not manual.ok and manual.stage == "admission" and not manual.events and manual.frame == frame)
	move.count = 1
	assert(Annual.run(frame,{"population":{"moves":[move]}}).ok)
	var sample = state.duplicate(true)
	sample.tiles.a.owner = ""
	sample.tiles.b.food = 0
	sample.tiles.b.harvest = 0
	sample.tiles.b.people = {"group_a":4,"group_b":1}
	sample.tiles.c.people = {"group_b":1}
	sample.tiles.c.food = 20
	var options = {"population":{"auto_migrate":true}}
	var local = Annual.start(sample,pack).frame
	var allowed = Annual.run(local,options,[{"op":"group","source":"开关","group":"准入","enabled":false}])
	var restricted = Annual.run(local,options)
	assert(allowed.ok and restricted.ok,str(restricted.get("error","")))
	print("migration | automatic ",allowed.world.migrants," -> ",restricted.world.migrants)
	assert(allowed.world.migrants == 5 and restricted.world.migrants == 1)
	assert(restricted.denials.size() == 1 and restricted.denials[0].order.count == 4)
	assert(restricted.frame.state.auto_migration_year == 1 and restricted.world.pop_after == allowed.world.pop_after)
	assert(restricted.mobility.b.remaining_100 == 200)
	assert(restricted.events.filter(func(e):return e.kind=="migration" and e.data.reason=="food_shortage").size() == 1)
	assert(restricted.estimates.any(func(r):return r.target==["c","group_a"]))
	assert(restricted == Annual.run(local,options))
	# 首选 c 拒绝大批迁入。仍有余粮的本国 a 可接收同一批人。
	sample.tiles.a.owner = "tuomatou"
	sample.tiles.a.people = {"group_b":1}
	sample.tiles.a.food = 20
	sample.tiles.c.attraction = 100
	options.tiles = {"transport":false}
	var rerouted = Annual.run(Annual.start(sample,pack).frame,options)
	assert(rerouted.ok and rerouted.denials.size()==1 and rerouted.world.migrants==5,str(rerouted.get("error",rerouted.get("mobility"))))
	assert(rerouted.events.any(func(e):return e.kind=="migration" and e.data.to=="a" and e.data.count==4))
	assert(rerouted.mobility.b.remaining_100==0)
	return true


func _status_and_territory():
	var sample = state.duplicate(true)
	var frame = Annual.start(sample,pack)
	assert(frame.ok,str(frame.get("error","")))
	var order = {"from":"b","to":"c","count":4,"species":"group_a"}
	var bad = Annual.run(frame.frame,{"population":{"moves":[order]}})
	assert(not bad.ok and bad.stage=="population" and bad.frame==frame.frame)
	order.count = 1
	var moved = Annual.run(frame.frame,{"population":{"moves":[order]}})
	assert(moved.ok and moved.frame.state.tiles.b.people.group_a==2)
	var empty = state.duplicate(true)
	for tile in empty.tiles.values(): tile.owner = "leviathan"
	var plan = Lab.prepare(empty,pack)
	var local = Lab.project(empty,plan)
	assert(local.ok and not local.requests.any(func(r):return r.host == ["country","tuomatou"]))
	return true


func _relations():
	var a = ["site","post"]
	var b = ["country","tuomatou"]
	var link = ["服务",a,b]
	var graph = Relations.prepare({"format":Relations.FORMAT,"objects":[{"kind":"site","id":"post","start":false},
		{"kind":"country","id":"tuomatou"}],"links":[{"name":"服务","from":a,"to":b,"start":false}]})
	var ports = {"bonus":{"hosts":["site"],"fields":[],"low":1,"high":10}}
	var scheme = {"format":Rules.FORMAT,"groups":{"驿站":true},"traits":{"递送":{"kind":"site","group":"驿站",
		"rules":{"转运":{"port":"bonus","amount":"2"}}}},"bindings":[{"kind":"site","id":"post","trait_id":"递送"}]}
	var plan = Rules.prepare(scheme,ports,graph.registry)
	var formed = Relations.step(graph,graph.initial,[{"source":"建站","op":"产生","target":a},
		{"source":"通车","op":"建立","target":link}])
	assert(formed.ok and plan.ok)
	var ended = Relations.step(graph,formed.frame,[{"source":"撤站","op":"消亡","target":a}])
	for snapshot in [graph.initial,formed.frame,ended.frame]:
		var rows = snapshot.links.map(func(edge): return {"port":"bonus","host":edge[1],"target":edge[2]})
		var batch = Rules.collect(plan,snapshot.tick+1,rows)
		assert(batch.ok and batch.requests.size() == (1 if snapshot.tick == 1 else 0))
	return true


func _invalid():
	assert(not IO.parse("{").ok and not IO.parse("测".repeat(180000)).ok)
	assert(not IO.parse("{}").ok and not Annual.restore("{}").ok)
	var draft = pack.duplicate(true)
	draft.traits["沃土"].rules["增产"].amount = "25 / (T.年份 - 2)"
	var first = Annual.run(Annual.start(state,draft).frame)
	assert(first.ok)
	var failed = Annual.run(first.frame)
	assert(not failed.ok and not failed.events and failed.frame == first.frame)
	for key in ["evolution/test","growth/test"]:
		assert(not Annual.run(first.frame,{"tiles":{"modifiers":{key:{}}}}).ok)
	var broken = pack.duplicate(true)
	broken.bindings[0].start = 0
	assert(not Annual.start(state,broken).ok)
	var double = state.duplicate(true)
	double.species.group_a.growth_skills = [{"id":"节食"}]
	var failed_project = Annual.run(Annual.start(double,pack).frame)
	assert(not failed_project.ok and failed_project.stage == "project")
	var invalid_fit = Annual.run(first.frame,{},[],{"x":{"groups":{}}})
	assert(not invalid_fit.ok and invalid_fit.stage == "environment")
	return true
