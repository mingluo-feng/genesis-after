extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const Links = preload("res://game/history/history_links.gd")
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")


func _id(graph,year,seq):
	for id in graph.by_year[year]:
		if graph.entries[id].seq == seq:
			return id
	return ""


func _edge(graph,a,b,rule):
	return graph.outgoing.get(a,[]).any(func(edge): return edge.to == b and edge.rule == rule)


func _init():
	var w = Sim.new()
	w.start_history_demo()
	for i in 60:
		w.step()
	var pages = w.journal.pages
	var before = JSON.stringify(pages)
	var stamp = Records.fingerprint(w)
	var g = Links.new().build(pages,60)
	assert(g.entries.size() == 872)
	assert(_audit(g))
	var hunger = _id(g,4,14)
	var receipt = _id(g,4,13)
	var policy = _id(g,2,5)
	assert(g.links(hunger,true,["cause"]).size() == 1 and _edge(g,receipt,hunger,"receipt"))
	assert(_edge(g,policy,receipt,"allocation") and _edge(g,_id(g,3,13),receipt,"balances"))
	assert(_edge(g,_id(g,0,2),receipt,"capacity"))
	assert(g.path(policy,hunger).map(func(e): return e.type) == ["condition","cause"])
	assert(g.indirect(policy,false).any(func(pair): return pair[1].to == hunger and pair[0].to == receipt))
	assert(g.indirect(hunger,true).any(func(pair): return pair[0].from == policy and pair[1].from == receipt))
	assert(g.path(policy,hunger,["cause"]).is_empty() and g.path(hunger,policy).is_empty())
	assert(g.path(_id(g,23,16),_id(g,24,15)).size() > 0)
	assert(_edge(g,_id(g,23,16),_id(g,23,17),"receipt"))
	assert(_edge(g,_id(g,23,17),_id(g,24,14),"activation"))
	assert(_edge(g,_id(g,24,14),_id(g,24,15),"yield"))
	assert(_edge(g,_id(g,1,9),_id(g,2,7),"scouted"))
	assert(_edge(g,_id(g,1,10),_id(g,2,7),"place"))
	assert(g.path(_id(g,1,10),_id(g,2,7),["association"]).size() == 1)
	assert(_edge(g,_id(g,2,7),_id(g,18,12),"border"))
	assert(_id(g,4,4) in g.contemporaries(hunger) and receipt not in g.contemporaries(hunger))
	var loaded = Records.restore(Records.store(w))
	var replay = Links.new().build(loaded.journal.pages,60)
	assert(g.incoming == replay.incoming and g.outgoing == replay.outgoing)
	var cut = Links.new().build(pages,23)
	assert(cut.outgoing == Links.new().build(pages.slice(0,24),23).outgoing)
	assert(cut.links(_id(g,23,17),false).is_empty() and not cut.entries.has(_id(g,24,14)))
	assert(cut.path(_id(g,23,17),_id(g,24,14)).is_empty())
	var fork = Records.branch(w,23)
	fork.step()
	var branch = Links.new().build(fork.journal.pages,24)
	assert(not branch.entries.has(_id(g,24,14)) and _edge(branch,_id(g,23,17),_id(branch,24,14),"activation"))
	var second = Records.branch(fork,24)
	second.step()
	var other = Links.new().build(second.journal.pages,25)
	assert(_audit(other))
	assert(Links.new().build(Records.restore(Records.store(second)).journal.pages,25).incoming == other.incoming)
	assert(before == JSON.stringify(pages) and stamp == Records.fingerprint(w))
	assert(_extension())
	assert(_long_history(w))
	print("LINKS PASS")
	quit()


func _long_history(w):
	for n in 180: w.step()
	var graph = Links.new().build(w.journal.pages,240)
	var widest = 0
	var example = ""
	for id in graph.by_year[240]:
		for edge in graph.links(id,true):
			var first = graph.entries[edge.from]
			if 240-first.round > widest:
				widest = 240-first.round
				example = "%s %s → %s %s" % [first.country,C.ref_no(first),C.ref_no(graph.entries[id]),edge.reason]
				assert(edge in graph.links(first.id,false))
				assert(graph.path(first.id,id).size() == 1)
	print("LONG HISTORY ",graph.entries.size()," events, widest final-year input gap ",widest," ",example)
	return widest >= 100


func _audit(g):
	var counts = {"cause":0,"condition":0,"association":0}
	for id in g.entries:
		var event = g.entries[id]
		for edge in g.incoming.get(id,[]):
			var origin = g.entries[edge.from]
			assert(edge.to == id and edge in g.outgoing[edge.from] and edge.reason)
			assert(origin.round < event.round or (origin.round == event.round and origin.seq < event.seq))
			assert(origin.world == event.world and event.round <= g.cutoff)
			if edge.type == "cause":
				assert(event.source == origin.id)
			if edge.rule == "border":
				assert(origin.kind == "founded" or (origin.kind == "expand" and origin.data.success))
				assert(event.data.check.neighbors.any(func(item): return item.country == origin.country and item.region == origin.data.region))
			if edge.rule == "yield":
				assert(origin.data.level == event.data.before.level and event.evidence.inputs.equipped > 0)
			counts[edge.type] += 1
		for edge in g.outgoing.get(id,[]):
			assert(edge.from == id and edge in g.incoming[edge.to])
	print("INDEX ",g.entries.size()," events ",counts)
	return counts.cause > 0 and counts.condition > 0 and counts.association > 0


func _extension():
	var w = Sim.new()
	w.start("extension")
	var cid = w.order[0]
	var j = w.journal
	var capital = j.pages[0][cid][0]
	var earlier = j.custom(cid,"salt.harvest","采盐。",{})
	var inputs = [{"id":earlier,"type":"cause","reason":"本次产盐入账"},
		{"id":capital.id,"type":"condition","reason":"使用建国时的仓库"}]
	for invalid in [null,inputs+[inputs[0]], [{"id":earlier,"type":"maybe","reason":"?"}],
			[{"id":j.line+"/1/2","type":"condition","reason":"尚未发生"}],
			[{"id":"other/0/1","type":"cause","reason":"另一条时间线"}]]:
		assert(j.custom(cid,"salt.store","储盐。",{}, {},{},[],invalid) == "" and j.serial == 1)
	var result = j.custom(cid,"salt.store","储盐。",{}, {},{},[],inputs)
	assert(result and j.serial == 2)
	inputs[0].reason = "已改写"
	assert(not Links.new().build(j.pages,1).entries.has(result))
	w.step()
	var g = Links.new().build(j.pages,1)
	return g.links(result,true).size() == 2 and g.links(earlier,false)[0].reason == "本次产盐入账"
