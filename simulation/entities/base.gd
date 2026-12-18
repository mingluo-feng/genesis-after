extends RefCounted
const Traits = preload("../evolution/template_traits.gd")
## 定义不含国家编号、居民、坐标和当前值。同一份基底可由不同投放者分别实例化。
const Formula = preload("../tiles/laws/formula.gd")
const FORMAT = "entity-base-1"
const STAGES = ["迁移","经过","转化后","接触","积累","发生"]
const REALM = ["内界生长","内界放牧","内界新生","内界粮产","内界研究","内界兽群繁殖","内界需粮","内界著述","内界科技等级","内界文化等级","聚落数量","聚落科技","聚落文化"]
const REALM_INPUTS = ["内界人口","内界植被","内界兽群","内界粮食","内界科技","内界文化","放牧实耗","本年收纳","本年研究","研究积累","著述积累","聚落人口","聚落研究","聚落族数","聚落年数","统治","科技","文化"]
const PORTS = {"邻区评分":1,"沿途损毁":2,"邻区沉积":2,"到期转化":3,"收纳转化者":3,"接触延迟":4,"接触人数":4,"孕育消耗":6,
	"占地千分比":5,"生物转化千分比":5,"风送粉尘":5,"雨洗粉尘":5,"河运沉尘":5,
	"内界生长":5,"内界放牧":5,"内界新生":5,"内界粮产":5,"内界研究":5,"内界兽群繁殖":5,"内界需粮":5,"内界著述":5,"内界科技等级":5,
	"内界文化等级":5,"聚落数量":5,"聚落科技":5,"聚落文化":5,"生态沉积":5}
const STOCKS = ["遗留物数量","孕育能量"]
const RESERVED_FIELDS = STOCKS + ["面积","风力","覆盖千分比","活动强度","经过强度","可转化人数","转化人数","待转化日",
	"单位面积","每日沉积","每人留下","延迟天数","门槛千分比","满密度日积累","单次消耗"]
# 旧基底可能已自定义同名属性。逐日求值先填这些属性，再补充新增的只读数据。
const FIELDS = RESERVED_FIELDS + ["粉尘量","水中沉尘","年降雨","潜伏人数","转化动物","转化植物"] + REALM_INPUTS
const EDGE = ["顺风","山地","水域","扰动","风力","面积","遗留物数量","覆盖千分比"]
const LIMIT = 1000000000000


static func blank():
	return {"format":FORMAT,"属性":{},"特性":{},"规律":{}}


# 旧包按原有部件投影到相同的执行器。所有参数引用本局副本，包含当年的国家修正。
static func standard(pack,body):
	var data = blank()
	var laws = data["规律"]
	if body.get("motion") == "wind":
		laws["逐风"] = {"特性":"迁移","目标":"邻区评分","公式":"B.顺风*(0.5+A.风力/100)-B.山地*0.6+B.水域*0.2+B.扰动"}
	if body.get("destroy"):
		laws["经过时损毁"] = {"特性":"破坏","目标":"沿途损毁","公式":"A.经过强度"}
	if body and pack.has("deposit"):
		laws["经过时沉积"] = {"特性":"沉积","阶段":2.0,"目标":"遗留物数量","公式":"A.经过强度*A.每日沉积"}
	if pack.has("contact"):
		laws["接触计时"] = {"特性":"接触","目标":"接触延迟","公式":"A.延迟天数"}
		laws["到期结算"] = {"特性":"转化","目标":"到期转化","公式":"A.可转化人数"}
		laws["转化后留下"] = {"特性":"转化","阶段":3.0,"目标":"遗留物数量","公式":"A.转化人数*A.每人留下"}
		if pack.has("archive"):
			laws["保留来源"] = {"特性":"收纳","目标":"收纳转化者","公式":"A.转化人数"}
	if pack.has("birth"):
		var enough = "A.覆盖千分比-A.门槛千分比+1"
		laws["覆盖积能"] = {"特性":"孕育","阶段":5.0,"条件":enough,"目标":"孕育能量","公式":"A.覆盖千分比*A.满密度日积累"}
		laws["扣能产生"] = {"特性":"孕育","条件":enough,"目标":"孕育消耗","公式":"A.单次消耗"}
	for r in laws.values(): data["特性"][r["特性"]] = true
	return data


