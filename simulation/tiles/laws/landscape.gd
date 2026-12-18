extends RefCounted
## 工厂只生成可导出的数据。运行时不根据包名、群名、属性名选择算法。
const P = preload("presets.gd")
const V = preload("views.gd")
const Watershed = preload("../watershed.gd")
const Development = preload("../development.gd")


static func initial(map):
	var state = {"seed":map.key,"year":1,"tiles":{}}
	for t in map.land:
		if map.land[t]=="水域": continue
		state.tiles[t]={"near":map.natural_neighbors(t),"land_state":{"soil":Development.INITIAL.soil}}
	Watershed.attach(map,state.tiles)
	return state


static func build(map,plants=false,basins=false,bindings=null):
	var state = initial(map)
	var p = P.empty()
	p.name = "原生地表"
	p.space = V.capture(map,map.land.keys())
	for role in P.ROLES:
		var unit = "毫米" if role in ["年降雨","土壤水","地表水","地下水"] else ("点" if role in ["热量","地力"] else "%")
		var f = P.field(role,"存量",unit)
		if role in ["年降雨","热量","旱损","涝损"]: f.reset=true
		if role in ["土壤水","地表水","地下水"]:
			f.total=true
			f.unit="毫米·格"
		p.fields.append(f)
		p.outputs[role] = role
	for title in P.REPORTS+["径流","来水","浮沙","水分","生长目标","压力","期初积水","常规旱损","旱级"]:
		var f=P.field(title)
		if title not in ["损伤","连续干旱","缺水积累"]: f.reset=true
		if title in ["径流","浮沙"]: f.discrete=true
		if title in P.REPORTS: p.outputs[title]=title
		p.fields.append(f)
	for key in P.SAMPLES+["高度"]:
		p.fields.append(P.field(key,"存量","毫米" if key=="种子降雨" else "点").merged({"input":key}))
	var unified = map.frozen.has("substrate")
	if unified:
		for key in ["水面","水深","封闭"]:
			p.fields.append(P.field(key,"存量","点").merged({"input":key}))
	var clouds = []
	for t in map.land:
		var values = {"年降雨":0,"热量":0}
		var land = state.tiles.has(t)
		if land:
			var n = state.tiles[t].nature
			values.merge({"土壤水":n.water,"地表水":n.pool,"地下水":state.tiles[t].get("groundwater",0),
				"植被":n.cover/10.0,"地力":state.tiles[t].land_state.soil,"旱损":0,"涝损":0})
			var seen = {}
			for edge in n.channels.values():
				if edge.to and not seen.has(edge.to):
					p.links.append(P.link("流向",t,edge.to))
					seen[edge.to]=true
		p.objects.append(P.object(t,"地块" if unified or land else "水域",values).merged({"scope":"@"+t}))
		var cloud = t+"上空"
		while map.land.has(cloud): cloud+="云"
		clouds.append(P.object(cloud,"气象").merged({"scope":"@"+t}))
		p.links.append(P.link("覆盖",cloud,t))
	p.objects.append_array(clouds)
	if plants:
		p.name = "林草演替"
		_plant_fields(p,map,state,bindings)
	if basins:
		p.name = "内陆洼地"
		p.fields.append(P.field("水面蒸发量","存量","毫米·格").merged({"reset":true}))
		for key in P.BASIN:
			p.fields.append(P.field(key,"存量","毫米"))
			p.outputs[key] = key
		for o in p.objects:
			if not state.tiles.has(o.name): continue
			var n = state.tiles[o.name].nature
			o.values.merge({"洼地底高":maxi(0,n.height),"蓄水上限":1200,"溢流深度":250,"通道能力":300,"取水深度":0})
	_rules(p,plants)
	# 土壤过程要求有土壤样本。气象、模板和玩家规律可覆盖任意地块。
	if unified:
		for rule in p.rules:
			if rule.a=="地块": rule.when = [P.condition("A.土壤容量",">","0")]+rule.when
	var soil = V.view("土壤水与河流","分区图",[V.layer("公式","A.土壤水/max(1,A.面积)","湖蓝","地块")])
	if p.links.any(func(e):return e.name=="流向"):
		soil.layers.append(V.layer("关系","流向","金橙"))
	p.views = [V.view("年降雨","分区图",[V.layer("属性","年降雨")]),soil,
		V.view("植被覆盖","分区图",[V.layer("属性","植被","青绿","地块")]),
		V.view("地力","分区图",[V.layer("属性","地力","金橙","地块")]),
		V.view("热量","分区图",[V.layer("属性","热量","冷暖")])]
	if plants:
		p.views.append(V.view("林冠占比","分区图",[V.layer("公式","A.树量/max(1,A.面积)/10","青绿","地块")]))
		p.views.append(V.view("草被占比","分区图",[V.layer("公式","A.草量/max(1,A.面积)/10","金橙","地块")]))
	if basins:
		p.views.append(V.view("洼地水深","分区图",[V.layer("公式","A.地表水/max(1,A.面积)","湖蓝","地块")]))
	return p


