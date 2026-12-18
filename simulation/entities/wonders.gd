extends RefCounted
const Traits = preload("../evolution/template_traits.gd")
## 巨型奇观。只持有自己的属性、位置与生灭，外部变化全部经请求交付。
const Base = preload("base.gd")
const Formula = Base.Formula
const FORMAT = "wonder-1"
const LIMIT = 128
const IMPACT = ["建筑损毁","灾害死亡","仓损千分比","农牧损失千分比","植被损失千分比"]
const DEPOSIT = "地块沉积"
const PORTS = ["邻区评分",DEPOSIT,"生成同类","消亡"]+IMPACT
const ENV = ["面积","山地","水域","降雨","实体数","人口"]
const SHAPES = ["旋涡","巨树","浮城","手绘","风暴"]
const STORM_COLOR = "ff2020"
var pack
var plans = {}
var year = 0
var serial
var living = {}
var audit = []
var inputs = []


static func blank():
	return {"format":FORMAT,"definitions":{},"seeds":{},"next":1}


static func body(title="新实体"):
	return {"name":title,"color":"ffca73","size":21,"shape":"旋涡","strokes":[],
		"属性":{},"特性":{},"规律":{}}


static func examples():
	var storm = body("源石风暴")
	storm.shape = "风暴"
	storm.color = STORM_COLOR
	storm.size = 32
	storm["属性"] = {"强度":{"初值":12,"上限":24}}
	storm["特性"] = {"漂移":true,"沉积":true,"衰减":true}
	storm["规律"] = {
		"越境":{"特性":"漂移","阶段":1,"目标":"邻区评分","公式":"100+B.降雨/10-B.山地*20-B.回头*50-B.水域*200"},
		"散落":{"特性":"沉积","阶段":2,"目标":DEPOSIT,"要素":"originium","存量":"源石数量","公式":"max(1,floor(A.强度/3))","条件":"1-A.水域"},
		"风息":{"特性":"衰减","阶段":3,"目标":"强度","公式":"-1"},
		"消散":{"特性":"衰减","阶段":4,"目标":"消亡","条件":"1-A.强度","公式":"1"}}
	var tree = body("世界树")
	tree["分组"] = "副层"
	tree.shape = "巨树"
	tree.color = "8bf2b3"
	tree["属性"] = {"树冠":{"初值":1,"上限":100}}
	tree["特性"] = {"萌发":true}
	tree["规律"] = {"汲水":{"特性":"萌发","目标":"树冠","公式":"1+floor(A.降雨/100)"}}
	var city = body("天空城")
	city["分组"] = "副层"
	city.shape = "浮城"
	city.color = "9bdcff"
	city["特性"] = {"巡航":true}
	city["规律"] = {"巡游":{"特性":"巡航","目标":"邻区评分","公式":"10+B.人口-B.回头*5","周期":2}}
	return {"originium_storm":storm,"world_tree":tree,"sky_city":city}


static func place(data,key,t):
	var id = "w"+str(int(data.next))
	data.next += 1
	data.seeds[id] = {"entity":key,"region":t,"values":{}}
	return id


static func grouped(definitions):
	var groups = {}
	for d in definitions.values(): groups[d.get("分组","主层")] = true
	return groups.size()>1


