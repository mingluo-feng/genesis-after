extends SceneTree
const S = preload("decision_samples.gd")
const D = preload("res://simulation/decision/choice.gd")


static func choose(w,full=false):
	var c = w.nations.tuomatou
	var stamp = S.Records.fingerprint(w)
	var snap = [w.local_state.duplicate(true),c.duplicate(true),w.journal.serial,w.dice]
	var info = D.Catalog.new(w.basis,w.production,w.basis.decision,w.foundation_plan)
	var r = D.decide(w,c,info,{},false,full)
	assert(S.Records.fingerprint(w)==stamp and snap==[w.local_state,c,w.journal.serial,w.dice])
	assert(full or r.trials<=D.BUDGET)
	print("CHOICE ",r.selected.id," ",r.selected.site," ",r.selected.shares," ",r.selected.score," ",r.trials)
	return r


func _initialize():
	assert(D.expected(4,14,[1,5])==[60,5])
	assert(D.expected(4,14,[3,5])==[40,5])
	assert(D.expected(10,14,[3,5])==[58,5])
	var w = S.harbor()
	var c = w.nations.tuomatou
	var t = c.explored.keys()
	assert(choose(w).selected.site==t[0])
	var tiles = w.local_state.tiles
	tiles[t[0]].land.food_capacity = 5
	tiles[t[1]].land.food_capacity = 500
	assert(choose(w).selected.site==t[1])
	w.basis.templates.expand.mode = "chance"
	w.basis.templates.expand.chance = 0
	assert(not choose(w).selected.id)
	w.basis.templates.expand.chance = 100
	w.basis.decision = S.Model.Supply.defaults()
	w.basis.decision.operations.expand = ["owner"]
	assert(not choose(w).selected.id)
	c.shares = [0,0,100]
	assert(choose(w).selected.shares[0]>0)
	for scope in ["lease","owner","empty"]:
		var parts = S.workshop()
		parts[0].decision = parts[1]
		if scope=="owner": parts[1].recipes.mill.scope = "owner"
		if scope=="empty": parts[0].stores.custom_b.start = 0
		var other = S.Case.make(parts[0])
		var picked = choose(other)
		assert(picked.selected.id=={"lease":"act_a","owner":"act_b","empty":""}[scope],str(picked.selected))
		assert(picked.selected==choose(other,true).selected)
	print("DECISION CHOICE PASS")
	quit()
