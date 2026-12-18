extends SceneTree
## 只读地区新局快照并复制到独立环境。此脚本不为正式程序安装任何规则。
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Annual = preload("annual.gd")
const World = Annual.World


func _initialize():
	assert(_regional())
	for mode in ["points","activity"]:
		assert(_long_run(mode))
	print("EVOLUTION ACCEPTANCE PASS")
	quit()


func _example(state):
	var cid = ""
	var tid = ""
	var sid = ""
	for place in state.tiles:
		var tile = state.tiles[place]
		if not tile.get("owner") or not tile.has("land") or not tile.people: continue
		for group in tile.people:
			if tile.people[group] > 0:
				cid = tile.owner
				tid = place
				sid = group
				break
		if tid: break
	assert(tid and cid and sid)
	return {"format":Annual.Lab.Rules.FORMAT,"groups":{"试验":true},"traits":{
		"修渠":{"kind":"tile","group":"试验","rules":{"容量":{"port":"food_capacity","amount":"20"}}},
		"农时":{"kind":"country","group":"试验","rules":{"产出":{"port":"yield_percent","amount":"10","every":2}}},
		"巧作":{"kind":"species","group":"试验","rules":{"效率":{"port":"work_percent","amount":"12"}}},
		"地方供给":{"kind":"cohort","group":"试验","rules":{"节粮":{"port":"need_percent","amount":"-10"}}}
	},"bindings":[{"kind":"tile","id":tid,"trait_id":"修渠"},{"kind":"country","id":cid,"trait_id":"农时"},
		{"kind":"species","id":sid,"trait_id":"巧作"},
		{"kind":"cohort","id":Annual.Lab.cohort_id(tid,sid),"trait_id":"地方供给","until":10}]}


func _baseline(state,pack):
	var off = pack.duplicate(true)
	off.groups["试验"] = false
	var frame = Annual.start(state,off)
	assert(frame.ok,str(frame.get("error","")))
	var result = Annual.run(frame.frame)
	var expected = World.run(state)
	assert(result.ok and expected.ok,str(result.get("error","")))
	assert(not result.requests and not result.estimates and result.frame.state == expected.state)
	for field in ["tiles","countries","world","events","species","mobility"]:
		assert(result[field] == expected[field],field)
	return true


func _regional():
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("云海",0,58,60,w.cfg.world_maps.regional)
	assert(w.set_world({"regions":map,"variant":"ruling","spacing":3,"habitat":Sim.Habitat.defaults()}))
	assert(w.configure_templates(w.catalog.initial.slice(0,3)))
	w.start("云海")
	var prior = Records.fingerprint(w)
	var source = w.local_state.duplicate(true)
	var state = source.duplicate(true)
	var pack = _example(state)
	if state.experiment.has("nutrition"):
		assert(not Annual.run(Annual.start(state,pack).frame).ok)
		for tid in state.tiles:
			state.tiles[tid].granary = Sim.Regional._granary(w.surface_cycle.entities,tid,false)
	assert(_baseline(state,pack))
	var start = Annual.start(state,pack)
	assert(start.ok)
	var options = {"tiles":{"modifiers":{}}}
	var adaptation = w.habitat.prepare(state,options.tiles,w.surface_cycle.entities,false)
	assert(not adaptation.is_empty())
	var result = Annual.run(start.frame,options,[],adaptation)
	assert(result.ok,str(result.get("error","")))
	var preview = Annual.preview(start.frame,options,[],adaptation)
	assert(result.world == preview.world and result.tiles == preview.tiles and result.requests.size() >= 3)
	var restored = Annual.restore(Annual.store(result.frame).text)
	assert(restored.ok and restored.frame == result.frame)
	assert(source == w.local_state and prior == Records.fingerprint(w))
	print("REGIONAL COPY PASS | ",state.tiles.size()," districts, ",result.requests.size()," requests")
	return true


func _long_run(mode):
	var built = World.create({"mode":mode,"variant":"ruling","seed":20261215})
	assert(built.ok)
	var pack = _example(built.state)
	assert(_baseline(built.state,pack))
	var frame = Annual.start(built.state,pack).frame
	var saved = {}
	var post = {}
	var ports = {}
	for year in range(1,101):
		var directives = []
		if year in [40,45]:
			directives.append({"op":"group","source":"test/"+str(year),"group":"试验","enabled":year==45})
		var result = Annual.run(frame,{},directives)
		assert(result.ok,str(result.get("error","")))
		for r in result.requests: ports[r.port] = true
		if year in [1,10,40,100]:
			var view = Annual.preview(frame,{},directives)
			assert(view.ok and view.requests == result.requests and view.world == result.world and view.tiles == result.tiles)
		if year >= 40 and year < 45: assert(not result.requests)
		var w = result.world
		assert(w.food_before+w.harvest == w.food_after+w.consumed+w.loss)
		assert(w.pop_before+w.births-w.deaths == w.pop_after)
		assert(w.materials_before == w.materials_after+w.materials_used)
		assert(w.sent == w.received+w.loss and w.need == w.consumed+w.shortage)
		assert(result.frame.state.year == year+1)
		frame = result.frame
		if year == 50: saved = Annual.store(frame)
		if year == 51: post = result
	assert(ports.has_all(["work_percent","food_capacity","need_percent","yield_percent"]))
	var back = Annual.restore(saved.text)
	assert(back.ok and Annual.run(back.frame) == post)
	var fork = Annual.run(back.frame,{},[{"op":"group","group":"试验","enabled":false,"source":"另外一支"}])
	assert(fork.ok and not fork.requests and post.requests)
	var rerun = back.frame
	for year in range(51,101):
		var replay = Annual.run(rerun)
		assert(replay.ok)
		rerun = replay.frame
	assert(rerun == frame)
	print("100 YEARS ",mode," | residents ",World.Population.census(frame.state).world.total," | replay 51-100 identical")
	return true
