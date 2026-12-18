extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const R = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")


func check_save(w):
	var copy = R.restore(R.store(w))
	assert(copy != null)
	assert(copy.journal.pages == w.journal.pages)
	assert(copy.journal.pending == w.journal.pending)
	assert(R.fingerprint(copy) == R.fingerprint(w))
	return copy


func _initialize():
	_check_action_points()
	var demo = Sim.new()
	demo.start_history_demo()
	for i in 6: demo.step()
	var old = R.fingerprint(demo)
	var entry = demo.journal.pages[1].chong.filter(func(e): return e.kind == "expand")[0]
	var fork = R.intervene(demo,entry)
	assert(fork and fork.nations.chong.pop == entry.data.before.pop)
	assert(fork.journal.serial == entry.seq-1 and fork.hand.problem(fork,"expand",entry.data.region) == "")
	assert(fork.hand.act(fork,["expand",entry.data.region]))
	assert(fork.journal.pending.chong.back().data == entry.data)
	assert(fork.hand.undo(fork) and not fork.hand.undo(fork))
	fork.hand.finish(fork)
	assert(fork.history[1].nations.chong.land.size() == 1)
	assert(R.fingerprint(demo) == old)
	check_save(fork)
	var w = Sim.new()
	w.start("云海")
	var cid = w.order[1]
	assert(w.take(cid))
	assert(not w.take(w.order[0]))
	var c = w.nations[cid]
	var before = R.fingerprint(w)
	for a in [["expand",c.land[0]],["shares",[10,0,70]],["invest","points"],["invest","ap"],["explore","?"],["directive",["bad",1,0]]]:
		assert(not w.hand.act(w,a))
	w.step()
	assert(before == R.fingerprint(w))
	var t = w.near[c.land[0]].filter(func(n): return not w.hand.problem(w,"explore",n))[0]
	assert(w.hand.act(w,["invest","tech"]))
	assert(w.hand.act(w,["shares",[80,20,0]]))
	assert(w.hand.act(w,["explore",t]))
	var roll = w.journal.pending[cid].back().data
	w = check_save(w)
	assert(w.hand.undo(w) and w.hand.act(w,["explore",t]))
	assert(w.journal.pending[cid].back().data == roll)
	assert(w.hand.act(w,["directive",["rest",3,9900]]))
	w.hand.finish(w)
	assert(w.nations[cid].shares == [80,20,0])
	assert(C.report(w,cid,1).contains("手操"))
	assert(not w.take(w.order[0]))
	for i in 4: w.step()
	assert(w.journal.pages[2][cid].any(func(e): return e.evidence.rule == "policy.directive"))
	assert(not w.journal.pages[2][cid].any(func(e): return e.kind in ["explore","expand"]))
	assert(not w.journal.pages[5][cid].any(func(e): return e.evidence.rule == "policy.directive"))
	check_save(w)
	for n in 5:
		for e in w.journal.pages[n+1][cid]:
			if e.kind in ["explore","expand","invest","plan"]:
				var child = R.intervene(w,e)
				assert(child and child.journal.serial == e.seq-1 and not child.hand.undo(child))
				if n==0 and e.kind == "explore": check_save(child)
	var model = preload("res://game/history/branch_history.gd").new()
	assert(model.build(fork,demo,1))
	assert(model.first.country == "chong" and model.countries.chong.impact == 1)
	assert(model.narrative("chong").size() >= 2)
	var switched = check_save(w)
	assert(switched.change_player(switched.order[3]))
	var later = switched.journal.pages[1][switched.player].filter(func(e): return e.kind == "invest")[0]
	var takeover = R.intervene(switched,later)
	assert(takeover and takeover.player == switched.order[3])
	for i in takeover.journal.pending[cid].size():
		assert(takeover.journal.pending[cid][i].data == w.journal.pages[1][cid][i].data)
	assert(takeover.journal.pending[cid].any(func(e): return e.kind == "explore" and e.actor == "player"))
	takeover = check_save(takeover)
	takeover.hand.finish(takeover)
	check_save(takeover)
	print("PLAYER TURN PASS")
	quit()


func _check_action_points():
	var w = Sim.new()
	w.start("云海")
	var cid = w.order.front()
	var annual = w.races[cid].stats.ap
	for id in w.order:
		assert(w.races[id].stats.ap == 2 and w.local_state.countries[id].ap == 2)
		assert(w.nations[id].ap == 2 and w.nations[id].moves == 2)
	var old_turn = ["hand",cid,0,0,[["invest","ap"],["invest","rule"]],false]
	assert(not w.Hand.replay(w,old_turn))
	assert(w.nations[cid].ap == annual and w.nations[cid].moves == annual)
	assert(w.hand.actions.is_empty())
	# 旧自建包保留的行动力不能覆盖新局默认值。回放沿用开局时封存的原值。
	var pack = w.races[cid].duplicate(true)
	pack.id = Sim.Packs.new_id()
	pack.stats.ap = 9
	# 自建种族所在的国家可以用满四项属性，不受内置五国的 13 点总数约束。
	pack.custom_species = {"name":"星民","description":"","traits":[]}
	pack.species = Sim.Packs.Species.key(pack.custom_species)
	for stat in ["pop","rule","tech","culture"]:
		pack.stats[stat] = 10
	var custom = Sim.new(false)
	assert(custom.configure({pack.id:pack}))
	custom.start("自建")
	var start = custom.nations[pack.id]
	assert(start.pop == 1000 and start.rule == 10 and start.tech == 10 and start.culture == 10)
	assert(start.people == {pack.species:1000})
	assert(custom.nations[pack.id].ap == 2 and custom.nations[pack.id].moves == 2)
	assert(pack.stats.ap == 9 and custom.local_state.countries[pack.id].ap == 2)
	var old = Sim.new(false)
	assert(old.configure({pack.id:pack}))
	old.start_recorded("自建")
	old.step()
	assert(check_save(old).nations[pack.id].ap == 9)
	assert(R.branch(old,0).nations[pack.id].moves == 9)
