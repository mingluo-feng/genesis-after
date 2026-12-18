extends RefCounted
## 在规则包绑定到地图时校验对象引用和地区边界。
const P = preload("presets.gd")
const World = preload("world.gd")
const V = preload("views.gd")


static func problem(pack,map):
	var error = World.new().prepare(pack)
	if error: return error
	pack = P.upgrade(pack)
	error = V.problem(pack)
	if error: return error
	if JSON.stringify(pack).to_utf8_buffer().size()>P.MAX_BYTES: return "规则包超过 4 MiB"
	var plants = P.PLANTS.any(func(role):return pack.outputs.has(role))
	if plants:
		if not pack.outputs.has_all(P.PLANTS+["土壤水","植被","蒸发量"]) or pack.time_unit!="年":
			return "林草演替需要年度树量、草量、树草耗水、土壤水、植被和蒸发量"
	var basin = P.BASIN.any(func(role):return pack.outputs.has(role))
	if basin:
		if not pack.outputs.has_all(P.BASIN+["地表水","土壤水","蒸发量","年降雨"]) or pack.time_unit!="年":
			return "洼地需要完整的年度地形、水量与交换读数"
		if plants or not map.cells: return "内陆洼地试验需要独立的地区水量预设"
		for template in map.frozen.get("biomes",{}).get("types",{}).values():
			if template.get("impacts",[]).any(func(r):return r.op in ["抬升地表","降低地表"]):
				return "固定海界试验暂不叠加地形升降"
	var stocks = []
	if plants or basin:
		for role in (["树量","草量","植被","土壤水"] if plants else P.BASIN+["地表水","土壤水"]):
			var field = pack.outputs[role]
			var total = role in ["地表水","土壤水"]
			if not pack.fields.any(func(f):return f.name==field and f.mode=="存量" and not f.get("reset",false) and f.get("total",false)==total):
				return role+" 需要按地区总量保存的存量" if total else role+" 需要不按面积折算的存量"
			stocks.append(field)
	var holders = {}
	var borders = {}
	for o in pack.objects:
		var scope = o.get("scope","")
		if stocks and scope and (o.kind!="地块" or scope!="@"+o.name) and stocks.any(func(k):return o.values.has(k)):
			return o.name+" 的环境库存须由对应地区唯一持有"
		if not scope.begins_with("@"): continue
		var t = scope.substr(1)
		if not map.land.has(t): return "当前地图没有「"+t+"」，请重新取全图或修改对象范围"
		if basin and not map.is_water(t) and o.kind=="地块":
			if o.name!=t or holders.has(t) or not o.get("start",true): return t+" 需要唯一的同名水量对象"
			holders[t] = true
			for role in P.BASIN:
				var n = o.values.get(pack.outputs[role])
				if n==null or n<0 or n>100000 or floorf(n)!=n: return t+" · "+role+" 应为 0～100000 毫米"
			if o.values[pack.outputs["溢流深度"]]>o.values[pack.outputs["蓄水上限"]]: return t+" 溢流口高于容量"
		if plants and not map.is_water(t) and o.kind=="地块":
			for key in ["图_树耗水率","图_草耗水率"]:
				if not o.values.has(key): return t+" 缺少"+key+"，零表示停用"
				if o.values[key]<0 or o.values[key]>100000: return t+" 的"+key+"超出范围"
			if o.name!=t or holders.has(t) or not o.get("start",true): return t+" 需要唯一的同名林草库存"
			holders[t] = true
			for role in ["树量","草量"]:
				var n = o.values.get(pack.outputs[role])
				if n==null: return t+" 缺少"+role
				if n<0 or n!=floorf(n) or n>map.regions[map.index[t]].area*1000: return t+" 的"+role+"超出容量"
		if pack.space.has(o.name): borders[t] = o.name
	if plants or basin:
		for t in map.land:
			if not map.is_water(t) and not holders.has(t): return t+" 缺少地区库存"
	if borders:
		var actual = V.capture(map,borders.keys())
		for t in borders:
			# JSON 数组读回为浮点数，分区已逐段校验为范围内的整数。
			if PackedInt32Array(actual[t]) != PackedInt32Array(pack.space[borders[t]]):
				return "地区边界已变，请从当前全图重新取样"
	return ""
