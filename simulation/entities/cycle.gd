extends RefCounted
## 一个投放者一套程序。仅持有编译结果和当年汇总，不持有世界或历史帧。
const Base = preload("base.gd")
const Formula = Base.Formula
var plan
var audit = {}
var explicit
var params
var day
var gates = {}
var annual_only = false


func _init(rules,body):
	explicit = rules.has("entity_base")
	var data = rules.entity_base if explicit else Base.standard(rules,body)
	plan = Base.compile_pack(data)
	assert(plan.ok)
	annual_only = not body and plan.ports.has("接触人数") and not rules.has("birth")
	for port in ["邻区沉积","接触延迟","接触人数"]:
		if plan.ports.has(port) and plan.ports[port].period!=365: annual_only = false
	for stage in plan.stages:
		for law in plan.stages[stage]:
			if law.period!=365 and not (stage==3 and law.condition==[["A","转化人数"]]): annual_only = false
	configure(rules,body,{})


func configure(rules,body,policy):
	var contact = rules.get("contact",{})
	var birth = rules.get("birth",{})
	params = {"单位面积":rules.get("deposit",{}).get("area",0),"每日沉积":body.get("per_visit",0),
		"每人留下":contact.get("per_death",0),"延迟天数":contact.get("delay",0),
		"门槛千分比":birth.get("min_percent",0)*10,"满密度日积累":birth.get("daily_at_full",0),
		"单次消耗":birth.get("cost",0)*1000}
	gates = policy


func attach(s):
	if plan.initial and not s.has("attributes"): s.attributes = plan.initial.duplicate()


func _scope(model,s,passing=0):
	attach(s)
	var a = params.duplicate()
	a.merge(s.get("attributes",{}))
	a.merge({"面积":s.area,"风力":s.wind,"遗留物数量":s.units,"覆盖千分比":model.density(s),
		"活动强度":model.strength(s),"经过强度":passing,"可转化人数":model._affected(s) if model.rules.has("contact") else 0,
		"转化人数":0,"待转化日":s.due,"孕育能量":s.energy})
	a.merge({"粉尘量":s.get("dust",0),"水中沉尘":s.get("sediment",0),"年降雨":s.get("rain",0),
		"潜伏人数":s.get("pending",{}).values().reduce(func(n,v):return n+v,0),
		"科技":model.rules.stats.tech,"文化":model.rules.stats.culture,"统治":model.rules.stats.rule})
	return {"A":a,"T":{"日":day}}


func _record(t,law,request,actual,why=""):
	if not explicit: return
	var events = audit.get_or_add(t,{})
	if not events.has(law.id):
		events[law.id] = {"target":law.target,"first":day,"count":0,"requested":0,"actual":0}
	var event = events[law.id]
	event.last = day
	event.count += 1
	event.requested += request
	event.actual += actual
	if why:
		event.reason = why
		event.conflict_day = day


func _enabled(t,law,scope):
	if day%law.period: return false
	var result = Formula.calc(law.condition,scope)
	if not is_finite(result):
		_record(t,law,0,0,"条件无效")
		return false
	return result>0


func _amount(t,law,scope):
	if not _enabled(t,law,scope): return 0
	var n = Formula.calc(law.code,scope)
	if not is_finite(n) or absf(n)>Base.LIMIT:
		_record(t,law,0,0,"公式无效或越界")
		return 0
	return roundi(n)


# 同阶段都读提交前的 scope。先合计，再对净变化限幅。只有超额一方按规律名分配余量。
func _modify(model,t,scope,stage):
	if not plan.stages.has(stage): return
	var s = model.sites[t]
	var changes = {}
	for law in plan.stages[stage]:
		var key = law.target
		if key=="遗留物数量" and not model.rules.has("deposit"): continue
		if key=="遗留物数量" and stage==2 and gates.get("沉积效率",100)<=0: continue
		if key=="孕育能量" and not model.rules.has("birth"): continue
		var n = _amount(t,law,scope)
		if not n: continue
		var c = changes.get_or_add(key,{"sum":0,"limit":law.limit,"items":[]})
		c.sum += n
		c.items.append([law,n])
	for key in changes:
		var c = changes[key]
		var old = scope.A[key]
		if key=="遗留物数量" and model.surface_changes!=null:
			for item in c.items: model.request_stock(t,item[0].id,item[1])
			continue
		var value = clampi(old+c.sum,0,c.limit)
		var excess = old+c.sum-value
		for item in c.items:
			var n = item[1]
			var cut = clampi(excess,mini(0,n),maxi(0,n))
			excess -= cut
			_record(t,item[0],n,n-cut,("超过上限" if cut>0 else "存量不足") if cut else "")
		scope.A[key] = value
		match key:
			"遗留物数量":
				s.units = value
				if not value: s.extra_area = 0
				scope.A["覆盖千分比"] = model.density(s)
			"孕育能量": s.energy = value
			_: s.attributes[key] = value


