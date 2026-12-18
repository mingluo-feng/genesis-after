extends RefCounted
## 每次试算独立创建。只向正式模块提交请求，随本次结算副本一起提交或丢弃。
const F = preload("foundation.gd")
const Population = preload("../populations/model.gd")
const Nutrition = Population.Nutrition
const Demography = preload("../populations/demography.gd")
const Migration = preload("foundation_migration.gd")
const Life = preload("foundation_life.gd")
var production
var graph_orders = []
var business = {}
var plan
var extra
var countries
var year
var weather = {}
var effects = {}
var values
var decisions = {}
var ration_inputs = {}
var unavailable = {}
var report = {"events":[],"errors":[],"actual":{}}


static func initial(state,compiled):
	var result = {"国家":{},"种族":{}}
	for cid in state.countries: result["国家"][cid] = F.defaults_for(compiled,"国家",cid).duplicate()
	for tid in state.tiles:
		for sid in state.tiles[tid].people:
			if state.tiles[tid].people[sid]>0:
				result["种族"].get_or_add(tid,{})[sid] = F.defaults_for(compiled,"种族",sid).duplicate()
	return result


func _init(w,state,opening=false):
	production = w.production
	plan = w.foundation_plan
	extra = w.opening_evolution if opening else w.evolution_plan
	countries = w.history[0].nations if opening else w.nations
	year = int(state.year)
	values = state.foundation.duplicate(true)
	if w.habitat: weather = w.habitat.opening if opening else w.habitat.current
	if w.surface_cycle: effects = w.surface_cycle.opening_effects if opening else w.surface_cycle.effects


func _countries(state,totals):
	var actors = {}
	for cid in countries:
		var c = countries[cid]
		if c.has("fell") or c.has("awaiting") or not totals.countries.has(cid): continue
		var row = totals.countries[cid]
		var primary = state.countries[cid].get("required_primary","")
		var other = 0
		for sid in row.people:
			if sid!=primary: other = maxi(other,row.people[sid])
		var food = 0
		for t in row.tiles: food += state.tiles[t].food
		var goal = production.grouped(c.target)
		actors[cid] = {"人口":row.total,"领地":row.tiles.size(),"粮食":food,"科技":c.tech,"统治":c.rule,
			"文化":c.culture,"点数":c.points,"行动力":c.moves,"农业目标":goal[0],"工业目标":goal[1],
			"研究目标":goal[2],"要求主体":int(primary!=""),"主体人数":row.people.get(primary,0),"最大他族":other}
		if not plan.legacy:
			actors[cid].merge({"住房":c.housing,"矿石":c.ore,"研究进度":c.research,
				"人口上限":c.capacity,"上年缺粮":c.balance.get("short",0)})
			for key in plan.defaults["种族"]:
				var total = 0.0
				for t in row.tiles:
					var local = values["种族"].get(t,{})
					for sid in state.tiles[t].people:
						total += state.tiles[t].people[sid]*local.get(sid,F.defaults_for(plan,"种族",sid))[key]
				actors[cid]["居民均值_"+key] = total/maxi(1,row.total)
	return actors


func decide(state):
	var facts = _countries(state,Population.census(state))
	var result = F.evaluate(plan,"决策",year,facts,values["国家"],extra)
	if result.ok and plan.stages["选址"]: result.facts = facts
	return result


func _accept(phase,result,t=""):
	if not result.ok:
		report.errors.append(phase+" "+t+" · "+result.error)
		return {}
	for e in result.events:
		if e.has("ref"): Life.collect(self,e,t)
		report.events.append(e.merged({"phase":phase,"tile":t}))
	if phase=="决策":
		decisions = result.out
		if result.has("done"): report.done = result.done.duplicate(true)
		if result.has("sites"): report.sites = result.sites.duplicate(true)
		report.errors.append_array(result.get("site_errors",[]))
	if t:
		values["种族"][t] = result.values
	else:
		values["国家"].merge(result.values,true)
	return result.out


func failures(state,totals):
	var actors = _countries(state,totals)
	var r = F.evaluate(plan,"存续",year,actors,values["国家"],extra)
	var outputs = _accept("存续",r)
	var failed = {}
	for cid in outputs:
		if outputs[cid].get("解体",0)<=0: continue
		var names = []
		for e in r.events:
			if e.actor==cid and not e.has("ref") and e.target=="解体" and e.amount>0 and e.rule not in names: names.append(e.rule)
		failed[cid] = {"reason":"civil_rule","law":"、".join(names),"population":actors[cid]["人口"]}
	Life.country_deaths(self,actors,failed)
	return failed


