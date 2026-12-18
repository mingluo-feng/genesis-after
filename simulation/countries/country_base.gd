extends RefCounted
const Traits = preload("../evolution/template_traits.gd")
## 模板只声明本国数据。复用世界法则的公式、阶段和库存分摊，不接管其他国家的年度流程。
const F = preload("res://simulation/evolution/foundation.gd")
const Institutions = preload("res://simulation/countries/country_institutions.gd")
const Core = preload("res://simulation/countries/country_core.gd")
const FORMAT = "country-base-3"
const SWITCHES = ["建立接触","收纳转化者","随风移动","沿途损毁"]
const POLICY = ["每区留居人数","孕育效率","沉积效率"]+SWITCHES
const ENTITY_FIELDS = ["遗留物数量","孕育能量","活动强度","待转化地区","累计收纳"]
const PORTS = {"产出率":"yield_percent","产粮上限":"food_capacity","劳动效率":"work_percent","需粮率":"need_percent"}
const SECTIONS = ["属性","特性","规律"]


static func blank(cid=""):
	return {"format":FORMAT,"属性":Core.definitions(cid),"特性":{},"规律":{}}


static func upgrade(data,cid):
	if data.format==FORMAT: return data
	var next = data.duplicate(true)
	next.format = FORMAT
	next["属性"].merge(Core.definitions(cid))
	return next


# 只在创建模板或迁移本地名单时展开。封存对局从自身的定义重演。
static func standard(country,settled,per_region):
	var data = blank(country.id)
	if settled:
		data["属性"]["留居基数"] = {"类型":"存量","初值":float(per_region)}
		data["特性"]["保留居民"] = true
		data["规律"]["开拓留居"] = {"特性":"保留居民","目标":"每区留居人数","公式":"A.留居基数"}
	if country.get("entity_rules",{}).has("birth"):
		var label = country.entity_rules.deposit.name+"孕育"
		data["属性"]["孕育倍率"] = {"类型":"存量","初值":1.0}
		data["特性"][label] = true
		data["规律"]["按密度孕育"] = {"特性":label,"目标":"孕育效率","公式":"100*A.孕育倍率"}
		data["属性"]["沉积倍率"] = {"类型":"存量","初值":1.0}
		data["特性"]["活动沉积"] = true
		data["规律"]["经过时沉积"] = {"特性":"活动沉积","目标":"沉积效率","公式":"100*A.沉积倍率"}
	elif not settled:
		data["属性"]["累计人口年"] = {"类型":"存量","初值":0.0}
		data["特性"]["人口记录"] = true
		data["规律"]["记录人口年"] = {"特性":"人口记录","目标":"累计人口年","公式":"A.人口"}
	var component = country.get("entity_rules",{})
	if component:
		var activity = preload("res://simulation/entities/behavior.gd").entity_trait({"country":component})
		var body = activity.get("entity",{})
		if body.get("motion")=="wind": _switch_rule(data,activity.name+"移动","随风移动")
		if body.get("destroy"): _switch_rule(data,activity.name+"损毁","沿途损毁")
		if component.has("contact"): _switch_rule(data,component.contact.name,"建立接触")
		if component.has("archive"): _switch_rule(data,component.archive,"收纳转化者")
	return data


static func _switch_rule(data,label,target):
	data["特性"][label] = true
	data["规律"][target] = {"特性":label,"目标":target,"公式":"1"}


static func sample():
	var p = blank()
	p["属性"]["水利"] = {"类型":"存量","初值":2.0}
	p["特性"]["兴修水利"] = true
	p["规律"]["逐年修渠"] = {"目标":"水利","公式":"1","条件":"10-A.水利","特性":"兴修水利"}
	p["规律"]["灌溉增产"] = {"目标":"产出率","公式":"2*A.水利","阶段":2.0}
	return p


static func uses_field(rule,field):
	if rule.has("国技"): return false
	if field in [rule["目标"],rule.get("来源","")]: return true
	for key in ["条件","公式"]:
		var text = rule.get(key,"")
		if F.R.Formula.rename(text,field,"")!=text: return true
	return false


# JSON 数字读回为浮点数，编辑中的相同整数不应与之冲突。
static func _same(a,b):
	if a is bool: return a==b
	if a.size()!=b.size() or not a.has_all(b.keys()): return false
	for key in a:
		if typeof(a[key])!=typeof(b[key]) and not (typeof(a[key]) in [TYPE_INT,TYPE_FLOAT] and typeof(b[key]) in [TYPE_INT,TYPE_FLOAT]):
			return false
		if a[key]!=b[key]: return false
	return true


