extends RefCounted
## 种族和国家的规则定义。只编译可读属性和数值请求，不取得人口、领土或环境的写权限。
const Live = preload("live.gd")
const Design = preload("foundation_design.gd")
const R = Live.Rules
const Stocks = preload("../tiles/laws/world.gd")
const LEGACY = "civil-laws-1"
const FORMAT = "civil-laws-2"
const KINDS = {"种族":"species","国家":"country"}
const PHASES = {"决策":"国家","选址":"国家","供养":"种族","生死":"种族","迁居":"种族","存续":"国家"}
const COUNTRY = ["人口","领地","粮食","科技","统治","文化","点数","行动力","农业目标","工业目标","研究目标","要求主体","主体人数","最大他族"]
const SPECIES = ["人口","总人数","族数","地力","旱损","涝损","深海适居","气温","湿度","可用氧","水压"]
const VITAL = ["余位","容量","增长潜力","增长倍率","环境死亡","环境生育","饥饿风险","营养生育","缺粮","需粮","配对"]
const EXTRA_FIELDS = {"决策":["住房","矿石","研究进度","人口上限","上年缺粮"],"供养":["原口粮率"],
	"选址":["探索中","扩张中","撤守中","平原","森林","山地","水域","沿海","本地人口","当地存粮","地力","本国邻区","他国邻区","同类地形数","距都步数","海域压力"],
	"生死":["缺粮率","需粮率","营养损伤","连饥年数","男性","女性"],
	"迁居":["余位","容量","缺粮率","预警","需粮率","余粮"],"存续":["住房","矿石","研究进度","人口上限","上年缺粮"]}
const EXTRA_OUTPUTS = {"决策":["优先住房","优先科技","优先统治","优先文化","优先探索","优先扩张","拒绝入境","拒绝出境"],"选址":["加分","减分","排除"],
	"生死":["优先生育","男性千分比"],"迁居":["迁出","优先迁出","偏同族","偏宜居","偏余位","偏境内"]}
const OUTPUTS = {"决策":["农业","工业","研究","投科技","投统治","投文化","投住房","探索","扩张","撤守","偏平原","偏山地","偏森林","偏水域"],
	"供养":["口粮率"],"生死":["出生","死亡","饥亡"],"存续":["解体"]}
const LIMIT = 1.0e9
const MODES = ["存量","守恒量","指数"]


static func blank():
	return {"format":FORMAT,"name":"空白法则","属性":{"国家":{},"种族":{}},"特性":{},"关系":[],"规则群":{},"规律":{}}


static func _rule(phase,group,field,amount,when="1",stage=1):
	return {"环节":phase,"群":group,"目标":field,"公式":amount,"条件":when,"阶段":stage}


static func standard():
	var p = blank()
	p.name = "定居与发展"
	p["规则群"] = {"生存":true,"繁殖":true,"迁居":true,"政务":true,"疆域":true,"国体":true}
	var rows = p["规律"]
	rows["居民口粮"] = _rule("供养","生存","口粮率","A.原口粮率")
	rows["自然损耗"] = _rule("生死","生存","死亡","A.人口 * (10 + A.环境死亡) / 1000")
	rows["饥荒损耗"] = _rule("生死","生存","饥亡","A.人口 * A.饥饿风险 / 1000")
	rows["深水生存"] = _rule("生死","生存","死亡","A.人口","1 - A.深海适居")
	rows["当地繁衍"] = _rule("生死","繁殖","出生","A.增长潜力 * A.增长倍率 * 32 * A.余位 / (10000 * max(1,A.容量)) * A.环境生育 / 100 * A.营养生育 / 1000000")
	rows["新生构成"] = _rule("生死","繁殖","男性千分比","500")
	rows["避荒"] = _rule("迁居","迁居","迁出","A.人口 * max(A.缺粮率,A.预警) / 1000","A.需粮率")
	rows["投亲"] = _rule("迁居","迁居","偏同族","20")
	rows["择居"] = _rule("迁居","迁居","偏宜居","1")
	rows["拥挤让位"] = _rule("迁居","迁居","偏余位","0.1")
	for field in ["农业","工业","研究"]:
		rows[field+"分工"] = _rule("决策","政务",field,"A."+field+"目标")
	rows["优先保粮"] = _rule("决策","政务","农业","100","A.人口 - A.粮食")
	rows["改善住地"] = _rule("决策","政务","投住房","min(1,A.点数)")
	rows["先安居"] = _rule("决策","政务","优先住房","1")
	rows["先考察"] = _rule("决策","疆域","优先探索","1")
	rows["发展科技"] = _rule("决策","政务","投科技","max(0,A.点数-1)")
	rows["考察邻地"] = _rule("决策","疆域","探索","A.行动力","A.粮食-A.人口")
	rows["开拓领地"] = _rule("决策","疆域","扩张","A.行动力","A.粮食-A.人口")
	rows["优先平原"] = _rule("选址","疆域","加分","A.平原","1-A.撤守中")
	rows["边地压力"] = _rule("选址","疆域","加分","A.距都步数+2*A.他国邻区+A.海域压力","A.撤守中")
	rows["相邻支援"] = _rule("选址","疆域","减分","A.本国邻区","A.撤守中")
	rows["保留粮矿"] = _rule("选址","疆域","减分","10000","A.撤守中*(A.平原+A.山地)*(2-A.同类地形数)")
	rows["无人立国"] = _rule("存续","国体","解体","1","1-A.人口")
	rows["主体族失位"] = _rule("存续","国体","解体","1","A.要求主体 * (A.最大他族 + 1 - A.主体人数)")
	return p


