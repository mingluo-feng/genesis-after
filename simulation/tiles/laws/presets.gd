extends RefCounted
## 预设和玩家导出的包采用同一结构。每条有向边各自匹配一次规律。
const FORMAT = "tile-laws-7"
const ROLES = ["年降雨","热量","土壤水","地表水","地下水","植被","地力","旱损","涝损"]
const SAMPLES = ["种子降雨","种子热量","面积","土壤容量","洼地容量","坡度","常年雨量","地下容量","灌渠","海口","邻地植被"]
const REPORTS = ["蒸发量","出海量","提水量","引水量","冲刷量","沉积量","入海沙","损伤","连续干旱","径流量","入渗量","来水量","再生量","补给量","缺水积累"]
const ENVIRONMENT = ["海拔","湿度","温度","山地","森林","沿海","河流","水面","水深","封闭"]
const BASIN = ["洼地底高","蓄水上限","溢流深度","通道能力","取水深度"]
const PLANT_SEEDS = {"树量":"初始林冠","草量":"初始草被"}
const PLANTS = ["树量","草量","树耗水","草耗水"]
const INPUTS = ["邻地林冠","邻地草被","年降雨","土壤水","地表水","植被","地力","热量","高度"]+ENVIRONMENT
const ZONES = ["全图","陆地","平原","森林","山地","水域"]
const MAX_BYTES = 4194304
const Views = preload("views.gd")
const BASELINE = "基线"


static func species(title=BASELINE,values={}):
	return {"name":title,"values":values}


static func upgrade(data):
	if data is Dictionary and data.get("format")=="tile-laws-6":
		return data.merged({"format":FORMAT,"actions":[]},true)
	if data is Dictionary and data.get("format")=="tile-laws-5" and data.get("outputs") is Dictionary:
		return data.merged({"format":FORMAT,"actions":[],"outputs":{}},true)
	if data is Dictionary and data.get("format")=="tile-laws-4" and not data.has("outputs"):
		return data.merged({"format":FORMAT,"actions":[],"outputs":{}},true)
	if not data is Dictionary or data.get("format") not in ["tile-laws-1","tile-laws-2","tile-laws-3"]:
		return data
	if data.has("groups") or data.has("views") or data.has("space") or (data.format!="tile-laws-3" and data.has("time_unit")):
		return data
	if data.format=="tile-laws-1" and data.has("species"): return data
	var copy = data.duplicate(true)
	copy.format = FORMAT
	copy.outputs = {}
	copy.actions = []
	copy.groups = [group("默认")]
	copy.views = [Views.network()]
	copy.space = {}
	if data.format=="tile-laws-3": return copy
	copy.time_unit = "年"
	if data.format=="tile-laws-2": return copy
	copy.species = [species()]
	# 旧版允许“世界”用作普通边名，新版将它保留给无对象的周期触发。
	if copy.get("links") is Array and copy.get("rules") is Array:
		var names = []
		for edge in copy.links:
			if edge is Dictionary: names.append(edge.get("name"))
		if "世界" in names:
			var title = "世界关系"
			var n = 1
			while title in names:
				title = "世界关系"+str(n)
				n += 1
			for edge in copy.links:
				if edge is Dictionary and edge.get("name")=="世界": edge.name=title
			for r in copy.rules:
				if r is Dictionary and r.get("via")=="世界": r.via=title
	return copy


static func empty():
	return {"format":FORMAT,"time_unit":"年","name":"新世界","fields":[],"objects":[],"links":[],"rules":[],"actions":[],"species":[species()],
		"groups":[group("默认")],"views":[Views.network()],"space":{},"outputs":{}}


static func group(title):
	return {"name":title,"enabled":true}


static func _assign(p,names):
	p.groups = []
	var seen = {}
	for i in p.rules.size():
		p.rules[i].group = names[i]
		if not seen.has(names[i]): p.groups.append(group(names[i]))
		seen[names[i]] = true


static func seed_value(field,value,area):
	return value*area if field.get("per_area",false) else value


static func field(title,mode="存量",unit=""):
	return {"name":title,"mode":mode,"unit":unit}


static func invoke(title):
	return {"op":"组合","action":title}


static func object(title,kind,values={}):
	return {"name":title,"kind":kind,"values":values}


static func link(title,source,target):
	return {"name":title,"from":source,"to":target}


static func condition(left,op,right):
	return {"left":left,"op":op,"right":right}


