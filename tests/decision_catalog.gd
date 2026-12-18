extends SceneTree
const S = preload("decision_samples.gd")
const Index = S.Index


func _initialize():
	var pack = S.Model.defaults()
	for i in 5:
		var p = pack.duplicate(true)
		if i in [1,4]: p.templates.expand.name = "远行"
		if i in [3,4]: p.weights.farm = "1"
		var w = S.Case.make(p,S.Sim.Foundation.F.blank() if i in [2,4] else {})
		var c = w.nations.tuomatou
		var snapshot = S.Records.fingerprint(w)
		var ctrl = Index.controls(w,c)
		assert(ctrl.action==["常规外派","世界模板","国家规律","常规外派","世界模板"][i])
		var info = Index.new(w.basis,w.production,{},w.foundation_plan)
		assert("expand" in info.opportunities("food").actions)
		assert(snapshot==S.Records.fingerprint(w))
		var start = Time.get_ticks_usec()
		w.step()
		print("CONTROL ",i," ",ctrl.action," ",ctrl.industry," ",c.land," ",c.shares," ",c.balance.harvest,"/",c.balance.eat," dice ",w.dice," us ",Time.get_ticks_usec()-start)
		var replay = S.Records.restore(S.Records.store(w))
		assert(replay and w.history==replay.history and w.dice==replay.dice and w.journal.pages==replay.journal.pages)
	var trial = S.harbor()
	assert(trial.nations.tuomatou.food==3)
	var parts = S.workshop()
	for scope in ["lease","owner","lease"]:
		parts[1].recipes.mill.scope = scope
		var idx = Index.new(S.Model.new(parts[0]),trial.production,parts[1])
		var found = idx.opportunities("custom_a")
		assert(found.actions==(["act_a"] if scope=="lease" else ["act_b"]),str(found))
		assert(found.passive==["basis/custom_a"])
		parts[0].templates.act_a.name = "改名"
		parts[0].stores.custom_a.name = "霜花"
	print("DECISION CATALOG PASS")
	quit()
