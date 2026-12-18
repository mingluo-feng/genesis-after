extends RefCounted
## 所有触发器先读取当前阶段，再由 Settlement 一次提交。时间表只索引有周期的持有者。
const Pack = preload("package.gd")
const A = Pack.A
const Settlement = preload("settlement.gd")
var pack
var objects = {}
var links = {}
var facts = {}
var edges = {}
var now = 0
var seed_key
var agenda = {}
var trace = []
var error = ""
var results = {}
var action_keys = {}
var selections = {}
var ghosts = {}
var last_edges = {}
var stage = 0
const MAX_EVENTS = 100000

func start(definitions,key,prepare=Callable()):
	error = Pack.problem(definitions)
	if error: return error
	pack = definitions.duplicate(true)
	action_keys.clear()
	seed_key = str(key)
	now = 0
	objects.clear()
	links.clear()
	facts.clear()
	agenda.clear()
	ghosts.clear()
	last_edges.clear()
	trace.clear()
	for id in pack.objects:
		objects[id] = instantiate_holder(pack.objects[id])
	if prepare.is_valid(): prepare.call()
	var initial = {}
	for id in objects:
		for tid in objects[id].traits: trigger(initial,id,"attach",objects[id],tid)
	schedule()
	run(initial.values())
	return error

func instantiate_holder(d):
	var h = {"kind":d.kind,"values":d.get("initial",{}).duplicate(true),"traits":d.get("traits",[]).duplicate(),"rules":d.get("rules",[]).duplicate()}
	for field in ["name","template"]:
		if d.has(field): h[field] = d[field]
	if d.kind=="relation": h.merge({"from":d.from,"to":d.to,"edge":d.edge})
	return h

func snapshot():
	return {"time":now,"objects":objects.duplicate(true)}

func peek(id,attr):
	return A.peek(pack.defs,objects[id],attr)

func sources(h):
	var ids = {}
	for rid in h.rules: ids[rid] = ["direct"]
	for tid in h.traits:
		for rid in pack.traits[tid].get("rules",[]): ids.get_or_add(rid,[]).append(tid)
	return ids

func schedule():
	agenda.clear()
	edges.clear()
	for id in objects:
		var h = objects[id]
		if h.kind=="relation":
			edges.get_or_add(h.from,{}).get_or_add(h.edge,[]).append(h.to)
			edges.get_or_add(h.to,{}).get_or_add("^"+h.edge,[]).append(h.from)
			edges[id] = edges.get(id,{})
			edges[id].merge({"from":[h.from],"to":[h.to]})
	for id in objects:
		for rid in sources(objects[id]):
			var rule = pack.rules[rid]
			if rule.get("on","tick")!="tick" or not rule.get("enabled",true): continue
			var period = int(rule.get("every",1))*int(pack.units[rule.get("unit","year")])
			agenda.get_or_add(now-now%period+period,[]).append([id,rid,period])

func advance(ticks):
	if error: return error
	if not A.accepts("int",ticks) or ticks<0: return "推进量无效"
	var end = now+int(ticks)
	trace = []
	while agenda:
		var due = agenda.keys().min()
		if due>end: break
		now = due
		var jobs = agenda[due]
		agenda.erase(due)
		for job in jobs: agenda.get_or_add(now+job[2],[]).append(job)
		run(jobs)
		if error: return error
	now = end
	return ""

func trigger(pending,id,event,h,tid=""):
	var rules = pack.traits[tid].get("rules",[]) if tid else sources(h).keys()
	for rid in rules:
		var r = pack.rules[rid]
		if r.get("enabled",true) and r.get("on","tick")==event: pending[[id,rid]] = [id,rid,0]

func change(id,tid,attach):
	if not objects.has(id) or not pack.traits.has(tid): return "引用无效"
	var h = objects[id]
	if attach and tid in h.traits: return "该对象已拥有此特性"
	if not attach and tid not in h.traits: return "对象未拥有此特性"
	if attach and not Pack.permits(pack.traits[tid],h.kind): return "特性不适用"
	var pending = {}
	modify(h,id,tid,attach,pending)
	schedule()
	run(pending.values())
	return error

func modify(h,id,tid,attach,pending):
	if attach: h.traits.append(tid)
	else: h.traits.erase(tid)
	trigger(pending,id,"attach" if attach else "detach",h,tid)