static func example():
	var p = standard()
	p.name = "汲能与信仰"
	p["属性"]["种族"] = {"魔力":10}
	p["属性"]["国家"] = {"信仰":3}
	p["特性"]["汲能"] = {"类别":"种族","对象":["*"]}
	p["规则群"]["魔力代谢"] = true
	var rows = p["规律"]
	rows["汲取"] = _rule("供养","魔力代谢","魔力","min(1,A.地力/100)")
	rows["维生"] = _rule("供养","魔力代谢","魔力","-2","1",2)
	rows["代替口粮"] = _rule("供养","魔力代谢","口粮率","-A.原口粮率","A.魔力",3)
	rows["魔力枯竭"] = _rule("生死","魔力代谢","死亡","A.人口","1+floor(-A.魔力)")
	for id in ["汲取","维生","代替口粮","魔力枯竭"]: rows[id]["特性"] = "汲能"
	rows["信仰消退"] = _rule("存续","国体","信仰","-1")
	rows["信仰耗尽"] = _rule("存续","国体","解体","1","1+floor(-A.信仰)",2)
	return p


static func trade(ids):
	var p = standard()
	p.name = "晶石互助"
	p["属性"]["国家"] = {"晶石":10,"工艺":0,"累计赠出":0}
	p["属性"]["种族"] = {"技艺":0}
	p["类型"] = {"国家":{"累计赠出":"存量"}}
	p["初值"] = {"国家":{"晶石":{ids[1]:4}}}
	p["关系"] = [["互助","国家",ids[0],ids[1]]]
	p["规则群"]["互助"] = true
	var laws = p["规律"]
	laws["援建"] = _rule("决策","互助","晶石","8").merged({"操作":"转移","关系":"互助","记录":"累计赠出"})
	laws["琢磨"] = _rule("决策","互助","工艺","8").merged({"操作":"转化","来源":"晶石","倍率":2})
	laws["学习"] = _rule("供养","互助","技艺","A.所属国_工艺/10")
	laws["开采"] = _rule("存续","互助","晶石","A.居民均值_技艺")
	return p