func found(state,events):
	Life.found(self,state,events)


func migration(state,budgets,entry_filter):
	return Migration.propose(self,state,budgets,entry_filter)


func _residents(t,tile):
	var climate = weather.get(t,{})
	var land = effects.get(t,{})
	var rows = {}
	var count = 0
	for sid in tile.people:
		if tile.people[sid]<=0: continue
		count += tile.people[sid]
		rows[sid] = {"人口":tile.people[sid],"地力":land.get("soil",tile.get("land_state",{}).get("soil",0)),
			"旱损":land.get("drought",0),"涝损":land.get("flood",0),
			"深海适居":int(not tile.has("deep_allowed") or tile.deep_allowed.has(sid)),
			"气温":climate.get("heat",0),"湿度":climate.get("humidity",0),
			"可用氧":climate.get("dissolved",climate.get("oxygen",0)),"水压":climate.get("water_pressure",0)}
	for row in rows.values():
		row.merge({"总人数":count,"族数":rows.size()})
		if not plan.legacy:
			for key in plan.defaults["国家"]:
				row["所属国_"+key] = values["国家"].get(tile.owner,{}).get(key,0)
	return rows


func supply(state,places,project):
	var mods = {}
	for t in places:
		var actors = _residents(t,state.tiles[t])
		if not actors: continue
		var site = null
		if not plan.legacy:
			site = project.call(state,t)
			for sid in actors: actors[sid]["原口粮率"] = site.groups[sid].need_pct
			ration_inputs[t] = {"actors":actors,"before":values["种族"].get(t,{})}
		var r = F.evaluate(plan,"供养",year,actors,values["种族"].get(t,{}),extra)
		var outputs = _accept("供养",r,t)
		for sid in actors:
			var rate = clampi(roundi(outputs.get(sid,{}).get("口粮率",0)),0,1000)
			if plan.legacy and rate==100: continue
			if not site: site = project.call(state,t)
			var base = site.groups[sid].need_pct
			var delta = roundi(base*(rate-100)/100.0) if plan.legacy else rate-base
			if delta:
				mods["civil/"+F.Live.District.cohort_id(t,sid)] = {"tile":t,"group":sid,"add":{"need_percent":delta}}
	return mods


# 首次到达的族群按当地供养规则试算。读取供养开始前的属性，不二次扣费或生成实际记录。
func arrival_rate(t,local,sid,base):
	if not plan.stages["迁居"]: return base
	var prior = ration_inputs.get(t,{"actors":{},"before":{}})
	var actors = _residents(t,local)
	for key in actors:
		actors[key]["原口粮率"] = base if key==sid else prior.actors.get(key,{}).get("原口粮率",0)
	var projected = F.evaluate(plan,"供养",year,actors,prior.before,extra)
	if not projected.ok:
		report.errors.append("迁入试算 "+t+" · "+projected.error)
		unavailable[[t,sid]] = true
		return base
	return clampi(roundi(projected.out[sid].get("口粮率",0)),0,1000)


