extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Workshop = preload("res://game/world/workshop_map.gd")
const Records = preload("res://game/history/records.gd")
const Feedback = Sim.Packs.Species.Feedback


func rule(title,op,key,amount,to=""):
	return {"name":title,"enabled":true,"every":1,"until":0,"condition":"1","op":op,"field":key,"amount":amount,"to":to}


# 两地使用相同快照。申请可以共用来源，新增库存不能在同一步转出。
func _trial(rows):
	var f = Feedback.new()
	f.register("种族","s","林居者",{"feedback":rows})
	f.register("国家","c","田园",{"feedback":[rule("供给","增加属性","灵气","1")]})
	var model = {"modes":{"灵气":"存量","潮能":"存量"},"resets":[],"discrete":{}}
	var stock = {"灵气":6.0,"潮能":Feedback.World.MAX_VALUE-1.0}
	var values = {"东":stock,"西":stock.duplicate()}
	var laws = {"model":model,"roles":{},"current":{"error":"","state":values},
		"targets":{"东":["东"],"西":["西"]},"sources":{"东":["东"],"西":["西"]},"cells":{}}
	var site = {"people":{"s":4},"owner":"c","land_state":{"road":0,"cleared":0}}
	var result = {"year":1,"state":{"tiles":{"东":site,"西":{"people":{},"owner":""}}},
		"tiles":{"东":{"economy":{"harvest":0}}}}
	var surface = {"law_system":laws,"entities":null}
	f.advance(surface,result)
	var first = f.events.duplicate(true)
	var initial = values.duplicate(true)
	# 东地易主，居民移至西地，原有变化留在东地。
	site.owner = ""
	site.people.s = 0
	result.state.tiles["西"].people.s = 4
	result.year = 2
	f.advance(surface,result)
	assert(values["东"]==initial["东"] and not f.events.has("东"))
	return {"events":first,"initial":initial,"after":values,"second":f.events}


func _checks():
	var inactive = rule("未到期","增加属性","灵气","B.不存在")
	inactive.condition = "0"
	assert(_trial([inactive]).events["东"].size()==1)
	inactive.condition = "1"
	inactive.every = 2
	var scheduled = _trial([inactive])
	assert(scheduled.events["东"].size()==1 and scheduled.second["西"].size()==1)
	var rules = [rule("炼化","转移资源","灵气","6","潮能"),rule("消耗","减少属性","灵气","6"),
		rule("空值","增加属性","灵气","B.不存在"),rule("除零","增加属性","灵气","1/0")]
	var trial = _trial(rules)
	rules.reverse()
	assert(_trial(rules)==trial)
	assert(trial.initial["东"]["灵气"]==3 and trial.initial["东"]["潮能"]==Feedback.World.MAX_VALUE)
	assert(trial.after["西"]["灵气"]==2 and trial.second["西"].size()==4)
	for row in trial.events["东"]:
		if row.rule in ["空值","除零"]: assert(row.actual==0 and row.issue)
		if row.rule=="炼化": assert(row.actual==1 and row.issue)
	for r in rules: r.enabled = false
	var off = _trial(rules)
	assert(off.initial["东"]["灵气"]==7 and off.after["西"]["灵气"]==6 and not off.second)
	print("TILE FEEDBACK ORDER / REFUND / DISABLE / MIGRATION PASS")


