extends SceneTree
const Case = preload("res://tests/world_basis.gd")
const Model = Case.Model
const Rules = Model.Templates
const Records = Case.Records


static func example():
	var pack = Model.defaults()
	pack.templates.clear()
	pack.metrics.metric_magic = "魔力强度"
	pack.effects.charge = Model.Effects.row("充能","metric_magic","A.科技 * 5")
	pack.stores.custom_coin = Model.store_row("金币")
	var a = Rules.row("exchange")
	a.name = "炼金"
	a.conditions = [{"key":"metric_magic","op":"≥","value":20.0}]
	a.costs = {"food":6.0,"ore":1.0}
	a.gains = {"custom_coin":3.0}
	pack.templates.act_gold = a
	pack.actions.act_gold = "A.魔力强度 - A.金币 * 10"
	return pack


func _initialize():
	var data = example()
	data = JSON.parse_string(JSON.stringify(data))
	var issue = Model.problem(data,Case.Sim.Production.defaults())
	assert(not issue,str(issue))
	var w = Case.make(data)
	var c = w.nations.tuomatou
	assert(w.take(c.id))
	var home = c.land.front()
	var initial = Records.fingerprint(w)
	assert(w.hand.problem(w,"explore",home))
	assert(not w.hand.act(w,["expand",home]))
	var before = c.food
	assert(not w.hand.problem(w,"act_gold",home),w.hand.problem(w,"act_gold",home))
	assert(w.hand.act(w,["act_gold",home]))
	assert(c.food==before-6 and w.local_state.tiles[home].food==c.food and c.goods["金币"]==3)
	assert(w.hand.undo(w) and Records.fingerprint(w)==initial)
	assert(w.hand.act(w,["act_gold",home]))
	var restored = Records.restore(Records.store(w))
	assert(restored and Records.fingerprint(restored)==Records.fingerprint(w))
	w.hand.finish(w)
	var entry = w.journal.pages[1][c.id].filter(func(e):return e.evidence.rule=="world.action").front()
	assert(entry.data.summary.contains("炼金") and entry.evidence.inputs.conditions[0].actual==20)
	assert(Records.intervene(w,entry))
	assert(preload("res://game/history/ui/evidence_reader.gd").sections(entry,w.races).size()>=2)
	var auto = Case.make(data)
	auto.step()
	assert(auto.nations.tuomatou.goods["金币"]==3)
	assert(Records.restore(Records.store(auto)))
	data.templates.act_gold.conditions[0].value = 100
	var blocked = Case.make(data)
	blocked.step()
	assert(blocked.nations.tuomatou.goods["金币"]==0)
	data.templates.clear()
	data.actions.clear()
	var empty = Case.make(data)
	empty.step()
	assert(empty.nations.tuomatou.explored.is_empty())
	assert(Records.restore(Records.store(empty)).basis.templates.is_empty())
	data.templates.act_claim = Rules.row("expand")
	var claim = data.templates.act_claim
	claim.explored = false
	claim.mode = "always"
	claim.party = 7.0
	claim.threshold = 0.0
	claim.source = 0.0
	claim.sea_food = 0.0
	claim.costs = {"food":5.0}
	data.templates.act_move = Rules.row("move")
	data.templates.act_move.party = 6.0
	var other = Case.make(data)
	assert(other.take("tuomatou"))
	c = other.nations.tuomatou
	var t = other.near[c.land.front()].filter(func(k):return not other.hand.problem(other,"act_claim",k)).front()
	var pop = c.pop
	assert(other.hand.act(other,["act_claim",t]))
	assert(c.land.size()==2 and c.pop==pop)
	assert(other.hand.act(other,["act_move",t]))
	assert(c.pop==pop and other.Regional.Growth._population(other.local_state.tiles[t])==13)
	other.hand.finish(other)
	assert(Records.restore(Records.store(other)))
	assert(preload("res://game/history/history_links.gd").new().build(other.journal.pages,1).entries)
	var bad = data.duplicate(true)
	bad.templates.act_claim.ap = 0
	assert(Model.problem(bad,Case.Sim.Production.defaults()))
	bad = example()
	bad.metrics.clear()
	assert(Model.problem(bad,Case.Sim.Production.defaults()))
	_probabilities()
	_sea()
	print("ACTION TEMPLATES PASS")
	quit()


func _probabilities():
	var pack = example()
	var a = pack.templates.act_gold
	a.mode = "chance"
	a.chance = 0
	a.priority = 0
	var w = Case.make(pack)
	assert(w.take("tuomatou"))
	var c = w.nations.tuomatou
	var dice = w.dice
	var stock = c.food
	assert(w.hand.act(w,["act_gold",""]))
	assert(c.food==stock-6 and c.goods["金币"]==0 and w.dice==dice+1)
	assert(w.hand.undo(w) and w.dice==dice)
	a.mode = "roll"
	a.metric = "metric_magic"
	var roll = Case.make(pack)
	assert(roll.take("tuomatou") and roll.hand.act(roll,["act_gold",""]))
	assert(roll.nations.tuomatou.goods["金币"]==3)
	var manual = Case.make(pack)
	manual.step()
	assert(manual.nations.tuomatou.goods["金币"]==0)
	a.priority = 30
	var civil = Case.make(pack,Case.Sim.Foundation.F.blank())
	civil.step()
	assert(civil.nations.tuomatou.goods["金币"]==3)
	assert(Records.restore(Records.store(civil)))
	var slot = Records.read_slot(Records.store(Case.make(Model.defaults())))
	slot.world_setup.basis.erase("templates")
	slot.world_setup.basis.erase("metrics")
	assert(Records.restore_data(slot))


func _sea():
	var pack = example()
	var a = Rules.row("explore")
	a.name = "魔法远航"
	a.area = "sea"
	a.mode = "always"
	a.sea_metric = "metric_magic"
	a.multiplier = 0
	a.threshold = 100
	pack.templates = {"act_sail":a}
	pack.actions = {}
	var map = Case.Sim.RegionWorld.new()
	var w = Case.Sim.new(false)
	var params = w.cfg.world_maps.regional
	map.build_legacy("云海",int(params.sea),int(params.hills),int(params.default_count),params)
	map.enable_waters()
	var target = map.land.keys().filter(func(t):return map.is_water(t) and map.near[t].any(func(n):return not map.is_water(n))).front()
	var port = map.near[target].filter(func(n):return not map.is_water(n)).front()
	for threshold in [100,1]:
		a.threshold = threshold
		var sea = Case.Sim.new(false)
		assert(sea.set_world({"regions":map,"capitals":{"tuomatou":port},"basis":pack}))
		assert(sea.configure_templates(["tuomatou"]))
		sea.start(map.key)
		assert(sea.take("tuomatou"))
		assert(sea.hand.problem(sea,"act_sail",port))
		var issue = sea.hand.problem(sea,"act_sail",target)
		if threshold==100: assert("魔力强度" in issue,str(issue))
		else:
			assert(not issue,str(issue))
			assert(sea.hand.act(sea,["act_sail",target]))
			assert(sea.nations.tuomatou.explored[target]==1)
			assert(Records.restore(Records.store(sea)))