func _destination(model,t,scope):
	var s = model.sites[t]
	var law = plan.ports.get("邻区评分")
	if not law or model.body.motion=="still" or not s.near or not _enabled(t,law,scope): return t
	var target = _rank_neighbor(model,t,scope,law,-INF)
	_record(t,law,1,int(target!=t),"" if target!=t else "无有效目的地")
	return target


func _rank_neighbor(model,t,scope,law,best):
	var s = model.sites[t]
	var angle = ("%s/wind/%d" % [model.seed_key,day]).hash()%360
	var wind = Vector2.from_angle(deg_to_rad(angle))
	var target = t
	for other in s.near:
		var dest = model.sites[other]
		scope.B = {"顺风":wind.dot(s.center.direction_to(dest.center)),"山地":int(dest.get("mountain",dest.terrain=="山地")),
			"水域":int(dest.terrain=="水域"),"扰动":(("%s/%d/%s/%s" % [model.seed_key,day,t,other]).hash()%101-50)/250.0,
			"面积":dest.area,"风力":dest.wind,"遗留物数量":dest.units,"覆盖千分比":model.density(dest)}
		var score = Formula.calc(law.code,scope)
		if is_finite(score) and score>best:
			best = score
			target = other
	return target


# 同日先按统一截面选择正分最高的邻区，平分沿用已排序的地区编号。每个来源最多一份。
func _spread(model,scopes):
	var law = plan.ports.get("邻区沉积")
	var arrivals = {}
	if not law or not model.rules.has("deposit") or gates.get("沉积效率",100)<=0 or day%law.period: return arrivals
	for t in scopes:
		if not model.sites[t].units or not _enabled(t,law,scopes[t]): continue
		var dest = _rank_neighbor(model,t,scopes[t],law,0)
		if dest==t:
			_record(t,law,1,0,"无正分邻区")
			continue
		arrivals.get_or_add(dest,[]).append(t)
	return arrivals


func _deposit(model,arrivals):
	var law = plan.ports["邻区沉积"]
	for dest in arrivals:
		var sources = arrivals[dest]
		sources.sort()
		if model.surface_changes!=null:
			# 与本区沉积一样，只在地表回执登记实收。保留各来源，避免把待结算显示成拒收。
			model.request_stock(dest,law.id,sources.size(),false,sources)
			continue
		var s = model.sites[dest]
		for t in sources:
			var accepted = int(s.units<Base.LIMIT)
			s.units += accepted
			_record(t,law,1,accepted,"" if accepted else "超过上限")


# 同日同地的在途批次共用目的地。首日留在出生地，末日仍有经过作用。
func _move(model,scopes):
	var impacts = {}
	var remaining = {}
	for t in scopes:
		var activity = model.sites[t].activity
		if not activity: continue
		var to = _destination(model,t,scopes[t]) if activity.size()>1 or not activity.has(int(model.body.days)) else t
		for days in activity:
			var first = days==int(model.body.days)
			var dest = t if first else to
			if model.trace!=null:
				if not first: model.trace.moves.get_or_add(day,{})[t] = dest
				if not model.trace.visits.has(dest): model.trace.visits[dest] = day
			impacts[dest] = impacts.get(dest,0)+activity[days]
			if days>1:
				var row = remaining.get_or_add(dest,{})
				row[days-1] = row.get(days-1,0)+activity[days]
	for t in scopes:
		_modify(model,t,scopes[t],1)
		model.sites[t].activity.clear()
	for t in remaining: model.sites[t].activity = remaining[t]
	for t in impacts:
		if not scopes.has(t): scopes[t] = _scope(model,model.sites[t])
		scopes[t].A["经过强度"] = impacts[t]
	for t in scopes: scopes[t].A["活动强度"] = model.strength(model.sites[t])


func _damage(model,t,scope):
	var law = plan.ports.get("沿途损毁")
	if not law or not model.body.get("destroy") or not scope.A["经过强度"]: return
	if _amount(t,law,scope)<=0: return
	# 正式局只请求一次，由地块模块回填实际损失。独立试验操作建筑副本。
	if not model.hits.has(t):
		model.hits[t] = day
		_record(t,law,1,1)
	else:
		_record(t,law,1,0,"本年已报损")
	var buildings = model.sites[t].buildings
	for id in buildings.keys():
		if buildings[id].layer in model.body.destroy:
			model.losses.append({"day":day,"place":t,"building":buildings[id].name})
			buildings.erase(id)