func _initialize():
	_checks()
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build_tiles("林歌",0,58,80,w.cfg.world_maps.regional)
	var stock = {}
	var empty = {}
	for t in map.land:
		stock[t] = 9
		empty[t] = 0
	var laws = Workshop.bind_fields({},map,{"灵气":stock,"潮能":empty})
	var p = Sim.Packs.builtin(w.catalog.initial[0]).duplicate(true)
	p.id = "user_000000000000000000000001"
	var q = Sim.Packs.builtin(w.catalog.initial[1]).duplicate(true)
	q.id = "user_000000000000000000000002"
	var ex = Sim.Packs.with_entities().originium.duplicate(true)
	ex.id = "user_000000000000000000000003"
	ex.entity_rules.erase("contact")
	ex.entity_rules.erase("archive")
	ex.entity_rules.erase("entity_base")
	ex.entity_rules.feedback = [rule("沉积","增加属性","潮能","A.遗留量")]
	var profile = {"name":"林居者","description":"","traits":[]}
	var old = Sim.Packs.Species.key(profile)
	profile.feedback = [rule("共生","增加属性","植被","A.本族人口*0.01"),rule("采集","减少属性","灵气","12")]
	profile.feedback[0].condition = "100-B.植被"
	p.custom_species = profile
	p.species = Sim.Packs.Species.key(profile)
	assert(old!=p.species and p.species==Sim.Packs.Species.key(JSON.parse_string(JSON.stringify(profile))))
	p.feedback = [rule("炼化","转移资源","灵气","B.灵气*2","潮能"),rule("育林","产生实体","grove","3"),
		rule("轮作","减少属性","地力","5"),rule("禁改","增加属性","年降雨","2"),rule("提水","转移资源","地下水","10","土壤水")]
	p.feedback[2].until = 1
	var bad = p.feedback.duplicate(true)
	bad[0].amount = "A.本族人口"
	assert(Feedback.problem(bad,"国家") and not Feedback.problem(p.feedback,"国家"))
	var roster = {p.id:p,q.id:q,ex.id:ex}
	assert(w.set_world({"regions":map,"tile_laws":laws,"entities":Sim.EntityCatalog.defaults(),"habitat":Sim.Habitat.defaults()}))
	assert(w.configure(roster,roster.keys()),str(Sim.Packs.problem(p,w.catalog.templates.keys())))
	w.start(map.key)
	var t = w.capital_site(p.id)
	var other = w.capital_site(q.id)
	var saved = Records.fingerprint(w)
	var forecast = w.Regional.run(w)
	assert(forecast.ok and saved==Records.fingerprint(w) and not w.history[0].has("feedback"))
	var water = w.surface_cycle.law_system.pending.state[t].duplicate()
	var total = water["地下水"]+water["土壤水"]
	w.step()
	var frame = w.history[1]
	assert(frame.has("feedback"))
	var first = frame.feedback[t]
	var by_name = {}
	for row in first: by_name[row.rule] = row
	assert(is_equal_approx(by_name["采集"].actual,3.6) and is_equal_approx(by_name["炼化"].actual,5.4),str(first))
	assert(by_name["禁改"].issue and by_name["禁改"].actual==0)
	assert(by_name["轮作"].actual==5 and by_name["育林"].actual==3)
	assert(by_name.has("共生") and by_name["共生"].actual>0)
	var written = frame.tile_laws.state[t]
	assert(written["地下水"]+written["土壤水"]==total)
	assert(written["地下水"]==w.surface_cycle.state.tiles[t].groundwater)
	assert(written["土壤水"]==w.surface_cycle.state.tiles[t].nature.water)
	assert(written["土壤水"]==water["土壤水"]+by_name["提水"].actual)
	assert(written["图_灵气"]==0 and written["图_潮能"]>=5.4-0.00001)
	assert(roundi(written["地力"])==w.local_state.tiles[t].land_state.soil)
	assert(roundi(written["植被"]*10)==frame.surface[t].cover)
	assert(not frame.feedback.get(other,[]).any(func(row):return row.id==p.id))
	assert(frame.feedback.values().any(func(rows):return rows.any(func(row):return row.kind=="实体" and row.actual>0)))
	var before = w.snapshot()
	var watch = w.snapshot()
	watch.feedback[t].clear()
	assert(w.snapshot()==before)
	w.step()
	assert(not w.history[2].feedback.get(t,[]).any(func(row):return row.rule=="轮作"))
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.history==w.history)
	var branch = Records.branch(w,1)
	branch.step()
	assert(branch.history==w.history)
	print("TILE FEEDBACK PASS")
	quit()
