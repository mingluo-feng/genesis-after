extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
const Links = preload("res://game/history/history_links.gd")
const Archive = preload("res://game/history/history_archive.gd")


func _init():
	var w = Sim.new()
	var maps = w.cfg.world_maps.regional
	assert(maps.default_count == 160 and maps.counts.back() == 240)
	for key in maps.presets:
		var opts = maps.presets[key]
		w = Sim.new(false)
		var data = Sim.RegionWorld.new()
		data.build(key,opts.get("sea",maps.sea),opts.get("hills",maps.hills),opts.get("regions",maps.default_count),maps)
		assert(w.set_world({"regions":data}) and w.configure_templates(w.catalog.initial))
		w.start(key)
		assert(_centuries(w))
		if key == "云海":
			assert(_audit(w))
			assert(_crisis(w))
		elif key == "苍原":
			var copy = Records.restore(Records.store(w))
			assert(copy and copy.history == w.history)
	for name in OS.get_cmdline_user_args():
		assert(name not in Records.slots() and Records.restore(name) == null)
	print("FRONTIER PASS")
	quit()


func _crisis(w):
	# 单独构造小国危机，核对常规保护、强制撤守、首都和历史快照。
	var trial = Records.branch(w,0)
	var cid = trial.order.front()
	var c = trial.nations[cid]
	var capital = c.land.front()
	var border = trial.near[capital].front()
	c.land.append(border)
	trial.owners[border] = cid
	trial.Regional.transfer(trial.local_state,border,cid)
	assert(not trial._retreat(c))
	c.balance.lost = 1
	assert(trial._retreat(c).chance == 100)
	c.balance.clear()
	var tile = trial.local_state.tiles[capital]
	tile.people = {"human":1}
	tile.food = 0
	# 营养规则将饥荒余数与自然死亡余数分开累计。模拟已经历过断粮的最后一人。
	tile.demography = {"human":{"starvation":900}}
	tile.nutrition = {"human":{"damage":750,"streak":1}}
	trial.Regional.sync(trial.local_state,c)
	assert(c.pop == 1 and c.food == 0)
	c.shares = [0,0,100]
	trial.close_year()
	assert(trial.annual.hunger_deaths == 1)
	assert(c.get("fell") == 1 and c.land.is_empty() and c.pop == 0)
	assert(not trial.owners.has(capital) and not trial.owners.has(border))
	var fall = trial.journal.pages[1][cid].back()
	assert(fall.kind == "fall" and fall.data.regions == [capital,border])
	var archived = c.duplicate(true)
	assert(trial.history.front() == w.history.front())
	trial.step()
	return c == archived and trial.journal.pages[2][cid].is_empty() and not trial.take(cid)


func _centuries(w):
	var last_owner = w.owners.duplicate()
	var switches = [0,0]
	var changes = [0,0]
	var exits = [0,0]
	var losses = [0,0]
	for i in 200:
		var century = int(i/100)
		var prior = w.history.back()
		w.step()
		changes[century] += int(prior.owners != w.owners)
		var count = 0
		for cid in w.order:
			var c = w.nations[cid]
			var before = prior.nations[cid]
			if c.has("fell"):
				assert(not c.land and cid not in w.owners.values())
				if before.has("fell"): assert(c == before and not w.journal.pages.back()[cid])
				else: assert(w.journal.pages.back()[cid].back().kind == "fall")
				continue
			assert(c.land[0] == w.history[0].nations[cid].land[0])
			var seen = {c.land[0]:true}
			var queue = [c.land[0]]
			while queue:
				for n in w.near[queue.pop_back()]:
					if w.owners.get(n) == cid and not seen.has(n):
						seen[n] = true
						queue.append(n)
			assert(seen.size() == c.land.size() and seen.has_all(c.land))
			count += c.land.size()
			losses[century] += int(c.land.size() < before.land.size())
			var total = before.land.size()
			for e in w.journal.pages.back()[cid]:
				var d = e.data
				if e.kind == "retreat":
					assert(prior.owners[d.region] == cid and not w.owners.has(d.region))
					assert(d.region != c.land[0] and e.evidence.accounts.land.before == total)
					assert(e.evidence.inputs.roll <= e.evidence.inputs.chance)
					if before.pop > 0 and not before.balance.lost:
						for age in int(w.rules.frontier.holdYears):
							assert(w.history[i-age].owners[d.region] == cid)
					exits[century] += 1
					total -= 1
				elif e.kind == "expand" and d.success:
					assert(before.return_after.get(d.region,0) <= i+1)
					switches[century] += int(last_owner.get(d.region,cid) != cid)
					last_owner[d.region] = cid
					total += 1
			assert(total == c.land.size() and w.economy.capacity(c.land,w.land) == _capacity(w,cid))
		assert(count == w.owners.size())
	print(w.master," regions=",w.capacity," active years=",changes," retreats=",exits," net contractions=",losses," handovers=",switches)
	return changes[1] >= 25 and losses[1] > 0 and switches[1] > 0


func _capacity(w,cid):
	for e in w.journal.pages.back()[cid]:
		if e.kind == "settlement": return e.evidence.environment.capacity
	return {}


func _audit(w):
	var graph = Links.new().build(w.journal.pages,200)
	var book = Archive.new().build(graph,w.races,w.land)
	for part in book.periods.slice(1):
		assert(part.finish.land-part.start.land == part.claims-part.retreats-part.released)
		assert(part.chapter.paragraphs)
	for t in w.land:
		var local = book.gazetteer(t)
		if w.owners.has(t):
			assert(graph.entries[local.claim].country == w.owners[t])
		else: assert(not local.claim)
	for cid in w.order:
		var volume = C.volume(w.journal.pages,cid,0,200)
		assert(1+volume.gains-volume.retreats-volume.released == w.nations[cid].land.size())
		for e in w.journal.pages[200][cid]:
			if e.kind == "retreat": assert(C.report(w,cid,200).contains(e.data.region))
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.journal.pages == w.journal.pages)
	var fork = Records.branch(w,125)
	while fork.turn < w.turn: fork.step()
	return fork.history == w.history
