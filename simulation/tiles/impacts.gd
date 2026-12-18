extends RefCounted
## 模板只提出请求。年末读同一份属性与关系，按目标合并后交由地块模块结算。
const Model = preload("laws/world.gd")
const TARGETS = ["本地","共边邻地","下游"]
const ACTIONS = ["抬升地表","降低地表","增加降雨","减少降雨","禁止通行","增加属性","减少属性"]
const LIMIT = 8


static func problem(rows,fields):
	if not rows is Array or rows.size()>LIMIT: return "最多 8 项世界作用"
	var keys = ["enabled","every","when","sign","threshold","target","op","amount"]
	for r in rows:
		if not r is Dictionary or not r.has_all(keys): return "世界作用格式不完整"
		var custom = r.op in ["增加属性","减少属性"]
		if r.size()!=keys.size()+int(custom): return "世界作用格式不完整"
		if custom and (r.get("field") not in fields or r.field.begins_with("环境·")): return "请指定要改变的自定义属性"
		if not r.enabled is bool or r.target not in TARGETS or r.op not in ACTIONS: return "请检查作用对象和操作"
		if r.when not in fields or r.sign not in Model.SIGNS: return "请检查世界作用的属性和条件"
		for key in ["every","threshold","amount"]:
			var n = r[key]
			if not typeof(n) in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n!=floorf(n): return "作用参数须为整数"
		if r.every<1 or r.every>999 or r.threshold<0 or r.threshold>1000000 or r.amount<1 or r.amount>1000: return "请检查作用周期、阈值和幅度"
	return ""


static func matches(r,year,values,env):
	if not r.enabled or year%int(r.every)!=0: return false
	var value = env.get(r.when.trim_prefix("环境·")) if r.when.begins_with("环境·") else values.get("图_"+r.when)
	return value!=null and Model._compare(value,r.sign,r.threshold)


static func destinations(t,target,map,tiles):
	if target=="本地": return [t]
	if target=="共边邻地": return map.near[t]
	var out = []
	if tiles.has(t):
		for edge in tiles[t].nature.channels.values():
			if edge.to and edge.to not in out: out.append(edge.to)
	return out


static func collect(year,map,tiles,frame,bindings,previous,names):
	var changes = {}
	var rise = {}
	var rain = {}
	var closed = {}
	var events = []
	for t in bindings:
		var b = bindings[t]
		if not frame.state.has(b.name): continue
		for i in b.rules.size():
			var r = b.rules[i]
			if not matches(r,year,frame.state[b.name],map.cells[t].environment): continue
			var targets = destinations(t,r.target,map,tiles)
			if r.has("field"):
				var key = "图_"+r.field
				targets = targets.filter(func(n): return names.has(n) and frame.state.get(names[n],{}).has(key))
				for dest in targets:
					var row = changes.get_or_add(dest,{})
					row[key] = row.get(key,0)+int(r.amount)*(1 if r.op=="增加属性" else -1)
			if not targets: continue
			var reading = map.cells[t].environment[r.when.trim_prefix("环境·")] if r.when.begins_with("环境·") else frame.state[b.name]["图_"+r.when]
			events.append({"source":t,"rule":i,"when":r.when,"value":reading,"targets":targets.duplicate(),
				"op":r.op,"field":r.get("field",""),"amount":int(r.amount)})
			for dest in targets:
				match r.op:
					"抬升地表": rise[dest] = rise.get(dest,0)+int(r.amount)
					"降低地表": rise[dest] = rise.get(dest,0)-int(r.amount)
					"增加降雨": rain[dest] = rain.get(dest,0)+int(r.amount)
					"减少降雨": rain[dest] = rain.get(dest,0)-int(r.amount)
					"禁止通行": closed[dest] = true
	var shifts = previous.duplicate()
	for t in rise:
		shifts[t] = clampi(shifts.get(t,0)+rise[t],-2000,2000)
		if not shifts[t]: shifts.erase(t)
	return {"shifts":shifts,"closed":closed,"rain":rain,"events":events,"changes":changes}
