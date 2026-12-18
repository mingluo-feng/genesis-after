extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const F = preload("res://simulation/evolution/foundation.gd")
var map


func _start(pack):
	var w = Sim.new(false)
	assert(w.set_world({"regions":map,"variant":"ruling","habitat":Sim.Habitat.defaults(),"civil_laws":pack}))
	assert(w.configure_templates(w.catalog.initial.slice(0,3)))
	w.start(map.key)
	return w


func _initialize():
	var base = Sim.new(false)
	map = Sim.RegionWorld.new()
	map.build("合流",0,58,60,base.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	for pack in [F.blank(),F.standard(),F.example()]:
		var info = F.prepare(pack,F.Live.registry(map,{}))
		print(pack.name," ",info.get("error",""))
		assert(info.ok)
		var w = _start(pack)
		for i in 3:
			var saved = w.local_state.duplicate(true)
			var run = w.Regional.run(w)
			assert(run.ok and saved==w.local_state)
			w.step()
			assert(not w.annual.foundation.errors)
			match pack.name:
				"空白法则":
					assert(not w.annual.births and not w.annual.deaths and not w.annual.need and w.owners.size()==3)
					assert(not w.annual.foundation.events)
				"定居与发展":
					assert(w.annual.need>0 and w.annual.births>0 and w.annual.deaths>0)
				"汲能与信仰":
					assert(not w.annual.need and w.local_state.foundation["国家"][w.order[0]]["信仰"]==2-i)
					if i==2:
						assert(not w.owners and w.annual.pop_after>0 and w.annual.displaced==w.annual.pop_after)
						for row in w.annual.falls.values(): assert(row.law=="信仰耗尽" and row.population>0)
		var saved_game = Records.restore(Records.store(w))
		assert(saved_game and saved_game.history==w.history)
		var fork = Records.branch(saved_game,2)
		assert(fork)
		fork.step()
		assert(fork.history[3]==w.history[3])
	assert(_dynamic(base.catalog.initial))
	assert(_trade(base.catalog.initial))
	assert(_routes(base.catalog.initial))
	assert(_sites())
	assert(_legacy())
	assert(_combined())
	assert(_edge_cases())
	assert(_long_run())
	print("FOUNDATION PASS")
	quit()


func _dynamic(ids):
	var pack = F.blank()
	pack["规则群"]["往来"] = true
	pack["关系"] = [["同盟","国家",ids[0],ids[1]]]
	pack["特性"]["商队"] = {"类别":"国家","对象":[ids[0]]}
	pack["属性"]["国家"] = {"水晶":10}
	var laws = pack["规律"]
	laws["换取"] = F._rule("决策","往来","水晶","B.水晶")
	laws["换取"].merge({"关系":"同盟","特性":"商队"})
	laws["开采"] = F._rule("决策","往来","水晶","2")
	laws["分工"] = F._rule("决策","往来","研究","100")
	laws["繁衍"] = F._rule("生死","往来","出生","1","1",1)
	var w = _start(pack)
	var one = ids[0]
	var two = ids[1]
	var edge = ["同盟",["country",one],["country",two]]
	var cut = {"op":"断开","target":edge,"source":"断交"}
	var restore = {"op":"建立","target":edge,"source":"建交"}
	var before = Records.fingerprint(w)
	var without = w.preview_evolution([cut])
	assert(without.ok and without.civil.values["国家"][one]["水晶"]==12 and Records.fingerprint(w)==before)
	assert(not w.apply_evolution([restore]).ok and before==Records.fingerprint(w))
	w.step()
	assert(w.nations[one].shares==[0,0,100] and w.annual.births>0)
	assert(w.local_state.foundation["国家"][one]["水晶"]==22)
	assert(w.apply_evolution([cut]).ok)
	w.step()
	assert(w.local_state.foundation["国家"][one]["水晶"]==24)
	assert(not w.evolution_state.graph.links)
	w.step()
	assert(w.local_state.foundation["国家"][one]["水晶"]==26)
	assert(w.apply_evolution([restore]).ok)
	w.step()
	assert(w.local_state.foundation["国家"][one]["水晶"]==44)
	var saved = Records.restore(Records.store(w))
	assert(saved and saved.history==w.history)
	var fork = Records.branch(saved,2)
	assert(fork and not fork.evolution_state.graph.links)
	fork.step()
	fork.step()
	assert(fork.local_state.foundation["国家"][one]["水晶"]==28)
	assert(w.local_state.foundation["国家"][one]["水晶"]==44)
	print("CIVIL RELATIONS PASS")
	return true


func _combined():
	var base = _start(F.blank())
	var hosts = F.Live.registry(map,base.races)
	var pack = F.example()
	pack["规律"]["分工协作"] = F._rule("决策","政务","信仰","1")
	pack["规律"]["分工协作"]["特性"] = "协作耕种"
	var cid = base.order[0]
	var t = base.capital_site(cid)
	var sid = base.local_state.tiles[t].people.keys().front()
	pack["特性"]["汲能"]["对象"] = hosts.species.keys().filter(func(id): return id!=sid)
	var setup = base.world_setup.duplicate(true)
	setup.civil_laws = pack
	setup.evolution_traits = F.Live.preset(hosts)
	setup.tile_laws = preload("res://simulation/tiles/laws/landscape.gd").shards(map)
	var w = Sim.new(false)
	assert(w.set_world(setup) and w.configure(base.races,base.order))
	w.start_recorded(base.master)
	var site = ["site","能量站"]
	var link = ["汲能",site,["species",sid]]
	assert(w.apply_evolution([{"op":"产生","target":site,"source":"建站"},{"op":"建立","target":link,"source":"连接"}]).ok)
	assert(w.take(cid))
	var first = Records.fingerprint(w)
	var cut = [{"op":"断开","target":link,"source":"停供"}]
	var trial = w.preview_evolution(cut)
	assert(trial.ok and trial.civil.need>0 and Records.fingerprint(w)==first)
	assert(w.apply_evolution(cut).ok and w.hand.undo(w) and Records.fingerprint(w)==first)
	assert(w.apply_evolution(cut).ok)
	w.hand.finish(w)
	assert(w.annual.need>0 and w.local_state.foundation["国家"][cid]["信仰"]==3)
	assert(w.local_state.foundation["种族"][t][sid]["魔力"]==10)
	var saved = Records.restore(Records.store(w))
	assert(saved and saved.history==w.history)
	print("CIVIL COMBINED PASS")
	return true


func _trade(ids):
	var w = _start(F.trade(ids))
	var original = Records.fingerprint(w)
	var preview = w.Regional.run(w)
	assert(preview.ok and preview.state.foundation["国家"][ids[0]]["累计赠出"]==5)
	assert(Records.fingerprint(w)==original)
	w.step()
	var values = w.history[1].foundation
	assert(values["国家"][ids[0]]["工艺"]==10 and values["国家"][ids[0]]["累计赠出"]==5)
	assert(is_equal_approx(values["国家"][ids[0]]["晶石"],1.0))
	assert(is_equal_approx(values["国家"][ids[1]]["晶石"],5.8))
	for row in values["种族"][w.capital_site(ids[0])].values(): assert(row["技艺"]==1)
	var disconnect = {"op":"断开","source":"停止援建","target":["互助",["country",ids[0]],["country",ids[1]]]}
	assert(w.apply_evolution([disconnect]).ok)
	w.step()
	assert(w.local_state.foundation["国家"][ids[0]]["累计赠出"]==5)
	var copy = Records.restore(Records.store(w))
	assert(copy and copy.history==w.history)
	var fork = Records.branch(copy,1)
	fork.step()
	assert(fork.local_state.foundation["国家"][ids[0]]["累计赠出"]==5.5)
	print("CIVIL TRADE PASS")
	return true


func _routes(ids):
	var caps = {}
	for t in map.land:
		if map.land[t]=="水域": continue
		for other in map.near[t]:
			if map.land[other]!="水域":
				caps = {ids[0]:t,ids[1]:other}
				break
		if caps: break
	assert(caps.size()==2)
	for closed in [false,true]:
		var p = F.blank()
		p["规则群"] = {"迁居":true,"门户":closed}
		p["规律"]["远行"] = F._rule("迁居","迁居","迁出","2")
		p["规律"]["边界"] = F._rule("决策","门户","拒绝入境","1")
		var w = Sim.new(false)
		assert(w.set_world({"regions":map,"capitals":caps,"variant":"ruling","habitat":Sim.Habitat.defaults(),"civil_laws":p}))
		assert(w.configure_templates(ids.slice(0,2)))
		w.start(map.key)
		var trial = w.Regional.run(w)
		w.step()
		assert(w.annual.pop_before==w.annual.pop_after and not w.annual.foundation.errors)
		assert(w.annual.migrants==trial.world.migrants and (w.annual.migrants==0)==closed,str(w.annual.foundation.migration))
		assert(Records.restore(Records.store(w)).history==w.history)
	print("CIVIL ROUTES PASS")
	return true


func _sites():
	var p = F.blank()
	p["规则群"]["边界"]=true
	p["规律"]["考察"] = F._rule("决策","边界","探索","1")
	p["规律"]["排除"] = F._rule("选址","边界","排除","A.探索中")
	p["规律"]["支援"] = F._rule("选址","边界","加分","A.本国邻区+10")
	var w = _start(p)
	w.step()
	assert(w.annual.foundation.has("sites") and not w.annual.foundation.errors)
	for choices in w.annual.foundation.sites.values():
		for scores in choices.values():
			assert(scores.explore.excluded and scores.explore.score>10)
	for cid in w.order: assert(w.nations[cid].explored.is_empty())
	print("CIVIL SITE SELECTION PASS")
	return true


func _legacy():
	var p = F.blank()
	p.format = F.LEGACY
	p["属性"]["国家"] = {"住房":5}
	p["规则群"]["留存"] = true
	p["规律"]["增加"] = F._rule("决策","留存","住房","A.住房")
	p["规律"]["食物"] = F._rule("供养","留存","口粮率","100")
	var w = _start(p)
	w.step()
	assert(w.local_state.foundation["国家"][w.order[0]]["住房"]==10)
	assert(not w.annual.foundation.has("migration") and w.annual.need>0)
	assert(Records.restore(Records.store(w)).history==w.history)
	print("CIVIL LEGACY PASS")
	return true


func _edge_cases():
	var p = F.blank()
	p["规则群"]["临界"] = true
	p["规律"]["消逝"] = F._rule("生死","临界","死亡","2*A.人口")
	var w = _start(p)
	w.step()
	assert(not w.annual.pop_after and w.owners.size()==3 and not w.annual.falls)
	w.step()
	assert(w.owners.size()==3 and w.history.size()==3)
	p["规律"]["消逝"]["公式"] = "B.人口"
	assert(not F.prepare(p,F.Live.registry(map,{})).ok)
	p["规律"]["消逝"]["公式"] = "1/(A.人口-A.人口)"
	w = _start(p)
	w.step()
	assert(w.annual.foundation.errors and not w.annual.deaths)
	var example = F.example()
	example["属性"]["种族"]["魔力"] = 0
	w = _start(example)
	w.step()
	assert(w.annual.deaths>0 and not w.annual.pop_after and not w.owners)
	print("CIVIL LIMITS PASS")
	return true


func _long_run():
	var w = _start(F.standard())
	for n in 24:
		if not w.owners: break
		w.step()
		assert(w.history.size()==n+2 and not w.annual.foundation.errors)
		assert(w.annual.pop_before+w.annual.births-w.annual.deaths==w.annual.pop_after)
	print("CIVIL ANNUAL PASS ",w.turn-1," years")
	return true
