extends SceneTree
const S = preload("decision_samples.gd")
const F = preload("res://simulation/decision/forecast.gd")


func _initialize():
	var w = S.harbor()
	var c = w.nations.tuomatou
	var t = c.explored.keys().front()
	var prior = [w.local_state.duplicate(true),c.duplicate(true),w.dice,w.journal.serial,w.owners.duplicate()]
	var ok = F.branch(w,c,"expand",t,true)
	var no = F.branch(w,c,"expand",t,false)
	assert(no.country.moves==c.moves-1 and no.country.food==1 and no.country.land==c.land)
	var view = F.project(w,ok.country,ok.state)
	var result = F.estimate(w,view,c.shares)
	print("FORECAST ",result)
	assert(ok.receipt.settlers==75 and ok.country.pop==300 and result.rows[t].tasks[0]==49 and result.rows[c.land.front()].tasks[0]==146)
	assert(prior==[w.local_state,c,w.dice,w.journal.serial,w.owners])
	var base = F.project(w,c,w.local_state)
	for p in [c.shares,[100,0,0],[0,0,100]]:
		var est = F.estimate(w,base,p)
		var actual = w.Regional.run(w,c.id,p).budgets[c.id]
		print("ACTUAL ",p," ",est.harvest,"/",actual.harvest," gap ",est.needs.food.gap,"/",actual.short)
		assert(est.harvest==actual.harvest and est.needs.food.gap==actual.short)
	var pair = S.workshop()
	pair[0].decision = pair[1]
	var other = S.harbor(pair[0])
	var nation = other.nations.tuomatou
	var trial = F.branch(other,nation,"act_a",nation.explored.keys()[0],true)
	var budget = F.estimate(other,F.project(other,trial.country,trial.state),nation.shares)
	assert(budget.needs.custom_a.gap==0 and budget.supply.processing.mill.workers==100)
	print("DECISION FORECAST PASS")
	quit()
