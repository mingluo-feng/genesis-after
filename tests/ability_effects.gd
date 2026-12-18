extends SceneTree
const Case = preload("res://tests/world_basis.gd")
const Model = Case.Model
const Records = Case.Records


func _initialize():
	var data = Model.defaults()
	data.effects.explore = "A.文化 * 3"
	data.effects.expand = "A.科技 + 2"
	data.effects.capacity = "A.文化 * 4"
	data.effects.study = "0"
	data.effects.administration = "100"
	data.effects.retreat = "A.科技 * 4"
	data.effects.aid = "A.统治 + 1"
	data.effects.voyage = "0"
	var w = Case.make(data)
	var c = w.nations.tuomatou
	var t = c.land.front()
	var local = w.Regional.project(w.local_state,t)
	var original = Case.make(Model.defaults())
	var usual = original.Regional.project(original.local_state,t)
	assert(local.capacity_points-usual.capacity_points==4*c.culture-c.rule-c.housing)
	assert(local.national_totals.retreat_reduction_pct.before==4*c.tech)
	assert(local.retreat_reduction_pct-local.national_totals.retreat_reduction_pct.before==10)
	assert(local.study_yield==usual.study_yield-c.tech and w.basis.effect(c,"expand")==c.tech+2)
	assert(Model.Effects.local(w.local_state,c.id,"aid")==c.rule+1)
	assert(w.basis.effect(c,"voyage")==0)
	var before = Records.fingerprint(w)
	var budget = w.preview(c,c.shares)
	assert(budget.actions.factor==100 and before==Records.fingerprint(w))
	assert(w.take(c.id))
	var target = w.near[t].filter(func(k):return not w.hand.problem(w,"explore",k)).front()
	assert(w.hand.act(w,["explore",target]))
	var check = w.journal.pending[c.id].back().data.check
	assert(check.base==3*c.culture and check.formula==data.effects.explore and check.levels.culture==c.culture)
	var cap = c.capacity
	assert(w.hand.act(w,["invest","pop"]))
	assert(c.capacity==cap and w.journal.pending[c.id].back().data.stat=="housing")
	w.hand.finish(w)
	var slot_name = Records.store(w)
	var legacy = Records.read_slot(slot_name)
	legacy.world_setup.basis.effects = Model.Effects.DEFAULTS.duplicate()
	for key in data.effects:
		if data.effects[key] is String: legacy.world_setup.basis.effects[key] = data.effects[key]
	var restored = Records.restore_data(legacy)
	assert(restored and restored.history==w.history)
	var custom = Case.rules()
	custom.effects.capacity = "A.灵性 * 4"
	custom.effects.study = "A.灵性 * 2"
	custom.effects.retreat = "A.灵性 * 50"
	var other = Case.make(custom)
	var nation = other.nations.tuomatou
	var home = nation.land.front()
	assert(other.take(nation.id))
	assert(other.hand.act(other,["invest","custom_spirit"]))
	var prior = other.Regional.project(other.local_state,home)
	assert(prior.capacity_points==local.capacity_points-8)
	other.hand.finish(other)
	var site = other.Regional.project(other.local_state,home)
	assert(site.capacity_points==prior.capacity_points+4 and site.study_yield==prior.study_yield+2 and site.retreat_reduction_pct==100,str([site.capacity_points,site.study_yield,site.retreat_reduction_pct]))
	assert(site.capacity==nation.capacity)
	var branch = Records.branch(other,1)
	assert(branch and branch.history==other.history)
	var old = Case.make(Case.rules())
	old.step()
	var slot = Records.read_slot(Records.store(old))
	slot.world_setup.basis.erase("effects")
	var back = Records.restore_data(slot)
	assert(back and back.history==old.history and back.basis.effects==Model.Effects.DEFAULTS)
	custom.effects.explore = "A.没有这个能力"
	assert(Model.problem(custom,Case.Sim.Production.defaults()))
	print("ABILITY EFFECTS PASS")
	quit()
