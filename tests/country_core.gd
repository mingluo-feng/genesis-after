extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Packs = Sim.Packs
const Base = Packs.Base
const Records = preload("res://game/history/records.gd")


func _initialize():
	var sample = Packs.builtin("tuomatou")
	var data = sample.country_base
	assert(data["属性"].has_all(Base.Core.FIELDS))
	assert(data["属性"]["住房"]["初值"]==2)
	assert(Base.blank(sample.id)["属性"]["住房"]["初值"]==0)
	var wrong = data.duplicate(true)
	wrong["属性"]["科技"]["绑定"] = "pop"
	assert(not Base.compile_pack(wrong).ok)
	data["属性"]["住房"]["初值"] = 5.0
	data["属性"]["行动力"]["初值"] = 3.0
	data["特性"]["普及教育"] = true
	data["规律"]["普及教育"] = {"目标":"科技","特性":"普及教育","公式":"min(2,10-A.科技)"}
	data["规律"]["住房建设"] = {"目标":"住房","公式":"1"}
	data["规律"]["行政投入"] = {"目标":"统治","公式":"99"}
	data["规律"]["文化消退"] = {"目标":"文化","公式":"-19"}
	data["规律"]["动员准备"] = {"目标":"行动力","公式":"1","条件":"2-T.年份"}
	data["规律"]["新生"] = {"目标":"人口","公式":"round(A.人口/100)"}
	var plan = Base.compile_pack(data)
	assert(plan.ok,str(plan))
	var w = Sim.new(false)
	assert(w.configure({sample.id:sample}))
	w.start("核心属性")
	var cid = sample.id
	var c = w.nations[cid]
	assert(c.housing==5 and c.ap==3 and c.pop==300)
	var stamp = Records.fingerprint(w)
	var trial = w.Regional.run(w)
	assert(trial.ok and Records.fingerprint(w)==stamp)
	var result = trial.country_base[cid]
	assert(result.requests["人口"]==3 and result.settled["人口"].actual==3)
	assert(trial.events.any(func(e):return e.kind=="birth" and e.data.get("reason")=="country_base"))
	assert(trial.world.pop_after==trial.world.pop_before+trial.world.births-trial.world.deaths)
	assert(result.settled["科技"].after==6 and result.settled["住房"].after==6)
	assert(result.settled["统治"].after==10 and result.settled["文化"].after==0)
	assert(result.settled["行动力"].after==4)
	w.step()
	var applied = w.country_state[cid].settled
	assert(c.tech==applied["科技"].after and c.housing==applied["住房"].after and c.ap>=4)
	assert(c.rule==10 and c.culture==0 and c.pop==w.Regional.totals(w.local_state,c.land).pop)
	var last = c.tech
	w.step()
	assert(w.local_state.countries[cid].tech==last and c.balance.actions.base==3)
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.history==w.history)
	var branch = Records.branch(replay,1)
	branch.step()
	assert(branch.history==w.history)
	print("CORE SETTLEMENT AND REPLAY PASS")
	data["特性"]["普及教育"] = false
	data["规律"]["新生"]["公式"] = "-100000"
	var gone = Sim.new(false)
	assert(gone.configure({cid:sample}))
	gone.start("核心属性")
	var check = gone.Regional.run(gone)
	assert(check.ok and check.world.pop_after==0)
	assert(not check.country_base[cid].requests.has("科技"))
	assert(check.country_base[cid].settled["人口"].after==0)
	assert(check.world.deaths==check.world.pop_before+check.world.births)
	print("CORE POPULATION AUDIT PASS")
	quit()
