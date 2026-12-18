extends RefCounted
## 对象图只处理独立对象。地方种族和国家的结构请求分别由人口与归属接口提交。
const F = preload("foundation.gd")
const Population = preload("../populations/model.gd")
const Demography = preload("../populations/demography.gd")


static func collect(session,e,t):
	var ref = e.ref
	if e.op in ["建立","断开"] or ref[0]=="site":
		session.graph_orders.append({"op":e.op,"target":ref,"source":e.rule})
		return
	var table = session.business.get_or_add(t,{})
	var people = ref[0]=="species" and e.op=="产生"
	var order = table.get_or_add([e.op,ref[1]],{"op":e.op,"target":ref,"tile":t,"sources":[],
		"requested":0 if people else 1,"actual":0,"reason":"","implicit":false,"tick":session.year})
	if e.rule not in order.sources: order.sources.append(e.rule)
	if people: order.requested = maxi(order.requested,floori(e.amount))


static func _guard(plan,kind,attrs):
	for key in plan.modes.get(kind,{}):
		if plan.modes[kind][key]=="守恒量" and attrs.get(key,0)>0: return "仍有守恒量「"+key+"」，请先转走"
	return ""


static func _new(plan,kind,id):
	var attrs = F.defaults_for(plan,kind,id).duplicate()
	for key in plan.modes.get(kind,{}):
		if plan.modes[kind][key]=="守恒量": attrs[key]=0
	return attrs


static func _sorted(table):
	var keys = table.keys()
	keys.sort()
	return keys


static func cohort_deaths(session,t,actors,outputs):
	var batch = session.business.get(t,{})
	for key in _sorted(batch):
		var q = batch[key]
		if q.op!="消亡": continue
		var sid = q.target[1]
		session.report.get_or_add("structure",[]).append(q)
		if not actors.has(sid):
			q.reason = "本地没有该族群"
			continue
		q.reason = _guard(session.plan,"种族",session.values["种族"][t][sid])
		if q.reason: continue
		q.actual = 1
		q.people = actors[sid]["人口"]
		outputs[sid]["死亡"] = q.people


static func cohort_births(session,t,tile,row,slots,orders):
	var batch = session.business.get(t,{})
	for key in _sorted(batch):
		var q = batch[key]
		if q.op!="产生": continue
		var sid = q.target[1]
		session.report.get_or_add("structure",[]).append(q)
		if batch.has(["消亡",sid]): q.reason = "同一期消亡优先"
		elif tile.people.get(sid,0)>0: q.reason = "本地已有该族群"
		elif tile.has("deep_allowed") and not tile.deep_allowed.has(sid): q.reason = "当地不适居"
		elif not q.requested: q.reason = "未满一人"
		elif not slots: q.reason = "没有余位"
		else:
			q.actual = mini(slots,q.requested)
			slots -= q.actual
			if q.actual<q.requested: q.reason = "受当地余位限制"
			orders.append(Demography._change("birth",t,sid,q.actual,row,"civil_origin"))
			session.values["种族"].get_or_add(t,{})[sid] = _new(session.plan,"种族",sid)
			session.report.actual.get_or_add(t,{})[sid] = {"出生":q.actual,"死亡":0,"饥亡":0}


static func country_deaths(session,actors,failed):
	var batch = session.business.get("",{})
	for key in _sorted(batch):
		var q = batch[key]
		if q.op!="消亡": continue
		var id = q.target[1]
		session.report.get_or_add("structure",[]).append(q)
		if not actors.has(id):
			q.reason = "国家未在场"
			continue
		q.reason = _guard(session.plan,"国家",session.values["国家"][id])
		if q.reason: continue
		q.actual = 1
		var names = q.sources.duplicate()
		if failed.has(id): names.append(failed[id].law)
		failed[id] = {"reason":"civil_rule","law":"、".join(names),"population":actors[id]["人口"]}


# 由 Population 在本年安置结束后调用，不允许直接写 owner 或凭空增加建国人口。
static func found(session,state,events):
	var batch = session.business.get("",{})
	for key in _sorted(batch):
		var q = batch[key]
		if q.op!="产生": continue
		var id = q.target[1]
		var profile = state.countries[id]
		session.report.get_or_add("structure",[]).append(q)
		if batch.has(["消亡",id]) or profile.get("fallen_year")==state.year: q.reason = "同一期消亡优先"
		elif profile.has("fallen_year"): q.reason = "该国已经灭亡，不能重复使用国号"
		elif not profile.has("awaiting"): q.reason = "国家已在场"
		else:
			var t = profile.awaiting
			var tile = state.tiles[t]
			q.tile = t
			if tile.owner: q.reason = "预定建都地已有归属"
			elif not tile.people.values().any(func(n):return n>0): q.reason = "预定建都地没有居民"
			else:
				var order = {"kind":"ownership","tile":t,"from":"","to":id,"reason":"civil_found"}
				q.reason = Population._change(state,events,order,0)
				if not q.reason:
					profile.erase("awaiting")
					q.actual = 1
					q.people = events.back().data.count
					session.values["国家"][id] = _new(session.plan,"国家",id)
					session.report.get_or_add("founded",{})[id] = t


static func register(w,c,t):
	c.awaiting = t
	c.land.clear()
	w.owners.erase(t)
	w.Regional.transfer(w.local_state,t,"")
	w.local_state.tiles[t].erase("vacated_by")
	w.local_state.countries[c.id].awaiting = t
	w.local_state.foundation["国家"].erase(c.id)


static func activate(w,c,t):
	c.erase("awaiting")
	c.land = [t]
	c.established = w.turn
	c.turn = w.turn
	w.owners[t] = c.id
	w.Regional.sync(w.local_state,c,w)
	c.base = c.capacity
	w.events[c.id].append("在%s建国，登记居民 %d 人" % [t,c.pop])
	w.journal.note(c.id,"founded","setup","system",{"region":t,"terrain":w.site_label(t),"pop":c.pop,
		"food":c.food,"ore":c.ore,"shares":c.shares,"land":1},"",w.Evidence.opening(c,
		w.world_setup.get("stock",w.rules.STARTING_STOCK),c.capacity,{"total":c.points},t,w.site_label(t),w.basis.skills))
