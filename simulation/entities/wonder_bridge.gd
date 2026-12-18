extends RefCounted
## 仅在正式结算边界交换请求。地图、试验和历史都只取副本。
const Wonders = preload("wonders.gd")


static func board(map,surface={},readings={},tiles={}):
	var result = {}
	for t in map.land:
		var people = 0
		for n in tiles.get(t,{}).get("people",{}).values(): people += int(n)
		var region = map.regions[map.index[t]]
		result[t] = {"near":map.near[t].duplicate(),"面积":region.area,"山地":int(map.mountainous(t)),
			"水域":int(map.land[t]=="水域"),"人口":people,"降雨":maxi(0,surface.get(t,{}).get("rain",0)),
			"_readings":readings.get(t,{})}
	return result


static func prepare(engine,map,cycle,tiles,result):
	var readings = cycle.wonder_readings() if cycle and cycle.has_method("wonder_readings") else {}
	engine.advance(board(map,cycle.snapshot() if cycle else {},readings,tiles))
	result.wonder_inputs = engine.inputs.duplicate(true)


static func finish(engine,map,result,cycle=null):
	var receipts = result.get("wonder_receipts",[]).duplicate()
	var index = 0
	for row in engine.audit:
		if row.target!=Wonders.DEPOSIT or row.amount<=0: continue
		row.reason = "地块未确认"
		if index<receipts.size():
			var receipt = receipts[index]
			if receipt.source==row.id and receipt.region==row.region and receipt.amount==row.amount:
				row.actual = clampi(receipt.actual,0,row.amount)
				row.reason = receipt.get("reason","" if row.actual==row.amount else "地块未全收")
		index += 1
	var births = result.get("wonder_outputs",[])
	var accepted = []
	accepted.resize(births.size())
	accepted.fill(0)
	var order = range(births.size())
	order.sort_custom(func(a,b): return JSON.stringify(births[a])<JSON.stringify(births[b]))
	for i in order:
		var item = births[i]
		if not map.land.has(item.region) or not Wonders.Base._integer(item.amount,1,1000000000): continue
		var n = engine.spawn(item.entity,item.region,int(item.amount),item.source)
		accepted[i] = n
		if n<item.amount:
			engine.audit.append({"id":item.source,"entity":item.entity,"region":item.region,"rule":"地块孕育",
				"target":"未生成","amount":int(item.amount)-n,"actual":0,"reason":"缺少基底或实例已满"})
	if cycle and births and not cycle.confirm_wonders(accepted):
		push_error("地块未能确认实体生成量")
