extends SceneTree
const S = preload("decision_samples.gd")
const D = preload("res://simulation/decision/choice.gd")


func _initialize():
	var pack = S.Model.defaults()
	pack.decision = S.Model.Supply.defaults()
	pack.decision.operations.expand = ["owner","migrate"]
	var old = S.harbor()
	var next = S.harbor(pack)
	for w in [old,next]:
		assert(w.take("tuomatou"))
	var cid = "tuomatou"
	for t in old.nations[cid].explored:
		for kind in ["explore","expand"]:
			for draw in [0,1,2,3]:
				for w in [old,next]:
					w.dice = draw
					assert(w.hand.act(w,[kind,t]))
				var a = old.journal.pending[cid].back()
				var b = next.journal.pending[cid].back()
				assert(a.data.roll==b.evidence.inputs.roll and a.data.success==b.data.success)
				# 原流程的探索收益为浮点，模板以整数计粮。按读档数值类型核对全部字段。
				var left = [old.local_state,old.nations,old.owners]
				var right = [next.local_state,next.nations,next.owners]
				assert(JSON.parse_string(JSON.stringify(left))==JSON.parse_string(JSON.stringify(right)))
				assert(old.hand.undo(old) and next.hand.undo(next))
	var scores = []
	for id in ["甲","留"]:
		var ok = {"needs":{"x":{"need":100,"gap":4 if id=="甲" else 12,"people":50}},"shares":[100],"limits":[],"harvest":0,"ore":0,"study":0}
		var failed = ok.duplicate(true)
		failed.needs.x.gap = 14 if id=="甲" else 12
		scores.append(D._option({"shares":[100]},[100],ok,failed,[1,5],id if id=="甲" else ""))
	assert(D.better(scores[1],scores[0]) and not D.better(scores[0],scores[1]))
	var data = S.workshop()
	data[0].decision = data[1]
	data[0].stores.custom_b.start = 0
	data[0].templates.act_extra = S.T.row("exchange")
	data[0].templates.act_extra.gains.custom_b = 10
	var supply = S.Case.make(data[0])
	var c = supply.nations.tuomatou
	c.rights = {"lease":[supply.near[c.land[0]][0]]}
	var report = D.decide(supply,c,supply.decision_index)
	assert(report.selected.id=="act_extra" and report.selected.success.custom_a.gap==40)
	data[0].templates.act_extra.priority = 0
	var manual = S.Case.make(data[0])
	assert(not manual.decision_index.opportunities("custom_a").actions.has("act_extra"))
	assert(manual.take(cid) and manual.hand.act(manual,["act_extra",""]))
	assert(manual.nations.tuomatou.goods.custom_b==10)
	print("DECISION PARITY PASS")
	quit()
