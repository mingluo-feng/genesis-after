extends "res://simulation/tiles/tile_program.gd"
## 旧文件入口和正式地区接线。属性、局部规律与试算共用地块程序。


var sites = {}
var templates = {}
var bindings = {}


static func environment(cell):
	var env = cell.get("environment",{}).duplicate()
	env["面积"] = maxi(1,cell.get("area",100))
	return env


func bind(map,pack):
	if not "frozen" in map: return
	var biomes = map.frozen.get("biomes",{})
	for id in biomes.get("types",{}):
		var d = biomes.types[id]
		if d.get("features",[]): templates[id] = prepare(d.features,d.attributes.keys(),id).plans
	if not templates: return
	for obj in pack.objects:
		if obj.kind not in ["地块","水域"] or not obj.get("scope","").begins_with("@") or not obj.get("start",true): continue
		var t = obj.scope.substr(1)
		var id = biomes.sites.get(t,"")
		if templates.has(id): sites[t] = {"type":id,"name":obj.name,"env":environment(map.cells.get(t,{}))}
	sites.sort()


func readings(frame,year):
	var result = {}
	for t in sites:
		var site = sites[t]
		if not frame.state.has(site.name): continue
		var obs = read(templates[site.type],frame.state[site.name],site.env,year)
		if not obs.error: result[t] = obs.fields
	return result


# 地块持有唯一存量。没有装配相应要素的独立试验沿用地区遗留物。
func bind_countries(frame,entries):
	for entry in entries:
		var link = entry.rules.get("deposit",{}).get("surface",{})
		if not link: continue
		var targets = {}
		for t in sites:
			var plan = templates[sites[t].type].get(link.feature)
			if plan and plan.data.attributes.has(link.field): targets[t] = sites[t].name
		if not targets: continue
		var id = entry.rules.country.id
		bindings[id] = {"link":link,"targets":targets}
		if entry.units:
			var request = {"source":id,"rule":"开局放置","region":entry.place,"feature":link.feature,"field":link.field,"amount":entry.units}
			frame.get_or_add("feature_changes",[]).append(_deposit(frame,request))


func stocks(frame,id):
	var binding = bindings[id]
	var result = {}
	for t in binding.targets:
		var values = frame.state.get(binding.targets[t],{})
		var n = values.get(PREFIX+binding.link.field,0)
		if n>0: result[t] = int(n)
	return result


func apply_changes(frame,result):
	if not bindings: return
	frame.erase("feature_changes")
	var requests = result.get("feature_changes",{})
	var sources = requests.keys()
	sources.sort()
	var groups = {}
	for id in sources:
		var link = bindings[id].link
		for t in requests[id]:
			var target = {"region":t,"feature":link.feature,"field":link.field}
			var group = groups.get_or_add(target,{"sum":0,"items":[]})
			var rules = requests[id][t].keys()
			rules.sort()
			for key in rules:
				var r = requests[id][t][key].merged(target)
				r.source = id
				group.sum += r.amount
				group.items.append(r)
	# 同一存量的申请先抵消，只对越界一侧按固定顺序扣减；没有装配的地区一律拒绝。
	for target in groups:
		var group = groups[target]
		var receipt = _deposit(frame,target.merged({"amount":group.sum}),true)
		var excess = group.sum-receipt.actual
		for r in group.items:
			var cut = clampi(excess,mini(0,r.amount),maxi(0,r.amount))
			excess -= cut
			if receipt.rejected: cut = r.amount
			r.actual = r.amount-cut
			r.reason = receipt.reason if cut else ""
			frame.get_or_add("feature_changes",[]).append(r)
			if r.has("account") and cut:
				var account = result.country_base[r.source].settled[r.account]
				account.actual -= cut
				account.after -= cut


func _deposit(frame,input,signed_change=false):
	var receipt = input.duplicate()
	if signed_change: receipt.rejected = true
	receipt.actual = 0
	receipt.reason = "当地没有对应要素"
	var site = sites.get(input.get("region"))
	if not site or not frame.state.has(site.name): return receipt
	var plan = templates[site.type].get(input.get("feature"))
	if not plan or not plan.data.attributes.has(input.get("field")): return receipt
	if not _integer(input.get("amount"),-LIMIT if signed_change else 1,LIMIT):
		receipt.reason = "申请量无效"
		return receipt
	var row = frame.state[site.name]
	var k = PREFIX+input.field
	if not row.has(k): return receipt
	if signed_change: receipt.rejected = false
	receipt.actual = clampi(input.amount,-maxi(0,row[k]),maxi(0,LIMIT-row[k]))
	receipt.reason = "" if receipt.actual==input.amount else ("存量不足" if input.amount<0 else "超过上限")
	row[k] += receipt.actual
	return receipt


func settle(frame,year,inputs):
	if not sites and not inputs: return
	var calendars = {}
	for id in templates: calendars[id] = schedule(templates[id],year)
	frame.feature_log = {}
	frame.feature_requests = []
	for t in sites:
		var site = sites[t]
		if not frame.state.has(site.name): continue
		var values = frame.state[site.name]
		var row = advance(templates[site.type],values,site.env,year,t,calendars[site.type])
		if row.error:
			frame.feature_log[t] = {"失败原因":row.error}
			continue
		values.merge(row.updates,true)
		frame.feature_log[t] = row.log
		frame.feature_requests.append_array(row.requests)
	# 年末统一接收经过的沉积，下年生效；按来源排序使超过库存上限时的实收可重演。
	var order = range(inputs.size())
	order.sort_custom(func(i,j): return JSON.stringify(inputs[i])<JSON.stringify(inputs[j]))
	frame.feature_receipts = []
	frame.feature_receipts.resize(inputs.size())
	for i in order: frame.feature_receipts[i] = _deposit(frame,inputs[i])


func confirm(frame,accepted):
	var requests = frame.get("feature_requests",[])
	if not accepted is Array or accepted.size()!=requests.size(): return false
	for i in requests.size():
		var r = requests[i]
		if r.has("actual") or not _integer(accepted[i],0,r.amount): return false
		var site = sites[r.region]
		var s = templates[site.type][r.source].data.spawn
		if frame.state[site.name][PREFIX+s.field]<s.cost*accepted[i]: return false
	for i in requests.size():
		var r = requests[i]
		var site = sites[r.region]
		var s = templates[site.type][r.source].data.spawn
		r.actual = int(accepted[i])
		r.reason = "" if r.actual==r.amount else "未全部接收"
		frame.state[site.name][PREFIX+s.field] -= s.cost*r.actual
	return true
