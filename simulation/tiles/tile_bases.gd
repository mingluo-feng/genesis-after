extends RefCounted
## 仅供旧地图回放和旧地块导入使用。新版地块按自身参数结算。
const Land = preload("res://simulation/tiles/land.gd")
const Deep = preload("res://map/deep_waters.gd")
const Scenarios = preload("res://simulation/populations/scenarios.gd")
const Development = preload("res://simulation/tiles/development.gd")
const INITIAL = {"土壤水":60,"地表水":0,"地下水":0,"地力":Development.INITIAL.soil}
const TERRAIN = {"平原":"plain","森林":"forest","山地":"ridge","水域":"marsh"}
# 早期地图按地形编号索引生产模板。
const KINDS = {
	"coast":["近海","marsh","浅湾","沿海"],"ocean":["深海","marsh","远洋","深水"],
	"lake":["湖泊","marsh","湖泊","湖泊"],"valley":["河谷","valley","河谷","河谷"],
	"forest":["森林","forest","林地","林地"],"plain":["平原","plain","平原","低地"],
	"ridge":["山地","ridge","山林","高山"],"marsh":["湿地","marsh","河谷","湿地"]
}
const WATER = ["coast","ocean","lake"]
const ECONOMY = {"food_capacity":["产粮上限",1000000],"yield_percent":["产出率 %",1000],"habitat":["居住容量",1000000],
	"clear_limit":["开垦上限",100],"road_limit":["道路上限",100]}
const NATURE = {"土壤水":["土壤水 · 毫米",10000],"地表水":["地表水 · 毫米",10000],
	"地下水":["地下水 · 毫米",10000],"植被":["植被覆盖 %",100],"地力":["地力",100]}


static func environment_kind(map,t):
	if map.lakes.has(t): return "lake"
	if map.deep.has(t): return "ocean"
	if map.land[t]=="水域": return "coast"
	if not map.frozen.has("tile_model"): return TERRAIN[map.land[t]]
	var r = map.regions[map.index[t]]
	var limits = map.frozen.tile_model
	if r.mountain>=limits.mountain*r.area: return "ridge"
	if r.forest>=limits.forest*r.area: return "forest"
	if map.cells.has(t) and map.cells[t].environment["水面"]>0: return "marsh"
	if r.river: return "valley"
	return "plain"


static func category(id):
	if id in WATER: return "水域"
	return "森林" if id=="forest" else ("山地" if id=="ridge" else "平原")


static func kind(map,t):
	if not map.frozen.has("tile_model"): return environment_kind(map,t)
	return resolve(map,t,map.Types.definition(map,t))


static func resolve(map,t,d):
	var id = d.get("foundation",{}).get("id",TERRAIN.get(d.get("base",""),""))
	# 水陆由当年高程决定。跨水陆的定义仍有属性和规律，生产条件随出露、淹没重新解析。
	if id and (id in WATER)==(map.land[t]=="水域"): return id
	return environment_kind(map,t)


static func templates(scale,waters):
	var table = JSON.parse_string(FileAccess.get_file_as_string(Land.TERRAIN_FILE))
	for spec in table.values():
		spec.local_people_per_point = scale
		spec.habitat = 300 + 55 * int(spec.food_capacity)
		spec.food_capacity = int(spec.food_capacity) * scale
		spec.yield_percent = roundi(spec.yield_percent * 1.35)
		spec.development.food_unit = scale
		spec.development.renew = true
	if waters:
		table.marsh.habitat = 2*scale
		table.marsh.food_capacity = 2*scale
	return table


static func defaults(id):
	var scale = int(JSON.parse_string(FileAccess.get_file_as_string(Scenarios.PRESETS)).people_per_point)
	var spec = templates(scale,id in WATER)[KINDS[id][1]]
	var values = {}
	for key in ECONOMY:
		if id=="ocean" and key in ["food_capacity","habitat"]: continue
		values[key] = int(spec.get(key,spec.development.get(key)))
	if id not in WATER:
		values.merge(INITIAL)
	return {"id":id,"values":values}


static func problem(base):
	if not base is Dictionary or base.size()!=2 or not KINDS.has(base.get("id")) or not base.get("values") is Dictionary:
		return "地块基底无效"
	var fields = ECONOMY if base.id in WATER else ECONOMY.merged(NATURE)
	for key in base.values:
		var n = base.values[key]
		if not fields.has(key) or typeof(n) not in [TYPE_INT,TYPE_FLOAT] or n<0 or n>fields[key][1] or n!=floorf(n):
			return "地块基底数值无效 · "+str(key)
	return ""


static func describe(base):
	var lines = ["基底 · "+KINDS[base.id][0]]
	var fields = ECONOMY.merged(NATURE)
	for key in base.get("values",{}):
		lines.append("%s　%d" % [fields[key][0],base.values[key]])
	return "\n".join(lines)


static func foundation(map,t):
	var b = map.frozen.get("biomes",{})
	return b.get("types",{}).get(b.get("sites",{}).get(t,""),{}).get("foundation",{})


# 真实水陆不随纹理改变。地表升降后按新水陆重新判断哪些基底参数仍适用。
static func local_land(map,t,table,scale):
	var local = Deep.layout(map.deep[t],scale) if map.deep.has(t) else {}
	var base = foundation(map,t)
	if not base or (base.id in WATER)!=(map.land[t]=="水域"): return local
	var dev = table[KINDS[kind(map,t)][1]].development
	for key in ECONOMY:
		if not base.values.has(key): continue
		if dev.has(key):
			if not local.has("development"): local.development = dev.duplicate(true)
			local.development[key] = int(base.values[key])
		else: local[key] = int(base.values[key])
	return local