func vitals(t,tile,site,row,food,prior,enabled):
	var actors = _residents(t,tile)
	if not actors: return []
	for sid in actors:
		var group = site.groups[sid]
		var health = {"risk":0,"fertility":1000}
		if food.rates[sid]>0:
			if enabled: health = Nutrition.record(tile,sid,group.count,prior.get(sid,{}))
			elif row.shortage:
				health = {"risk":120.0*row.shortage/row.need,"fertility":1000.0*row.consumed/row.need}
		elif enabled: tile.rations.exempt += group.count
		var fit = food.get("adaptation",{}).get(sid,{})
		if not plan.legacy:
			var mix = tile.get("mix",{}).get(sid,{})
			actors[sid].merge({"缺粮率":food.get("gap",1000.0*row.shortage/maxi(1,row.need)),
				"需粮率":food.rates[sid],"营养损伤":health.get("damage",0),"连饥年数":health.get("streak",0),
				"男性":mix.get("male",0),"女性":mix.get("female",0)})
		actors[sid].merge({"余位":site.room,"容量":site.capacity,"增长潜力":group.natural_per_1000,
			"增长倍率":site.natural_pct,"环境死亡":fit.get("mortality",0),"环境生育":fit.get("birth",100),
			"饥饿风险":health.risk,"营养生育":health.fertility,"缺粮":row.shortage,"需粮":row.need,"配对":group.get("pairs",0)})
	var result = F.evaluate(plan,"生死",year,actors,values["种族"].get(t,{}),extra)
	var outputs = _accept("生死",result,t)
	var slots = site.room
	var orders = []
	var carry = tile.get("demography",{})
	var next = {}
	if not result.ok: return []
	Life.cohort_deaths(self,t,actors,outputs)
	var queue = outputs.keys()
	if not plan.legacy:
		queue.sort_custom(func(a,b):
			var x = outputs[a].get("优先生育",0)
			var y = outputs[b].get("优先生育",0)
			return a<b if x==y else x>y)
	for sid in queue:
		var old = carry.get(sid,{})
		var left = actors[sid]["人口"]
		var actual = {}
		var rest = {}
		for field in ["死亡","饥亡","出生"]:
			var amount = outputs[sid].get(field,0)+old.get(field,0)
			var birth = field=="出生"
			var limit = left
			if birth: limit = slots if left else 0
			var n = mini(floori(amount),limit)
			rest[field] = amount-floorf(amount)
			actual[field] = n
			if n<=0: continue
			var order = Demography._change("birth" if birth else "death",t,sid,n,row,"shortage" if field=="饥亡" else "natural")
			if birth:
				slots -= n
				if not plan.legacy and outputs[sid].has("男性千分比") and tile.get("mix",{}).has(sid):
					var share = minf(1000,outputs[sid]["男性千分比"])
					var desired = n*share/1000.0+old.get("male_fraction",0)
					var male = mini(n,floori(desired))
					rest.male_fraction = desired-male
					order.mix = {"male":male,"female":n-male}
				elif plan.legacy and tile.get("mix",{}).get(sid,{}).has_all(["male","female"]):
					var both = n+old.get("parity",0)
					var male = both >> 1
					rest.parity = both%2
					order.mix = {"male":male,"female":n-male}
			else: left -= n
			orders.append(order)
		if left:
			if plan.legacy and not rest.has("parity"): rest.parity = old.get("parity",0)
			if old.has("male_fraction") and not rest.has("male_fraction"): rest.male_fraction = old.male_fraction
			next[sid] = rest
		report.actual.get_or_add(t,{})[sid] = actual
	Life.cohort_births(self,t,tile,row,slots,orders)
	tile.demography = next
	return orders


func finish(result):
	var current = initial(result.state,plan)
	for t in current["种族"]:
		for sid in current["种族"][t]:
			if values["种族"].get(t,{}).has(sid): current["种族"][t][sid] = values["种族"][t][sid]
	current["国家"] = values["国家"]
	result.state.foundation = current
	result.world.foundation = report


# 评分只读取候选地与年初国家快照。重复考察不会多扣一次国家属性。
static func site_score(w,c,t,kind,distance=0,pressure=0,observe=false):
	var decision = w.foundation_decision
	var base = 0
	if kind!="retreat":
		var output = decision.get("out",{}).get(c.id,{})
		for role in ["平原","山地","森林","水域"]:
			if w.supports_site(t,role): base+=output.get("偏"+role,0)
	if not decision.has("facts"): return base
	var facts = decision.facts[c.id].duplicate()
	var local = w.local_state.tiles[t]
	var friends = 0
	var others = 0
	for n in w.near[t]:
		if w.owners.get(n)==c.id: friends+=1
		elif w.owners.has(n): others+=1
	for terrain in ["平原","山地","森林","水域"]: facts[terrain] = int(w.supports_site(t,terrain))
	facts.merge({"探索中":int(kind=="explore"),"扩张中":int(kind=="expand"),"撤守中":int(kind=="retreat"),
		"沿海":int(w.geography.regions[w.geography.index[t]].coast),"本地人口":w.Regional.Growth._population(local),
		"当地存粮":local.food,"地力":local.get("land_state",{}).get("soil",0),"本国邻区":friends,"他国邻区":others,
		"同类地形数":c.land.filter(func(held):return w.site_label(held)==w.site_label(t)).size(),"距都步数":distance,"海域压力":pressure})
	var result = F.evaluate(w.foundation_plan,"选址",w.turn,{c.id:facts},decision.values,w.evolution_plan)
	if not result.ok:
		if not observe: decision.get_or_add("site_errors",[]).append(t+" · "+result.error)
		return null
	var out = result.out[c.id]
	var score = base+out.get("加分",0)-out.get("减分",0)
	var excluded = out.get("排除",0)>0
	if observe: return null if excluded else score
	decision.get_or_add("sites",{}).get_or_add(t,{}).get_or_add(c.id,{})[kind] = {
		"score":score,"excluded":excluded,"rules":result.events.map(func(e):return e.rule)}
	return null if excluded else score


