extends SceneTree
const Case = preload("res://tests/world_basis.gd")
const Model = Case.Model
const Effects = Model.Effects
const Sim = Case.Sim


func _initialize():
	var data = Model.defaults()
	data.skills.clear()
	data.effects.clear()
	var empty = Case.make(data)
	var country = empty.nations.tuomatou
	assert(empty.basis.enabled().is_empty())
	for target in Effects.DEFAULTS: assert(empty.basis.effect(country,target)==0)
	assert(country.rule==0 and country.housing==0 and country.tech==0 and country.culture==0)
	empty.step()
	assert(country.points==2 and empty.basis.skills.is_empty())
	var restored = Case.Records.restore(Case.Records.store(empty))
	assert(restored and restored.basis.skills.is_empty() and restored.basis.effect(restored.nations.tuomatou,"administration")==0)
	data.skills.custom_a = Model.skill_row("航海")
	data.skills.custom_z = Model.skill_row("手艺")
	data.stores.custom_x = Model.store_row("珍珠")
	data.effects = {"voyage_bonus":Effects.row("远航","voyage","A.航海 * 3"),
		"craft":Effects.row("造船","voyage","A.手艺"),
		"mine":Effects.row("采珠","store/custom_x","A.手艺 * 2"),
		"learn":Effects.row("见闻","skill/custom_a","A.手艺"),
		"reward":Effects.row("奖励","store/points","1")}
	data.effects.mine.condition = "A.手艺 - 2"
	data.effects.craft.condition = "A.手艺 - 1"
	data.actions = {"expand":"0","explore":"0"}
	var invalid = data.duplicate(true)
	invalid.effects.learn.target = "skill/custom_missing"
	assert(Model.problem(invalid,Sim.Production.defaults()))
	var exchanged = data.duplicate(true)
	exchanged.effects = {}
	for id in ["reward","learn","mine","craft","voyage_bonus"]: exchanged.effects[id] = data.effects[id]
	var p = Sim.Packs.builtin("tuomatou").duplicate(true)
	p.policy = Sim.Packs.make_policy(p.policy[1],"custom_z",data.skills)
	p.initial_skills = {"custom_a":1,"custom_z":2}
	var w = Case.make(data,{},Sim.Production.defaults(),p)
	var c = w.nations.tuomatou
	assert(w.basis.effect(c,"voyage")==5)
	assert(w.preview(c,c.shares).goods["珍珠"]==0)
	w.step()
	assert(c.abilities=={"custom_a":4,"custom_z":3},str(c.abilities))
	assert(c.points==2 and c.goods["珍珠"]==6)
	assert(w.basis.effect(c,"voyage")==15 and Effects.local(w.local_state,c.id,"voyage")==15)
	assert(c.balance.basis.effects.mine.request==6)
	var swapped = Case.make(exchanged,{},Sim.Production.defaults(),p)
	swapped.step()
	assert(swapped.nations.tuomatou.balance.basis==c.balance.basis)
	assert(swapped.nations.tuomatou.abilities==c.abilities)
	assert(w.take(c.id))
	assert(not w.hand.act(w,["invest","tech"]))
	assert(w.hand.act(w,["invest","custom_a"]))
	assert(w.basis.effect(c,"voyage")==18)
	var copy = Case.Records.restore(Case.Records.store(w))
	assert(copy and Case.Records.fingerprint(copy)==Case.Records.fingerprint(w))
	w.hand.finish(w)
	assert(Case.Records.branch(w,1))
	var renamed = Model.defaults()
	renamed.skills.tech.name = "格物"
	renamed.skills.tech.cap = 20
	for row in renamed.effects.values(): row.formula = Model.Formula.rename(row.formula,"科技","格物")
	var race = Sim.Packs.builtin("tuomatou").duplicate(true)
	race.stats.tech = 11
	var other = Case.make(renamed,{},Sim.Production.defaults(),race)
	assert(other.basis.effect(other.nations.tuomatou,"explore")==11)
	other.step()
	assert(other.nations.tuomatou.tech==12)
	print("CUSTOM ABILITIES PASS")
	quit()