static func cycle(ids):
	var p = blank()
	p.name = "工坊与新邦"
	p["待建国家"] = [ids[1]]
	p["对象"] = {"工坊":false}
	p["属性"]["国家"] = {"工艺":0}
	p["特性"]["匠会"] = {"类别":"国家","对象":[]}
	p["规则群"] = {"兴衰":true}
	var treaty = ["互助","国家",ids[0],ids[1]]
	var guild = ["匠会","服务国家","工坊",ids[0]]
	p["关系"] = [treaty+[false],guild+[false]]
	p["组合动作"] = {
		"筹建":{"环节":"存续","步骤":[
			{"操作":"产生","目标":["国家",ids[1]],"公式":"1"},
			{"操作":"产生","目标":["对象","工坊"],"公式":"1"},
			{"操作":"建立","目标":treaty,"公式":"1"},
			{"操作":"建立","目标":guild,"公式":"1"},
			{"目标":"工艺","公式":"1"}]},
		"撤离":{"环节":"存续","步骤":[
			{"操作":"断开","目标":treaty,"公式":"1"},
			{"操作":"消亡","目标":["对象","工坊"],"公式":"1"},
			{"操作":"消亡","目标":["国家",ids[1]],"公式":"1"}]}}
	var caller = {"环节":"存续","群":"兴衰","发起者":ids[0]}
	p["规律"]["元年建邦"] = caller.merged({"动作":"筹建","条件":"2-T.年份"})
	p["规律"]["匠会授艺"] = _rule("决策","兴衰","工艺","2").merged({"特性":"匠会"})
	p["规律"]["互助交流"] = _rule("决策","兴衰","工艺","1+B.工艺").merged({"关系":"互助"})
	p["规律"]["三年解约"] = caller.merged({"动作":"撤离","条件":"T.年份-2","周期":3})
	return p


static func _fail(issue):
	return {"ok":false,"error":issue}


static func _id(value):
	return R._id(value) and not value.contains("\n") and not value.contains("\r")


static func _number(value):
	return (value is int or value is float) and is_finite(value) and value>=0 and value<=LIMIT


static func fields(pack,phase):
	var kind = PHASES[phase]
	var extra = []
	if pack.format==FORMAT:
		extra.append_array(EXTRA_FIELDS[phase])
		if kind=="国家":
			for key in pack["属性"]["种族"]: extra.append("居民均值_"+key)
		else:
			for key in pack["属性"]["国家"]: extra.append("所属国_"+key)
	return (COUNTRY if kind=="国家" else SPECIES+(VITAL if phase=="生死" else [])) + extra + pack["属性"][kind].keys()


static func outputs(pack,phase):
	return OUTPUTS.get(phase,[]) + (EXTRA_OUTPUTS.get(phase,[]) if pack.format==FORMAT else [])