static func _fail(message):
	return {"ok":false,"error":"实体基底 · "+message}


static func _integer(n,lo,hi):
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and is_finite(n) and n>=lo and n<=hi and floor(n)==n


static func valid_name(key):
	return key is String and key.length()<=24 and RegEx.create_from_string("^"+Formula.IDENT+"\\z").search(key)!=null


# 复用单项时连同公式引用的存量和特性复制，遇到不同的同名定义不覆盖。
static func reuse(draft,source,section,key):
	var copy = draft.duplicate(true)
	var added = Traits.merge_into(copy,source,section,key,func(a,b):
		return JSON.parse_string(JSON.stringify(a))==JSON.parse_string(JSON.stringify(b)))
	if not added.ok: return added
	var result = compile_pack(copy)
	if not result.ok: return result
	return {"ok":true,"data":copy}


static func compile_pack(data):
	if not data is Dictionary or not data.get("format") is String or data.format!=FORMAT or data.size()!=4+int(data.has("归属"))+int(data.has("互斥")):
		return _fail("版本或字段错误")
	for section in ["属性","特性","规律"]:
		var rows = data.get(section)
		if not rows is Dictionary or rows.size()>64: return _fail(section+" 应为至多 64 项的字典")
		for key in rows:
			if not valid_name(key):
				return _fail(section+"名称限 24 字，使用中文、字母、数字和下划线，不能以数字开头")
	for key in data["特性"]:
		if not data["特性"][key] is bool: return _fail(key+" 需要特性开关")
	var traits = Traits.compose("entity",data)
	if not traits.ok: return traits
	var plan = {"ok":true,"composition":traits,"initial":{},"stages":{},"ports":{}}
	var fields = {"T.日":true}
	for name in FIELDS: fields["A."+name] = true
	for key in data["属性"]:
		var a = data["属性"][key]
		if key in RESERVED_FIELDS or key in PORTS: return _fail(key+" 是保留名称")
		if not a is Dictionary or a.size()!=2 or not _integer(a.get("初值"),0,LIMIT) or not _integer(a.get("上限"),1,LIMIT) or a["初值"]>a["上限"]:
			return _fail(key+" 需要非负整数初值和正整数上限，初值不能超过上限")
		plan.initial[key] = int(a["初值"])
		fields["A."+key] = true
	var edges = fields.duplicate()
	for name in EDGE: edges["B."+name] = true
	var names = data["规律"].keys()
	names.sort()
	for key in names:
		var r = data["规律"][key]
		if not r is Dictionary: return _fail(key+" 需要规律定义")
		for field in r:
			if field not in ["目标","公式","条件","特性","启用","阶段","周期"]: return _fail(key+" 有未知字段")
		var tag = r.get("特性","")
		var target = r.get("目标")
		var step = r.get("阶段",PORTS.get(target,5))
		var period = r.get("周期",1)
		if not tag is String or (tag and not data["特性"].has(tag)) or not r.get("启用",true) is bool:
			return _fail(key+" 特性或启用开关无效")
		if not target is String or not (target in STOCKS or target in PORTS or target in plan.initial):
			return _fail(key+" 目标不存在")
		if not _integer(step,1,6 if target in PORTS else 5) or not _integer(period,1,1000000) or PORTS.get(target,step)!=step:
			return _fail(key+" 阶段或日周期无效")
		var inputs = fields
		if target in REALM: inputs = ["T.日"]+REALM_INPUTS.map(func(k):return "A."+k)
		elif target=="生态沉积": inputs = ["T.日","A.转化动物","A.转化植物"]
		var code = Formula.compile(r.get("公式"),edges if target in ["邻区评分","邻区沉积"] else inputs)
		var condition = Formula.compile(r.get("条件","1"),inputs)
		if not code or not condition: return _fail(key+" 公式或条件无效，请检查字段和括号")
		if not r.get("启用",true) or not traits.active.get(tag,true): continue
		var law = {"id":key,"target":target,"period":int(period),"condition":condition,"code":code}
		if target in PORTS:
			if target in plan.ports: return _fail(target+" 只能启用一条规律")
			plan.ports[target] = law
		else:
			law.limit = int(data["属性"].get(target,{}).get("上限",LIMIT))
			plan.stages.get_or_add(int(step),[]).append(law)
	return plan