static func compile_body(d):
	if not d is Dictionary or d.size()!=8+int(d.has("扩散"))+int(d.has("取值"))+int(d.has("分组"))+int(d.has("归属"))+int(d.has("互斥")) or not d.get("name") is String or not d.name.strip_edges() or d.name.length()>24 or d.name.strip_escapes()!=d.name:
		return {"error":"请填写 1 至 24 字的名称并检查基底字段"}
	if not d.get("color") is String or d.color.length()!=6 or not d.color.is_valid_hex_number(false) or d.get("shape") not in SHAPES or not Base._integer(d.get("size"),10,48):
		return {"error":"外观需要六位色号、有效形状及 10 至 48 的半径"}
	if not d.get("strokes") is Array or d.strokes.size()>64: return {"error":"手绘最多 64 笔"}
	for line in d.strokes:
		if not line is Array or line.size()<2 or line.size()>256: return {"error":"每笔需 2 至 256 点"}
		for p in line:
			if not p is Array or p.size()!=2 or not Base._integer(p[0],-100,100) or not Base._integer(p[1],-100,100):
				return {"error":"手绘点越界"}
	if d.shape=="手绘" and not d.strokes: return {"error":"请先绘制图案"}
	for section in ["属性","特性","规律"]:
		if not d.get(section) is Dictionary or d[section].size()>48: return {"error":section+"最多 48 项"}
		for key in d[section]:
			if not Base.valid_name(key): return {"error":section+"名称无效"}
	var traits = Traits.compose("wonder",d)
	if not traits.ok: return traits
	var plan = {"composition":traits,"initial":{},"stages":{}}
	if d.has("分组") and d["分组"] not in ["主层","副层"]: return {"error":"地图分组无效"}
	if d.has("取值") and not Base.valid_name(d["取值"]): return {"error":"请填写有效的地块读数"}
	if d.has("扩散") and not d["属性"].has(d["扩散"]): return {"error":"请选择控制邻区影响的属性"}
	var fields = {"T.年":true,"A.年龄":true}
	if d.has("取值"): fields["A.地块读数"] = true
	for key in ENV: fields["A."+key] = true
	for key in d["属性"]:
		var a = d["属性"][key]
		if fields.has("A."+key) or key in ["near","回头"] or key in PORTS or not a is Dictionary or a.size()!=2 or not Base._integer(a.get("上限"),1,1000000000) or not Base._integer(a.get("初值"),0,a["上限"]):
			return {"error":key+" 名称保留或初值、上限无效"}
		fields["A."+key] = true
		plan.initial[key] = int(a["初值"])
	for key in d["特性"]:
		if not d["特性"][key] is bool: return {"error":key+" 需要开关"}
	var edges = fields.duplicate()
	if d.has("取值"): edges["B.地块读数"] = true
	for key in ENV+["回头"]: edges["B."+key] = true
	for key in ordered(d["规律"]):
		var rule = d["规律"][key]
		if not rule is Dictionary: return {"error":key+" 需要规律"}
		for f in rule:
			if f not in ["特性","目标","公式","条件","阶段","周期","启用","要素","存量"]: return {"error":key+" 未知字段"}
		var tag = rule.get("特性","")
		var target = rule.get("目标")
		if target==DEPOSIT:
			if not Base.valid_name(rule.get("要素")) or not Base.valid_name(rule.get("存量")):
				return {"error":key+" 请填写目标地块特性编号和存量属性"}
		elif rule.has("要素") or rule.has("存量"): return {"error":key+" 非沉积规律不能绑定存量"}
		var phase = rule.get("阶段",1)
		var period = rule.get("周期",1)
		if not tag is String or (tag and tag not in d["特性"]) or not rule.get("启用",true) is bool or not target is String or (target not in PORTS and target not in plan.initial):
			return {"error":key+" 目标或特性无效"}
		if not Base._integer(phase,1,6) or not Base._integer(period,1,9999): return {"error":key+" 阶段或周期无效"}
		var code = Formula.compile(rule.get("公式"),edges if target=="邻区评分" else fields)
		var test = Formula.compile(rule.get("条件","1"),fields)
		if not code or not test: return {"error":key+" 公式或条件有误"}
		if rule.get("启用",true) and traits.active.get(tag,true):
			plan.stages.get_or_add(int(phase),[]).append({"name":key,"target":target,"code":code,"test":test,"period":int(period)})
	return plan


static func problem(data,regions=null):
	if not data is Dictionary or not data.get("format") is String or data.format!=FORMAT or data.size()!=4 or not data.get("definitions") is Dictionary or not data.get("seeds") is Dictionary or not Base._integer(data.get("next"),1,999999999):
		return "实体作品版本或字段无效"
	if data.definitions.size()>32 or data.seeds.size()>LIMIT: return "最多 32 种基底、128 个实例"
	for key in data.definitions:
		if not Base.valid_name(key): return "基底编号无效"
		var result = compile_body(data.definitions[key])
		if result.has("error"): return key+" · "+result.error
	for id in data.seeds:
		var s = data.seeds[id]
		if not id is String or id.length()>10 or not id.begins_with("w") or id!="w"+str(id.substr(1).to_int()) or not Base._integer(id.substr(1).to_int(),1,data.next-1):
			return "实例编号无效"
		if not s is Dictionary or s.size()!=3 or not s.get("entity") is String or not data.definitions.has(s.entity) or not s.get("region") is String or not s.region or not s.get("values") is Dictionary:
			return id+" 实例无效"
		if regions!=null and not regions.has(s.region): return id+" 起点已不在地图内，请重新放置"
		var attrs = data.definitions[s.entity]["属性"]
		for key in s.values:
			if key not in attrs or not Base._integer(s.values[key],0,attrs[key]["上限"]): return id+" 属性初值无效"
	return ""


static func ordered(rows):
	var keys = rows.keys()
	keys.sort()
	return keys


func _init(data):
	pack = data.duplicate(true)
	serial = int(pack.next)
	for key in pack.definitions: plans[key] = compile_body(pack.definitions[key])
	for id in ordered(pack.seeds):
		var s = pack.seeds[id]
		_add(id,s.entity,s.region,s.values)
		audit.append({"id":id,"entity":s.entity,"region":s.region,"rule":"初始放置","target":"诞生","amount":1,"actual":1})


func _add(id,key,t,values):
	var attrs = plans[key].initial.duplicate()
	for attr in values: attrs[attr] = int(values[attr])
	living[id] = {"entity":key,"region":t,"from":"","age":0,"values":attrs}


func snapshot():
	return {"year":year,"instances":living.duplicate(true),"audit":audit.duplicate(true)}


func _facts(site,entity):
	var facts = site.duplicate()
	var attribute = pack.definitions[entity].get("取值","")
	if attribute:
		facts["地块读数"] = site.get("_readings",{}).get(attribute,site.get("地块读数",0))
	return facts


