extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Comparison = preload("res://game/history/branch_history.gd")
const Links = preload("res://game/history/history_links.gd")
const Annals = preload("res://game/narrative/voice_annals.gd")
const Voice = preload("res://game/narrative/voice_pack.gd")
const C = preload("res://game/history/chronicle.gd")
const STREAM = "0123456789abcdef"


func _advance(w,n):
	while w.turn <= n: w.step()
	return w


func _init():
	var w = Sim.new()
	w.start_history_demo()
	_advance(w,60)
	var stamp = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	var saved = Records.store(w)
	var saved_hash = FileAccess.get_sha256("user://"+saved)
	var model = Comparison.new()
	var plain = _advance(Records.branch(w,1),60)
	assert(model.build(plain,w,60) and not model.first and model.common == 1)
	assert(plain.history == w.history and plain.journal.pages[2] != w.journal.pages[2])
	assert(model.countries.values().all(func(t): return t.first < 0 and t.impact < 0))
	var fork = Records.branch(w,1,STREAM)
	var at_fork = Records.restore(Records.store(fork))
	assert(at_fork and at_fork.roll_stream == STREAM and at_fork.journal.pages == w.journal.pages.slice(0,2))
	_advance(fork,60)
	var snapshot = Records.fingerprint(fork)
	assert(fork.journal.pages == _advance(at_fork,60).journal.pages)
	assert(fork.history != w.history and fork.history == _advance(Records.branch(w,1,STREAM),60).history)
	assert(fork.world_setup == w.world_setup and fork.master == w.master)
	var another = _advance(Records.branch(fork,1),60)
	assert(another.history == fork.history and another.roll_stream == STREAM)
	assert(model.build(fork,w,60) and model.common == 1 and model.first.year == 2)
	print("FIRST ",model.first)
	assert(model.first == {"year":2,"seq":2,"country":"tuomatou"})
	var first = model.countries.tuomatou.years[2].pair
	assert(first.map(C.ref_no) == ["2.02","2.02"] and first.map(func(e): return e.data.roll) == [9,5])
	assert(first.all(func(e): return e.data.region == "灵关" and e.data.target == 4 and not e.data.success))
	assert(model.countries.tuomatou.impact == 3 and model.countries.chong.impact == 12)
	assert(model.countries.chong.peak == 31 and model.countries.chong.gap == 3)
	assert(model.narrative("chong").back().text.contains("均为 21 人") and model.countries.leviathan.impact == -1)
	for cid in w.order:
		var track = model.countries[cid]
		var texts = model.narrative(cid)
		print(cid," ",texts)
		assert(texts.all(func(t): return t.year >= 0 and t.year <= 60))
		for n in 61:
			var row = track.years[n]
			for side in 2:
				var current = model.worlds[side]
				var state = current.history[n].nations[cid]
				for key in Comparison.METRICS:
					var value = state.land.size() if key == "land" else state[key]
					assert(row.ends[side][key] == value)
					assert((key in row.changes) == (row.ends[0][key] != row.ends[1][key]))
				assert(row.ends[side].entry in current.journal.pages[n][cid])
				var unique = state.land.filter(func(t): return model.worlds[1-side].history[n].owners.get(t) != cid)
				assert(row.unique[side].map(func(e): return e.data.region) == unique)
				for e in row.unique[side]:
					assert(e.round <= n and e in current.journal.pages[e.round][cid])
				if row.pair and row.pair[side]:
					assert(row.pair[side] in current.journal.pages[n][cid])
	var fork_slot = Records.store(fork)
	var copy = Records.restore(fork_slot)
	assert(copy.journal.pages == fork.journal.pages and Records.fingerprint(copy) == snapshot)
	var restored = Records.restore(saved)
	assert(restored.journal.pages == w.journal.pages and Records.fingerprint(restored) == stamp)
	var before = model.countries
	assert(model.build(copy,restored,60) and model.countries == before)
	assert(model.build(copy,restored,1) and model.common == 1 and not model.first)
	assert(model.countries.chong.years.size() == 2 and not model.lineage(0,1).contains("另掷"))
	var second = _advance(Records.branch(copy,13,"fedcba9876543210"),21)
	assert(model.build(second,copy,60) and model.common == 13 and model.cutoff == 21 and model.first.year == 14)
	assert(model.lineage(0,13) == model.lineage(1,13) and model.lineage(0,14) != model.lineage(1,14))
	assert(Records.restore(Records.store(second)).journal.pages == second.journal.pages)
	var graph = Links.new().build(second.journal.pages,21)
	assert(not graph.entries.has(copy.journal.pages[14].chong[0].id))
	assert(model.build(second,restored,60) and model.common == 1)
	assert(model.build(restored,second,0) and model.common == 0 and not model.first)
	var foreign = Sim.new()
	foreign.start("another")
	assert(not model.build(w,foreign,60) and not model.worlds and not model.countries)
	for bad in [null,13,"BAD!","abcdef123456789x",""]:
		assert(Records._replay(Sim.new(),"bad",[["fork",STREAM,bad]]) == null)
	assert(Records._replay(Sim.new(),"bad",[["fork",STREAM],["fork",STREAM]]) == null)
	assert(Records.branch(w,1,"short") == null)
	var pack = Voice.read_file(Voice.PRESETS+"bamboo.json").pack
	var note = Annals.inscription(w.journal.pages,"tuomatou",4,4,pack)
	assert(note.sources.map(C.ref_no) == ["2.03","4.02"])
	assert(note == Annals.inscription(w.journal.pages.slice(0,5),"tuomatou",4,4,pack))
	assert(not Annals.inscription(w.journal.pages,"tuomatou",3,3,pack).get("topic") == "route")
	assert(Records.fingerprint(w) == stamp and JSON.stringify(w.journal.pages) == pages)
	assert(FileAccess.get_sha256("user://"+saved) == saved_hash and Records.fingerprint(fork) == snapshot)
	print("BRANCHES PASS")
	quit()
