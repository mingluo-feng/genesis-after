extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const R = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
const Reader = preload("res://game/history/ui/evidence_reader.gd")
const Links = preload("res://game/history/history_links.gd")


func _init():
	var w = Sim.new()
	assert(w.uses_culture() and w.culture_reduction(1) == 5 and w.culture_reduction(10) == 50)
	w.start("云海")
	for i in 80: w.step()
	var graph = Links.new().build(w.journal.pages,80)
	var saved = {}
	var withdrawals = 0
	for year in range(1,81):
		for cid in w.order:
			assert(w.history[year].nations[cid].culture <= w.rules.culture.limit)
			for e in w.journal.pages[year][cid]:
				var x = e.evidence.inputs
				if e.kind == "retreat" and x.chance == 100:
					assert(not x.has("reduction"))
				if e.evidence.rule == "frontier.culture" or (e.kind == "retreat" and x.has("reduction")):
					assert(x.culture == w.history[year-1].nations[cid].culture)
					assert(x.reduction == 5*x.culture+x.skill_reduction)
					assert(x.chance == roundi(x.base_chance*(100-x.reduction)/100.0))
					assert(x.roll <= x.base_chance)
					assert(Reader.sections(e,w.races).any(func(s): return s[0] == "文化与守土"))
					if e.kind == "retreat":
						assert(x.roll <= x.chance)
						withdrawals += 1
					else:
						assert(x.roll > x.chance and w.history[year].owners.get(x.region) == cid)
						assert(graph.links(e.id,true).any(func(edge): return "文化" in edge.reason))
						if not saved: saved = e
	assert(saved and withdrawals and saved.data.summary in C.report(w,saved.country,saved.round))
	print("HELD ",saved.country," ",saved.round," ",C.ref_no(saved)," ",saved.data.summary)
	var copy = R.restore(R.store(w))
	assert(copy and copy.journal.pages == w.journal.pages)
	var fork = R.branch(w,saved.round-1)
	fork.step()
	assert(fork.history.back() == w.history[saved.round])
	assert(fork.journal.pages.back()[saved.country].front().data == saved.data)
	var hand = Sim.new(false)
	var cid = w.order.front()
	var roster = w.races.duplicate(true)
	roster[cid].stats.culture = 9
	assert(hand.configure(roster,w.order))
	hand.start("云海")
	assert(hand.take(cid))
	var points = hand.nations[cid].points
	assert(hand.hand.act(hand,["invest","culture"]) and hand.nations[cid].culture == 10)
	assert(not hand.hand.act(hand,["invest","culture"]) and hand.nations[cid].points == points-1)
	assert(R.restore(R.store(hand)).nations[cid].culture == 10)
	assert(hand.hand.undo(hand) and hand.nations[cid].culture == 9 and hand.nations[cid].points == points)
	assert(w.nations.niciyuan.culture == w.rules.culture.limit)
	print("CULTURE PASS")
	quit()