static func effect(op,src,dst,amount,ratio=1.0):
	return {"op":op,"src":src,"dst":dst,"amount":amount,"ratio":ratio}


static func rule(title,via,a,b,conditions,effects,every=1,unit="随世界"):
	return {"name":title,"enabled":true,"via":via,"a":a,"b":b,"every":every,"unit":unit,"when":conditions,"effects":effects}


static func valley():
	var p = empty()
	p.name = "山谷水循环"
	p.species = [species(BASELINE,{"水量":35,"热量":24,"植被":20})]
	p.fields = [field("水量","守恒量","份"),field("热量","指数"),field("植被","存量","点")]
	p.objects = [
		object("雨云","气象",{"水量":120,"热量":12}),
		object("山林","地块",{"水量":60,"热量":24,"植被":72}),
		object("河谷","地块",{"水量":35,"热量":30,"植被":18})]
	p.links = [link("覆盖","雨云","山林"),link("覆盖","雨云","河谷"),link("流向","山林","河谷")]
	p.rules = [
		rule("降雨","覆盖","气象","地块",[condition("A.水量",">","40")],
			[effect("转移","A.水量","B.水量","(A.水量 - 40) * 0.25")]),
		rule("蒸发","覆盖","气象","地块",[condition("B.热量",">","0")],
			[effect("转移","B.水量","A.水量","B.热量 * 0.4")]),
		rule("径流","流向","地块","地块",[condition("A.水量",">","50")],
			[effect("转移","A.水量","B.水量","(A.水量 - 50) / 3")]),
		rule("生长","自身","地块","全部",[condition("A.水量",">","35"),condition("A.植被","<","100")],
			[effect("增加","","A.植被","(100 - A.植被) * 0.1")],2),
		rule("枯萎","自身","地块","全部",[condition("A.水量","<=","35")],
			[effect("减少","A.植被","","3")])]
	_assign(p,["气象","气象","水文","植被","植被"])
	p.views = [Views.view("水量与流向","关系网",[Views.layer("属性","水量"),Views.layer("关系","流向","金橙"),Views.layer("关系","覆盖","青绿")]),
		Views.view("植被分布","分区图",[Views.layer("属性","植被","青绿","地块")]),
		Views.view("水量趋势","趋势图",[Views.layer("属性","水量")]),
		Views.view("气象交换","关系网",[Views.layer("实际转移","气象","金橙")])]
	return p


static func crystal():
	var p = empty()
	p.name = "浮岛与晶雨"
	p.species = [species(BASELINE,{"魔力":0,"晶石":0,"温度":20})]
	p.fields = [field("魔力","存量","点"),field("晶石","存量","枚"),field("温度","指数","℃")]
	p.objects = [object("星雾","气象",{"魔力":130,"温度":-8}),
		object("寒台","地块",{"魔力":45,"温度":2}),object("晶塔","建筑",{"晶石":2})]
	p.links = [link("覆盖","星雾","寒台"),link("汲取","晶塔","寒台"),link("回流","晶塔","星雾")]
	p.rules = [
		rule("晶雨","覆盖","气象","地块",[condition("A.魔力",">","20")],
			[effect("转移","A.魔力","B.魔力","A.魔力 * 0.3"),effect("减少","B.温度","","1")]),
		rule("低温结晶","自身","地块","全部",[condition("A.温度","<","10"),condition("A.魔力",">=","10")],
			[effect("转化","A.魔力","A.晶石","30",0.1)]),
		rule("采晶","汲取","建筑","地块",[],[effect("转移","B.晶石","A.晶石","3")]),
		rule("回流","回流","建筑","气象",[],[effect("转化","A.晶石","B.魔力","6",10)],3)]
	_assign(p,["气象","结晶","循环","循环"])
	p.views = [Views.view("魔力循环","关系网",[Views.layer("属性","魔力","紫罗兰"),Views.layer("关系","全部","金橙")]),
		Views.view("魔力当量","趋势图",[Views.layer("公式","A.魔力 + A.晶石 * 10")])]
	return p


