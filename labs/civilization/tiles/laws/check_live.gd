extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Native = preload("res://simulation/tiles/laws/landscape.gd")
const Laws = preload("res://simulation/tiles/laws/regional.gd")
const P = preload("res://simulation/tiles/laws/presets.gd")


func _initialize():
	var base = Sim.new()
	base.start("云海")
	var map = base.geography
	var pack = Native.build(map)
	assert(not Laws.problem(pack,map) and pack.space.size()==map.land.size())
	assert(JSON.parse_string(JSON.stringify(pack))==base.world_setup.tile_laws)
	var home = base.capital_site(base.order[0])
	_replace_actions(base,pack,home)
	var empty = _make(base,P.empty())
	empty.step()
	assert(empty.history[1].tile_laws.state.is_empty())
	for site in empty.history[1].surface.values():
		assert(site.water==0 and site.rain==0 and site.cover==0 and site.percent==100)
	var initial = base.history[0].duplicate(true)
	var original = _make(base,pack)
	for i in 3:
		base.step()
		original.step()
		assert(original.history.back()==base.history.back())
	assert(base.history[0]==initial)
	var saved = Records.restore(Records.store(base))
	assert(saved and saved.history==base.history)
	var before = Records.fingerprint(base)
	var fork = Records.branch(base,1)
	fork.step()
	assert(fork.history.back()==base.history[2] and Records.fingerprint(base)==before)
	var invalid=pack.duplicate(true)
	invalid.objects[0].scope="@不存在"
	assert(not _valid(base,invalid))
	invalid=pack.duplicate(true)
	invalid.rules[0].effects[0].dst="A.种子降雨"
	assert(not _valid(base,invalid))
	var dry=pack.duplicate(true)
	for r in dry.rules:
		if r.name=="降水": r.effects[0].amount="77"
	for e in dry.links:
		if e.name=="覆盖" and e.to==home: e.start=false
	for g in dry.groups:
		if g.name!="气象": g.enabled=false
	var changed=_make(base,dry)
	changed.step()
	for t in changed.history[1].surface:
		var row=changed.history[1].surface[t]
		assert(row.rain==(0 if t==home else 77))
		assert(row.water==60 and not row.pool and row.percent==100)
		assert(changed.history[1].tile_laws.processes.get(t,{"触发":{}})["触发"].values().all(func(g):return g=="气象"))
	_custom(base,home)
	var crystal=_make(base,Native.shards(map))
	crystal.step()
	assert(crystal.history[1].tile_laws.state[home]["晶砂"]>0)
	assert(crystal.history[1].surface[home].rain==0 and crystal.history[1].tile_laws.processes[home]["触发"].has("晶雨"))
	assert(crystal.surface_cycle.forecast.local[home].cover==crystal.history[1].surface[home].cover+50)
	_large(base)
	print("LIVE LAWS PASS default parity / replacement / conditional effects / monthly / replay / branch")
	quit()


func _replace_actions(base,pack,home):
	var p=pack.duplicate(true)
	for a in p.actions:
		assert(a.effects.all(func(e):return e.op in Laws.World.OPS))
	for g in p.groups: g.enabled=g.name in ["气象","水循环"]
	for r in p.rules:
		r.enabled=r.name in ["降水","降水入地","入渗","蒸散"]
		if r.name=="降水": r.effects[0].amount="100"
		if r.name=="入渗":
			r.effects[0]=P.invoke("晶雨凝结")
			r.name="化雨"
		if r.name=="蒸散": r.name="光解"
	for a in p.actions:
		if a.name=="蒸散": a.effects[0].amount="A.入渗量/2"
		if a.name=="入渗":
			a.name="晶雨凝结"
			a.effects[0].amount="20*A.面积"
			a.effects.append(P.effect("增加","","A.晶粒","A.年降雨/4"))
	p.fields.append(P.field("晶粒"))
	var w=_make(base,JSON.parse_string(JSON.stringify(p)))
	w.step()
	var page=w.history[1]
	var area=page.tile_laws.state[home]["面积"]
	assert(page.surface[home].water==70 and page.surface[home].pool==80)
	assert(page.tile_laws.state[home]["晶粒"]==25 and page.tile_laws.state[home]["蒸发量"]==10*area)
	assert(w.surface_cycle.law_system.read_page(page.tile_laws)==w.surface_cycle.law_system.current)
	assert(Records.restore(Records.store(w)).history==w.history)
	print("COMPOSED SURFACE PASS")


