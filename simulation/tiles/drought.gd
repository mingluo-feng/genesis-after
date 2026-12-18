extends RefCounted
## 地形、天气种子与设施样本。供水、损伤和恢复由地块规则包定义。
const BLOCK = 32
var sites = {}
var seed_key
var entities


func _init(map,tiles,works):
	seed_key = map.key
	entities = works
	for t in tiles:
		var region = map.regions[map.index[t]]
		var n = tiles[t].nature
		# 低洼地和河谷有较大的浅层蓄水空间，开局水量为零，必须先补给。
		var basin = n.pond_limit >= 50
		var capacity = 12 + (72 if region.river else 0) + (64 if basin else 0)
		sites[t] = {"center":region.center,"river":region.river,"basin":basin,"capacity":capacity}


# 在同一片相邻地带持续少雨，按开局种子和年份计算，不消耗国家行动的随机数。
func rain_factors(year):
	@warning_ignore("integer_division")
	var block = (year-1)/BLOCK
	var key = ("%s/dry/%d" % [seed_key,block]).sha256_text()
	var elapsed = (year-1)%BLOCK - (8+key.left(4).hex_to_int()%19)
	if not sites or elapsed < 0 or elapsed >= 2+key.substr(4,4).hex_to_int()%4: return {}
	var center = sites[sites.keys()[key.substr(8,4).hex_to_int()%sites.size()]].center
	var radius = 65+key.substr(12,4).hex_to_int()%46
	var core = 5+key.substr(16,4).hex_to_int()%21
	var factors = {}
	for t in sites:
		var distance = sites[t].center.distance_to(center)
		if distance < radius:
			factors[t] = roundi(lerpf(core,100,smoothstep(radius*.5,radius,distance)))
	return factors


func irrigated(t):
	if not entities: return false
	for id in entities.places[t].active:
		var item = entities.defs[id]
		if item.kind == "facility" and (id == "canal" or "irrigation" in item.get("tags",[])): return true
	return false
