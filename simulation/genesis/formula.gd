extends RefCounted
## JSON 表达式树，数组即调用。错误与无分开传播，禁止执行脚本。
const A = preload("attributes.gd")
const BINARY = ["+","-","*","/","==","!=",">","<",">=","<=","concat"]
const UNARY = ["not","abs","floor","ceil","round","neg"]
const GROUP = ["sum","avg","min","max","and","or"]
var error = ""
var lookup: Callable
var fact: Callable
var actual = {}

func fail(message):
	error = message
	return null

func evaluate(expr):
	if not expr is Array: return expr
	if not expr: return fail("空公式")
	var op = expr[0]
	if op=="fact" and expr.size() in [2,3] and fact.is_valid():
		return fact.call(expr[1],expr[2] if expr.size()==3 else "target")
	if op=="read" and expr.size() in [2,3] and lookup.is_valid():
		return lookup.call(expr[1],expr[2] if expr.size()==3 else "target")
	if op=="actual" and expr.size() in [2,3]:
		var result = actual.get(expr[1] if expr.size()==2 else [expr[1],expr[2]],0)
		return result if result!=null else fail("实际结果有多个来源，请指定规律 UUID")
	var args = []
	for sub in expr.slice(1):
		args.append(evaluate(sub))
		if error: return null
	if op in GROUP:
		args = args.filter(func(v):return v!=null)
		if not args: return null
		if op in ["and","or"]:
			if not args.all(func(v):return v is bool): return fail("需要布尔条件")
			return not args.has(false) if op=="and" else args.has(true)
		if not args.all(A.numeric): return fail("需要数值")
		if op=="min": return args.min()
		if op=="max": return args.max()
		var total = args.reduce(func(a,b):return a+b,0.0)
		return total/args.size() if op=="avg" else total
	if op in UNARY and args.size()==1:
		var v = args[0]
		if v==null: return null
		if op=="not": return not v if v is bool else fail("需要布尔条件")
		if not A.numeric(v): return fail("需要数值")
		match op:
			"neg": return -v
			"abs": return abs(v)
			"floor": return floor(v)
			"ceil": return ceil(v)
			"round": return round(v)
	if op not in BINARY or args.size()!=2: return fail("未知操作或参数数量错误")
	var a = args[0]
	var b = args[1]
	if op=="/" and A.numeric(b) and b==0: return fail("除数不能为零")
	if a==null or b==null:
		if op not in ["+","-"] or a==b: return null
		if a==null: a = 0
		if b==null: b = 0
	if op=="concat": return a+b if a is String and b is String else fail("需要文本")
	if op in ["==","!="]:
		if typeof(a)!=typeof(b) and not (A.numeric(a) and A.numeric(b)): return fail("比较类型不一致")
		return (a==b)==(op=="==")
	if not A.numeric(a) or not A.numeric(b): return fail("需要数值")
	match op:
		"+": return float(a)+b
		"-": return float(a)-b
		"*": return float(a)*b
		"/": return float(a)/b
		">": return a>b
		"<": return a<b
		">=": return a>=b
		"<=": return a<=b