# 没有显式编号的动作以内容和同内容出现次数区分。换行次序不改变抽签和子代编号。
func keys_for(rule_id,branch,actions):
	var slot = [rule_id,branch]
	if action_keys.has(slot): return action_keys[slot]
	var ids = []
	var seen = {}
	for action in actions:
		if action.has("id"):
			ids.append(action.id)
			continue
		var signature = JSON.stringify(Pack._json_value(action),"",true,true).sha256_text()
		var index = seen.get(signature,0)
		ids.append([signature,index])
		seen[signature] = index+1
	action_keys[slot] = ids
	return ids

func run(jobs):
	results.clear()
	selections.clear()
	ghosts.clear()
	last_edges.clear()
	var phases = {}
	stage = 0
	var waves = 0
	while jobs or phases:
		waves += 1
		for job in jobs:
			var index = maxi(stage+1,int(pack.rules[job[1]].get("stage",1)))
			phases.get_or_add(index,[]).append(job)
		stage = phases.keys().min()
		var batch = phases[stage]
		phases.erase(stage)
		var requests = []
		var ports = []
		var changes = []
		var salt = JSON.stringify([seed_key,now,stage])
		for job in batch:
			var id = job[0]
			if not objects.has(id) and not (job[2]==0 and ghosts.has(id)): continue
			if job[2] and not sources(objects[id]).has(job[1]): continue
			var r = pack.rules[job[1]]
			for target in select_targets(id,r.get("select",{}),salt+job[1]):
				var f = formula(id,target)
				var active = f.evaluate(r.get("when",true))
				if f.error or (active!=null and not active is bool):
					error = f.error if f.error else "规律条件需要布尔值"
					return
				if active==null: continue
				var actions = r.actions if active else r.get("otherwise",[])
				var ids = keys_for(job[1],active,actions)
				for i in actions.size():
					var a = actions[i]
					var receiver = id if a.get("to")=="self" else target
					if requests.size()+changes.size()+ports.size()>=MAX_EVENTS:
						error = "单阶段申请过多"
						return
					var key = JSON.stringify([id,job[1],target,ids[i]])
					var row = {"key":key,"host":id,"rule":job[1],"selected":target,"target":receiver,"op":a.op,"time":now,"stage":stage,"id":a.get("id","")}
					if a.op=="request":
						row.port = a.port
						row.amount = f.evaluate(a.expr)
						if f.error or (row.amount!=null and (not A.accepts("int",row.amount) or abs(row.amount)>1000000)):
							error = f.error if f.error else "地区修正需要 ±1000000 内的整数"
							return
						row.actual = null
						row.reason = "不适用" if row.amount==null else ""
						ports.append(row)
					elif a.has("attr"):
						if not objects.has(receiver): continue
						row.attr = a.attr
						row.amount = f.evaluate(a.get("expr"))
						if f.error:
							error = f.error
							return
						row.mode = r.get("mode","independent")
						row.group = JSON.stringify([id,job[1],target])
						requests.append(row)
					else:
						row.action = a
						changes.append(row)
		if error: return
		var s = Settlement.new()
		error = s.commit(pack.defs,objects,requests,salt)
		if error: return
		for row in s.trace:
			if row.id and row.actual!=null:
				var receipts = results.get_or_add([row.host,row.selected],{})
				receipts[[row.rule,row.id]] = row.actual
				selections.get_or_add([row.host,row.rule,row.id],{})[row.selected] = true
				# 简写只允许唯一来源，重名不能随请求顺序覆盖。
				if receipts.has(row.id): receipts[row.id] = null
				else: receipts[row.id] = row.actual
		trace.append_array(s.trace)
		ports.sort_custom(func(a,b):return a.key<b.key)
		trace.append_array(ports)
		jobs = lifecycle(changes,salt) if changes else []
		if jobs and (waves>=128 or trace.size()>MAX_EVENTS):
			error = "生灭触发链过长"
			return

func formula(id,target):
	var f = Pack.F.new()
	f.lookup = func(attr,who):
		var ref = id if who=="self" else target
		return A.read(pack.defs,objects.get(ref,ghosts.get(ref)),attr)
	f.fact = func(field,who):
		var ref = id if who=="self" else target
		if field=="residents":
			return facts.get(ref,{}).get("groups",{}).get(id.trim_prefix("species/"))
		return facts.get(ref,{}).get(field)
	f.actual = results.get([id,target],{})
	return f

