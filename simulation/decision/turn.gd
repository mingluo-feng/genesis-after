extends RefCounted
## 与手操共用 problem_at / execute。按事件前缀介入时不抢先决定产业。
const Choice = preload("choice.gd")
const T = Choice.T


static func _explore(w,c,vacated,report):
	var ids = []
	var ctrl = report.control
	for id in w.basis.templates:
		var a = w.basis.templates[id]
		if a.type!="explore" or (ctrl.specified and ctrl.specified!=id): continue
		ids.append(id)
	if not ids: return {}
	ids.sort()
	var candidates = Choice._candidates(w,c,vacated,ids,report,false)
	candidates.sort_custom(func(a,b):return a.rank>b.rank)
	# 只验证最优合法目标的失败代价，未知收获一律不读。不得扩大已知生存缺口。
	if not candidates: return {}
	var best = candidates.front()
	if ctrl.specified: return best
	if report.trials>=Choice.BUDGET:
		report.cut = true
		return {}
	var branch = Choice.F.branch(w,c,best.id,best.site,false)
	var result = Choice.F.estimate(w,Choice.F.project(w,branch.country,branch.state),report.stay.shares)
	report.trials += 1
	for key in result.needs:
		if result.needs[key].gap>report.stay.success[key].gap:
			report.excluded.append([best.id,best.site,"探索失败会扩大缺口"])
			return {}
	report.scouting = {"reason":"取得未知邻地信息","risk":result.needs,"cost":branch.receipt.bill}
	return best


static func govern(w,c,vacated,limit,start,rest,done=null):
	var mode = w.basis.decision.get("mode","legacy")
	if mode=="legacy": return false
	if mode=="apply" and not rest and not c.moves and not w.foundation_plan and not w.basis.decision.get("countries",{}).has(c.id):
		var frontier = {}
		for held in c.land:
			for t in w.near[held]:
				if w._open_frontier(c,t,vacated): frontier[t] = true
		if frontier and w._mobilize_frontier(c,frontier) and w.journal.serial-start==limit: return true
	var report = Choice.decide(w,c,w.decision_index,vacated,rest)
	report.labels = {}
	report.resources = {}
	for id in w.basis.templates: report.labels[id] = w.basis.templates[id].name
	for id in report.baseline.needs: report.resources[id] = w.basis.stores[id].name
	var choice = report.selected
	if not rest and not choice.id:
		var scout = _explore(w,c,vacated,report)
		if scout: choice = scout
	report.request = [choice.id,choice.site]
	w.decision_reports[c.id] = report
	if mode=="suggest": return false
	var plan = report.stay.shares
	if choice.id:
		var issue = T.problem_at(w,c,choice.id,choice.site,vacated,{})
		if issue:
			report.rejected = issue
		else:
			T.execute(w,c,choice.id,choice.site,{"supply":report},"ai")
			var entry = w.journal.pending[c.id].back()
			report.event = entry.id
			report.success = entry.data.success
			if entry.data.success and choice.has("shares"): plan = choice.shares
			if done!=null: done.get_or_add("世界行动",{})[choice.id] = 1
			if w.journal.serial-start==limit: return true
	elif report.control.specified:
		report.rejected = "指定行动没有合法目标或已被禁止"
	if limit>=0: return true
	# 仅用真实回执重读控制权与份额。已比较过的分支不再掷骰或重复收费。
	var prior = c.shares
	var actual = Choice.control(w,c,rest)
	if actual.fixed: plan = actual.fixed
	if report.has("event") and report.trials<Choice.BUDGET and not actual.fixed:
		var after = Choice.decide(w,c,w.decision_index,vacated,true,false,Choice.BUDGET-report.trials)
		report.trials += after.trials
		report.after = after.stay
		plan = after.stay.shares
	c.shares = plan.duplicate()
	c.decision = actual.industry if actual.fixed else "按供需调整产业" if prior!=plan else "维持现行分配"
	if done!=null: done["产业分配"] = c.shares.duplicate()
	w.journal.plan(c,prior,{"capacity":w.economy.capacity(c.land,w.land),"supply":report,"chosen":c.shares})
	return true
