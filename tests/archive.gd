extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Links = preload("res://game/history/history_links.gd")
const Records = preload("res://game/history/records.gd")
const Archive = preload("res://game/history/history_archive.gd")
const Ledger = preload("res://game/history/event_evidence.gd")


func _book(w,n):
	return Archive.new().build(Links.new().build(w.journal.pages,n),w.races,w.land)


func _init():
	var w = Sim.new()
	w.start_history_demo()
	for i in 60: w.step()
	var stamp = Records.fingerprint(w)
	var before = JSON.stringify(w.journal.pages)
	var a = _book(w,60)
	assert(a.periods.size() == 7 and a.search({}).size() == 872)
	var prefix = w.journal.line
	var action = prefix+"/1/12"
	var border = prefix+"/22/6"
	assert(a.search({"country":"chong","first":1,"last":1,"region":"枫谷","resource":"food",
		"trait":"support_first","text":"field.expand 1.12"}) == [action])
	assert(a.search({"text":"不存在的关键词"}).is_empty() and a.search({"first":4,"last":1}).is_empty())
	assert(a.search({"text":action})[0] == action)
	var local = a.gazetteer("灵岭")
	assert(local.claim == prefix+"/0/2" and local.local == 1 and border in local.ids)
	assert(border in a.search({"country":"leviathan","region":"灵岭"}))
	assert(a.neighbor(a.graph.entries[border],"灵岭").delta == -1)
	assert(a.gazetteer("枫谷").claim == action)
	var coastal = a.influence("coastal")
	var support = a.influence("support_first")
	print("TRAITS ",coastal.changed.size(),"/",coastal.ids.size()," and ",support.changed.size(),"/",support.ids.size())
	assert(coastal.changed.size() == 15 and support.changed.size() == 12)
	assert(prefix+"/2/3" in a.influence("coastal","tuomatou").changed)
	assert(action not in support.changed and action in support.ids)
	var seen = []
	var stories = 0
	var net = 0.0
	for part in a.periods:
		seen.append_array(part.events)
		for item in part.stories:
			assert(item.last >= part.first and item.last <= part.last)
			for id in item.sources: assert(a.graph.entries[id].round <= part.last)
			stories += 1
		var pop = a.ledger(part,"pop")
		net += pop.plus-pop.minus
		assert(net == part.finish.pop and part.finish.ids.size() == 5)
		if part.first:
			assert(part.finish.pop-part.start.pop == part.born-part.loss-part.scout_loss-part.sent)
			assert(part.finish.land-part.start.land == part.claims-part.retreats)
		for key in a.topics:
			var amounts = a.ledger(part,key)
			var sum = amounts.by_country.values().reduce(func(x,y): return x+y,0.0)
			assert(absf(sum-amounts.plus+amounts.minus) < 0.00001)
	assert(stories == 58 and seen == a.search({}))
	print("WORLD ",a.periods.back().finish," LOCAL ",local.ids)
	for n in [0,1,4,10,21,22,59]:
		var cut = _book(w,n)
		assert(cut.periods.back().last == n and cut.search({}) == a.search({"last":n}))
		assert((border in cut.gazetteer("灵岭").ids) == (n >= 22))
		for part in cut.periods:
			assert(part.stories.all(func(item): return item.last <= n))
	var replay = Records.restore(Records.store(w))
	assert(_book(replay,60).periods == a.periods)
	var fork = Records.branch(w,21)
	fork.step()
	var branch = _book(fork,22)
	assert(border not in branch.search({}) and action in branch.search({}))
	assert(branch.gazetteer("灵岭").ids.back() == fork.journal.line+"/22/6")
	assert(Records.fingerprint(w) == stamp and before == JSON.stringify(w.journal.pages))
	assert(_custom())
	for i in 180: w.step()
	var long_book = _book(w,240)
	assert(long_book.periods.size() == 25 and long_book.search({"first":240}) == long_book.graph.by_year.back())
	print("ARCHIVE PASS ",long_book.graph.entries.size()," events in 240 years")
	quit()


func _custom():
	var w = Sim.new()
	w.start("saltern")
	var rows = {"salt":Ledger.account(1,1,{"采盐":2,"赠送":-2},"海盐"),"idle":Ledger.account(0,0,{"静置":0})}
	var id = w.journal.custom(w.order[0],"salt.store","分盐。",rows,{"region":"南滩"},{"潮汐":true},[w.order[1]])
	assert(id and not _book(w,1).traits.has("潮汐"))
	w.step()
	var a = _book(w,1)
	assert(a.topics.salt == "海盐" and not a.topics.has("idle"))
	assert(a.search({"trait":"潮汐","resource":"salt","region":"南滩","country":w.order[1]}) == [id])
	assert(a.influence("潮汐").unknown == 1 and a.gazetteer("南滩").local == 1)
	var result = a.ledger(a.periods[1],"salt")
	return result.plus == 2 and result.minus == 2 and result.ids == [id]
