extends RefCounted
## 本局按真实来源选法则。请求已经换为库存单位，分配只返回各申请的份额。
const Links = preload("resource_links.gd")
const MODES = {"demand":"按需求比例","absorption":"按吸收能力","formula":"自定义公式"}
const EXAMPLE = "吸收能力 * 人口 + 需求量"
const VARIABLES = {"吸收能力":"A.a","人口":"A.p","需求量":"A.d"}
const MAX_LENGTH = 160


# 复用地块的受限算术。只给公式提供这笔申请的三项读数，需求量已折成实际库存单位。
static func compile_weight(expression):
	if not expression is String or expression.length()>MAX_LENGTH or "\n" in expression or "\r" in expression: return []
	var text = expression.replace("＋","+").replace("－","-").replace("＊","*").replace("／","/")
	text = text.replace("−","-").replace("×","*").replace("÷","/").replace("（","(").replace("）",")").replace("，",",")
	var translated = ""
	var offset = 0
	for token in RegEx.create_from_string(Links.Formula.IDENT).search_all(text):
		var key = token.get_string()
		if not VARIABLES.has(key) and not Links.Formula.ARITY.has(key): return []
		translated += text.substr(offset,token.get_start()-offset)+VARIABLES.get(key,key)
		offset = token.get_end()
	return Links.Formula.compile(translated+text.substr(offset),VARIABLES.values())


static func evaluate(code,ability,people,requested):
	if not code: return {"weight":0.0,"error":"请检查变量、运算符和括号"}
	var value = Links.Formula.calc(code,{"A":{"a":ability,"p":people,"d":requested}})
	if not is_finite(value): return {"weight":0.0,"error":"除数为零或结果超出数值范围"}
	if value<0: return {"weight":0.0,"error":"权重不能为负，可用 max(0, 表达式)"}
	if value>1.0e30: return {"weight":0.0,"error":"权重过大，请缩小系数"}
	return {"weight":value,"error":""}


static func weight_text(value):
	if value>0 and value<0.000000001: return String.num_scientific(value)
	return Links.number(value)


static func problem(rules):
	if not rules is Dictionary: return "分配法则应按实际库存名保存"
	var identifier = RegEx.create_from_string("^"+Links.Formula.IDENT+"$")
	for source in rules:
		if not source is String or source.length()>12 or not identifier.search(source):
			return "请检查分配法则的库存名"
		var rule = rules[source]
		if rule is String and rule in ["demand","absorption"]: continue
		if not rule is Dictionary or rule.size()!=1 or not rule.has("formula"):
			return source+" 的分配法则无效"
		if rule.formula is String and rule.formula.length()>MAX_LENGTH: return source+" · 公式最多 %d 字" % MAX_LENGTH
		var code = compile_weight(rule.formula)
		if not code: return source+" · 请检查分配公式的变量、运算符和括号"
		if not code.any(func(item):return item is Array):
			var result = evaluate(code,1,1,1)
			if result.error: return source+" · "+result.error
	return ""


# 先满足申请上限与权重之比最小的族群，
# 剩余库存再按剩余权重分配。只读原申请量，零权重不参与，也不消耗库存。
static func by_weight(stock,claims):
	var eligible = []
	for row in claims:
		if row.weight<=0: continue
		eligible.append(row)
	eligible.sort_custom(func(a,b):return a.requested/a.weight < b.requested/b.weight)
	# 由末尾累加，防止大权重退出后小权重被浮点减法抹掉。
	var remaining = PackedFloat64Array()
	remaining.resize(eligible.size()+1)
	for i in range(eligible.size()-1,-1,-1):
		remaining[i] = remaining[i+1]+eligible[i].weight
	var left = stock
	for i in eligible.size():
		var row = eligible[i]
		var share = left if i==eligible.size()-1 else left*row.weight/remaining[i]
		row.actual = minf(row.requested,minf(left,share))
		row.gain = row.actual*row.ratio
		left -= row.actual
	return left