static func groups():
	var p = P.empty()
	_rules(p)
	return p.groups


static func _rules(p,plants=false):
	p.groups=[]
	_rule(p,"气象","降水","覆盖","气象","全部",P.effect("增加","","B.年降雨","A.种子降雨"))
	_rule(p,"气象","受热","覆盖","气象","全部",P.effect("增加","","B.热量","A.种子热量"))
	_water(p)
	_ecology(p,plants)
	_damage(p,plants)
	if plants: _plants(p)


static func _rule(p,group,title,via,a,b,effect):
	if not p.groups.any(func(g):return g.name==group): p.groups.append(P.group(group))
	var rule = P.rule(title,via,a,b,[],[effect],1,"年")
	rule.group=group
	p.rules.append(rule)


# 以下仅构造编辑器中的数据。阶段决定可读的中间结果，同阶段的作用共享库存。
static func _action(p,group,title,phase,effects,conditions=[],via="自身"):
	p.actions.append({"name":title,"effects":effects})
	_rule(p,group,title,via,"地块","全部" if via=="自身" else "地块",P.invoke(title))
	p.rules.back().phase=phase
	p.rules.back().when=conditions


static func _add(field,amount):
	return P.effect("增加","","A."+field,amount)


static func _sub(field,amount):
	return P.effect("减少","A."+field,"",amount)


static func _convert(src,dst,amount,record=""):
	var e=P.effect("转化","A."+src,dst,amount)
	if record: e.record=record
	return e


static func _water(p):
	var g="水循环"
	_action(p,g,"降水入地",2,[_add("期初积水","A.地表水"),_add("地表水","round(A.年降雨*A.面积)")])
	_action(p,g,"入渗",3,[_convert("地表水","A.土壤水",
		"min((A.土壤容量+round(A.植被))*A.面积-A.土壤水,round(A.地表水*(0.32+A.植被*0.004)))","入渗量")])
	_action(p,g,"蒸散",4,[_convert("土壤水","A.蒸发量",
		"min((120+A.热量)*A.面积,round(A.土壤水*(120+A.热量)/(390+A.热量)))")])
	var report = "水面蒸发量" if p.outputs.has("洼地底高") else ""
	_action(p,g,"水面蒸发",5,[_convert("地表水","A.蒸发量","round(((120+A.热量)*A.面积-A.蒸发量)*0.38)",report)])
	if p.outputs.has("洼地底高"): return # 溢流与取用在地表交换阶段统一结算。
	var dry=P.condition("A.年降雨","<","0.55*A.常年雨量")
	_action(p,g,"灌渠引水",6,[_convert("地表水","A.土壤水","min(90*A.面积-A.土壤水,32*A.面积)","引水量")],
		[dry,P.condition("A.灌渠",">","0")])
	_action(p,g,"地下提水",7,[_convert("地下水","A.土壤水","min(90*A.面积-A.土壤水,18*(1+A.灌渠)*A.面积)","提水量")],[dry.duplicate()])
	_action(p,g,"地下补给",7,[_convert("地表水","A.地下水",
		"min(A.地下容量*A.面积-A.地下水,floor((A.地表水-max(A.期初积水,A.洼地容量*A.面积))*0.1))","补给量")],
		[P.condition("A.年降雨",">=","0.55*A.常年雨量")])
	_action(p,g,"径流",8,[_convert("地表水","A.径流","A.地表水-A.洼地容量*A.面积")])
	var outlet=[P.condition("A.海口",">","0")]
	_action(p,g,"入海",10,[_convert("径流","A.出海量","A.径流","径流量")],outlet)
	if p.links.any(func(e):return e.name=="流向"):
		_action(p,g,"沿河输送",10,[_convert("径流","B.来水","A.径流","径流量")],[],"流向")
	_action(p,g,"汇入地表",11,[_convert("来水","A.地表水","A.来水","来水量"),_convert("径流","A.地表水","A.径流")])


