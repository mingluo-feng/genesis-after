extends RefCounted
## 名称只用于创作。编译后按能力编号读本阶段的等级，行动和地方结算各用自己的时间截面。
const Formula = preload("../tiles/laws/formula.gd")
const DEFAULTS = {
	"capacity":"A.统治 + A.住房",
	"study":"A.科技",
	"retreat":"A.文化 * 5",
	"administration":"80 + 2 * A.统治 + A.科技 + A.文化",
	"explore":"A.科技",
	"expand":"A.统治",
	"voyage":"A.科技",
	"aid":"min(16, A.科技 * 2)",
	"outward":"A.文化",
	"resistance":"A.文化",
	"stock":"min(50, A.科技 * 2.5)"}
const LABELS = {
	"capacity":["地区容量",1000,"每区额外容量点。普通住地每点可多容纳 4 人。"],
	"study":["研究产出",1000,"每批科研劳动力的额外研究产出，基础产出仍保留。"],
	"retreat":["撤守减免",100,"普通撤守的风险减免百分比。饥荒等强制撤守不适用。"],
	"administration":["行政系数",1000,"非首都地区的行政贡献按此百分比折算。100 表示原值。"],
	"explore":["探索判定",100,"探索目标的基础值。此前探索次数另行计入。"],
	"expand":["扩张判定",100,"扩张目标的基础值。相邻领地的支援和阻力另行计入。"],
	"voyage":["出海能力",100,"与航线的出海门槛比较。门槛仍受居民、海况等影响。"],
	"aid":["环境适应",100,"抵消环境压力的点数。避难设施的保护另计。"],
	"outward":["对外影响",1000,"居民跨国往来时的文化影响力，国家特性在此基础上调整。"],
	"resistance":["文化抵抗",1000,"跨国往来时的基础抵抗力。文化积累另计。"],
	"stock":["储粮特性增产",100,"仅对具有储粮增产特性的国家生效，按百分比增加地方产出。"]}
const NATIVE = {"统治":"rule","科技":"tech","文化":"culture","住房":"housing"}
static var defaults = {}


static func _static_init():
	for id in DEFAULTS:
		defaults[id] = _compile(DEFAULTS[id],NATIVE)


const LIMIT = 64


static func row(title,target,formula="0"):
	return {"name":title,"target":target,"formula":formula,"condition":""}


static func catalog():
	var result = {}
	for id in DEFAULTS: result[id] = row(LABELS[id][0],id,DEFAULTS[id])
	return result


static func targets(skills,stores,metrics={}):
	var result = {}
	for id in LABELS: result[id] = LABELS[id][0]
	result.merge(metrics)
	for id in stores: result["store/"+id] = "年末补充 · "+stores[id].name
	for id in skills: result["skill/"+id] = "年末成长 · "+skills[id].name
	return result


static func _compile(text,keys):
	var code = Formula.compile(text,keys.keys().map(func(k):return "A."+k))
	for token in code:
		if token is Array:
			token[1] = keys[token[1]]
			if token[1] not in NATIVE.values(): token[0] = "B"
	if code and not code.any(func(t):return t is Array) and not is_finite(Formula.calc(code,{})): return []
	return code


# 按目标归集。同一目标的各条规律独立判定、相加后取整，移除最后一条时显式关闭贡献。
static func build(rows,skills,stores={},metrics={}):
	if not rows is Dictionary or rows.size()>LIMIT: return {"error":"效果最多 %d 项"%LIMIT}
	var keys = {}
	for id in skills: keys[skills[id].name] = "housing" if id=="pop" else id
	var ports = targets(skills,stores,metrics)
	var terms = {}
	var labels = {}
	var names = []
	var ids = rows.keys()
	for id in ids:
		if not (id is String or id is StringName) or not str(id).is_valid_ascii_identifier() or id.length()>48: return {"error":"效果编号无效"}
	ids.sort()
	for id in ids:
		var r = rows[id]
		if not r is Dictionary or r.size()!=4 or not r.get("name") is String or not r.get("condition") is String or not ports.has(r.get("target")):
			return {"error":"效果格式或目标无效 · "+id}
		if r.name in names or not r.name.strip_edges() or r.name.length()>12 or r.name.contains("\n"): return {"error":"效果名称为空、过长或重复 · "+r.name}
		names.append(r.name)
		var code = _compile(r.get("formula"),keys)
		var gate = _compile(r.condition,keys) if r.condition else []
		if not code or (r.condition and not gate): return {"error":r.name+"公式无效，请检查能力名和除数"}
		terms.get_or_add(r.target,[]).append({"id":id,"code":code,"gate":gate})
		var text = r.formula if not gate else "当 "+r.condition+" > 0 时 "+r.formula
		if r.name!=ports[r.target]: text = r.name+"（"+text+"）"
		labels.get_or_add(r.target,[]).append(text)
	var programs = {}
	var descriptions = {}
	var annual = {}
	for target in ports:
		var parts = terms.get(target,[])
		if metrics.has(target):
			descriptions[target] = " + ".join(labels.get(target,[])) if parts else "0"
			continue
		if target not in DEFAULTS:
			if parts: annual[target.get_slice("/",1)] = parts
			continue
		descriptions[target] = " + ".join(labels[target]) if parts else "0"
		if parts.size()==1 and not parts[0].gate:
			if parts[0].code!=defaults[target]:
				programs[target] = parts[0].code
		else: programs[target] = {"terms":parts}
	return {"error":"","programs":programs,"annual":annual,"descriptions":descriptions,"terms":terms}


static func total(c,terms,trace=null):
	var scope = {"A":c,"B":c.get("abilities",{})}
	var amount = 0.0
	for term in terms:
		var gate = Formula.calc(term.gate,scope) if term.gate else 1.0
		var active = is_finite(gate) and gate>0
		var n = Formula.calc(term.code,scope) if active else 0.0
		if not is_finite(n): n = 0.0
		if trace!=null: trace[term.id] = {"active":active,"request":n}
		amount += n
	return amount if is_finite(amount) else 0.0


static func value(c,id,programs={}):
	var code = programs.get(id,defaults[id])
	# 老回放的判定值和行政系数保留原属性的数值类型，避免改变待封存记录的指纹。
	if not programs.has(id) and id in ["explore","expand"]:
		return c.get(code[0][1],0)
	var result = total(c,code.terms) if code is Dictionary else Formula.calc(code,{"A":c,"B":c.get("abilities",{})})
	if not is_finite(result): return 0
	var bounded = clampf(result,0,LABELS[id][1])
	if id=="stock": return bounded
	if id=="administration" and not programs.has(id) and (c.rule is float or c.tech is float or c.culture is float): return bounded
	return roundi(bounded)


static func local(state,cid,id):
	if not state.countries.has(cid): return 0
	return value(state.countries[cid],id,state.get("experiment",{}).get("ability_effects",{}))
