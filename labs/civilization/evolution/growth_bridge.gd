extends RefCounted
## 由已结算的成长结果生成一次经济输入。输出与原有 growth/ 表互斥，不能叠加。
const Rules = preload("res://simulation/evolution/rules.gd")
const PORTS = {
	"need_percent":{"hosts":["species"],"fields":["B.需粮"],"low":-100,"high":900},
	"work_percent":{"hosts":["species"],"fields":["B.效率"],"low":-100,"high":100},
	"production_bp":{"hosts":["country"],"fields":["B.产出率"],"low":0,"high":20000},
	"reserve":{"hosts":["country"],"fields":["B.用工"],"low":0,"high":4}
}
const TRAITS = {
	"族群":{"kind":"species","group":"成长","rules":{
		"代谢":{"port":"need_percent","amount":"B.需粮 - 100"},
		"劳动":{"port":"work_percent","amount":"B.效率 - 100"}}},
	"国家":{"kind":"country","group":"成长","rules":{
		"生产":{"port":"production_bp","amount":"B.产出率 * 100"},
		"预留":{"port":"reserve","amount":"B.用工"}}}
}
static func _plan(state):
	var bindings = []
	for sid in state.species:
		bindings.append({"kind":"species","id":sid,"trait_id":"族群"})
	for cid in state.countries:
		bindings.append({"kind":"country","id":cid,"trait_id":"国家"})
	var pack = {"format":Rules.FORMAT,"groups":{"成长":true},"traits":TRAITS,"bindings":bindings}
	return Rules.prepare(pack,PORTS,{"species":state.species,"country":state.countries})


# 入参不含原修正表。既有成长规则负责作用条件、技能叠加、上限和升级。
static func project(state, sites, events):
	var reserved = {}
	for event in events:
		if event.kind == "growth_order" and event.data.work_cost:
			var tid = event.tiles[0]
			reserved[tid] = reserved.get(tid,0) + int(event.data.work_cost)
	var rows = []
	for tid in sites:
		var tile = state.tiles[tid]
		var site = sites[tid]
		if tile.get("owner"):
			for port in ["production_bp","reserve"]:
				rows.append({"port":port,"host":["country",tile.owner],"target":[tid],
					"B":{"产出率":site.production_pct,"用工":reserved.get(tid,0)}})
		for sid in site.groups:
			var group = site.groups[sid]
			for port in ["work_percent","need_percent"]:
				if port == "work_percent" and not tile.has("land"): continue
				rows.append({"port":port,"host":["species",sid],"target":[tid,sid],
					"B":{"效率":group.work_pct,"需粮":group.need_pct}})
	var batch = Rules.collect(_plan(state),state.year,rows)
	if not batch.ok: return batch
	var table = {}
	var jobs = {}
	for request in batch.requests:
		var tid = request.target[0]
		var delta = request.requested
		var prefix = "growth/" + tid.uri_encode() + "/"
		match request.port:
			"reserve":
				if delta: jobs[tid] = delta
			"production_bp":
				# 先把倍率作用于地形产出率。整数基点保留半个百分点与向下取整。
				var base = int(state.tiles[tid].get("land",{}).get("yield_percent",100))
				@warning_ignore("integer_division")
				var add = base * delta / 10000 - base
				if add:
					table[prefix+"country"] = {"tile":tid,"country":request.host[1],"add":{"yield_percent":add}}
			"work_percent","need_percent":
				if delta:
					var sid = request.target[1]
					var key = prefix + "group/" + sid.uri_encode()
					table.get_or_add(key,{"tile":tid,"group":sid,"add":{}}).add[request.port] = delta
	return {"ok":true,"modifiers":table,"reserved_workers":jobs,"requests":batch.requests}