# 复制特性时带上关联规律，复制规律时只带它直接用到的属性及特性开关。
static func reuse(current,source,section,key):
	var next = current.duplicate(true)
	if source.format==FORMAT and next.format!=FORMAT:
		next.format = FORMAT
		next["属性"].merge(Core.definitions())
	elif source.format=="country-base-2" and next.format=="country-base-1": next.format = source.format
	var result = Traits.merge_into(next,source,section,key,_same)
	if not result.ok: return result
	var check = compile_pack(next)
	if not check.ok: return check
	return {"ok":true,"data":next}


static func compile_pack(data):
	if not F.R._shape(data,SECTIONS+["format"],["归属","互斥"]) or data.format not in ["country-base-1","country-base-2",FORMAT]:
		return F._fail("无法识别国家基底版本")
	var modern = data.format!="country-base-1"
	var core = data.format==FORMAT
	var targets = PORTS.keys()+(POLICY if modern else [])+(Core.FIELDS if core else [])
	if JSON.stringify(data).to_utf8_buffer().size()>F.Live.PackIO.MAX_BYTES: return F._fail("国家基底超过 512 KiB")
	for section in SECTIONS:
		var rows = data[section]
		if not rows is Dictionary or rows.size()>256: return F._fail(section+" 最多 256 项")
		for key in rows:
			if not F._id(key): return F._fail(section+"名称无效")
	var pack = F.blank()
	var attrs = pack["属性"]["国家"]
	var modes = {}
	if core and not data["属性"].has_all(Core.FIELDS): return F._fail("核心属性不完整")
	for key in data["属性"]:
		var a = data["属性"][key]
		if core and key in Core.FIELDS:
			if not Core.valid(key,a): return F._fail("核心属性绑定或初值无效 · "+key)
			continue
		if key in targets or (modern and key in ENTITY_FIELDS) or not F.R._shape(a,["类型","初值"]) or a["类型"] not in ["存量","指数"]:
			return F._fail("属性类型或名称无效 · "+key)
		if not F._initial_number(a["初值"],a["类型"]): return F._fail("初值无效 · "+key)
		attrs[key] = float(a["初值"])
		modes[key] = a["类型"]
	pack["类型"] = {"国家":modes}
	for key in data["特性"]:
		if not data["特性"][key] is bool: return F._fail("特性需要开关 · "+key)
	var traits = Traits.compose("country",data)
	if not traits.ok: return traits
	var institutions = []
	var special = {}
	for key in data["规律"]:
		var r = data["规律"][key]
		var native = modern and F.R._shape(r,["国技","参数"],["启用","特性","触发","旁注","分级"])
		if not native and not F.R._shape(r,["目标","公式"],["启用","条件","特性","阶段","周期","来源","倍率"]):
			return F._fail("请检查规律字段 · "+key)
		var tag = r.get("特性","")
		if not tag is String or (tag and not data["特性"].has(tag)): return F._fail("特性不存在 · "+key)
		if not r.get("启用",true) is bool: return F._fail("规律需要开关 · "+key)
		var enabled = r.get("启用",true) and traits.active.get(tag,true)
		if native:
			var item = Institutions.resolve(r)
			if not item: return F._fail("国技或参数无效 · "+key)
			if enabled: institutions.append(item)
			continue
		if not r["目标"] in attrs.keys()+targets:
			return F._fail("目标或开关无效 · "+key)
		if r["目标"] in POLICY and modern: special[r["目标"]] = true
		pack["规则群"][key] = enabled
		var row = r.duplicate()
		row.erase("启用")
		row.erase("特性")
		row["环节"] = "决策"
		row["群"] = key
		if row.has("来源"): row["操作"] = "转化"
		if typeof(row.get("倍率"))==TYPE_INT: row["倍率"] = float(row["倍率"])
		pack["规律"][key] = row
	if not Institutions.National.valid({"growth_skills":institutions}): return F._fail("启用的国技重复或互斥")
	var plan = F.prepare(pack,{},{},targets,ENTITY_FIELDS if modern else [])
	if not plan.ok: return plan
	plan.composition = traits
	plan.institutions = institutions
	plan.modern = modern
	plan.core = core
	plan.special = special
	return plan


static func initial(plans):
	var rows = {}
	for cid in plans:
		rows[cid] = {"values":plans[cid].defaults["国家"].duplicate(),"events":[],"effects":{}}
	return rows