static func prepare(pack,hosts,traits={},signed_outputs=[],additional_fields=[]):
	if not R._shape(pack,["format","name","属性","特性","关系","规则群","规律"],["类型","初值","组合动作","对象","待建国家"]) or pack.format not in [FORMAT,LEGACY] or not _id(pack.name):
		return _fail("无法识别种族与国家法则或名称")
	if pack.format==LEGACY and ["类型","初值","组合动作","对象","待建国家"].any(func(k):return pack.has(k)): return _fail("旧版法则不含新版定义")
	if JSON.stringify(pack).to_utf8_buffer().size()>Live.PackIO.MAX_BYTES: return _fail("法则包超过 512 KiB")
	if not R._shape(pack["属性"],KINDS.keys()) or not pack["关系"] is Array or pack["关系"].size()>2048:
		return _fail("请检查两类属性与有向关系")
	if pack.format==LEGACY and pack["关系"].any(func(edge):return not edge is Array or edge.size()!=4 or not KINDS.has(edge[1])):
		return _fail("旧版只支持开局建立的种族或国家关系")
	for key in ["特性","规则群","规律"]:
		if not pack[key] is Dictionary or pack[key].size()>256: return _fail(key+" 应为字典，最多 256 项")
		for id in pack[key]:
			if not _id(id): return _fail(key+" 名称无效")
	for enabled in pack["规则群"].values():
		if not enabled is bool: return _fail("规则群需要布尔开关")
	var pattern = RegEx.create_from_string("^"+R.Formula.IDENT+"$")
	var presets = {"国家":{},"种族":{}}
	for option in ["类型","初值"]:
		if not R._shape(pack.get(option,{}),[],KINDS.keys()): return _fail(option+" 类别无效")
	for kind in KINDS:
		var attrs = pack["属性"][kind]
		if not attrs is Dictionary or attrs.size()>64: return _fail(kind+"最多 64 个自定义属性")
		var modes = pack.get("类型",{}).get(kind,{})
		var overrides = pack.get("初值",{}).get(kind,{})
		if not R._shape(modes,[],attrs.keys()) or not R._shape(overrides,[],attrs.keys()): return _fail(kind+" 的类型或初值指向了未知属性")
		for field in attrs:
			var mode = modes.get(field,"存量")
			if not _id(field) or not pattern.search(field) or mode not in MODES or not _initial_number(attrs[field],mode) or field in COUNTRY+SPECIES+VITAL:
				return _fail("属性重名或初值无效 · "+str(field))
			var selected = overrides.get(field,{})
			if not selected is Dictionary: return _fail("对象初值应按编号填写 · "+field)
			for id in selected:
				if not hosts.get(KINDS[kind],{}).has(id) or not _initial_number(selected[id],mode):
					return _fail("对象不存在或初值无效 · "+str(id)+" / "+field)
				presets[kind].get_or_add(id,attrs.duplicate())[field] = selected[id]
			if pack.format==FORMAT and (field.begins_with("居民均值_") or field.begins_with("所属国_")):
				return _fail("属性占用跨模块读数名称 · "+field)
			for phase in PHASES:
				if field in outputs(pack,phase) or (pack.format==FORMAT and field in EXTRA_FIELDS[phase]):
					return _fail("属性占用系统字段 · "+field)
	var bindings = traits.duplicate(true)
	if not bindings and (pack["特性"] or pack["关系"] or pack.get("对象")): bindings = {"format":R.FORMAT,"groups":{},"traits":{},"bindings":[]}
	if bindings and not Live.compile_for(hosts,bindings).ok: return _fail("请先检查演化特性包")
	for id in pack["特性"]:
		var item = pack["特性"][id]
		if not R._shape(item,["类别","对象"]) or not KINDS.has(item["类别"]) or not item["对象"] is Array or bindings.traits.has(id):
			return _fail("特性定义无效或同名 · "+id)
		var kind = KINDS[item["类别"]]
		bindings.groups.get_or_add("基底特性",true)
		bindings.traits[id] = {"kind":kind,"group":"基底特性","marker":true,"rules":{}}
		var keys = hosts[kind].keys() if item["对象"]==["*"] else item["对象"]
		for key in keys:
			if not key is String or not hosts[kind].has(key): return _fail("特性对象不存在 · "+str(key))
			bindings.bindings.append({"trait_id":id,"kind":kind,"id":key})
	var design = Design.graph(pack,hosts,bindings)
	if not design.ok: return design
	var extra = {}
	if bindings:
		extra = Design.effective(hosts,bindings,design.start,1)
		if not extra.ok: return extra
		extra.definitions = bindings
		extra.initial_links = design.start.links
		extra.initial_objects = design.start.objects
		extra.declared = design.declared
		extra.peers = peers(design.start.links)
	var stages = {}
	for phase in PHASES: stages[phase] = {}
	var expanded = Design.expand(pack,PHASES)
	if not expanded.ok: return expanded
	var structural = not design.waiting.is_empty() or not design.objects.is_empty()
	for entry in expanded.rows:
		var id = entry.id
		var row = entry.row
		var unused = entry.get("unused",false)
		var optional = ["阶段","条件","特性","关系","周期"]
		if pack.format==FORMAT: optional.append_array(["操作","来源","倍率","记录","发起者","未连接"])
		if not R._shape(row,["环节","群","目标","公式"],optional) or not PHASES.has(row["环节"]) or (not unused and not pack["规则群"].has(row["群"])):
			return _fail("请检查环节、规则群和规律字段 · "+id)
		var phase = row["环节"]
		var kind = PHASES[phase]
		var level = row.get("阶段",1)
		var every = row.get("周期",1)
		if not R.in_integer_range(level,1,32) or not R.in_integer_range(every,1,999): return _fail("阶段或周期无效 · "+id)
		if pack.format==LEGACY and not OUTPUTS.has(phase): return _fail("旧版法则没有此环节")
		var attrs = pack["属性"][kind]
		if phase=="选址" and (attrs.has(row["目标"]) or row.get("关系","")): return _fail("选址只对候选地区评分 · "+id)
		var op = row.get("操作","增减")
		var change = op in Design.OPS
		if change:
			var issue = Design.target_problem(op,row["目标"],phase,row.get("关系",""),hosts,design)
			if issue: return _fail(issue+" · "+id)
			structural = true
		elif not row["目标"] in outputs(pack,phase)+attrs.keys()+signed_outputs: return _fail("目标不可写 · "+id)
		var initiator = row.get("发起者","")
		if not initiator is String or (initiator and not hosts.get(KINDS[kind],{}).has(initiator)): return _fail("发起者未参演 · "+id)
		if not row.get("未连接",false) is bool or (row.get("未连接",false) and (not row.get("关系") or op=="转移")):
			return _fail("未连接匹配需要指定关系，且不能转移 · "+id)
		var source = row.get("来源",row["目标"])
		var record = row.get("记录","")
		var ratio = row.get("倍率",1)
		var modes = pack.get("类型",{}).get(kind,{})
		if (not change and op not in ["增减","转移","转化"]) or not record is String: return _fail("操作或记录字段无效 · "+id)
		if (change or op=="增减") and row.has("记录"): return _fail("实耗记录只用于转移或转化 · "+id)
		if op!="转化" and (row.has("来源") or row.has("倍率")): return _fail("只有转化可指定来源和倍率 · "+id)
		if op=="转化" and (source==row["目标"] or not attrs.has(source) or not _number(ratio) or ratio<=0 or ratio>10000):
			return _fail("转化须指定不同的存量和有效倍率 · "+id)
		if op=="转移" and not row.get("关系",""): return _fail("转移需要有向关系 · "+id)
		if op in ["转移","转化"] and not attrs.has(row["目标"]): return _fail("转移或转化只能写入自定义属性 · "+id)
		if record and (not attrs.has(record) or record in [source,row["目标"]]): return _fail("实耗需记录到另一属性 · "+id)
		if record and modes.get(record,"存量")!="存量": return _fail("实耗只能记入存量 · "+id)
		for field in ([] if change else [source,row["目标"]]):
			var mode = modes.get(field,"存量")
			if mode=="指数" and op!="增减": return _fail("指数只允许增减 · "+id)
			if mode=="守恒量" and op!="转移": return _fail("守恒量只允许沿关系转移 · "+id)
		var tag = row.get("特性","")
		if not tag is String or (tag and bindings.get("traits",{}).get(tag,{}).get("kind")!=KINDS[kind]):
			return _fail("特性不存在或类型不符 · "+id)
		var via = row.get("关系","")
		if not via is String or (via and not pack["关系"].any(func(e):return e[0]==via and e[1]==kind)):
			return _fail("缺少有向关系 · "+id)
		var refs = R.Calendar.REFS.duplicate()
		for key in fields(pack,phase)+additional_fields:
			refs.append("A."+key)
			if via: refs.append("B."+key)
		var gate = R.Formula.compile(row.get("条件","1"),refs)
		var amount = R.Formula.compile(row["公式"],refs)
		for code in [gate,amount]:
			if not code or (not code.any(func(v):return v is Array) and not is_finite(R.Formula.calc(code,{}))):
				return _fail("公式无效或引用未开放字段 · "+id)
		if not unused and pack["规则群"][row["群"]]:
			stages[phase].get_or_add(int(level),[]).append({"id":id,"via":via,"tag":tag,"period":int(every),
				"actor":initiator,"unlinked":row.get("未连接",false),"action":entry.get("action",""),"step":entry.get("step",0),
				"gate":gate,"amount":amount,"target":row["目标"],"op":op,"source":source,"ratio":ratio,"record":record})
	return {"ok":true,"legacy":pack.format==LEGACY,"stages":stages,"defaults":pack["属性"].duplicate(true),
		"design":design,"structural":structural,"candidates":peers(design.declared),
		"modes":pack.get("类型",{}).duplicate(true),"presets":presets,"extra":extra,"signed_outputs":signed_outputs}