func advance(board):
	year += 1
	audit = []
	inputs = []
	for s in living.values(): s.age += 1
	for phase in range(1,7):
		var counts = {}
		for s in living.values(): counts[s.region] = counts.get(s.region,0)+1
		var batch = []
		for id in ordered(living):
			var s = living[id]
			if s.age==0: continue
			var a = _facts(board[s.region],s.entity)
			a.merge(s.values)
			a["年龄"] = s.age
			a["实体数"] = counts.get(s.region,0)
			var scope = {"A":a,"T":{"年":year}}
			for law in plans[s.entity].stages.get(phase,[]):
				if s.age%law.period: continue
				if law.target in IMPACT and s.values.get(pack.definitions[s.entity].get("扩散",""),0)>0:
					# 以本阶段所在区为中心，邻地独立读取当地人口，不能沿新命中地区继续扩散。
					var neighbors = board[s.region].near.duplicate()
					neighbors.sort()
					for t in neighbors:
						var local = _facts(board[t],s.entity).merged(s.values)
						local["年龄"] = s.age
						local["实体数"] = counts.get(t,0)
						var context = {"A":local,"T":scope.T}
						var check = Formula.calc(law.test,context)
						if not is_finite(check) or check<=0: continue
						var amount = Formula.calc(law.code,context)
						if not is_finite(amount): continue
						batch.append({"id":id,"entity":s.entity,"region":t,"phase":phase,"rule":law.name,
							"target":law.target,"amount":roundi(clampf(amount,-1e9,1e9)),"actual":0,"center":s.region})
				var test = Formula.calc(law.test,scope)
				if is_finite(test) and test<=0: continue
				var row = {"id":id,"entity":s.entity,"region":s.region,"phase":phase,"rule":law.name,"target":law.target,"amount":0,"actual":0}
				if not is_finite(test): row.reason = "条件未定义"
				elif law.target=="邻区评分":
					var invalid = false
					var near = board[s.region].near.duplicate()
					near.sort()
					for t in near:
						var b = _facts(board[t],s.entity)
						b["回头"] = int(t==s.from)
						b["实体数"] = counts.get(t,0)
						scope.B = b
						var score = Formula.calc(law.code,scope)
						if not is_finite(score):
							invalid = true
							continue
						if score>row.amount:
							row.amount = score
							row.to = t
					if not row.has("to"): row.reason = "邻区评分未定义" if invalid else "无正分邻区"
				else:
					var value = Formula.calc(law.code,scope)
					if not is_finite(value): row.reason = "公式未定义"
					else: row.amount = roundi(clampf(value,-1e9,1e9))
				batch.append(row)
		_commit(batch)


# 收集完全部请求再执行。按稳定编号、规律名分配各自的期初存量与空位，新增量下阶段可用。
func _commit(batch):
	var budgets = {}
	var moves = {}
	var dead = {}
	for r in batch:
		audit.append(r)
		if r.has("reason"): continue
		var s = living[r.id]
		if r.target in s.values:
			var old = s.values[r.target]
			var cap = int(pack.definitions[s.entity]["属性"][r.target]["上限"])
			var pool = budgets.get_or_add(r.id,{}).get_or_add(r.target,[old,cap-old])
			var side = int(r.amount>0)
			r.actual = clampi(r.amount,-pool[0],pool[1])
			pool[side] -= absi(r.actual)
			s.values[r.target] += r.actual
			if r.actual!=r.amount: r.reason = "阶段初库存或容量不足"
		elif r.amount>0:
			if r.target==DEPOSIT:
				var output = pack.definitions[s.entity]["规律"][r.rule]
				r.field = output["存量"]
				r.feature = output["要素"]
				inputs.append({"region":r.region,"feature":output["要素"],"field":output["存量"],"amount":r.amount,"source":r.id})
				r.reason = "等待地块回执"
				continue
			match r.target:
				"邻区评分":
					if not moves.has(r.id) or r.amount>moves[r.id].amount: moves[r.id] = r
					r.reason = "同阶段仅执行最高分迁移"
				"生成同类":
					r.actual = spawn(s.entity,r.region,r.amount,r.id)
					if r.actual<r.amount: r.reason = "实例已满"
				"消亡":
					if dead.has(r.id): r.reason = "同阶段重复消亡"
					else:
						dead[r.id] = true
						r.actual = 1
				_:
					if r.target in IMPACT: r.reason = "等待地块回执"
	for id in moves:
		var r = moves[id]
		living[id].from = r.region
		living[id].region = r.to
		r.actual = 1
		r.erase("reason")
	for id in dead: living.erase(id)


func spawn(key,t,n,source):
	var count = mini(n,LIMIT-living.size()) if key in plans else 0
	for i in count:
		var id = "w"+str(serial)
		serial += 1
		_add(id,key,t,{})
		audit.append({"id":id,"entity":key,"region":t,"rule":source,"target":"诞生","amount":1,"actual":1})
	return count
