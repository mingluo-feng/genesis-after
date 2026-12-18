extends RefCounted
## 按开局名录生成只读页。只处理实录里的地点字段，保留原事件编号、主体和原始封页。
var names = {}
var pages = []
var entities = []


func _init(table):
	names = table


func _name(t):
	return names.get(t,t)


func named_keys(table):
	var result = {}
	for t in table: result[_name(t)] = table[t]
	return result


func _fields(row,keys):
	for key in keys:
		if row.has(key): row[key] = _name(row[key])


func _entity(d):
	for key in ["owners","coverage","visits"]: d[key] = named_keys(d[key])
	for key in ["contacts","waters"]: d[key] = d[key].map(_name)
	for item in d.people+d.losses+d.births: _fields(item,["place"])
	for route in d.routes: route.via = route.via.map(_name)


func _option(original):
	var row = original.duplicate()
	if row.get("site",""):
		row.site_key = row.site
		row.site = _name(row.site)
	return row


func _processing(original):
	var supply = original.duplicate()
	supply.processing = supply.processing.duplicate()
	for id in supply.processing:
		supply.processing[id] = _option(supply.processing[id])
	return supply


func _supply(original):
	var report = original.duplicate()
	for key in ["selected","stay"]:
		if report.has(key): report[key] = _option(report[key])
	if report.has("options"): report.options = report.options.map(_option)
	if report.has("excluded"):
		report.excluded = report.excluded.duplicate(true)
		for row in report.excluded:
			if row.size()==3: row[1] = _name(row[1])
	if report.get("request",[]).size()==2:
		report.request_key = report.request
		report.request = [report.request[0],_name(report.request[1])]
	for key in ["baseline","projection"]:
		if report.get(key,{}).has("rows"):
			var view = report[key].duplicate()
			view.rows = named_keys(view.rows)
			if view.get("supply",{}).has("processing"): view.supply = _processing(view.supply)
			report[key] = view
	return report


func _entry(original):
	# 地方账本中的人口、收支与技能占用较大，沿用封存值，只复制引用地点的部分。
	var proof = original.evidence
	var location = original.data.has("region") or proof.get("environment",{}).has("region")
	var inputs = proof.inputs
	var decision = proof.get("decision",{})
	var has_decision = decision.has("supply") or inputs.has("advice")
	if not location and not has_decision and not proof.has("narrators") and not inputs.has("entities") and not inputs.has("local") and not inputs.has("region"):
		return original
	var e = original.duplicate()
	e.data = original.data.duplicate(true)
	e.evidence = proof.duplicate()
	var p = e.evidence
	p.inputs = proof.inputs.duplicate()
	if decision.has("supply"):
		p.decision = decision.duplicate()
		p.decision.supply = _supply(decision.supply)
	if inputs.has("advice"): p.inputs.advice = _supply(inputs.advice)
	if inputs.get("supply",{}).has("processing"): p.inputs.supply = _processing(inputs.supply)
	for key in ["environment","narrators"]:
		if p.has(key): p[key] = p[key].duplicate(true)
	if p.inputs.has("entities"): p.inputs.entities = p.inputs.entities.duplicate(true)
	# 决策请求仍按原地区键封存，只在阅读副本上保留对照。
	if proof.get("rule")=="world.action" and e.data.has("region"): e.data.region_key = e.data.region
	_fields(e.data,["region"])
	if e.kind=="fall": e.data.regions = e.data.regions.map(_name)
	_fields(p.get("environment",{}),["region"])
	_fields(p.inputs,["origin","region"])
	for note in p.get("narrators",{}).values(): _fields(note,["place"])
	for d in p.inputs.get("entities",[]): _entity(d)
	if p.inputs.has("local"):
		var local = p.inputs.local.duplicate()
		p.inputs.local = local
		local.vitals = local.vitals.duplicate(true)
		local.routes = local.routes.duplicate(true)
		for key in ["sites","shortages"]: local[key] = named_keys(local[key])
		for event in local.vitals: _fields(event,["place"])
		for route in local.routes: _fields(route,["from","to"])
	if e.kind in ["explore","expand"]:
		p.decision = p.decision.duplicate(true)
		p.traits = p.traits.duplicate(true)
		_fields(e.data.check.get("voyage",{}),["origin"])
		var choice = p.decision
		if choice.has("eligible"):
			choice.eligible = named_keys(choice.eligible)
			for site in choice.eligible.values(): _fields(site.get("fit",{}),["origin"])
		for table in [choice.get("traits",{}),p.traits]:
			for item in table.values():
				if item is Dictionary: _fields(item,["without"])
		for row in e.data.check.get("neighbors",[])+choice.get("neighbors",[]): _fields(row,["region"])
	return e


func page(source):
	var result = {}
	for cid in source: result[cid] = source[cid].map(_entry)
	return result
