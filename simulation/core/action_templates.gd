extends RefCounted
## 模板只保存编号与参数。每次行动先检查本次快照，再由国家账和地区账提交变化。
const Effects = preload("../growth/ability_effects.gd")
const Files = preload("res://game/game_files.gd")
static var rules = JSON.parse_string(FileAccess.get_file_as_string(Files.atlas())).rules
const TYPES = {"explore":"勘探边地","expand":"迁入并占领","move":"境内迁居","exchange":"资源转换"}
const AREAS = {"any":"陆地和水域","land":"仅陆地","sea":"仅水域"}
const MODES = {"always":"必定成功","roll":"指标掷骰","chance":"固定概率"}
const OPERATORS = ["≥","≤","=","<",">"]
const LIMIT = 24
const FACTS = {"population":"人口","land":"领地","moves":"行动力","materials":"物料","need":"需粮"}


static func row(kind):
	var frontier = kind in ["explore","expand"]
	var cost = rules.cost.get(kind,{})
	return {"name":TYPES[kind],"type":kind,"area":"any","ap":float(cost.get("ap",1)),
		"conditions":[],"costs":{"food":cost.food} if cost.has("food") else {},"gains":{},
		"mode":"roll" if frontier else "always","metric":kind if frontier else "explore","chance":80.0,
		"priority":20.0 if kind=="expand" else 10.0,"explored":kind=="expand","party":100.0,
		"sea_metric":"voyage","threshold":rules.waters.tech if frontier else 0.0,
		"sea_food":rules.waters.expandFood if kind=="expand" else 0.0,
		"source":rules.waters.sourcePopulation if kind=="expand" else 0.0,
		"multiplier":rules.exploreRewardMultiplier,"loss":true,"guarantee":rules.exploreGuaranteedAt}


static func defaults():
	var result = {"explore":row("explore"),"expand":row("expand")}
	result.explore.name = "探索"
	result.expand.name = "扩张"
	return result


static func metrics(extra):
	var options = {}
	for id in Effects.LABELS: options[id] = Effects.LABELS[id][0]
	options.merge(extra)
	return options


static func readings(pack):
	var options = FACTS.duplicate()
	for id in pack.stores: options["store/"+id] = pack.stores[id].name
	for id in pack.skills: options["skill/"+id] = pack.skills[id].name
	var ports = metrics(pack.metrics)
	for id in ports: options[id] = "指标 · "+ports[id]
	return options


static func whole(n,low,high):
	return typeof(n) in [TYPE_FLOAT,TYPE_INT] and is_finite(n) and n>=low and n<=high and floorf(n)==n


static func valid_name(s):
	return s is String and s and s.length()<=12 and s.strip_edges()==s and s.strip_escapes()==s


static func custom_id(id,prefix):
	return (id is String or id is StringName) and id.begins_with(prefix) and str(id).length()<=48 and str(id).is_valid_ascii_identifier()


static func problem(pack):
	if not pack.get("metrics") is Dictionary or pack.metrics.size()>Effects.LIMIT: return "指标最多 %d 项"%Effects.LIMIT
	var names = metrics({}).values()
	for id in pack.metrics:
		var title = pack.metrics[id]
		if not custom_id(id,"metric_") or not valid_name(title) or title in names: return "指标编号或名称无效，名称不可重复"
		names.append(title)
	if not pack.get("templates") is Dictionary or pack.templates.size()>LIMIT: return "行动最多 %d 项"%LIMIT
	var ports = metrics(pack.metrics)
	var fields = readings(pack)
	var required = row("exchange")
	names.clear()
	for id in pack.templates:
		var a = pack.templates[id]
		if id not in ["explore","expand"] and not custom_id(id,"act_"): return "行动编号无效"
		if not a is Dictionary or a.size()!=required.size() or not a.has_all(required.keys()) or not valid_name(a.name) or a.name in names:
			return "请检查行动字段和名称，名称不可重复"
		names.append(a.name)
		if not TYPES.has(a.type) or not MODES.has(a.mode) or not AREAS.has(a.area) or not ports.has(a.metric) or not ports.has(a.sea_metric):
			return a.name+"的执行方式或指标无效"
		if not a.explored is bool or not a.loss is bool: return a.name+"的条件无效"
		for k in ["ap","priority","party","chance","threshold","sea_food","source","multiplier","guarantee"]:
			var high = 100 if k in ["ap","chance","priority","multiplier","guarantee"] else 100000
			if not whole(a[k],1 if k in ["ap","party"] else 0,high): return a.name+"的数值超出范围"
		if not a.conditions is Array or a.conditions.size()>16: return a.name+"最多 16 项条件"
		for test in a.conditions:
			if not test is Dictionary or test.size()!=3 or not fields.has(test.get("key")) or test.get("op") not in OPERATORS or not whole(test.get("value"),-1000000,1000000):
				return a.name+"的条件无效"
		for table in [a.costs,a.gains]:
			if not table is Dictionary: return a.name+"的收支无效"
			for key in table:
				if not pack.stores.has(key) or not whole(table[key],1,1000000): return a.name+"的资源或数量无效"
	return ""