static func _ecology(p,plants):
	_action(p,"植被","可用水分",8,[_add("水分","min(1,max(0,(A.土壤水/A.面积-32)/112))")])
	if not plants:
		_action(p,"植被","生长条件",9,[_add("生长目标","A.水分*min(1,max(0,(A.热量-40)/320))*A.地力")])
		_action(p,"植被","植被演替",10,[
			_add("植被","round((A.生长目标-A.植被)*(0.35+0.0065*A.邻地植被))/10"),
			_sub("植被","round((A.植被-A.生长目标)*(0.35+0.0065*A.邻地植被))/10")])
	var g="土壤"
	_action(p,g,"表土侵蚀",9,[_add("浮沙",
		"round(min(A.地力*100*A.面积,(A.径流-0.9*min(A.径流,max(0,A.期初积水-A.洼地容量*A.面积)))*min(A.坡度,300)*(1-A.植被*0.009)*A.地力*0.0000006))")])
	_action(p,g,"泥沙入海",10,[_convert("浮沙","A.入海沙","A.浮沙","冲刷量")],[P.condition("A.海口",">","0")])
	if p.links.any(func(e):return e.name=="流向"):
		_action(p,g,"沿河输沙",10,[_convert("浮沙","B.沉积量","A.浮沙","冲刷量")],[],"流向")
	_action(p,g,"土壤再生",10,[_add("再生量","round(A.面积*(0.35+0.12*A.植被)*A.水分)")])
	_action(p,g,"地力变化",11,[_sub("地力","A.冲刷量/(100*A.面积)"),_add("地力","(A.沉积量+A.再生量)/(100*A.面积)")])


static func _damage(p,plants):
	var g="旱涝"
	_action(p,g,"缺水压力",8,[
		_add("压力","max(0,1-A.年降雨/(A.常年雨量*0.55))*max(0,1-(min(A.入渗量,A.期初积水*0.45)+A.提水量+A.引水量)/(85*A.面积))"),
		_add("常规旱损","round(35*max(0,1-A.土壤水/(90*A.面积))+40*max(0,1-A.土壤水/(32*A.面积)))")])
	_action(p,g,"旱情累积",9,[_add("连续干旱","1"),_sub("缺水积累","A.缺水积累"),
		_add("缺水积累","min(500,round(A.缺水积累*min(1,A.压力/0.65)+100*A.压力))")],[P.condition("A.压力",">","0.05")])
	_action(p,g,"复雨修复",9,[_sub("连续干旱","A.连续干旱"),_sub("缺水积累","A.缺水积累"),
		_sub("损伤","2+round(4*min(1,A.土壤水/(90*A.面积))+0.04*A.植被)")],[P.condition("A.压力","<=","0.05")])
	_action(p,g,"旱情分级",10,[_add("旱级","A.缺水积累/100")])
	var damage = [_add("损伤","min(68-A.损伤,round((4+A.旱级*3.5)*A.压力))"),
		_sub("地力","min(A.地力-25,2.4*A.旱级*A.压力*(1-0.006*A.植被))")]
	if not plants: damage.append(_sub("植被","A.植被*min(0.55,0.08*A.旱级*A.压力)"))
	_action(p,g,"久旱损伤",11,damage,[P.condition("A.旱级",">=","1.5")])
	_action(p,g,"持续干旱",12,[_add("旱损",
		"max(A.损伤,max(min(38,A.常规旱损),round(32*A.旱级+max(0,A.旱级-1)-10*max(0,A.旱级-2)-13*max(0,A.旱级-3)-8*max(0,A.旱级-4))))")],[P.condition("A.压力",">","0.05")])
	_action(p,g,"一般旱损",12,[_add("旱损","max(A.损伤,A.常规旱损)")],[P.condition("A.压力","<=","0.05")])
	_action(p,g,"断水绝收",13,[_add("旱损","100-A.旱损")],[P.condition("A.土壤水","<","A.面积"),P.condition("A.年降雨","<","1")])
	_action(p,g,"洪涝影响",12,[_add("涝损","round(50*min(1,min(A.年降雨-A.常年雨量*1.25,(max(0,A.径流量-max(0,A.期初积水-A.洼地容量*A.面积))+A.地表水-A.来水量)/A.面积)/700))")])


static func monsoon(map):
	var p=build(map)
	p.name="丰枯交替"
	p.fields.append(P.field("雨势","存量","%"))
	for o in p.objects:
		if o.kind=="气象": o.values["雨势"]=100
	p.rules[0].effects[0].amount="A.种子降雨 * A.雨势 / 100"
	_rule(p,"季风","丰水期","自身","气象","全部",P.effect("增加","","A.雨势","25"))
	p.rules.back().every=2
	_rule(p,"季风","丰水期结束","自身","气象","全部",P.effect("减少","A.雨势","","50"))
	p.rules.back().every=4
	return p