func lifecycle(changes,salt):
	var pending = {}
	var dead = {}
	var changed_traits = {}
	changes.sort_custom(func(a,b):return a.key<b.key)
	for row in changes:
		var a = row.action
		var id = row.target
		var h = objects.get(id)
		row.actual = false
		trace.append(row)
		match a.op:
			"die":
				if h: dead[id] = true
				row.actual = h!=null
			"create":
				var child = (salt+row.key).sha256_text()
				var value = instantiate_holder(pack.templates[a.template])
				if value.kind=="relation":
					for k in ["from","to"]:
						if value[k]=="self": value[k] = row.host
						elif value[k]=="target": value[k] = row.selected
					if not objects.has(value.from) or not objects.has(value.to): continue
				objects[child] = value
				trigger(pending,child,"birth",value)
				for tid in value.traits: trigger(pending,child,"attach",value,tid)
				row.actual = child
			"attach","detach":
				# 同一阶段不能卸下刚装上的特性，也不能重新装配刚卸下的特性。
				if not h or changed_traits.has([id,a.trait]) or (a.trait in h.traits)==(a.op=="attach"):
					row.reason = "该对象已拥有此特性" if a.op=="attach" else "对象未拥有此特性"
					continue
				if not Pack.permits(pack.traits[a.trait],h.kind):
					row.reason = "特性不适用"
					continue
				changed_traits[[id,a.trait]] = true
				modify(h,id,a.trait,a.op=="attach",pending)
				row.actual = true
	var more = true
	while more and dead:
		more = false
		for id in objects:
			var h = objects[id]
			if h.kind=="relation" and not dead.has(id) and (dead.has(h.from) or dead.has(h.to)):
				dead[id] = true
				more = true
	for id in dead:
		ghosts[id] = objects[id]
		last_edges[id] = edges.get(id,{})
		trigger(pending,id,"death",objects[id])
		objects.erase(id)
	schedule()
	return pending.values()

func neighbors(id,edge):
	var out = links.get(id,{}).get(edge,[]).duplicate()
	out.append_array(edges.get(id,last_edges.get(id,{})).get(edge,[]))
	return out

func distances(id,limit):
	var result = {id:0}
	var queue = [id]
	for place in neighbors(id,"location")+neighbors(id,"territory")+neighbors(id,"members"):
		if not result.has(place):
			result[place] = 0
			queue.append(place)
	for key in queue:
		if result[key]>=limit: continue
		for nxt in neighbors(key,"near"):
			if result.has(nxt): continue
			result[nxt] = result[key]+1
			queue.append(nxt)
	for place in queue:
		for key in neighbors(place,"residents")+neighbors(place,"^location")+neighbors(place,"owner"):
			result[key] = mini(result.get(key,limit+1),result[place])
	return result

func select_targets(id,q,salt):
	if not q: return [id]
	var start_id = q.get("id",id)
	var ids = [start_id]
	if start_id.begins_with("type/") or start_id.begins_with("group/"):
		ids = neighbors(start_id,"members")
	if q.has("receipt"):
		ids = selections.get([id,q.receipt[0],q.receipt[1]],{}).keys()
	var distance = {}
	if q.has("distance") or q.get("order")=="nearest":
		distance = distances(start_id,int(q.get("distance",objects.size())))
		if not q.get("path",[]) and not q.has("id") and not q.has("receipt"): ids = distance.keys()
	for edge in q.get("path",[]):
		var next = {}
		if edge=="*": ids = objects.keys()
		else:
			for key in ids:
				for other in neighbors(key,edge): next[other] = true
			ids = next.keys()
	var ranks = {}
	var order = q.get("order","all")
	for key in ids:
		if not objects.has(key) or (q.has("distance") and not distance.has(key)): continue
		var h = objects[key]
		if q.has("kind") and h.kind!=q.kind: continue
		if q.has("trait") and q.trait not in h.traits: continue
		var f = formula(id,key)
		var pass_filter = f.evaluate(q.get("where",true))
		if f.error: error = f.error
		if pass_filter!=null and not pass_filter is bool: error = "筛选条件需要布尔值"
		if not pass_filter is bool or not pass_filter: continue
		match order:
			"all": ranks[key] = key
			"random": ranks[key] = (salt+id+key).sha256_text()
			"nearest": ranks[key] = distance.get(key,objects.size()+1)
			_: ranks[key] = A.read(pack.defs,h,order)
	ids = ranks.keys()
	ids.sort_custom(func(a,b):
		var x = ranks[a]
		var y = ranks[b]
		if x==y: return a<b
		if x==null: return false
		if y==null: return true
		if x is bool: return x if q.get("desc",false) else y
		return x>y if q.get("desc",false) else x<y)
	return ids.slice(0,int(q.get("limit",ids.size())))