static func read(model,c,key):
	match key:
		"population": return c.pop
		"land": return c.land.size()
		"moves": return c.moves
		"materials": return c.get("materials",0)
		"need": return c.get("need",0)
	if key.begins_with("skill/"): return model.level(c,key.get_slice("/",1))
	if key.begins_with("store/"):
		var id = key.get_slice("/",1)
		return c[id] if id in model.STORES else c.goods[model.product_key(id)]
	return model.effect(c,key)


static func passes(n,test):
	match test.op:
		"≥": return n>=test.value
		"≤": return n<=test.value
		">": return n>test.value
		"<": return n<test.value
	return n==test.value


static func cost(a,sea):
	var bill = a.costs.duplicate()
	if sea and a.sea_food: bill.food = sea.food
	return bill


static func problem_at(w,c,id,t,vacated,tried):
	var model = w.basis
	if not w.local_state: return "此行动需要地区世界"
	if not model.templates.has(id): return "本世界没有这项行动"
	var a = model.templates[id]
	if c.moves<a.ap: return "行动力不足"
	for test in a.conditions:
		var n = read(model,c,test.key)
		if not passes(n,test):
			return "%s 需 %s %d，当前 %s"%[model.fields[test.key],test.op,test.value,str(n)]
	var sea = {}
	if a.type!="exchange":
		if not w.land.has(t): return "请选择地区"
		var wet = w.geography.is_water(t)
		if a.area!="any" and wet!=(a.area=="sea"): return AREAS[a.area]
		if a.type=="move":
			if w.owners.get(t)!=c.id: return "请选择本国的迁入地"
			if not w.Regional.expedition_source(w.local_state.tiles,c,t,w.near[t]): return "没有可迁出的相邻居民"
		else:
			if w.owners.has(t): return "已归属"+w.nations[w.owners[t]].name
			if not w._open_frontier(c,t,vacated): return "撤守后暂不可进入"
			if not w.near[t].any(func(n):return w.owners.get(n)==c.id): return "需要与本国领土共边且可通行"
			if a.explored and not c.explored.has(t): return "需先探索一次"
			if a.type=="expand" and tried.has(t): return "本年已尝试扩张"
			if c.pop<=1 and ("migrate" in operations(model,id) or (a.type=="explore" and a.loss and a.mode!="always")): return "需至少留守 1 人"
			if a.type=="expand" and not a.gains:
				var ops = operations(model,id)
				if ops.all(func(op):return op.begins_with("right/") and t in c.get("rights",{}).get(op.trim_prefix("right/"),[])):
					return "已取得所需关系"
		if wet:
			sea = w.voyage(c,t,null,null,null,a)
			var issue = w.water_problem(c,a.type,t,a,sea)
			if issue: return issue
		if a.type in ["expand","move"] and "migrate" in operations(model,id):
			var origin = sea.get("origin","") if wet else w.Regional.expedition_source(w.local_state.tiles,c,t,w.near[t])
			if not origin: return "没有可派遣的居民"
			var people = w.local_state.tiles[origin].people
			if w.habitat and not wet: people = w.habitat.eligible(w.local_state,c.id,t,people)
			if people.values().reduce(func(x,y):return x+y,0)<4: return "可迁出居民不足 4 人"
	var bill = cost(a,sea)
	for key in bill:
		if read(model,c,"store/"+key)<bill[key]: return "%s不足，需要 %d"%[model.stores[key].name,bill[key]]
	return ""


