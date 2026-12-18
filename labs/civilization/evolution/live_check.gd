extends SceneTree
## 用真实开局和地图测试同一份特性在原生、自定义地表和旧路径上的行为。
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Live = preload("res://simulation/evolution/live.gd")
const Native = preload("res://simulation/tiles/laws/landscape.gd")
const Regional = Sim.Regional


func _initialize():
	var base = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("合流",0,58,60,base.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	assert(base.set_world({"regions":map,"variant":"ruling","habitat":Sim.Habitat.defaults()}))
	assert(base.configure_templates(base.catalog.initial.slice(0,3)))
	base.start(map.key)
	assert(not base.world_setup.has("evolution_traits"))
	var hosts = Live.registry(map,base.races)
	var pack = Live.preset(hosts)
	var t = base.capital_site(base.order[0])
	var sid = base.local_state.tiles[t].people.keys().front()
	pack.traits["临时工班"].rules["班组供餐"] = {"port":"need_percent","amount":"-20"}
	pack.bindings.append({"kind":"cohort","id":Live.District.cohort_id(t,sid),"trait_id":"临时工班","until":2})
	pack.bindings.append({"kind":"tile","id":t,"trait_id":"粮田扩容"})
	var original = base.world_setup.duplicate(true)
	assert(_invalid(base,pack))
	assert(_parity(base,pack))
	assert(_together(base,pack,Native.build(map),t))
	assert(_together(base,pack,Native.shards(map),t))
	assert(_bad_formula(base,pack))
	assert(base.world_setup == original)
	print("LIVE EVOLUTION PASS")
	quit()


func _start(base,pack,landscape):
	var w = Sim.new(false)
	var setup = base.world_setup.duplicate(true)
	setup.tile_laws = landscape
	setup.evolution_traits = pack
	assert(w.set_world(setup))
	assert(w.configure(base.races,base.order))
	w.start_recorded(base.master)
	return w


func _invalid(base,pack):
	var bad = pack.duplicate(true)
	bad.bindings[0].id = "未参演的国家"
	var w = Sim.new(false)
	assert(not w.set_world(base.world_setup.merged({"evolution_traits":bad})) or not w.configure(base.races,base.order))
	var duplicate = pack.duplicate(true)
	duplicate.bindings.append(duplicate.bindings.back())
	w = Sim.new(false)
	assert(not w.set_world(base.world_setup.merged({"evolution_traits":duplicate})) or not w.configure(base.races,base.order))
	return true


func _parity(base,pack):
	var off = pack.duplicate(true)
	for group in off.groups: off.groups[group] = false
	var w = _start(base,off,base.world_setup.tile_laws)
	for i in 3:
		base.step()
		w.step()
		assert(not base.history.back().annual.has("evolution"))
		assert(w.local_state == base.local_state and base.dice == w.dice)
		assert(w.history.back().surface == base.history.back().surface)
		assert(w.history.back().tiles == base.history.back().tiles)
	var old = Records.restore(Records.store(base))
	assert(old and old.history == base.history and not old.world_setup.has("evolution_traits"))
	print("TRAITS OFF PASS")
	return true


func _together(base,pack,landscape,home):
	var original = pack.duplicate(true)
	var w = _start(base,original,landscape)
	var frozen = w.world_setup.evolution_traits.duplicate(true)
	original.groups["耕作"] = false
	assert(frozen == w.world_setup.evolution_traits)
	var first = Records.fingerprint(w)
	var trial = Regional.run(w)
	assert(trial.ok and trial.evolution.sites.has(home))
	assert(trial.evolution.sites[home].any(func(r):return r.rule=="班组供餐"))
	assert(trial.evolution.receipts[home].need < Regional.run(base,"",[],true).tiles[home].economy.need)
	assert(Regional.run(w).evolution == trial.evolution and first == Records.fingerprint(w))
	assert(trial.evolution.sites[home].any(func(r):return r.trait_id=="粮田扩容"))
	assert(trial.evolution.sites[home].any(func(r):return r.trait_id=="协作耕种"))
	var drought = w.surface_cycle.effects[home].drought
	assert(trial.evolution.sites[home].any(func(r):return r.rule=="抗旱组织") == (drought>0))
	for cid in w.order:
		assert(trial.budgets[cid].eat == trial.countries[cid].economy.need)
		assert(trial.budgets[cid].eat == w.nations[cid].need)
	# 跳过自动行动，保证预览与结算拿到完全相同的年初输入。
	var same = _start(base,pack,landscape)
	same.close_year()
	assert(same.history[1].annual.evolution == trial.evolution and same.local_state == trial.state)
	for i in 5:
		w.step()
		var page = w.history.back()
		assert(page.round == i+1 and page.annual.evolution.year == i+1)
		for tid in page.annual.evolution.receipts:
			var receipt = page.annual.evolution.receipts[tid]
			assert(receipt.harvest == page.tiles[tid].harvest and receipt.consumed == page.tiles[tid].consumed)
		assert(not page.annual.evolution.error)
		if i>=2:
			assert(not page.annual.evolution.sites.get(home,[]).any(func(r):return r.trait_id=="临时工班"))
	var stamp = Records.fingerprint(w)
	var stored = Records.store(w)
	var saved = Records.restore(stored)
	assert(saved and saved.history == w.history and Records.fingerprint(saved)==stamp)
	var fork = Records.branch(saved,2)
	assert(fork and fork.world_setup.evolution_traits==frozen)
	fork.step()
	assert(fork.history[3] == w.history[3] and Records.fingerprint(w) == stamp)
	print("JOINT PASS ",landscape.name," | ",w.land.size()," districts | replay + branch")
	return true


func _bad_formula(base,pack):
	var bad = pack.duplicate(true)
	bad.traits["协作耕种"].rules["有人耕作"].amount = "8 / (T.年份 - 2)"
	var w = _start(base,bad,base.world_setup.tile_laws)
	w.step()
	w.step()
	var record = w.history.back().annual.evolution
	assert(record.error and not record.sites and w.turn==3)
	w.step()
	assert(not w.history.back().annual.evolution.error)
	return true
