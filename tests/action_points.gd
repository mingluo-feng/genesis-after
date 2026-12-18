extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const R = preload("res://game/history/records.gd")


func _thresholds(p):
	var c = {"id":"port","land":[]}
	var tiles = {}
	for i in 10:
		var t = str(i)
		c.land.append(t)
		tiles[t] = {"owner":c.id,"people":{"human":20,"elf":5},"land_state":{"road":1},"shortage":0}
		var b = Sim.Actions.calculate(c,tiles,2,p,true)
		assert(b.limit == [2,2,2,3,3,3,4,4,4,4][i] and not "0" in b.sites)
	tiles["1"].owner = ""
	tiles["2"].shortage = 1
	tiles["3"].people.elf = 4
	assert(Sim.Actions.calculate(c,tiles,2,p,true).limit == 4)
	tiles["4"].land_state.road = 0
	var down = Sim.Actions.calculate(c,tiles,2,p,true)
	assert(down.sites == ["5","6","7","8","9"] and down.limit == 3)
	assert(Sim.Actions.calculate(c,tiles,2,p,false).limit == 0)


func _init():
	var w = Sim.new()
	w.start("云海")
	for id in w.order:
		var stats = w.races[id].stats
		assert(stats.pop + stats.rule + stats.tech + stats.culture == 13)
		assert(stats.ap == 2 and w.nations[id].moves == 2)
	_thresholds({"version":1,"residents":25,"road":1,"sitesPerPoint":3,"maxBonus":2})
	assert(w.world_setup.action_rules.version == 2)
	var hand_checked = false
	var gain = false
	var loss = false
	var maxed = false
	var extra_used = false
	for year in range(1,51):
		w.step()
		var f = w.history.back()
		for id in w.order:
			var c = f.nations[id]
			var last = w.history[year-1].nations[id]
			if c.has("fell"): continue
			var actions = w.journal.pages[year][id].filter(func(e): return e.kind in ["expand","explore"])
			var bonus = c.balance.get("mobilization",{}).get("level",0)
			assert(actions.size() <= last.ap+bonus)
			if bonus: assert(actions.size() > last.ap)
			if actions.size() > 2: extra_used = true
			if c.ap > last.ap: gain = true
			if c.ap < last.ap: loss = true
			if c.ap == 4: maxed = true
			if hand_checked or c.ap < 3: continue
			var hand = R.branch(w,year)
			assert(hand.take(id))
			var targets = w.land.keys().filter(func(t): return not hand.hand.problem(hand,"explore",t))
			if not targets: continue
			var before = R.fingerprint(hand)
			hand.preview(hand.nations[id],[45,35,20])
			assert(R.fingerprint(hand) == before)
			var action = ["explore",targets.front()]
			for i in c.ap: assert(hand.hand.act(hand,action))
			assert(hand.nations[id].moves == 0 and not hand.hand.act(hand,action))
			var copy = R.restore(R.store(hand))
			assert(copy and copy.nations[id].moves == 0 and copy.nations[id].ap == c.ap)
			assert(copy.hand.undo(copy) and copy.nations[id].moves == 1)
			assert(copy.hand.act(copy,action) and R.fingerprint(copy) == R.fingerprint(hand))
			hand_checked = true
			print("Year ",year+1," ",id," spent ",c.ap," with ",c.balance.actions.sites)
	assert(gain and loss and maxed and extra_used and hand_checked)
	var stamp = R.fingerprint(w)
	var copy = R.restore(R.store(w))
	assert(copy and copy.history == w.history and copy.journal.pages == w.journal.pages)
	var branch = R.branch(w,18)
	while branch.turn < w.turn: branch.step()
	assert(branch.history == w.history and R.fingerprint(w) == stamp)
	var old = Sim.new()
	old.use_history_demo_stats()
	old.start_recorded("云海")
	for i in 12: old.step()
	assert(not old.world_setup.has("action_rules") and old.nations.chong.ap == 4)
	assert(R.restore(R.store(old)).history == old.history)
	print("ACTION POINTS PASS")
	quit()
