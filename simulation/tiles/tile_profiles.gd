extends RefCounted
## 一份地块作品自带全部参数。这里不读取地形表，也不按作品名、编号或来源选择生产算法。
const P = preload("res://simulation/tiles/laws/presets.gd")
const INDUSTRIES = {"平原":"farm","山地":"industry","森林":"forest","水域":"water"}
const SKILLS = {"plain":"耕作","forest":"林地","ridge":"山地","valley":"河谷","marsh":"湿地"}
const SURFACES = ["不限","陆地","水域"]

# 出厂作品的种子数据。只在创建作品时填入，分配和演化只读作品副本。
const PRESETS = {
	"近海":{"surface":"水域","priority":10,"limits":{},"skills":["marsh"],"suffix":"湾港浦岬滩屿潮洲",
		"food_capacity":200,"yield_percent":128,"habitat":200,"clear_limit":3,"road_limit":2,"rest":2,"field_years":3,"road_years":2,"care_gain":4,
		"road_workers":2,"road_materials":4,"keep_road_workers":2,"keep_road_materials":2,"clear_workers":1,"clear_materials":2,"water":2,"food":1,"beast":1},
	"深海":{"surface":"水域","priority":20,"limits":{"水深":[45,100]},"skills":["marsh"],"suffix":"洋渊海潮涡溟",
		"food_capacity":200,"yield_percent":128,"habitat":200,"clear_limit":3,"road_limit":2,"rest":2,"field_years":3,"road_years":2,"care_gain":4,
		"road_workers":2,"road_materials":4,"keep_road_workers":2,"keep_road_materials":2,"clear_workers":1,"clear_materials":2,"water":2,"food":1,"beast":1,"pressure":1},
	"湖泊":{"surface":"水域","priority":30,"limits":{"封闭":[100,100]},"skills":["marsh"],"suffix":"湖泽泊潭池淀",
		"food_capacity":200,"yield_percent":128,"habitat":200,"clear_limit":3,"road_limit":2,"rest":2,"field_years":3,"road_years":2,"care_gain":4,
		"road_workers":2,"road_materials":4,"keep_road_workers":2,"keep_road_materials":2,"clear_workers":1,"clear_materials":2,"water":2,"food":1,"beast":1},
	"河谷":{"surface":"陆地","priority":20,"limits":{"河流":[100,100]},"skills":["valley"],"suffix":"谷川溪渡津涧",
		"food_capacity":700,"yield_percent":182,"habitat":685,"clear_limit":4,"road_limit":4,"rest":5,"field_years":4,"road_years":6,"care_gain":4,
		"road_workers":1,"road_materials":3,"keep_road_workers":1,"keep_road_materials":2,"clear_workers":1,"clear_materials":1,"farm":3,"food":3,"植被":10,"cover_gain":70},
	"森林":{"surface":"陆地","priority":40,"limits":{"森林":[40,100]},"skills":["forest"],"suffix":"林苑森野谷麓",
		"food_capacity":500,"yield_percent":149,"habitat":575,"clear_limit":6,"road_limit":3,"rest":4,"field_years":3,"road_years":5,"care_gain":4,
		"road_workers":2,"road_materials":3,"keep_road_workers":1,"keep_road_materials":2,"clear_workers":2,"clear_materials":2,"forest":2,"food":1,"beast":1,"植被":10,"cover_gain":70},
	"平原":{"surface":"陆地","priority":10,"limits":{},"skills":["plain"],"suffix":"原野丘川洲田陵畴",
		"food_capacity":900,"yield_percent":203,"habitat":795,"clear_limit":5,"road_limit":4,"rest":3,"field_years":4,"road_years":7,"care_gain":4,
		"road_workers":1,"road_materials":2,"keep_road_workers":1,"keep_road_materials":1,"clear_workers":1,"clear_materials":1,"farm":3,"food":3,"植被":10,"cover_gain":70},
	"山地":{"surface":"陆地","priority":50,"limits":{"山地":[24,100]},"skills":["ridge"],"suffix":"岭峰崖岗山关岩岳",
		"food_capacity":200,"yield_percent":115,"habitat":410,"clear_limit":2,"road_limit":2,"rest":1,"field_years":6,"road_years":4,"care_gain":4,
		"road_workers":3,"road_materials":5,"keep_road_workers":2,"keep_road_materials":3,"clear_workers":2,"clear_materials":3,"industry":3,"ore":2,"植被":10,"cover_gain":70},
	"湿地":{"surface":"陆地","priority":30,"limits":{"水面":[1,100]},"skills":["marsh"],"suffix":"泽滩洼浦沼汀",
		"food_capacity":300,"yield_percent":128,"habitat":465,"clear_limit":3,"road_limit":2,"rest":2,"field_years":3,"road_years":2,"care_gain":4,
		"road_workers":2,"road_materials":4,"keep_road_workers":2,"keep_road_materials":2,"clear_workers":1,"clear_materials":2,"farm":3,"food":3,"植被":10,"cover_gain":70},
}

