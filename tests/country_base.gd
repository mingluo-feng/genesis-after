extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Base = Sim.Packs.Base
const Records = preload("res://game/history/records.gd")


func _initialize():
	var p = Base.sample()
	var plan = Base.compile_pack(p)
	assert(plan.ok,str(plan))
	assert(Base._same({"初值":2},{"初值":2.0}))
	assert(not Base._same({"初值":"2"},{"初值":2.0}))
	var sample = Base.evaluate(plan,1,{},{"水利":2})
	assert(sample.values["水利"]==3 and sample.effects["产出率"]==6)
	var invalid = p.duplicate(true)
	invalid["规律"]["灌溉增产"]["公式"] = "101"
	var failed = Base.evaluate(Base.compile_pack(invalid),1,{},{"水利":2})
	assert(failed.has("error") and failed.values["水利"]==2 and not failed.effects)
	var other = p.duplicate(true)
	other["特性"]["兴修水利"] = false
	other["属性"]["水利"]["初值"] = 6
	other["规律"]["省粮"] = {"目标":"需粮率","公式":"-10","周期":2}
	assert(not Base.reuse(other,p,"特性","兴修水利").ok)
	assert(not other["特性"]["兴修水利"])
	var negative = Base.evaluate(Base.compile_pack(other),2,{},{"水利":6})
	assert(negative.values["水利"]==6 and negative.effects["需粮率"]==-10)
	var stock = Base.blank()
	stock["属性"].merge({"石材":{"类型":"存量","初值":4},"石板":{"类型":"存量","初值":0},"声望":{"类型":"指数","初值":0}})
	stock["规律"] = {"铺路":{"目标":"石材","公式":"-4"},"切割":{"目标":"石板","来源":"石材","公式":"4","倍率":2},
		"记录":{"目标":"声望","公式":"-A.石板","阶段":2}}
	var trade = Base.compile_pack(stock)
	assert(trade.ok)
	var spent = Base.evaluate(trade,1,{},trade.defaults["国家"])
	assert(spent.values=={"石材":0.0,"石板":4.0,"声望":-4.0})
	assert(spent.events[0].actual==2 and spent.events[1].actual==2)
	var broken = other.duplicate(true)
	broken["规律"]["省粮"]["条件"] = "A.不存在"
	assert(not Base.compile_pack(broken).ok)
	broken["规律"]["省粮"]["条件"] = "1/A.人口"
	assert(Base.evaluate(Base.compile_pack(broken),2,{"人口":0},{"水利":6}).has("error"))
	var w = Sim.new(false)
	var roster = {}
	for key in w.catalog.initial.slice(0,3):
		var entry = Sim.Packs.builtin(key).duplicate(true)
		entry.id = Sim.Packs.new_id()
		roster[entry.id] = entry
	var ids = roster.keys()
	roster[ids[0]].country_base = p
	roster[ids[1]].country_base = other
	var batch = preload("res://game/editors/countries/country_batch.gd").new()
	assert(not batch.export_roster("user://with-base.json",roster))
	batch.read_files(["user://with-base.json"],{}, {},w.catalog.templates.keys())
	assert(batch.additions[ids[0]].country_base==p)
	assert(Base.reuse(batch.additions[ids[0]].country_base,p,"规律","灌溉增产").ok)
	var ex = Sim.Packs.with_entities().originium.duplicate(true)
	ex.id = Sim.Packs.new_id()
	ex.country_base = p.duplicate(true)
	roster[ex.id] = ex
	ids.append(ex.id)
	var map = Sim.RegionWorld.new()
	map.build("水利",0,58,60,w.cfg.world_maps.regional)
	for laws in [{},Base.F.standard()]:
		var options = {"regions":map}
		if laws: options.civil_laws = laws
		w = Sim.new(false)
		assert(w.set_world(options) and w.configure(roster,ids))
		w.start(map.key)
		var before = Records.fingerprint(w)
		var trial = w.Regional.run(w)
		assert(trial.ok and Records.fingerprint(w)==before)
		assert(trial.country_base[ids[0]].effects["产出率"]==6)
		assert(trial.country_base[ids[1]].effects["产出率"]==12)
		assert(trial.country_base[ids[2]].policy["每区留居人数"]==Sim.Packs.per_region)
		assert(trial.country_base[ex.id].values["水利"]==3)
		for i in 3:
			var country = ids[i]
			var mods = trial.tiles[w.capital_site(country)].economy.production.get("modifiers",{})
			var source = "country_base/"+country
			assert(mods.has(source)==(i<2))
			if i<2: assert(mods[source].add.yield_percent==6*(i+1))
		w.step()
		var second = w.Regional.run(w)
		var home = w.capital_site(ids[1])
		assert(second.tiles[home].economy.production.modifiers["country_base/"+ids[1]].add.need_percent==-10)
		w.step()
		assert(w.history[0].country_base[ids[0]].values["水利"]==2)
		assert(w.country_state[ids[0]].values["水利"]==4)
		assert(w.country_state[ids[1]].values["水利"]==6)
		var slot = Records.store(w)
		var replay = Records.restore(slot)
		assert(replay and replay.history==w.history)
		var branch = Records.branch(w,1)
		branch.step()
		assert(branch.history==w.history)
	print("COUNTRY BASE PASS")
	quit()