## 从空包创建的全图示例。只有普通对象、条件和数值作用。
static func shards(map):
	var p=P.empty()
	p.name="晶雨原野"
	p.space=V.capture(map,map.land.keys())
	p.fields=[P.field("晶砂","存量","份"),P.field("根网","存量","%"),
		P.field("辉度","存量","点"),P.field("晶壤","存量","点"),P.field("晶露","存量","毫米")]
	p.outputs={"植被":"根网","热量":"辉度","地力":"晶壤","土壤水":"晶露"}
	for t in map.land:
		var sea=map.land[t]=="水域"
		var values={} if sea else {"根网":25,"晶壤":65,"晶露":90}
		var sky=t+"晶云"
		while map.land.has(sky): sky+="云"
		var stock=80 if map.supports(t,"山地") else (60 if map.supports(t,"森林") else (20 if sea else 40))
		p.objects.append(P.object(t,"镜海" if sea else "晶原",values).merged({"scope":"@"+t}))
		p.objects.append(P.object(sky,"晶云",{"晶砂":stock,"辉度":450}).merged({"scope":"@"+t}))
		p.links.append(P.link("洒落",sky,t))
	p.rules=[
		P.rule("凝砂","自身","晶云","全部",[],[P.effect("增加","","A.晶砂","40")],4,"年"),
		P.rule("晶雨","洒落","晶云","晶原",[],[P.effect("转移","A.晶砂","B.晶砂","A.晶砂 / 2")]),
		P.rule("扎根","自身","晶原","全部",[P.condition("A.根网","<","95")],
			[P.effect("转化","A.晶砂","A.根网","10",0.5)]),
		P.rule("养壤","自身","晶原","全部",[P.condition("A.根网",">","40"),P.condition("A.晶壤","<","99")],
			[P.effect("增加","","A.晶壤","1")])]
	P._assign(p,["云层","云层","根网","根网"])
	p.views=[V.view("云中晶砂","分区图",[V.layer("属性","晶砂","紫罗兰","晶云").merged({"via":"洒落"},true)]),
		V.view("地面晶砂","分区图",[V.layer("属性","晶砂","金橙","晶原")]),
		V.view("根网分布","分区图",[V.layer("属性","根网","青绿","晶原")])]
	return p


# 林草初值按每格生物量填写，年度法则持有全区总量。模板可由宿主或地块特性供值。
static func _plant_fields(p,map,state,bindings):
	for key in P.PLANTS:
		var f = P.field(key,"存量","毫米·格" if key.ends_with("耗水") else "生物量")
		if key.ends_with("耗水"): f.reset=true
		if P.PLANT_SEEDS.has(key):
			f.seed = P.PLANT_SEEDS[key]
			f.per_area = true
		p.fields.append(f)
		p.outputs[key]=key
	for name in ["邻地林冠","邻地草被"]:
		p.fields.append(P.field(name,"存量","‰").merged({"input":name}))
	for kind in ["树","草"]:
		p.fields.append(P.field(kind+"需水","存量","毫米·格").merged({"reset":true}))
		p.fields.append(P.field("图_"+kind+"耗水率","存量","毫米"))
	for obj in p.objects:
		var t = obj.name
		if not state.tiles.has(t): continue
		var n = state.tiles[t].nature
		var d = map.Types.definition(map,t)
		var start = map.Types.Features.initial(d) if d else {}
		obj.values.merge({"树量":maxi(0,n.cover-350)*n.area,"草量":mini(350,n.cover)*n.area,
			"图_树耗水率":start.get("树耗水率",100),"图_草耗水率":start.get("草耗水率",55)})
		for field in (p.fields if bindings==null else bindings):
			if field.has("seed") and start.has(field.seed):
				obj.values[field.name] = P.seed_value(field,start[field.seed],n.area)
		var tree = float(obj.values["树量"])/n.area
		var grass = float(obj.values["草量"])/n.area
		obj.values["植被"] = (tree+grass-tree*grass*.001)*.1


static func _plants(p):
	# 邻地种源取期初。耗水率为零表示当地停用，保留原有存量。
	for kind in ["树","草"]:
		var tree = kind=="树"
		var stock = "A."+kind+"量"
		var rate = "A.图_"+kind+"耗水率"
		var source = "A.邻地林冠" if tree else "A.邻地草被"
		var active = [P.condition(rate,">","0")]
		var available = active+[P.condition(stock,">","0-"+source)]
		var need = "A."+kind+"需水"
		var used = "A."+kind+"耗水"
		var g = "林草演替"
		_action(p,g,kind+"萌发与需水",12,[_add(kind+"需水",
			"round("+rate+"*min(A.面积,0.25*A.面积+"+stock+"/1000))")],available)
		_action(p,g,kind+"吸水",13,[_convert("土壤水","A.蒸发量",need,kind+"耗水")],active)
		var ratio = "("+used+"/max(1,"+need+"))"
		var growth = "0.12" if tree else "0.28"
		var loss = "0.32" if tree else "0.50"
		_action(p,g,kind+"生长与枯损",14,[
			_add(kind+"量","round((1000*A.面积-"+stock+")*"+growth+"*max(0,2*"+ratio+"-1))"),
			_sub(kind+"量","round("+stock+"*"+loss+"*max(0,1-2*"+ratio+"))")],
			[P.condition(need,">","0")])