static func mist():
	var p = empty()
	p.name = "晨雾聚散"
	p.time_unit = "月"
	p.fields = [field("湿度","存量","%"),field("浓度","存量","点")]
	p.species = [species(BASELINE,{"湿度":65,"浓度":10})]
	p.objects = [object("溪谷","地块",{"湿度":80}),object("晨雾","气象",{"浓度":30})]
	p.objects[1].start = false
	var edge = link("笼罩","晨雾","溪谷")
	p.links = [edge.merged({"start":false})]
	p.rules = [
		rule("起雾","自身","地块","全部",[condition("A.湿度",">=","R.湿度")],
			[{"op":"产生","target":"晨雾"},{"op":"建立","edge":edge.duplicate()}]),
		rule("风吹雾淡","自身","气象","全部",[],[effect("减少","A.浓度","","10")]),
		rule("雾离山谷","笼罩","气象","地块",[condition("A.浓度","<=","R.浓度")],
			[{"op":"断开","edge":null},effect("减少","B.湿度","","35")]),
		rule("雾散","自身","气象","全部",[condition("A.浓度","<=","0")],[{"op":"消亡","role":"A"}]),
		rule("夜露","自身","地块","全部",[condition("A.湿度","<","R.湿度")],[effect("增加","","A.湿度","10")])]
	_assign(p,["成雾","消散","消散","消散","水汽"])
	p.views = [Views.network(),Views.view("雾浓度","趋势图",[Views.layer("属性","浓度","湖蓝","气象")])]
	return p


static func settlement():
	var p = empty()
	p.name = "河谷族群"
	p.time_unit = "月"
	p.fields = [field("户数","存量","户"),field("存粮","存量","份"),field("年产","存量","份")]
	p.species = [species(BASELINE,{"存粮":4})]
	p.objects = [object("河谷聚落","族群",{"户数":20,"存粮":100}),object("河滩田","地块",{"年产":100})]
	p.links = [link("耕作","河谷聚落","河滩田")]
	p.rules = [
		rule("九月秋收","耕作","族群","地块",[condition("T.月份","=","9")],
			[effect("增加","","A.存粮","B.年产")],1,"月"),
		rule("按季用粮","自身","族群","全部",[],
			[effect("减少","A.存粮","","A.户数 * R.存粮 / 4")],3,"月"),
		rule("年末增户","自身","族群","全部",[condition("A.存粮",">=","A.户数 * R.存粮")],
			[effect("增加","","A.户数","1")],1,"年")]
	_assign(p,["收获","消耗","增户"])
	p.views = [Views.network(),Views.view("存粮趋势","趋势图",[Views.layer("属性","存粮","金橙","族群")])]
	return p


# 只读当前帧。按单位面积折算水量，取一段实际出水河道；海口只取本区。
static func region(frame,place,map=null,neighborhood=false):
	var p = valley()
	var tiles = frame.state.tiles
	var places = [place]
	if neighborhood:
		for t in tiles[place].near:
			if tiles.has(t) and t not in places and places.size()<20: places.append(t)
	var best = -1
	for edge in tiles[place].nature.channels.values():
		if not neighborhood and edge.to and edge.to != place and edge.weight > best:
			best = edge.weight
			places = [place,edge.to]
	p.name = "%s · 第 %d 年" % [place,frame.state.year]
	p.objects = []
	p.links = []
	for t in places:
		var n = tiles[t].nature
		var weather = frame.local[t]
		var cloud = t + "上空"
		p.objects.append(object(t,"地块",{"水量":(n.water+n.pool)/float(n.area),
			"热量":n.heat/20.0,"植被":n.cover/10.0}))
		p.objects.append(object(cloud,"气象",{"水量":weather.rain/float(n.area),"热量":weather.heat/20.0}))
		p.links.append(link("覆盖",cloud,t))
		p.objects[-2].scope="@"+t
		p.objects[-1].scope="@"+t
	var flows = []
	for t in (places if neighborhood else [place]):
		for edge in tiles[t].nature.channels.values():
			if edge.to in places and edge.to!=t and flows.size()+places.size()<96:
				var route = link("流向",t,edge.to)
				if route not in flows: flows.append(route)
	p.links.append_array(flows)
	if not flows:
		p.rules.remove_at(2)
	if map: p.space = Views.capture(map,places)
	var water = Views.view("地表水系","分区图",[Views.layer("属性","水量","湖蓝","地块")])
	if flows: water.layers.append(Views.layer("关系","流向","金橙"))
	var clouds = Views.layer("属性","水量","紫罗兰","气象")
	clouds.via = "覆盖"
	p.views = [water,Views.view("上空水量","分区图",[clouds]),p.views[1],p.views[2],Views.network()]
	p.views[3].layers[0].kind = "地块"
	return p
