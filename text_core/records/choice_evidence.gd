extends RefCounted
## 只比较同年同国的两个封存版本。行动时尚无事件号，执行后由计划或结算补记。
const Ledger = preload("res://game/history/event_evidence.gd")


static func _same_page(e,r):
	return e.world==r.world and e.branch==r.branch and e.country==r.country and e.round==r.round and e.seq<=r.seq and e.evidence.parties==[r.country]


static func _autonomous(s):
	if not s is Dictionary or s.get("version")!="supply-1" or s.has("rejected") or s.has("scouting"): return false
	if not s.get("selected") is Dictionary or not s.get("stay") is Dictionary or not s.get("baseline") is Dictionary: return false
	if not s.get("resources") is Dictionary or not s.get("options") is Array: return false
	if s.selected not in s.options or s.stay not in s.options: return false
	var c = s.get("control",{})
	return c.get("action")=="供需比较" and c.get("industry")=="供需比较" and c.get("specified")=="" and c.get("directive")=={} and c.get("fixed")==[] and c.get("conflict")==false


static func _matched(action,s):
	var d = action.data
	if action.actor!="ai" or action.id!=s.get("event") or d.success!=s.get("success"): return false
	if action.evidence.inputs.get("success")!=d.success or action.evidence.inputs.has("advice"): return false
	var prior = action.evidence.decision.get("supply",{})
	if not _autonomous(prior): return false
	for key in ["selected","stay","baseline","projection","control","resources","request","labels"]:
		if not prior.has(key) or prior[key]!=s.get(key): return false
	if not s.projection is Dictionary or not s.labels is Dictionary: return false
	var site = d.get("region_key",d.get("region",""))
	if s.request!=[d.action_id,d.get("region","")] or s.selected.get("id")!=d.action_id or s.selected.get("site")!=s.request[1]: return false
	if s.get("request_key",s.request)!=[d.action_id,site] or prior.get("request_key",prior.request)!=[d.action_id,site]: return false
	if s.selected.get("site_key",s.selected.site)!=site: return false
	if s.selected.get("success")!=s.projection.get("needs") or s.selected.get("shares")!=s.projection.get("shares"): return false
	var moves = action.evidence.accounts.get("moves",{}).get("flows",{})
	if moves.size()!=1 or not moves.has(s.labels.get(d.action_id)) or moves.values()[0]>=0: return false
	var chance = s.selected.get("chance",[])
	return chance is Array and chance.size()==2 and Ledger._number(chance[0]) and Ledger._number(chance[1]) and chance[0]>0 and chance[0]<=chance[1] and (d.success or chance[0]<chance[1])


static func _population(view,cid):
	var total = 0
	for row in view.get("rows",{}).values():
		if row.get("owner")!=cid or not row.has("people"): return -1
		total += row.people
	return total


static func _gap(row,need):
	return row.get("need")==need and Ledger._number(row.get("gap")) and row.gap>=0 and row.gap<=need


static func _comparison(s,r,allocation):
	var best = {}
	var stay = s.get("stay",{})
	var base = s.get("baseline",{})
	var pick = s.get("selected",{})
	if stay.get("id")!="" or stay.get("site")!="" or not base.has("needs"): return {}
	if not pick.has_all(["success","failure","shares"]) or not stay.has("success"): return {}
	if _population(base,r.country)!=r.data.before.pop: return {}
	if not allocation and _population(s.projection,r.country)!=r.data.before.pop: return {}
	var before = base.needs if allocation else stay.get("success",{})
	for id in s.get("resources",{}):
		var a = before.get(id,{})
		var b = pick.get("success",{}).get(id,{})
		var fail = pick.get("failure",{}).get(id,{})
		var need = a.get("need")
		if not Ledger._number(need) or need<=0: continue
		if not _gap(a,need) or not _gap(b,need) or not _gap(fail,need) or a.gap<=b.gap: continue
		var name = s.resources[id]
		if id=="food":
			var flow = r.evidence.accounts.get("food",{}).get("flows",{})
			if r.data.eat!=need or flow.get("实际口粮")!=r.data.short-need: continue
			name = "粮"
		else:
			var real = r.evidence.inputs.get("supply",{}).get("consumed",{}).get(id,{})
			var row = r.evidence.accounts.get("product/"+id,{})
			if row.get("label")!=name or not _gap(real,need) or real.get("actual")!=need-real.gap: continue
			if row.flows.get("居民实耗")!=-real.actual: continue
			if [a,b,fail,real].any(func(x): return x.get("people")!=r.data.before.pop): continue
		if not best or a.gap*best.need>best.gap*need:
			best = {"id":id,"name":name,"gap":a.gap,"need":need,"new_gap":b.gap}
	return best


static func reason(actions,plan,r):
	var proof = plan if plan else r
	if not _same_page(proof,r) or (plan and (plan.actor!="ai" or plan.data.after!=r.data.shares or r.source!=plan.id)): return ""
	var decision = proof.evidence.decision
	var s = decision.get("supply",{})
	if not _autonomous(s) or decision.get("chosen")!=r.data.shares: return ""
	if r.evidence.inputs.has("advice") or actions.size()>1: return ""
	var allocation = actions.is_empty()
	if allocation:
		if not plan or s.has("event") or s.get("request")!=["",""] or s.get("selected")!=s.get("stay"): return ""
		if plan.data.before==plan.data.after or plan.data.before!=s.get("baseline",{}).get("shares") or plan.data.after!=s.get("stay",{}).get("shares"): return ""
	else:
		var e = actions.front()
		if not _same_page(e,r) or e.seq>=proof.seq or not _matched(e,s): return ""
	var x = _comparison(s,r,allocation)
	if not x: return ""
	var estimate = "原估留守缺%s%d，若行动成功，缺口可降至%d。"%[x.name,x.gap,x.new_gap]
	if allocation:
		estimate = "按原分配预计缺%s%d，调整后预计缺%d。"%[x.name,x.gap,x.new_gap]
	return {"text":estimate,"resource":x.id}
