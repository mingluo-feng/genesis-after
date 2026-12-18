extends SceneTree
const Case = preload("res://tests/world_production.gd")
const Sim = Case.Sim
const Model = Sim.WorldBasis
const Records = Case.Records


static func rules():
	var data = Model.defaults()
	data.stores.points.merge({"start":4,"cap":6,"change":"1 + A.灵性"},true)
	data.stores.ore.change = "A.灵性 * 2"
	data.stores.food.change = "-5"
	data.stores.beast.change = "2"
	data.stores.research.start = 1
	data.stores.custom_mana = {"name":"魔力","start":4,"cap":12,"change":"A.灵性 * 2"}
	data.skills.custom_spirit = {"name":"灵性","start":1,"change":"0","cap":3,"cost":2,"enabled":true,"priority":"A.魔力"}
	data.skills.tech.cost = 2
	data.skills.culture.enabled = false
	data.skills.culture.change = "-1"
	data.actions = {"explore":"0","expand":"0"}
	data.weights = {"farm":"A.人口","mine":"0","lab":"0"}
	return data


static func make(data,laws={},production=Sim.Production.defaults(),country=null):
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	var regional = w.cfg.world_maps.regional
	map.build_tiles("渔港",int(regional.sea),int(regional.hills),60,regional)
	var options = {"regions":map,"basis":data,"production":production}
	if laws: options.civil_laws = laws
	assert(w.set_world(options))
	assert(w.configure({"tuomatou":country if country else w.Packs.builtin("tuomatou").duplicate(true)}))
	w.start("渔港")
	return w


func _initialize():
	var data = rules()
	assert(not Model.problem(data,Sim.Production.defaults()),str(Model.problem(data,Sim.Production.defaults())))
	var bad = data.duplicate(true)
	bad.skills.custom_spirit.cost = 0
	assert(Model.problem(bad,Sim.Production.defaults()))
	bad = data.duplicate(true)
	bad.stores.food.change = "A.不存在"
	assert(Model.problem(bad,Sim.Production.defaults()))
	var w = make(data)
	var c = w.nations.tuomatou
	assert(c.points==4 and c.goods["魔力"]==4 and c.abilities.custom_spirit==1)
	assert(w.take(c.id))
	assert(not w.hand.act(w,["invest","culture"]))
	assert(w.hand.act(w,["invest","custom_spirit"]))
	assert(c.points==2 and c.abilities.custom_spirit==2)
	assert(w.hand.act(w,["invest","tech"]))
	assert(c.points==0 and not w.hand.act(w,["invest","custom_spirit"]))
	var before = Records.fingerprint(w)
	var b = w.preview(c,c.shares)
	assert(Records.fingerprint(w)==before)
	assert(b.upgrade.total==3 and b.goods["魔力"]==8 and b.basis.changes.ore.actual==4)
	var restored = Records.restore(Records.store(w))
	assert(restored and Records.fingerprint(restored)==before)
	var old = c.culture
	w.hand.finish(w)
	assert(c.goods["魔力"]==8 and c.points==3 and c.culture==old-1)
	assert(c.food==b.food and c.ore==b.ore and w.local_state.growth.accounts[c.id].points==3)
	for event in w.journal.pages[1][c.id]:
		if event.kind=="invest": assert("custom_" not in Case.Journal.describe(event))
		for account in event.evidence.get("accounts",{}).values():
			var total = account.flows.values().reduce(func(a,v):return a+v,account.before)
			assert(is_equal_approx(total,account.after),str(account))
	w.step()
	assert(c.shares==[100,0,0] and c.abilities.custom_spirit==3 and c.goods["魔力"]==12)
	assert(w.local_state.growth.accounts[c.id].points==c.points)
	restored = Records.restore(Records.store(w))
	assert(restored and restored.history==w.history and Records.fingerprint(restored)==Records.fingerprint(w))
	var fork = Records.branch(w,1)
	assert(fork and fork.basis.skills.custom_spirit.name=="灵性" and fork.history[1]==w.history[1])
	var cap = rules()
	cap.skills.tech.cap = 2
	cap.stores.points.start = 0
	cap.stores.points.change = "0"
	cap.stores.food.ration = 50
	cap.stores.food.fresh_loss = 0
	cap.stores.food.old_loss = 0
	cap.stores.ore.tools = 0
	cap.stores.ore.study = 0
	cap.stores.food.change = "-999999"
	cap.stores.ore.change = "-999999"
	cap.stores.custom_mana.change = "A.矿产"
	var capped = make(cap)
	var small = capped.nations.tuomatou
	assert(small.points==0 and small.tech==2 and capped.local_state.countries[small.id].tech==2)
	capped.step()
	assert(small.points==0 and small.food==0 and small.ore==0)
	assert(small.balance.eat==150 and small.balance.spoilage==0)
	assert(small.balance.farm_cost==0 and small.balance.study_cost==0)
	assert(small.goods["魔力"]==minf(12,4+small.balance.basis.inputs["矿产"]))
	var auto = make(rules())
	auto.step()
	var nation = auto.nations.tuomatou
	assert(nation.abilities.custom_spirit==3 and nation.points==4 and nation.land.size()==1)
	var civil = make(rules(),Sim.Foundation.F.blank())
	civil.step()
	assert(civil.nations.tuomatou.abilities.custom_spirit==3 and civil.nations.tuomatou.shares==[100,0,0])
	var producer = Sim.Production.defaults()
	producer.rows[0].outputs["魔力"] = 1
	var market = make(rules(),{},producer)
	var budget = market.preview(market.nations.tuomatou,[100,0,0])
	assert(budget.goods["魔力"]==9 and budget.products["魔力"]==3)
	assert(small.food==capped.annual.food_after and capped.annual.basis_food<0)
	print("WORLD BASIS PASS")
	quit()