static func _initial_number(value,mode):
	return _number(value) or (mode=="指数" and (value is float or value is int) and _number(-value))


static func defaults_for(plan,kind,id):
	return plan.presets[kind].get(id,plan.defaults[kind])


static func peers(links):
	var result = {}
	for edge in links:
		if edge[1][0]=="site": continue
		result.get_or_add([edge[0],edge[1]],[]).append(edge[2][1])
	for ids in result.values(): ids.sort()
	return result


static func _holds(extra,kind,id,tag,year):
	for span in extra.get("held",{}).get([KINDS[kind],id,tag],[]):
		if year>=span[0] and year<=span[1]: return true
	return false


# 即使一行写了自己的属性，同阶段其他参与者读到的仍是旧值。共同阶段完成后才更新。
static func evaluate(plan,phase,year,actors,values,extra):
	var kind = PHASES[phase]
	var local = {}
	var outputs = {}
	var events = []
	var levels = plan.stages[phase].keys()
	levels.sort()
	var ids = actors.keys()
	ids.sort()
	var date = R.Calendar.date(year,"年")
	for id in ids:
		local[id] = values.get(id,defaults_for(plan,kind,id)).duplicate()
		outputs[id] = {}
	for level in levels:
		var delta = {}
		var requests = []
		var demand = {}
		for id in ids:
			var self_row = actors[id].merged(local[id])
			for rule in plan.stages[phase][level]:
				if rule.actor and rule.actor!=id: continue
				if year % rule.period or (rule.tag and not _holds(extra,kind,id,rule.tag,year)): continue
				var targets = extra.get("peers",{}).get([rule.via,[KINDS[kind],id]],[]) if rule.via else [id]
				if rule.unlinked:
					var active = targets
					targets = plan.candidates.get([rule.via,[KINDS[kind],id]],[]).filter(func(other):return other not in active)
				for peer in targets:
					if not actors.has(peer): continue
					var scope = {"A":self_row,"B":actors[peer].merged(local[peer]) if rule.via else {},"T":date}
					var gate = R._value(rule.gate,scope)
					if not is_finite(gate): return _fail("条件计算失败 · "+rule.id)
					if gate<=0: continue
					var n = R._value(rule.amount,scope)
					if not is_finite(n) or absf(n)>LIMIT: return _fail("作用量无效 · "+rule.id)
					if n==0 and (plan.legacy or rule.op in Design.OPS or rule.target!="男性千分比"): continue
					var key = [id,rule.target]
					events.append({"stage":level,"actor":id,"peer":peer if rule.via else "","rule":rule.id,
						"target":rule.target,"amount":n})
					if rule.action: events.back().merge({"action":rule.action,"step":rule.step})
					if rule.op in Design.OPS:
						if n<0: return _fail("结构作用量不能为负 · "+rule.id)
						events.back().merge({"op":rule.op,"ref":Design.ref_for(rule,KINDS[kind],id,peer)})
						continue
					if plan.legacy or not local[id].has(rule.target):
						delta[key] = delta.get(key,0.0)+n
						continue
					if rule.op!="增减" and n<0: return _fail("转移或转化的申请量不能为负 · "+rule.id)
					var debit = rule.op!="增减" or n<0
					var event = events.back()
					event.merge({"op":rule.op,"from":id if debit else "","src":rule.source,
						"to":peer if rule.op=="转移" else (id if n>0 else ""),"dst":rule.target,
						"requested":absf(n),"ratio":rule.ratio})
					if rule.record: event.record = rule.record
					if debit and plan.modes.get(kind,{}).get(rule.source)!="指数":
						var bucket = demand.get_or_add(id,{})
						bucket[rule.source] = bucket.get(rule.source,0.0)+absf(n)
					requests.append(event)
		if requests:
			var issue = Stocks.settle_stock(local,requests,demand,plan.modes.get(kind,{}))
			if issue: return _fail(issue)
			for event in requests:
				if (event.to and absf(local[event.to][event.dst])>LIMIT) or (event.from and absf(local[event.from][event.src])>LIMIT):
					return _fail("属性超限 · "+event.rule)
				if event.has("record") and local[event.from][event.record]>LIMIT: return _fail("实耗记录超限 · "+event.rule)
		for key in delta:
			var dest = local[key[0]] if local[key[0]].has(key[1]) else outputs[key[0]]
			var minimum = -LIMIT if key[1] in plan.signed_outputs else 0.0
			dest[key[1]] = clampf(dest.get(key[1],0.0)+delta[key],minimum,LIMIT)
	return {"ok":true,"values":local,"out":outputs,"events":events}