# 标题、初值、下限、上限。空白地块没有产业或种族偏好。
const FIELDS = {
	"生产与自然":{
		"food_capacity":["产粮上限",300,0,1000000],"yield_percent":["产出率 %",100,0,1000],
		"habitat":["居住容量",300,0,1000000],"pressure":["每点水压减容",0,0,1000],
		"土壤水":["土壤水 · 毫米",60,0,10000],"地表水":["地表水 · 毫米",0,0,10000],
		"地下水":["地下水 · 毫米",0,0,10000],"植被":["植被覆盖 %",0,0,100],
		"地力":["地力 %",100,0,100],"cover_gain":["森林占比系数 %",0,0,100]},
	"开垦与道路":{
		"clear_limit":["开垦上限",0,0,100],"road_limit":["道路上限",0,0,100],
		"field_years":["耕地寿命 · 年",1,1,1000],"road_years":["道路寿命 · 年",1,1,1000],
		"wear":["地力耗损",1,0,100],"rest":["休耕恢复",1,0,100],"care_gain":["养地恢复",1,0,100]},
	"工程成本":{
		"clear_workers":["开垦用工",1,1,1000],"clear_materials":["开垦用料",1,0,1000],
		"road_workers":["修路用工",1,1,1000],"road_materials":["修路用料",1,0,1000],
		"keep_field_workers":["护田用工",1,1,1000],"keep_field_materials":["护田用料",1,0,1000],
		"keep_road_workers":["养路用工",1,1,1000],"keep_road_materials":["养路用料",1,0,1000],
		"care_workers":["养地用工",1,1,1000],"care_materials":["养地用料",1,0,1000]},
	"产业与适应":{
		"farm":["农耕容量",0,0,100],"industry":["采矿容量",0,0,100],
		"forest":["林产容量",0,0,100],"water":["水产容量",0,0,100],"tool_bonus":["农具增产百分点",200,0,1000],
		"food":["探索获粮",0,0,100],"ore":["矿产量",0,0,100],"beast":["驼兽产量",0,0,100]}
}


static func blank():
	var p = {"skills":[],"surface":"不限","priority":0,"limits":{},"suffix":"原野丘泽谷岭洲湾"}
	for group in FIELDS.values():
		for key in group: p[key] = group[key][1]
	return p


static func number(value,low,high):
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(value) and value==floorf(value) and value>=low and value<=high


static func problem(p):
	if not p is Dictionary or p.size()!=blank().size(): return "请检查地块参数是否完整"
	for group in FIELDS.values():
		for key in group:
			var spec = group[key]
			if not number(p.get(key),spec[2],spec[3]): return "地块参数超出范围 · "+spec[0]
	if not p.get("skills") is Array or p.skills.size()>SKILLS.size(): return "地块适应标签无效"
	for tag in p.skills:
		if not SKILLS.has(tag) or p.skills.count(tag)!=1: return "地块适应标签无效"
	if p.get("surface") not in SURFACES or not number(p.get("priority"),0,100): return "地块分布条件无效"
	if not p.get("limits") is Dictionary: return "地块环境范围无效"
	for key in p.limits:
		var pair = p.limits[key]
		if key not in P.ENVIRONMENT or not pair is Array or pair.size()!=2 or not number(pair[0],0,100) or not number(pair[1],pair[0],100):
			return "请检查环境条件的上下限 · "+str(key)
	if not p.get("suffix") is String or p.suffix.length()>32 or not p.suffix.strip_edges() or p.suffix!=p.suffix.strip_escapes():
		return "地名后缀无效"
	return ""


static func describe(p):
	var facts = [p.surface+"　优先级 "+str(int(p.priority))]
	for key in p.limits: facts.append("%s　%d ～ %d" % [key,p.limits[key][0],p.limits[key][1]])
	for key in ["food_capacity","yield_percent","habitat","植被","地力","clear_limit","road_limit"]:
		var label = FIELDS["生产与自然"].get(key,FIELDS["开垦与道路"].get(key))
		facts.append("%s　%d" % [label[0],p[key]])
	return "\n".join(facts)


static func land(d,key,scale):
	var p = d.params
	var dev = {"food_unit":scale,"renew":true,"costs":{}}
	for field in FIELDS["开垦与道路"]: dev[field] = int(p[field])
	for job in ["clear","road","keep_field","keep_road","care"]:
		dev.costs[job] = {"workers":int(p[job+"_workers"]),"materials":int(p[job+"_materials"])}
	return {"name":d.name,"terrain":key,"skills":p.skills.duplicate(),"food_capacity":int(p.food_capacity),
		"yield_percent":int(p.yield_percent),"habitat":int(p.habitat),"local_people_per_point":scale,"development":dev}


static func local(map,t):
	var p = map.Types.definition(map,t).params
	var pressure = map.deep.get(t,{}).get("water_pressure",0)
	var loss = int(p.pressure)*maxi(0,pressure-45)
	var result = {"food_capacity":maxi(0,int(p.food_capacity)-loss),"habitat":maxi(0,int(p.habitat)-loss),
		"yield_percent":int(p.yield_percent),"sea":map.land[t]=="水域"}
	if map.deep.has(t): result.attributes = map.deep[t].duplicate()
	return result