static func _priority(keys,out):
	var result = keys.duplicate()
	result.sort_custom(func(a,b):
		var x = out.get("优先"+a.trim_prefix("投"),0)
		var y = out.get("优先"+b.trim_prefix("投"),0)
		return keys.find(a)<keys.find(b) if x==y else x>y)
	return result


static func govern(w,c,vacated,limit,start,rest):
	var out = w.foundation_decision.get("out",{}).get(c.id,{})
	var done = {}
	if not w.foundation_plan.legacy and out: w.foundation_decision.get_or_add("done",{})[c.id] = done
	var stats = {"投住房":"housing","投科技":"tech","投统治":"rule","投文化":"culture"}
	var use_scores = w.basis.custom_growth or w.cfg.policies[c.id][2] in ["","pop"] or (w.Hand.mandate(w,c) and w.directive.mode not in ["tech","rest"])
	if use_scores:
		w.basis.invest(w,c,"tech" if w.Hand.mandate(w,c) and w.directive.mode=="tech" else w.cfg.policies[c.id][2],limit,start,out,done)
		if w.journal.serial-start==limit: return
	for key in _priority(stats.keys(),out) if not use_scores else []:
		var stat = stats[key]
		var cap = w.rules.culture.limit if stat=="culture" and w.uses_culture() else w.Regional.Growth.LIMIT
		var amount = mini(c.points,mini(cap-c[stat],floori(out.get(key,0))))
		if out.get(key,0)>0: done[key] = 0
		if amount<=0: continue
		if w._invest(c,"pop" if stat=="housing" else stat,amount,{"law":key}): done[key] = amount
		if w.journal.serial-start==limit: return
	if w.decision_index and w.SupplyTurn.govern(w,c,vacated,limit,start,rest,done): return
	var actions = {"探索":"explore","扩张":"expand"}
	if w.basis.custom_actions:
		w.WorldBasis.Templates.govern(w,c,vacated,limit,start,rest,done)
	for key in _priority(actions.keys(),out) if not w.basis.custom_actions else []:
		if out.get(key,0)>0: done[key] = 0
		if rest: break
		var kind = actions[key]
		var tried = {}
		var remaining = floori(out.get(key,0))
		while remaining>0 and w.basis.permits(c,kind) and not w.Hand.cost_problem(w,c,kind):
			var eligible = []
			for held in c.land:
				for t in w.near[held]:
					if tried.has(t) or t in eligible or not w._open_frontier(c,t,vacated): continue
					if c.explored.has(t)!=(kind=="expand") or (w.geography.is_water(t) and w.water_problem(c,kind,t)): continue
					eligible.append(t)
			if not eligible: break
			eligible.sort()
			var best = ""
			var top = -INF
			var allowed = []
			for t in eligible:
				var score = site_score(w,c,t,kind)
				if score==null: continue
				allowed.append(t)
				if score>top:
					top = score
					best = t
			if not best: break
			var choice = w._site_choice(c,kind,allowed,best,"")
			choice.traits = {}
			choice.law = key
			w._field(c,kind,best,choice)
			done[key] += 1
			if w.journal.serial-start==limit: return
			tried[best] = true
			remaining -= 1
	if limit>=0: return
	if w.basis.plan(w,c):
		done["产业分配"] = c.shares.duplicate()
		return
	var a = out.get("农业",0)
	var b = out.get("工业",0)
	var total = a+b+out.get("研究",0)
	if total<=0: return
	var prior = c.shares
	var farm = roundi(100.0*a/total)
	var both = roundi(100.0*(a+b)/total)
	c.shares = w.production.policy(c.target,[farm,both-farm,100-both])
	done["农工研" if w.production.standard else "产业分配"] = c.shares.duplicate()
	c.decision = "种族与国家法则"
	w.journal.plan(c,prior,{"capacity":w.economy.capacity(c.land,w.land),"law":c.decision,"chosen":c.shares})