static func settle(w,c,bill,gains,state=null):
	if state==null: state = w.local_state
	var accounts = {}
	for key in w.basis.stores:
		if not bill.has(key) and not gains.has(key): continue
		var row = w.basis.stores[key]
		var prior = read(w.basis,c,"store/"+key)
		var spent = int(bill.get(key,0))
		var earned = gains.get(key,0)
		if row.cap: earned = minf(earned,maxf(0,row.cap-prior+spent))
		if key in ["food","points"]: earned = int(earned)
		var delta = earned-spent
		if key=="food": w.Regional.food(state,c,delta)
		if key=="points": state.growth.accounts[c.id].points += delta
		if key in w.WorldBasis.STORES: c[key] += delta
		else: c.goods[w.basis.product_key(key)] += delta
		var flows = {}
		if spent: flows["消耗"] = -spent
		if earned: flows["获得"] = earned
		if flows: accounts[key if key in w.WorldBasis.STORES else "product/"+w.basis.product_key(key)] = w.Evidence.account(prior,prior+delta,flows,row.name)
	return accounts


static func verdict(w,c,a,modifier,attempt,roll):
	if a.mode=="always": return {"success":true,"reason":"always","base":0,"target":0}
	if a.mode=="chance": return {"success":roll<=a.chance,"reason":"chance","base":a.chance,"target":a.chance}
	var base = w.basis.effect(c,a.metric)
	var target = base+modifier
	var config = w.rules.merged({"exploreGuaranteedAt":a.guarantee if a.guarantee else INF},true)
	var result = w.field_verdict(target,roll,attempt,config)
	result.merge({"base":base,"target":target})
	return result


static func sequence(a,id,config):
	if config.get("operations",{}).has(id): return config.operations[id]
	match a.type:
		"expand": return ["owner","migrate"]
		"move": return ["migrate"]
	return []


static func operations(model,id):
	return sequence(model.templates[id],id,model.decision)


static func apply_success(w,state,c,id,t,party,sea,check):
	for op in operations(w.basis,id):
		if op=="owner":
			w.Regional.transfer(state,t,c.id)
			c.land.append(t)
		elif op=="migrate":
			check.settlers = w.Regional.expedition(state,c,t,party,w.habitat,sea,int(w.basis.templates[id].party),w.near[t])
		else:
			var places = c.get_or_add("rights",{}).get_or_add(op.trim_prefix("right/"),[])
			if t not in places: places.append(t)


