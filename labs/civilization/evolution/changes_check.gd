extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Live = Sim.Evolution
var a = ["site","北部农会"]
var b = ["site","山谷站"]
var meet = ["联络",a,b]


func _initialize():
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("联络",0,58,60,w.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var ids = w.catalog.initial.slice(0,3)
	assert(w.configure_templates(ids))
	var pack = Live.preset(Live.registry(map,w.races))
	pack.traits["供餐"] = {"group":"代谢","kind":"cohort","rules":{"共餐":{"port":"need_percent","amount":"-30"}}}
	w = Sim.new(false)
	assert(w.set_world({"regions":map,"variant":"ruling","habitat":Sim.Habitat.defaults(),"evolution_traits":pack}))
	assert(w.configure_templates(ids))
	w.start(map.key)
	var c = w.order[0]
	var t = w.capital_site(c)
	var sid = w.local_state.tiles[t].people.keys().front()
	var cohort = Live.District.cohort_id(t,sid)
	var service = ["供餐",a,["cohort",cohort]]
	var opening = w.world_setup.duplicate(true)
	var before = Records.fingerprint(w)
	var initial = w.Regional.run(w)
	var build = [_op("建立",service,"供餐"),_op("产生",a,"农会"),_op("产生",b,"建站"),_op("建立",meet,"交流")]
	var trial = w.preview_evolution(build)
	assert(trial.ok,str(trial.get("error","")))
	var reverse = build.duplicate(true)
	reverse.reverse()
	assert(trial == w.preview_evolution(reverse))
	assert(trial.report.sites[t].any(func(r):return r.get("provider")=="北部农会"))
	assert(before == Records.fingerprint(w) and not w.evolution_state and not w.commands)
	assert(w.apply_evolution(build).ok)
	build.clear()
	assert(w.evolution_state.graph.links.size()==2)
	assert(w.Regional.run(w).tiles[t].economy.need < initial.tiles[t].economy.need)
	assert(w.Regional.run(w,"",[],true).evolution == initial.evolution)
	assert(_saved(w))
	var bad = _op("建立",["供餐",b,["cohort",cohort]],"重复")
	before = Records.fingerprint(w)
	for batch in [[bad],[_op("消亡",["tile",t],"删地")],[_op("产生",a,"农会")],
			[_op("建立",["共用",a,["site","不存在"]],"无效"),_op("消亡",a,"移除")],
			[_op("断开",meet,"断"),_op("建立",meet,"开")],
			[_op("建立",["供餐",b,["cohort","不存在"]],"非法")]]:
		assert(not w.apply_evolution(batch).ok and Records.fingerprint(w)==before)
	w.step()
	assert(w.history[1].annual.evolution.changes[0].events.size()==4)
	assert(w.history[1].evolution.graph.links.size()==2 and not w.history[0].has("evolution"))
	assert(w.apply_evolution([_op("断开",meet,"中断")]).ok)
	assert(w.apply_evolution([_op("建立",meet,"重建")]).ok)
	var invalid = [_op("未知操作",b,"无效"),_op("消亡",a,"撤站")]
	assert(not w.preview_evolution(invalid).ok and not w.apply_evolution(invalid).ok)
	assert(w.evolution_state.graph.links.size()==2)
	assert(w.apply_evolution([_op("消亡",a,"撤站")]).ok)
	assert(w.evolution_state.graph.links.is_empty() and w.evolution_state.graph.objects==[b])
	assert(w.evolution_state.entries.back().events.filter(func(e):return e.implicit).size()==2)
	assert(not w.apply_evolution([_op("产生",a,"农会")]).ok)
	assert(w.apply_evolution([_op("产生",a,"新建")]).ok and not w.evolution_state.graph.links)
	w.step()
	assert(not w.history[2].annual.evolution.sites[t].any(func(r):return r.trait_id=="供餐"))
	assert(w.history[2].annual.evolution.sites[t].any(func(r):return r.trait_id=="协作耕种"))
	w.step()
	assert(not w.history[3].annual.evolution.sites.get(t,[]).any(func(r):return r.trait_id=="供餐"))
	assert(w.world_setup==opening)
	assert(_saved(w))
	var original = Records.fingerprint(w)
	var fork = Records.branch(w,1)
	assert(fork and fork.evolution_state.graph.links.size()==2 and not fork.evolution_state.used.has("撤站"))
	assert(fork.apply_evolution([_op("消亡",b,"分支撤站")]).ok)
	fork.step()
	assert(fork.history[2].evolution.graph.links==[service] and _saved(fork))
	assert(Records.fingerprint(w)==original)
	assert(_manual(w,c,service))
	var decisions = w.journal.pages[2][c].filter(func(e):return e.kind in ["invest","explore","expand","plan"])
	assert(decisions,str(w.journal.pages[2][c].map(func(e):return e.kind)))
	var replay = Records.intervene(w,decisions.front())
	assert(replay and replay.hand and replay.evolution_state.used.has("撤站"))
	assert(replay.evolution_state.graph.links.is_empty() and _saved(replay))
	assert(Records.fingerprint(w)==original)
	print("DYNAMIC EVOLUTION PASS | previews + services + cascade + fork + manual")
	quit()


func _manual(w,c,service):
	var manual = Records.branch(w,0)
	assert(manual and manual.take(c))
	var original = Records.fingerprint(manual)
	var build = [_op("产生",a,"建站"),_op("建立",service,"供餐")]
	var invalid = [_op("未知操作",a,"无效")]
	assert(not manual.apply_evolution(invalid).ok and not manual.hand.act(manual,["evolution",invalid]))
	assert(manual.apply_evolution(build).ok)
	assert(manual.evolution_state.graph.links==[service] and _saved(manual))
	assert(manual.hand.undo(manual) and Records.fingerprint(manual)==original)
	assert(not manual.apply_evolution([_op("产生",["country","伪造"],"禁止")]).ok)
	assert(Records.fingerprint(manual)==original)
	assert(manual.apply_evolution(build).ok)
	manual.hand.finish(manual)
	assert(manual.history[1].annual.evolution.changes.size()==1 and _saved(manual))
	return true


func _op(op,target,source):
	return {"op":op,"target":target,"source":source}


func _saved(w):
	var copy = Records.restore(Records.store(w))
	assert(copy,"恢复失败")
	assert(copy.history==w.history,"历史帧不一致")
	return Records.fingerprint(copy)==Records.fingerprint(w)
