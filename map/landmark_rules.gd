extends RefCounted
## 识别条件读取当前地理和开局地块，不依赖画风或模拟随机序列。每组按列表顺序占用名称。
const Geo = preload("res://map/geography.gd")
const FORMAT = "landmark-1"
const MAX_RULES = 12
const MAX_TESTS = 4
const SHAPES = {"area":"陆地连片","stream":"入水主干","lake":"封闭水域","ocean":"外海分区"}
const FIELDS = {"elevation":"高程","rain":"湿度","heat":"温度","flow":"汇水量","shore":"离岸距离",
	"terrain":"原生地貌","tile":"地块名","attribute":"初始属性"}
const OPS = [">",">=","=","<=","<"]
const BOUNDS = {"elevation":[-1.,1.],"rain":[0.,1.],"heat":[0.,1.],"flow":[0,1000000],"shore":[0.,40.],"attribute":[0,1000000]}
const SIZES = {
	"area":{"area":["最少格数",1,Geo.SIZE,30],"length":["最短路径",1,Geo.SIZE,19],"major":["优先显示",0,24,3]},
	"stream":{"length":["最短路径",1,Geo.SIZE,16],"major":["优先显示",0,24,2]},
	"lake":{"room":["离岸至少",0,40,5]},
	"ocean":{"room":["最小余宽",1,40,17],"gap":["中心间距",1,600,185],"skip":["跳过前几处",0,24,0]}
}
const FIRST = "苍青白玉碧紫玄赤长鸣飞落寒霜暮晚晴丹银金归望流千九天"


static func sizes(shape):
	var result = {}
	for key in SIZES[shape]: result[key] = SIZES[shape][key][3]
	return result


static func condition(field="elevation",op=">",value=.47):
	return {"field":field,"op":op,"value":value,"key":""}


static func rule(title,shape,last,conditions=[],limit=24):
	return {"title":title,"enabled":true,"shape":shape,"sizes":sizes(shape),"limit":limit,
		"conditions":conditions,"first":FIRST,"last":last,"pattern":"{甲}{乙}"+title}


static func defaults():
	var sea = rule("海","ocean","帆鲸沙珊雾霞潮鸥星月舟岬",[],3)
	sea.sizes.skip = 1
	return {"format":FORMAT,"rules":[
		rule("湖","lake","镜莲鹤芦月星云枫柳鹭玉泉"),
		rule("洋","ocean","帆星澜鲸潮岚月霞渊风云曦",[],1),sea,
		rule("山脉","area","龙云雪雁霞鹤松岚石屏岳岩月霄",[condition()]),
		rule("河","stream","沙泉柳汀芦川鹿枫鹭石花杉林梨",[condition("flow",">=",Geo.RIVER_FLOW)])
	]}


static func words(text):
	# 连写按单字取词，也可用顿号分隔多字词（单个词可在末尾补顿号）。
	var parts = text.split("、",false) if text.contains("、") else text.split("")
	var result = []
	for part in parts:
		var word = part.strip_edges()
		if word and not result.has(word): result.append(word)
	return result


static func _text(s,limit):
	return s is String and s.length()<=limit and not s.strip_edges().is_empty() and s==s.strip_escapes()


static func _number(n,lo,hi,whole=true):
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and is_finite(n) and n>=lo and n<=hi and (not whole or floorf(n)==n)


static func _check(r):
	if not r is Dictionary or r.size()!=9 or not _text(r.get("title"),12) or not r.get("enabled") is bool or not SHAPES.has(r.get("shape")):
		return "请填写规则名（1～12 字）并选择识别方式"
	var spec = SIZES[r.shape]
	if not r.get("sizes") is Dictionary or r.sizes.size()!=spec.size() or not _number(r.get("limit"),1,24):
		return "请检查识别参数，每条规则最多命名 24 处"
	for key in spec:
		if not _number(r.sizes.get(key),spec[key][1],spec[key][2]): return "请检查"+spec[key][0]
	if not r.get("conditions") is Array or r.conditions.size()>MAX_TESTS: return "最多同时使用四个条件"
	for c in r.conditions:
		if not c is Dictionary or c.size()!=4 or not FIELDS.has(c.get("field")) or c.get("op") not in OPS or not c.get("key") is String:
			return "识别条件无效"
		if c.field in ["tile","terrain","attribute"] and not _text(c.key,12): return "请填写"+FIELDS[c.field]+"名称"
		if c.field in ["tile","terrain"]:
			if c.op!="=" or not _number(c.get("value"),0,0): return "名称只能按相等识别"
		else:
			var bounds = BOUNDS[c.field]
			if not _number(c.get("value"),bounds[0],bounds[1],false): return "%s 应在 %s 至 %s 之间" % [FIELDS[c.field],bounds[0],bounds[1]]
			if c.field!="attribute" and c.key!="": return "数值条件不需要字段名"
	return pattern_problem(r)


static func pattern_problem(r):
	if not _text(r.get("pattern"),32): return "请填写命名格式"
	var literal = r.pattern.replace("{甲}","").replace("{乙}","")
	if "{" in literal or "}" in literal: return "格式只支持 {甲} 和 {乙} 两个词库"
	var longest = literal.length()
	for pair in [["first","{甲}"],["last","{乙}"]]:
		var bank = r.get(pair[0])
		if not bank is String or bank.length()>128 or bank!=bank.strip_escapes() or "{" in bank or "}" in bank: return "词库限 128 字，不能包含换行或花括号"
		var length = 0
		for word in words(bank): length = maxi(length,word.length())
		if pair[1] in r.pattern and not length: return "请填写 "+pair[1]+" 词库"
		longest += length*r.pattern.count(pair[1])
	if longest>12: return "组合后的名称最长不能超过 12 字"
	return ""


static func validate(data):
	if not data is Dictionary or data.size()!=2 or data.get("format")!=FORMAT or not data.get("rules") is Array or data.rules.is_empty() or data.rules.size()>MAX_RULES:
		return "请选择 landmark-1 命名方案，包含 1～12 条规则"
	var titles = {}
	for i in data.rules.size():
		var r = data.rules[i]
		var issue = _check(r)
		if issue: return "第 %d 条 · %s" % [i+1,issue]
		if titles.has(r.title.strip_edges()): return "规则名重复 · "+r.title
		titles[r.title.strip_edges()] = true
	return ""


static func assign(seed_text,rule_data,features,start,used):
	var first = words(rule_data.first) if "{甲}" in rule_data.pattern else []
	var last = words(rule_data.last) if "{乙}" in rule_data.pattern else []
	if not first: first.append("")
	if not last: last.append("")
	var total = first.size()*last.size()
	for i in range(start,features.size()):
		var f = features[i]
		var n = (seed_text+"/landmark/"+rule_data.title+str(f.anchor)).hash()
		# 词库可能只有一个组合。尝试次数有界，耗尽后用序号保证唯一。
		var label = ""
		for offset in mini(total,used.names.size()+used.stems.size()+first.size()+1):
			var a = first[(n+offset)%first.size()]
			var b = last[((n+offset)/first.size())%last.size()]
			label = rule_data.pattern.replace("{甲}",a).replace("{乙}",b)
			if a!=b and not used.stems.has(a+b) and not used.names.has(label):
				used.stems[a+b] = true
				break
		f.name = reserve(label,used.names)


static func reserve(label,used):
	var unique = label
	var number = 1
	while used.has(unique):
		number += 1
		unique = label+str(number)
	used[unique] = true
	return unique
