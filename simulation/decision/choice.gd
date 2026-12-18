extends RefCounted
## 每次请求只比较当前时点的一次行动。排序只用整数和稳定编号，不读取耗时或下一骰。
const Catalog = preload("catalog.gd")
const F = preload("forecast.gd")
const T = F.T
const BUDGET = 8
const VISITS = 96


static func expected(ok,failed,chance):
	return [int(ok)*chance[0]+int(failed)*(chance[1]-chance[0]),chance[1]]


static func better(a,b):
	for i in a.score.size():
		var x = a.score[i]
		var y = b.score[i]
		var diff = x[0]*y[1]-y[0]*x[1]
		if diff: return diff<0
	return a.tie>b.tie


static func _deficit(result):
	var gap = 0
	var affected = 0
	var reserve = 0
	for row in result.needs.values():
		gap += row.gap if result.needs.size()==1 else roundi(1000000.0*row.gap/maxi(1,row.need))
		affected += row.people if row.gap else 0
		reserve += row.get("reserve_gap",0)
	return [gap,affected,reserve]


static func _option(c,target,ok,failed,chance,id="",t="",rank=[],ap=0):
	var yes = _deficit(ok)
	var no = _deficit(failed)
	var score = []
	for i in yes.size(): score.append(expected(yes[i],no[i],chance))
	var distance = 0
	for i in target.size(): distance += absi(ok.shares[i]-target[i])
	score.append_array([[distance,1],[int(id!=""),1],[ap,1],[int(ok.shares!=c.shares),1]])
	return {"id":id,"site":t,"shares":ok.shares,"score":score,"tie":rank,"chance":chance,
		"success":ok.needs,"failure":failed.needs,"limits":ok.limits,"harvest":ok.harvest,"ore":ok.ore,"study":ok.study}


static func control(w,c,rest):
	var d = w.basis.decision
	var p = d.get("countries",{}).get(c.id,{})
	var out = w.foundation_decision.get("out",{}).get(c.id,{})
	var info = Catalog.controls(w,c)
	info.action = "休养" if rest else "指定行动" if p.has("action") else "供需比较"
	info.industry = "供需比较"
	info.target = c.target
	info.fixed = []
	info.ban = p.get("ban",[]).duplicate()
	info.specified = p.get("action","")
	info.prefer = p.get("prefer","")
	if p.has("shares"):
		info.industry = "国家指定"
		info.fixed = w.production.target(p.shares)
	elif out.get("农业",0)+out.get("工业",0)+out.get("研究",0)>0:
		var total = out.get("农业",0)+out.get("工业",0)+out.get("研究",0)
		var farm = roundi(100.0*out.get("农业",0)/total)
		var both = roundi(100.0*(total-out.get("研究",0))/total)
		info.fixed = w.production.policy(c.target,[farm,both-farm,100-both])
		info.industry = "国家规律"
	elif w.basis.weighted:
		info.target = w.basis.distribution(w,c).shares
		info.industry = "世界参考目标"
		if d.get("weights","fixed")=="fixed":
			info.fixed = info.target
			info.industry = "世界固定权重"
	if not rest and not p.has("action"):
		for key in ["扩张","探索"]:
			if out.get(key,0)>0:
				info.specified = "expand" if key=="扩张" else "explore"
				info.action = "国家规律"
				break
	return info


static func _sites(w,c,report,unlimited):
	var found = {}
	for held in c.land:
		for t in w.near[held]:
			if not unlimited and report.visits>=VISITS:
				report.cut = true
				return found.keys()
			report.visits += 1
			if not w.owners.has(t): found[t] = true
	return found.keys()


static func _candidates(w,c,vacated,ids,report,unlimited):
	var ctrl = report.control
	var frontier = _sites(w,c,report,unlimited)
	var options = []
	for id in ids:
		if not w.basis.templates.has(id) or id in ctrl.ban or not w.basis.templates[id].priority or not w.basis.permits(c,id):
			report.excluded.append([id,"未启用、被禁或仅手操"])
			continue
		var a = w.basis.templates[id]
		var targets = [""] if a.type=="exchange" else c.land.duplicate() if a.type=="move" else frontier
		targets.sort()
		for t in targets:
			if not unlimited and report.queries>=VISITS:
				report.cut = true
				break
			report.queries += 1
			if a.type=="explore" and c.explored.has(t): continue
			var issue = T.problem_at(w,c,id,t,vacated,{})
			if issue:
				report.excluded.append([id,t,issue])
				continue
			var rank = [int(id==ctrl.prefer),int(a.priority)]
			if t and a.type!="move":
				if w.foundation_plan:
					var score = w.Foundation.site_score(w,c,t,a.type,0,0,true)
					if score==null:
						report.excluded.append([id,t,"选址规律排除"])
						continue
					rank.append(score)
				var fit = w.Automatic.destination(w,c,t) if w.habitat and w.world_setup.has("auto_policy") else {}
				var site = w._rank(c,t,"",w.preferences[c.id],fit)
				site.pop_back()
				rank.append_array(site)
			options.append({"id":id,"site":t,"rank":rank})
	return options


