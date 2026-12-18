extends RefCounted
## 内化世界独立年结。收纳档案永远保留来源，内界出生不会增加外部晶簇或收纳总量。
const Base = preload("base.gd")


static func start(model,prior):
	var realm = prior.get("realm",{}).duplicate(true)
	if not realm:
		realm = {"nations":{},"plants":0,"animals":0,"food":0,"people":0,"ecology":{},
			"tech":int(model.rules.stats.tech),"culture":int(model.rules.stats.culture),"research":0,"works":0}
	realm.collect = model.cycle.plan.ports.has("收纳转化者") and model.cycle.gates.get("收纳转化者",1)>0
	realm.intake = []
	realm.arrivals = 0
	for f in model.archive:
		var nation = realm.nations.get_or_add(f.owner,{"people":{},"since":ceili(f.day/365.0),"population":0})
		nation.people[f.species] = nation.people.get(f.species,0)+f.count
		nation.population += f.count
		realm.people += f.count
		realm.arrivals += f.count
	return realm


static func _level(plan,target,scope,prior):
	return mini(100,_amount(plan,target,scope,prior))


static func _amount(plan,target,scope,fallback=0):
	var law = plan.ports.get(target)
	if not law or int(scope.T["日"])%law.period: return fallback
	var condition = Base.Formula.calc(law.condition,scope)
	if not is_finite(condition) or condition<=0: return fallback
	var value = Base.Formula.calc(law.code,scope)
	return clampi(roundi(value),0,1000000000) if is_finite(value) else fallback


static func advance(row,year,plan):
	var r = row.realm
	for e in r.intake:
		for k in e.counts:
			r.ecology[k] = r.ecology.get(k,0)+e.counts[k]
		r.animals += e.animals
		r.plants += e.plants
	# 内界各族保留记忆。口粮不足只暂停新生，不抹去已经收纳的居民。
	var scope = {"T":{"日":365*year},"A":{"内界人口":r.people,"内界植被":r.plants,"内界兽群":r.animals,
		"内界粮食":r.food,"内界科技":r.tech,"内界文化":r.culture,
		"科技":row.stats.tech,"统治":row.stats.rule,"文化":row.stats.culture}}
	r.growth = _amount(plan,"内界生长",scope) if r.plants else 0
	r.grazed = mini(r.plants,_amount(plan,"内界放牧",scope)) if r.animals else 0
	r.plants += r.growth-r.grazed
	scope.A["放牧实耗"] = r.grazed
	r.animals += _amount(plan,"内界兽群繁殖",scope)
	scope.A["内界植被"] = r.plants
	scope.A["内界兽群"] = r.animals
	r.harvest = _amount(plan,"内界粮产",scope)
	r.consumed = mini(_amount(plan,"内界需粮",scope),r.food+r.harvest)
	r.food = mini(1000000000,r.food+r.harvest-r.consumed)
	scope.A["内界粮食"] = r.food
	r.born = mini(r.food,_amount(plan,"内界新生",scope)) if r.people else 0
	var study = _amount(plan,"内界研究",scope) if r.people else 0
	r.research += study
	scope.A.merge({"本年收纳":r.arrivals,"本年研究":study,"研究积累":r.research,"著述积累":r.works},true)
	r.works += _amount(plan,"内界著述",scope)
	scope.A["著述积累"] = r.works
	r.tech = _level(plan,"内界科技等级",scope,r.tech)
	r.culture = _level(plan,"内界文化等级",scope,r.culture)
	var total = 0
	var paid = 0
	var scholars = 0
	for cid in r.nations:
		var nation = r.nations[cid]
		for sid in nation.people:
			total += nation.people[sid]
			var births = roundi(r.born*float(total)/r.people)-paid
			nation.people[sid] += births
			nation.population += births
			paid += births
		var share = roundi(study*float(total)/r.people)-scholars
		scholars += share
		nation.study = nation.get("study",0)+share
		var local = {"T":scope.T,"A":scope.A.merged({"聚落人口":nation.population,"聚落研究":nation.study,
			"聚落年数":year-nation.since+1,"聚落族数":nation.people.size()})}
		nation.villages = _amount(plan,"聚落数量",local)
		nation.tech = _level(plan,"聚落科技",local,nation.get("tech",row.stats.tech))
		nation.culture = _level(plan,"聚落文化",local,nation.get("culture",row.stats.culture))
	r.people += paid
	r.food -= paid
