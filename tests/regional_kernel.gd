extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Local = Sim.Regional


func seeded(key,variant="single",roster=null,food_per_pop=-1):
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	var cfg = w.cfg.world_maps.regional
	map.build(key,6,58,80,cfg)
	var setup = {"regions":map,"variant":variant}
	if food_per_pop >= 0:
		setup.stock = w.rules.STARTING_STOCK.duplicate()
		setup.stock.foodPerPop = food_per_pop
	assert(w.set_world(setup))
	assert(w.configure_templates(w.catalog.initial if roster == null else roster))
	w.start(key)
	assert(w.local_state.tiles.size() == w.land.size() and w.capacity == 80)
	assert(w.land.size() == 80+w.land.values().count("水域"))
	for t in w.land:
		assert(w.near[t] == w.local_state.tiles[t].near)
	return w


static func audit(w):
	var f = w.history.back()
	var prior = w.history[-2]
	var food = 0
	var residents = 0
	var materials = 0
	var old_food = 0
	var old_residents = 0
	var old_materials = 0
	var exploration = 0
	var losses = 0
	var expenses = 0
	for t in f.tiles:
		var tile = f.tiles[t]
		assert(tile.owner == f.owners.get(t,"") and tile.food >= 0 and tile.materials >= 0)
		food += tile.food
		materials += tile.materials
		residents += Local.Growth._population(tile)
		old_food += prior.tiles[t].food
		old_materials += prior.tiles[t].materials
		old_residents += Local.Growth._population(prior.tiles[t])
	for cid in w.order:
		var c = f.nations[cid]
		var total = Local.totals(w.local_state,c.land)
		assert(total.food == c.food and total.pop == c.pop and total.people == c.people)
		assert(total.materials == c.materials and w.races[cid].stats.ap == 2)
		var sites = []
		var score = 0
		for t in c.land.slice(1):
			var tile = f.tiles[t]
			var value = c.balance.actions.contributions[t]
			if not Local.Growth._population(tile) or (tile.shortage and not tile.consumed):
				assert(value == 0)
			if value: sites.append(t)
			score += value
		assert(score == c.balance.actions.score)
		var limit = 0 if c.has("fell") else 2 + mini(2,floori(score/100.0))
		assert(c.ap == limit and c.moves == limit and w.local_state.countries[cid].ap == limit)
		assert(c.balance.actions.sites == sites and c.balance.actions.limit == limit)
		if not c.has("fell"):
			assert(w.local_state.growth.accounts[cid].points == c.points)
			assert(c.balance.food == c.food and c.balance.pop == c.pop)
		for event in w.journal.pages.back()[cid]:
			if event.kind == "explore":
				if not event.data.success: losses += event.data.check.cost.pop
				else: exploration += event.data.check.goods.get("food",0)*event.data.check.multiplier
			if event.kind == "expand": expenses += event.data.check.cost.food
	var a = f.annual
	assert(old_residents-losses+a.births-a.deaths == residents and a.pop_after == residents)
	assert(old_food+exploration-expenses+a.harvest-a.consumed-a.loss-a.overflow-a.get("spoilage",0) == food and a.food_after == food)
	assert(old_materials+a.materials_made-a.materials_used == materials and a.materials_after == materials)
	assert(a.need == a.shortage+a.consumed and a.sent == a.received+a.loss)


func _init():
	var full = seeded("东湾")
	var stocked = full.nations.tuomatou
	assert(full.preview(stocked,[100,0,0]).harvest == 0)
	# 降低开局储备，令本年的农业投入有收粮空间。
	var w = seeded("东湾","single",null,1)
	var state = w.local_state
	assert(state.species.size() == 8 and Local.Population.census(state).world.total == 1800)
	assert(w.nations.tuomatou.people == {"human":255,"elf":6,"dwarf":15,"merfolk":24})
	assert(w.nations.leviathan.people == {"merfolk":160,"human":40})
	assert(w.nations.chong.people == {"swarm":600} and w.nations.niciyuan.people == {"newt":300})
	assert(w.nations.mingmingming.people == {"sign":400})
	var stamp = Records.fingerprint(w)
	var c = w.nations.tuomatou
	var ag = w.preview(c,[100,0,0])
	var sci = w.preview(c,[0,0,100])
	assert(ag.harvest > sci.harvest and ag.food > sci.food and ag.study < sci.study)
	assert(Records.fingerprint(w) == stamp)
	assert(w.take("tuomatou"))
	assert(w.hand.act(w,["shares",[100,0,0]]))
	var point = Records.fingerprint(w)
	assert(w.hand.act(w,["explore",w.near[c.land.front()].front()]))
	assert(w.hand.undo(w) and point == Records.fingerprint(w))
	w.hand.finish(w)
	assert(w.nations.tuomatou.food == ag.food and w.nations.mingmingming.balance.eat == 0)
	audit(w)
	var tie = seeded("并列","ruling",["niciyuan"])
	var home = tie.nations.niciyuan.land.front()
	var tile = tie.local_state.tiles[home]
	assert(tile.people == {"newt":200,"orc":100})
	# 同为一人时自然死亡余数未满，二刺猿无配对，年末仍并列。
	tile.people = {"newt":1,"orc":1}
	tile.mix.newt = {"male":1,"female":0}
	Local.sync(tie.local_state,tie.nations.niciyuan)
	tie.close_year()
	assert(tie.annual.falls.niciyuan.reason == "lost_primary")
	assert(tie.owners.is_empty() and tie.local_state.tiles[home].displaced.origin == "niciyuan")
	assert(tie.annual.pop_after == 2 and tie.order == ["niciyuan"])
	var report = preload("res://game/history/chronicle.gd").report(tie,"niciyuan",1)
	assert("未能独居全国第一" in report and "转为无主地居民 2 人" in report and "人口归零" not in report)
	for key in ["北山","南海","东湾"]:
		w = seeded(key,"ruling")
		var first = w.history[0].duplicate(true)
		var checked = 0
		for i in 100:
			w.step()
			audit(w)
			checked += w.annual.get("birth_checks",[]).size()
		assert(w.history[0] == first and checked > 0)
		var before = Records.fingerprint(w)
		var fork = Records.branch(w,5)
		assert(fork and fork.history == w.history.slice(0,6))
		fork.step()
		assert(fork.history[6] == w.history[6] and Records.fingerprint(w) == before)
		var e = w.journal.pages[1].tuomatou.filter(func(entry): return entry.kind == "explore").front()
		var hand = Records.intervene(w,e)
		assert(hand and hand.hand and hand.journal.serial+1 == e.seq)
		assert(Records.restore(Records.store(hand)).local_state == hand.local_state)
		assert(Records.fingerprint(w) == before)
		print(key," year=100 people=",w.annual.pop_after," food=",w.annual.food_after," held=",w.owners.size()," birth_checks=",checked)
	print("REGIONAL KERNEL PASS")
	quit()