static func _plans(w,c,ctrl,fields,base):
	var result = [ctrl.fixed if ctrl.fixed else c.shares]
	if ctrl.fixed: return result
	if ctrl.target not in result: result.append(ctrl.target)
	for i in fields:
		var full = w.production.adjust(ctrl.target,i,100)
		if full not in result: result.append(full)
		# 定额工艺的整数分界。其余联产、工具和天气使曲线可能不单调，只取有限样本。
		var row = w.production.rows[i]
		if row.work=="direct" and c.land.size()==1 and not c.has("mobilization") and not base.supply.get("processing",{}):
			for id in base.needs:
				var rate = row.outputs.get(w.basis.stores[id].name,0)
				if not rate or not base.needs[id].gap: continue
				var crew = w.production.workers(c.pop,c.shares)[i]
				var need = floori(rate*crew/100.0)+base.needs[id].gap
				for share in range(101):
					var plan = w.production.adjust(ctrl.target,i,share)
					if floori(rate*w.production.workers(c.pop,plan)[i]/100.0)>=need:
						if plan not in result: result.append(plan)
						break
	return result


static func decide(w,c,index,vacated={},rest=false,unlimited=false,budget=BUDGET):
	var ctrl = control(w,c,rest)
	var view = F.project(w,c,w.local_state)
	var base = F.estimate(w,view,ctrl.fixed if ctrl.fixed else c.shares)
	var report = {"control":ctrl,"baseline":base,"options":[],"excluded":[],"queries":0,"visits":0,
		"trials":0,"cut":false,"paths":{},"omitted":0,"version":"supply-1"}
	var fields = []
	var ids = []
	var urgent = base.needs.keys()
	urgent.sort_custom(func(x,y):
		var a = base.needs[x]
		var b = base.needs[y]
		var delta = a.gap*maxi(1,b.need)-b.gap*maxi(1,a.need)
		if delta: return delta>0
		return x<y)
	for resource in urgent.slice(0,urgent.size() if unlimited else 2):
		var need = base.needs[resource]
		if not need.gap and not need.get("reserve_gap",0): continue
		var choices = index.opportunities(resource)
		report.paths[resource] = choices
		for i in choices.shares:
			if i not in fields: fields.append(i)
		for id in choices.actions:
			if id not in ids: ids.append(id)
	report.omitted = maxi(0,urgent.size()-2) if not unlimited else 0
	if ctrl.specified:
		ids = [ctrl.specified] if w.basis.templates.get(ctrl.specified,{}).get("type","")!="explore" else []
	ids.sort()
	var plans = _plans(w,c,ctrl,fields,base)
	var best = _option(c,ctrl.target,base,base,[1,1])
	report.options.append(best)
	for plan in plans.slice(1):
		if not unlimited and report.trials>=budget:
			report.cut = true
			break
		var b = F.estimate(w,view,plan)
		report.trials += 1
		var option = _option(c,ctrl.target,b,b,[1,1])
		report.options.append(option)
		if better(option,best): best = option
	var candidates = _candidates(w,c,vacated,ids,report,unlimited) if ids and not rest else []
	# 先给各地点同一次机会，再换分配。失败沿用最好的留守分配。
	var stay = best
	var allocations = [stay.shares]
	for plan in plans:
		if plan not in allocations: allocations.append(plan)
	var tested = {}
	for plan in allocations:
		for candidate in candidates:
			if not unlimited and report.trials>=budget:
				report.cut = true
				break
			var id = candidate.id
			var t = candidate.site
			var a = w.basis.templates[id]
			var key = [id,t]
			if not tested.has(key):
				var chance = F.chances(w,c,a,t)
				var ok = F.branch(w,c,id,t,true)
				var no = F.branch(w,c,id,t,false)
				var fail_plan = control(w,no.country,rest).fixed if w.basis.weighted else []
				var failed = F.estimate(w,F.project(w,no.country,no.state),fail_plan if fail_plan else stay.shares)
				tested[key] = [F.project(w,ok.country,ok.state),failed,chance,ok.receipt]
			var test = tested[key]
			var fixed = control(w,test[0].country,rest).fixed if w.basis.weighted else []
			var success = F.estimate(w,test[0],fixed if fixed else plan)
			report.trials += 1
			var option = _option(c,ctrl.target,success,test[1],test[2],id,t,candidate.rank,int(a.ap))
			option.receipt = test[3]
			report.options.append(option)
			if (ctrl.specified and not best.id) or better(option,best):
				best = option
				report.projection = success
	report.stay = stay
	report.selected = best
	return report