func _convert(model,t,scope):
	var s = model.sites[t]
	if s.due!=day: return
	var convert = plan.ports.get("到期转化")
	var request = maxi(0,_amount(t,convert,scope)) if convert else 0
	s.due = 0
	scope.A["待转化日"] = 0
	var pending = s.get("pending",{})
	s.erase("pending")
	if not request: return
	var available = scope.A["可转化人数"]
	if pending:
		available = 0
		for sid in pending: available += mini(pending[sid],s.people.get(sid,0))
	var left = mini(request,available)
	_record(t,convert,request,left,"可转化人数不足" if left<request else "")
	var facts = []
	var ids = s.people.keys()
	# 限额时按种族编号稳定分配，全额时保持旧回放的记录顺序。
	if left<available: ids.sort()
	for sid in ids:
		if model._excluded.has(sid): continue
		var count = mini(left,int(s.people[sid]))
		if pending: count = mini(count,pending.get(sid,0))
		if count==s.people[sid]: s.people.erase(sid)
		elif count: s.people[sid] -= count
		if not count: continue
		left -= count
		scope.A["可转化人数"] -= count
		model.deaths += count
		scope.A["转化人数"] += count
		var fact = {"place":t,"owner":s.owner,"species":sid,"count":count,"day":day}
		model.conversions.append(fact)
		facts.append(fact)
	var law = plan.ports.get("收纳转化者")
	if facts and law and model.rules.has("archive") and gates.get("收纳转化者",1)>0 and _amount(t,law,scope)>0:
		model.archive.append_array(facts)
		_record(t,law,scope.A["转化人数"],scope.A["转化人数"])


# 同一批次按在地易感人数分配，累计取整确保各族之和与批次数一致。
func _expose(model,t,s,law):
	var scope = _scope(model,s)
	var total = scope.A["可转化人数"]
	if not total: return false
	var request = maxi(0,_amount(t,law,scope))
	if not request: return false
	var n = mini(total,request)
	var ids = s.people.keys()
	ids.sort()
	s.pending = {}
	var seen = 0
	var paid = 0
	for sid in ids:
		if model._excluded.has(sid): continue
		seen += s.people[sid]
		var count = roundi(float(n)*seen/total)-paid
		if count: s.pending[sid] = count
		paid += count
	_record(t,law,request,n,"易感人数不足" if request>n else "")
	return true


func _contact(model,scopes):
	var law = plan.ports.get("接触延迟")
	if not law or not model.rules.has("contact") or gates.get("建立接触",1)<=0: return
	var batch = plan.ports.get("接触人数")
	if day%law.period or (batch and day%batch.period): return
	var requests = {}
	for t in scopes:
		var s = model.sites[t]
		var airborne = batch!=null and (s.get("dust",0)>0 or s.get("sediment",0)>0)
		if not s.units and not airborne: continue
		var delay = _amount(t,law,scopes[t])
		if delay<=0: continue
		if delay>1000000:
			_record(t,law,delay,0,"超过期限上限")
			continue
		for dest in [t]+s.near if model.rules.contact.reach and s.units else [t]:
			requests[dest] = mini(delay,requests.get(dest,delay))
	for t in requests:
		var s = model.sites[t]
		s.exposed = true
		if not s.due and plan.ports.has("到期转化") and model._affected(s):
			if batch and not _expose(model,t,s,batch): continue
			s.due = day+requests[t]
			_record(t,law,requests[t],requests[t])


func _birth(model,t,scope):
	var law = plan.ports.get("孕育消耗")
	if not law or not model.rules.has("birth") or gates.get("孕育效率",100)<=0: return
	var cost = _amount(t,law,scope)
	if cost<=0: return
	var s = model.sites[t]
	if s.energy<cost:
		_record(t,law,cost,0,"能量不足")
		return
	s.energy -= cost
	s.activity[int(model.body.days)] = 1
	model.births.append({"place":t,"day":day})
	_record(t,law,cost,cost)


func advance(model):
	day = model.day
	if annual_only and day%365 and day%365!=1 and day!=model.next_due: return
	model.next_due = 0
	var scopes = {}
	for t in model.sites:
		var s = model.sites[t]
		s.exposed = false
		if s.units or s.activity or s.energy or s.due or s.get("dust",0) or s.get("sediment",0): scopes[t] = _scope(model,s)
	_move(model,scopes)
	var arrivals = _spread(model,scopes)
	for t in scopes:
		var scope = scopes[t]
		_damage(model,t,scope)
		_modify(model,t,scope,2)
		_convert(model,t,scope)
		_modify(model,t,scope,3)
	_contact(model,scopes)
	for t in scopes:
		var scope = scopes[t]
		_modify(model,t,scope,4)
		scope.A["待转化日"] = model.sites[t].due
		_modify(model,t,scope,5)
		_birth(model,t,scope)
	if arrivals: _deposit(model,arrivals)
	if annual_only:
		for s in model.sites.values():
			if s.due and (not model.next_due or s.due<model.next_due): model.next_due = s.due