static func facts(c):
	var target = c.get("target",[0,0,0])
	var s = c.get("stats",c)
	return {"人口":c.pop,"领地":c.get("land",[]).size(),"粮食":c.get("food",0),"科技":s.tech,
		"统治":s.rule,"文化":s.culture,"点数":c.get("points",0),"行动力":c.get("moves",0),
		"农业目标":target[0],"工业目标":target[1],"研究目标":target[2],"住房":c.get("housing",0),
		"矿石":c.get("ore",0),"研究进度":c.get("research",0),"人口上限":c.get("capacity",0),
		"上年缺粮":c.get("balance",{}).get("short",0),"要求主体":0,"主体人数":0,"最大他族":0}


static func entity_facts(entity):
	var reads = {}
	for key in ENTITY_FIELDS: reads[key] = 0
	reads["累计收纳"] = entity.get("inside",0)
	for site in entity.get("sites",{}).values():
		reads["遗留物数量"] += site.units
		reads["孕育能量"] += site.energy/1000.0
		reads["活动强度"] += site.strength
		reads["待转化地区"] += int(site.due>0)
	return reads


static func evaluate(plan,year,inputs,before):
	var result = F.evaluate(plan,"决策",year,{"self":inputs},{"self":before},{})
	if not result.ok: return {"values":before.duplicate(),"events":[],"effects":{},"error":result.error}
	var effects = {}
	var policy = {}
	var requests = {}
	for field in plan.special:
		var amount = result.out.self.get(field,0.0)
		var limit = 1000000 if field=="每区留居人数" else 1000
		if amount<0 or amount>limit:
			return {"values":before.duplicate(),"events":[],"effects":{},"error":field+"超出 0～"+str(limit)}
		policy[field] = int(amount>0) if field in SWITCHES else amount
	for field in result.out.self:
		if field in policy: continue
		var n = roundi(result.out.self[field])
		if plan.core and field in Core.FIELDS:
			if n: requests[field] = n
			continue
		var port = F.Live.PORTS[PORTS[field]]
		if n<port.low or n>port.high:
			var issue = "%s修正为 %d，允许 %d 至 %d" % [field,n,port.low,port.high]
			return {"values":before.duplicate(),"events":[],"effects":{},"error":issue}
		if n: effects[field] = n
	var row = {"values":result.values.self,"events":result.events,"effects":effects}
	if policy: row.policy = policy
	if requests: row.requests = requests
	return row


# 一律读封存的年初快照。产业试算返回副本，只有正式年结成功才提交。
static func project_year(w,opening,modifiers,only=""):
	var frame = w.history[0] if opening else w.history.back()
	var rows = {}
	for cid in ([only] if only else w.country_plans.keys()):
		var before = frame.country_base[cid].values
		var c = frame.nations.get(cid,{})
		var activity = {}
		for entity in frame.get("entity_countries",[]):
			if entity.id==cid:
				activity = entity
				break
		if not c: c = activity
		if not c or c.has("awaiting") or c.has("fell"):
			rows[cid] = {"values":before.duplicate(),"events":[],"effects":{}}
			continue
		var inputs = facts(c.merged({"target":w.production.grouped(c.target)},true) if c.has("target") else c)
		if w.country_plans[cid].modern: inputs.merge(entity_facts(activity))
		# 旧版国史样本没有地区开局快照，亦无主体种族要求。
		var primary = w.opening_state.get("countries",{}).get(cid,{}).get("required_primary","")
		inputs["要求主体"] = int(primary!="")
		inputs["主体人数"] = c.get("people",{}).get(primary,0)
		inputs["最大他族"] = 0
		for sid in c.get("people",{}):
			if sid!=primary: inputs["最大他族"] = maxi(inputs["最大他族"],c.people[sid])
		var row = evaluate(w.country_plans[cid],frame.round+1,inputs,before)
		rows[cid] = row
		if not frame.nations.has(cid):
			row.effects.clear()
			continue
		if not row.effects: continue
		var add = {}
		for field in row.effects: add[PORTS[field]] = row.effects[field]
		modifiers["country_base/"+cid] = {"country":cid,"add":add}
	return rows


static func describe(row):
	var lines = []
	for key in row.values: lines.append(key+" "+str(row.values[key]))
	for key in row.effects: lines.append("%s %+d" % [key,row.effects[key]])
	for key in row.get("requests",{}):
		var detail = "%s 申请 %+d" % [key,row.requests[key]]
		if row.get("settled",{}).has(key):
			var change = row.settled[key]
			detail += "，实际 %+d（%d → %d）" % [change.actual,change.before,change.after]
		lines.append(detail)
	for key in row.get("policy",{}):
		if key in SWITCHES: lines.append(key+(" 开" if row.policy[key] else " 关"))
		else: lines.append(key+" "+str(row.policy[key])+("" if key=="每区留居人数" else "%"))
	if row.get("error"): lines.append("本年未执行 · "+row.error)
	return "　".join(lines)
