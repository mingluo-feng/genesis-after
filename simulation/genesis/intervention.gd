extends RefCounted
## 预览和正式操作均从当前年度状态制作独立副本。只有验证通过的正式操作会替换当前状态。
const OPS = ["装配特性","卸载特性","放置实体","建立连线","移除实例"]

static func matches(orders):
	return orders is Array and orders.size()==1 and orders[0] is Dictionary and orders[0].get("op") in OPS

static func reject(message):
	return {"ok":false,"error":message}

static func apply(w,orders,commit):
	if not w.genesis: return reject("世界未设置演化规律")
	var row = orders.front()
	if row.size()!=4 or not row.get("target") is String or not row.get("origin") is String or not row.get("definition") is String:
		return reject("操作参数无效")
	var origin = row.origin
	var target = row.target
	var key = row.definition
	var current = w.genesis
	if not current.objects.has(target): return reject("持有者不存在")
	var next = current.get_script().new()
	next.pack = current.pack
	next.objects = current.objects.duplicate(true)
	next.now = current.now
	next.interventions = current.interventions.duplicate(true)
	next.opening_events = current.opening_events.duplicate(true)
	var id = JSON.stringify([w.master,w.turn,next.interventions.size(),row]).sha256_text()
	next.seed_key = id
	next.observe_business(w.local_state,w.geography,w.surface_cycle.effects if w.surface_cycle else {})
	next.schedule()
	var events = {}
	match row.op:
		"装配特性","卸载特性":
			var issue = next.change(target,key,row.op=="装配特性")
			if issue: return reject(issue)
		"移除实例":
			if next.objects[target].kind not in ["entity","relation"]: return reject("只能移除实体和关系实例")
			events = next.lifecycle([{"op":"die","action":{"op":"die"},"target":target,"key":id}],id)
			next.run(events)
		"建立连线","放置实体":
			if not next.pack.templates.has(key): return reject("请选择模板")
			var value = next.instantiate_holder(next.pack.templates[key])
			var relation = row.op=="建立连线"
			if value.kind!=("relation" if relation else "entity"): return reject("模板类别不符")
			if relation:
				if not next.objects.has(origin): return reject("起点不存在")
				value.from = origin
				value.to = target
			else:
				var location = {"kind":"relation","edge":"location","from":id,"to":target}
				next.objects[id+"/location"] = next.instantiate_holder(location)
			next.objects[id] = value
			next.trigger(events,id,"birth",value)
			for tid in value.traits: next.trigger(events,id,"attach",value,tid)
			next.schedule()
			next.run(events.values())
	if next.error: return reject(next.error)
	next.interventions.append({"year":w.turn,"order":row.duplicate(),"events":next.trace.duplicate(true)})
	next.seed_key = current.seed_key
	if commit: w.genesis = next
	return {"ok":true,"orders":orders.duplicate(true),"changes":next.trace.size(),"delta":next.objects.size()-current.objects.size()}
