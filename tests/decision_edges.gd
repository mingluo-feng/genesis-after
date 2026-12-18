extends SceneTree
const S = preload("decision_samples.gd")
const D = preload("res://simulation/decision/choice.gd")
const F = D.F


func _reorder():
	var pair = S.workshop()
	var pack = pair[0]
	pack.decision = pair[1]
	var world = S.Case.make(pack)
	world.step()
	var chosen = world.decision_reports.tuomatou.selected
	for key in ["templates","stores"]:
		var reversed = {}
		var keys = pack[key].keys()
		keys.reverse()
		for id in keys: reversed[id] = pack[key][id]
		pack[key] = reversed
	pack.templates.act_a.name = "划拨"
	pack.templates.act_b.name = "约定"
	pack.stores.custom_a.name = "清水"
	pack.stores.custom_b.name = "乙料"
	pack.decision.relations.lease = "许可"
	var other = S.Case.make(pack)
	other.step()
	assert(other.decision_reports.tuomatou.selected==chosen)
	assert(other.nations.tuomatou.goods==world.nations.tuomatou.goods)
	assert(S.Records.restore(S.Records.store(other)))
	# 普通关系与归属分开。换成另一种合法关系，旧行动不再命中。
	pack.decision.relations.second = "签证"
	pack.decision.recipes.mill.scope = "second"
	var broken = S.Case.make(pack)
	broken.step()
	assert(not broken.decision_reports.tuomatou.selected.id)
	assert(broken.nations.tuomatou.goods.custom_a==1)
	assert(broken.nations.tuomatou.balance.supply.consumed.custom_a.gap==60)
	pack.decision.operations.act_a = ["migrate","owner"]
	assert(S.Model.problem(pack,S.Sim.Production.defaults()))


func _competition():
	var pair = S.workshop()
	var pack = pair[0]
	pack.decision = pair[1]
	pack.decision.recipes.mill.workers = 2
	pack.decision.recipes.other = pack.decision.recipes.mill.duplicate()
	pack.stores.custom_b.start = 300
	var w = S.Case.make(pack)
	var c = w.nations.tuomatou
	assert(w.take(c.id))
	var t = w.near[c.land.front()].filter(func(k):return not w.hand.problem(w,"act_a",k)).front()
	assert(w.hand.act(w,["act_a",t]))
	assert(w.hand.problem(w,"act_a",t))
	assert(w.hand.act(w,["mobilize",1]))
	var b = w.Regional.run(w).budgets[c.id]
	var total = 0
	var spent = 0
	for row in b.supply.processing.values():
		total += row.workers
		spent += row.spent
	assert(total+b.power+b.mobilization.workers==c.pop and total==2*spent)
	assert(spent<=300 and b.goods.custom_b==300-spent)
	w.hand.finish(w)
	assert(c.balance.supply==b.supply)


func _routes():
	var w = S.harbor()
	var c = w.nations.tuomatou
	var destination = c.explored.keys().front()
	var ok = F.branch(w,c,"expand",destination,true)
	var tile = ok.state.tiles[destination]
	tile.food = 500
	tile.near = []
	var result = F.estimate(w,F.project(w,ok.country,ok.state),c.shares)
	assert(not result.routes and result.needs.food.gap>0)
	var h = c.land.front()
	assert(result.rows[h].cap<result.rows[h].potential)
	var start = w.local_state.tiles[h].people
	for id in start: start[id] = 3 if id==start.keys().front() else 0
	w.Regional.sync(w.local_state,c,w)
	assert(S.T.problem_at(w,c,"expand",destination,{},{}))


func _switches():
	var pack = S.Model.defaults()
	pack.decision = S.Model.Supply.defaults()
	pack.weights = {"farm":"0","mine":"100","lab":"0"}
	var w = S.harbor(pack)
	var c = w.nations.tuomatou
	var r = D.decide(w,c,w.decision_index,{},true)
	assert(r.selected.shares==[0,100,0] and not r.selected.id)
	w.basis.decision.weights = "target"
	r = D.decide(w,c,w.decision_index,{},true)
	assert(r.selected.shares[0]>0 and not r.selected.id)
	var parts = S.workshop()
	parts[0].decision = parts[1]
	parts[0].decision.countries = {"tuomatou":{"shares":{"farm":80,"mine":20,"lab":0}}}
	w = S.Case.make(parts[0])
	w.step()
	var entries = w.journal.pages[1].tuomatou
	var plan = entries.filter(func(e):return e.kind=="plan").front()
	var control = S.Records.intervene(w,plan)
	assert(control and control.nations.tuomatou.has("rights") and control.nations.tuomatou.shares[0]==65)
	assert(control.hand.act(control,["shares",[60,20,20]]))
	control.hand.finish(control)
	assert(w.nations.tuomatou.shares[0]==80 and control.nations.tuomatou.shares[0]==60)
	assert(S.Records.restore(S.Records.store(control)))
	var civil = S.Case.make(parts[0],S.Sim.Foundation.F.blank())
	civil.step()
	assert(civil.nations.tuomatou.has("rights") and S.Records.restore(S.Records.store(civil)))


func _direct():
	var pair = S.workshop()
	var pack = pair[0]
	pack.decision = pair[1]
	pack.decision.recipes.clear()
	pack.templates.clear()
	pack.decision.operations.clear()
	var sectors = S.Sim.Production.defaults()
	sectors.rows.append({"id":"wave","work":"direct","name":"水场","outputs":{"潮露":100}})
	var w = S.Case.make(pack,{},sectors)
	w.step()
	var c = w.nations.tuomatou
	assert(c.shares[3]==20 and c.balance.supply.consumed.custom_a.gap==0,str(c.shares))
	assert(c.goods.custom_a==1 and S.Records.restore(S.Records.store(w)))


func _initialize():
	_reorder()
	_competition()
	_routes()
	_switches()
	_direct()
	print("DECISION EDGES PASS")
	quit()