func _custom(base,home):
	var p = P.empty()
	p.time_unit="月"
	p.fields=[P.field("余辉"),P.field("晶壤"),P.field("晶林"),P.field("霜害"),P.field("晶露")]
	p.outputs={"地力":"晶壤","植被":"晶林","旱损":"霜害","地表水":"晶露"}
	p.objects=[P.object("光潮","天象",{"余辉":120}),P.object("晶原","晶体",{"晶壤":30,"晶林":50,"霜害":0,"晶露":5})]
	p.objects[1].scope="@"+home
	p.links=[P.link("照耀","光潮","晶原")]
	p.rules=[P.rule("凝晶","照耀","天象","晶体",[P.condition("A.余辉",">","0")],
		[P.effect("减少","A.余辉","","10"),P.effect("增加","","B.晶壤","2"),
		P.effect("增加","","B.晶露","1"),P.effect("增加","","B.霜害","3")])]
	var w = _make(base,p)
	p.objects[0].values["余辉"]=0
	assert(w.world_setup.tile_laws.objects[0].values["余辉"]==120)
	assert(w.surface_cycle.effects[home].soil==54 and w.surface_cycle.effects[home].percent==64)
	w.step()
	var frame = w.history[1]
	assert(frame.tile_laws.tick==12 and frame.tile_laws.events.size()==48)
	assert(frame.tile_laws.state["光潮"]["余辉"]==0 and frame.surface[home].pool==17)
	assert(frame.surface[home].rain==0 and frame.surface[home].percent==64)
	assert(roundi(frame.tile_laws.state["晶原"]["晶壤"])==frame.tiles[home].land_state.soil)
	assert(Records.restore(Records.store(w)).history==w.history)
	p.objects[0].values["余辉"]=120
	p.rules[0].effects[0].amount="1 / (T.月份 - 6)"
	var broken = _make(base,p)
	broken.step()
	var last = broken.history[1].tile_laws
	assert(last.error and not last.events and not last.tick and last.state["光潮"]["余辉"]==120)
	assert(broken.history[1].surface[home].rain==0)
	var mist = P.mist()
	mist.objects[1].scope="@"+home
	var fog=_make(base,mist)
	fog.step()
	for op in ["产生","建立","断开","消亡"]:
		assert(fog.history[1].tile_laws.events.any(func(e):return e.op==op))


func _large(base):
	var large = Sim.RegionWorld.new()
	large.build("全图",0,58,240,base.cfg.world_maps.regional)
	large.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var full = Native.build(large)
	assert(full.space.size()==large.land.size() and not Laws.problem(full,large))
	assert(Laws.problem(base.world_setup.tile_laws,large))
	var live = Sim.new(false)
	var ocean = large.deep.keys()[0]
	full.rules[0].effects[0].amount="410"
	assert(live.set_world({"regions":large,"habitat":Sim.Habitat.defaults(),"tile_laws":full}))
	assert(live.configure(base.races,base.order))
	live.start(large.key)
	live.step()
	var page=live.history[1]
	assert(page.tile_laws.state[ocean]["年降雨"]==410 and page.habitat.conditions[ocean].rain==410)
	assert(Records.restore(Records.store(live)).history==live.history)
	print("FULL MAP PASS ",full.space.size())


func _valid(base,pack):
	return Sim.new(false).set_world(base.world_setup.merged({"tile_laws":pack},true))


func _make(base,pack):
	var w = Sim.new(false)
	assert(w.set_world(base.world_setup.merged({"tile_laws":pack},true)))
	assert(w.configure(base.races,base.order))
	w.start_recorded(base.master)
	return w