static func execute(w,c,id,t,choice,actor):
	var model = w.basis
	var a = model.templates[id]
	if a.type=="exchange": t = ""
	var sea = w.voyage(c,t,null,null,null,a) if t and w.geography.is_water(t) else {}
	var bill = cost(a,sea)
	var trace = []
	for test in a.conditions:
		trace.append({"label":model.fields[test.key],"op":test.op,"value":test.value,"actual":read(model,c,test.key)})
	var before = {"moves":c.moves,"pop":c.pop,"land":c.land.size(),"limit":c.capacity}
	var die = 100 if a.mode=="chance" else int(w.rules.die)
	var roll = w._roll(id+":"+c.id+":"+t,die) if a.mode!="always" else 0
	var scout = a.type=="explore"
	var modifier = c.explored.get(t,0) if scout else (w._support(c.id,t) if a.type=="expand" else 0)
	var attempt = modifier+1 if scout else 0
	var check = verdict(w,c,a,modifier,attempt,roll)
	var success = check.success
	check.merge({"roll":roll,"mode":a.mode,"costs":bill,"conditions":trace,"metric":model.fields[a.metric],"modifier":modifier,
		"requires_exploration":a.explored,"attempt":attempt,"draw":w.dice if roll else 0})
	if sea:
		check.voyage = sea
		if a.threshold: trace.append({"label":model.fields[a.sea_metric],"op":"≥","value":sea.tech,"actual":model.effect(c,a.sea_metric)})
	c.moves -= int(a.ap)
	var gains = a.gains.duplicate() if success else {}
	var party = {}
	if scout:
		c.explored[t] = attempt
		if success:
			var goods = w.geography.parameters(t) if w.geography.independent() else w.terrain[w.land[t]]["yield"]
			for key in ["food","ore","beast"]:
				var n = goods.get(key,0)*a.multiplier
				if n: gains[key] = gains.get(key,0)+n
		elif a.loss: w.Regional.expedition(w.local_state,c,"",party)
	check.gains = gains
	var accounts = settle(w,c,bill,gains)
	if success and a.type in ["expand","move"]:
		apply_success(w,w.local_state,c,id,t,party,sea,check)
		if "owner" in operations(model,id): w.owners[t] = c.id
		if model.decision: check.operations = operations(model,id)
	w.Regional.sync(w.local_state,c,w)
	var after = {"moves":c.moves,"pop":c.pop,"land":c.land.size(),"limit":c.capacity}
	accounts.merge(w.Evidence.changes(before,after,a.name))
	var text = a.name+(" · "+w.geography.place_name(t) if t else "")+("成功" if success else "失败")
	if check.has("settlers"): text += "，迁入 %d 人"%check.settlers
	if a.mode!="always": text += "，掷出 %d / 目标 %s"%[roll,str(check.target)]
	var changes = []
	for key in accounts:
		var account = accounts[key]
		if key=="moves" or account.after==account.before: continue
		var n = account.after-account.before
		changes.append(w.Evidence.label(key,account)+(" +" if n>0 else " ")+String.num(n,3).trim_suffix(".0"))
	if changes: text += "，"+"、".join(changes)
	var data = {"summary":text,"action_id":id,"operation":a.type,"success":success,"before":before,"after":after,"settlers":check.get("settlers",0)}
	if t: data.region = t
	w.events[c.id].append(text)
	w.journal.note(c.id,"custom","action",actor,data,"",{"rule":"world.action","accounts":accounts,
		"decision":choice,"inputs":check,"environment":party})


static func govern(w,c,vacated,limit,start,rest,done=null):
	if rest: return
	var model = w.basis
	var tried = {}
	var priority = model.templates.keys()
	priority.sort_custom(func(a,b):
		var diff = model.templates[a].priority-model.templates[b].priority
		return a<b if diff==0 else diff>0)
	while c.moves>0:
		var selected = ""
		var destination = ""
		var choice = {}
		var need = ""
		for terrain in ["平原","山地"]:
			if not c.land.any(func(t):return w.supports_site(t,terrain)):
				need = terrain
				break
		for id in priority:
			var a = model.templates[id]
			if not a.priority or c.moves<a.ap or not model.permits(c,id): continue
			var sites = []
			if a.type=="exchange": sites.append("")
			elif a.type=="move": sites = c.land.duplicate()
			else:
				for held in c.land:
					for t in w.near[held]:
						if not w.owners.has(t) and t not in sites: sites.append(t)
			var best = []
			for t in sites:
				if a.type=="explore" and not a.explored and c.explored.has(t) and w.geography.is_water(t) and model.templates.values().any(func(r):return r.type=="expand" and r.priority>0 and r.area!="land"): continue
				if problem_at(w,c,id,t,vacated,tried): continue
				var rank = [0]
				if a.type in ["explore","expand"]:
					var fit = {}
					if w.habitat and w.world_setup.has("auto_policy"):
						fit = w.Automatic.destination(w,c,t)
						if not fit: continue
					rank = w._rank(c,t,need,w.preferences[c.id],fit)
					if w.foundation_plan:
						var score = w.Foundation.site_score(w,c,t,a.type)
						if score==null: continue
						rank.push_front(score)
				elif a.type=="move": rank = [-w.Regional.Growth._population(w.local_state.tiles[t])]
				if not best or rank>best:
					best = rank
					destination = t
					selected = id
			if selected:
				choice = {"priority":a.priority,"rank":best,"inputs":model.scope(c).A,"need":need}
				break
		if not selected: break
		execute(w,c,selected,destination,choice,"ai")
		if done!=null:
			var counts = done.get_or_add("世界行动",{})
			counts[selected] = counts.get(selected,0)+1
		if model.templates[selected].type=="expand": tried[destination] = true
		if w.journal.serial-start==limit: return
