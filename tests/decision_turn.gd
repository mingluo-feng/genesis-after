extends SceneTree
const S = preload("decision_samples.gd")
const Records = S.Records
const Reader = preload("res://game/history/ui/evidence_reader.gd")


func _initialize():
	var pack = S.Model.defaults()
	pack.decision = S.Model.Supply.defaults()
	pack.templates.expand.mode = "always"
	var w = S.harbor(pack)
	var c = w.nations.tuomatou
	w.step()
	assert(c.land.size()==2 and c.pop>0 and c.balance.short<117)
	print("HARBOR ",c.land," ",c.balance.short," ",c.balance.harvest)
	var parts = S.workshop()
	pack = parts[0]
	pack.decision = parts[1]
	var live = S.Case.make(pack)
	live.step()
	var nation = live.nations.tuomatou
	assert(nation.land.size()==1 and nation.rights.lease.size()==1)
	assert(nation.goods.custom_a==141 and nation.goods.custom_b==0,str(nation.goods))
	assert(nation.balance.supply.processing.mill.workers==100 and nation.balance.power==200)
	var entries = live.journal.pages[1][nation.id]
	var action = entries.filter(func(e):return e.evidence.rule=="world.action").front()
	assert(action.data.action_id=="act_a")
	for e in entries: Reader.sections(e,live.races)
	var before = Records.intervene(live,action)
	assert(before and before.hand and not before.nations.tuomatou.has("rights"))
	assert(before.hand.act(before,["act_a",action.data.region]))
	assert(before.hand.undo(before) and not before.nations.tuomatou.has("rights"))
	before.hand.finish(before)
	assert(before.nations.tuomatou.balance.supply.consumed.custom_a.gap==60)
	assert(Records.restore(Records.store(before)))
	var after = S.Case.make(pack)
	after.change_player(nation.id)
	assert(after.Hand.new().begin(after,nation.id,action.seq))
	assert(after.nations.tuomatou.rights==nation.rights)
	assert(Records.restore(Records.store(after)))
	after.hand.finish(after)
	assert(after.nations.tuomatou.goods==nation.goods)
	for i in 2: live.step()
	var replay = Records.restore(Records.store(live))
	assert(replay and replay.history==live.history and replay.dice==live.dice and replay.journal.pages==live.journal.pages)
	var branch = Records.branch(live,1)
	branch.step()
	assert(branch.history[2]==live.history[2])
	pack.decision.countries = {"tuomatou":{"action":"act_b","shares":{"farm":80,"mine":20,"lab":0}}}
	pack.templates.act_b.mode = "chance"
	pack.templates.act_b.chance = 0
	pack.templates.act_b.costs = {"food":2}
	var failed = S.Case.make(pack)
	var cost = failed.nations.tuomatou.food
	failed._govern(failed.nations.tuomatou,{})
	assert(failed.nations.tuomatou.food==cost-2 and failed.dice==1 and failed.nations.tuomatou.land.size()==1)
	assert(failed.nations.tuomatou.shares==[80,20,0])
	pack.decision.countries.tuomatou.ban = ["act_b"]
	var banned = S.Case.make(pack)
	banned.step()
	assert(banned.dice==0 and banned.decision_reports.tuomatou.has("rejected"))
	var legacy = S.Case.make(S.Model.defaults())
	pack = S.Model.defaults()
	pack.decision = S.Model.Supply.defaults()
	pack.decision.mode = "suggest"
	var observer = S.Case.make(pack)
	legacy.step()
	observer.step()
	assert(legacy.nations==observer.nations and legacy.dice==observer.dice and observer.decision_reports)
	_competition()
	_policy()
	print("DECISION TURN PASS")


func _competition():
	var w = S.Sim.new(false)
	var map = S.Sim.RegionWorld.new()
	map.build("相邻",6,58,60,w.cfg.world_maps.regional)
	var target = map.land.keys().filter(func(t):return not map.is_water(t) and map.near[t].size()>=2).front()
	var ids = ["tuomatou","chong"]
	var pack = S.Model.defaults()
	pack.decision = S.Model.Supply.defaults()
	pack.templates.expand.mode = "always"
	pack.decision.countries = {}
	for id in ids: pack.decision.countries[id] = {"action":"expand"}
	assert(w.set_world({"regions":map,"basis":pack,"capitals":{ids[0]:map.near[target][0],ids[1]:map.near[target][1]}}))
	assert(w.configure_templates(ids))
	w.start(map.key)
	for id in ids: w.nations[id].explored[target] = 1
	w.step()
	assert(w.owners[target]==ids[0] and w.nations[ids[1]].land.size()==1)
	assert(w.decision_reports[ids[1]].has("rejected"))


func _policy():
	var w = S.Sim.new(false)
	var map = S.Sim.RegionWorld.new()
	map.build("偏好",6,58,60,w.cfg.world_maps.regional)
	var p = w.Genesis.Pack.blank()
	var ids = [w.Genesis.A.uuid(),w.Genesis.A.uuid()]
	for id in ids: p.traits[id] = {"name":"偏好"+id.left(2),"kinds":["world"],"auto_policy":w.Automatic.defaults()}
	p.traits[ids[1]].auto_policy.stress = 68
	p.objects["world"] = {"kind":"world","traits":[ids[1]]}
	assert(not w.Genesis.Pack.problem(p),w.Genesis.Pack.problem(p))
	assert(w.set_world({"regions":map,"genesis":p,"auto_policy":w.Automatic.defaults()}) and w.configure_templates(["tuomatou"]))
	w.start(map.key)
	var controls = S.Index.controls(w,w.nations.tuomatou)
	assert(controls.active==[ids[1]] and controls.idle==[ids[0]] and controls.effective.stress==68)
	var unload = [{"op":"卸载特性","target":"world","definition":ids[1],"origin":""}]
	assert(w.apply_evolution(unload).ok and w.Automatic.active(w).stress==40)
	quit()
