extends RefCounted
## 同一阶段先收齐请求。按稳定编号排序，连浮点求和也不依赖输入顺序。
const A = preload("attributes.gd")
var salt
var buckets = {}
var groups = {}
var trace = []

func commit(defs,objects,requests,seed_key):
	salt = seed_key
	buckets.clear()
	groups.clear()
	trace.clear()
	requests.sort_custom(func(a,b):return a.key<b.key)
	for r in requests:
		var d = defs[r.attr]
		var h = objects[r.target]
		if r.op!="remove" and r.amount==null:
			r.before = A.peek(defs,h,r.attr)
			r.actual = null
			r.reason = "不适用"
			trace.append(r)
			continue
		var stock = A.read(defs,h,r.attr)
		var b = buckets.get_or_add([r.target,r.attr],{"value":stock,"type":d.type,"sets":[],"add":null,"factor":1.0,"claims":[],"remove":false})
		r.before = stock
		r.actual = null
		r.reason = ""
		trace.append(r)
		if r.op=="remove":
			b.remove = true
			continue
		if r.op!="set" and d.type not in A.NUMBER: return "非数值属性只能赋值"
		if not A.accepts("real" if r.op=="mul" else d.type,r.amount): return "写入类型错误"
		r.actual = r.amount
		match r.op:
			"set": b.sets.append(r)
			"add": b.add = float(r.amount) if b.add==null else b.add+r.amount
			"mul": b.factor *= r.amount
			"consume":
				if r.amount<0: return "消耗量不能为负"
				r.actual = 0
				if r.amount==0: continue
				r.cap = r.amount
				r.integral = d.type=="int"
				if r.integral:
					b.demand = b.get("demand",0)+int(r.amount)
					if b.demand>4611686018427387903: return "整数申请总量超出精确分配范围"
				b.claims.append(r)
				if r.get("mode","independent")!="independent":
					groups.get_or_add(r.group,[]).append(r)
			_: return "未知写入"
	for b in buckets.values():
		if b.sets:
			var v = b.sets[0].amount
			if b.sets.all(func(r):return r.amount==v): b.value = v
			else:
				for r in b.sets:
					r.actual = null
					r.reason = "赋值冲突"
		if b.add!=null: b.value = b.add if b.value==null else b.value+b.add
		if b.value!=null and b.type in A.NUMBER:
			b.value *= b.factor
			if not A.accepts(b.type,b.value): return "计算结果超出属性类型"
	allocate()
	for k in buckets:
		var b = buckets[k]
		var h = objects[k[0]]
		for r in b.claims:
			if r.actual>0: b.value = maxf(0,b.value-r.actual)
			if r.actual<r.amount: r.reason = "组合受限" if r.cap<r.amount else "库存不足"
			if r.integral: r.actual = int(r.actual)
			r.erase("cap")
			r.erase("fixed")
			r.erase("integral")
		if b.remove: A.erase_value(h,k[1])
		elif b.value!=null:
			h.get_or_add("removed",{}).erase(k[1])
			h.values[k[1]] = int(b.value) if b.type is String and b.type=="int" else b.value
	for r in trace: r.after = A.peek(defs,objects[r.target],r.attr)
	return ""

# 求 floor(n * m / d) 与精确余数。大额库存用逐位除法，避免乘法溢出或浮点同余误判。
@warning_ignore("integer_division")
static func split_integer(n:int,m:int,d:int):
	if not n or not m: return [0,0]
	if n<=9223372036854775807/m: return [n*m/d,n*m%d]
	var q = 0
	var r = 0
	var bit = 1
	while bit<n: bit <<= 1
	while bit:
		q *= 2
		r *= 2
		if r>=d:
			r -= d
			q += 1
		if n & bit:
			r += m
			if r>=d:
				r -= d
				q += 1
		bit >>= 1
	return [q,r]


func distribute(b):
	if not b.claims: return
	var supply = maxf(0,b.value) if b.value!=null else 0.0
	var active = []
	for r in b.claims:
		if r.get("fixed",false):
			supply = maxf(0,supply-r.actual)
		else: active.append(r)
	var whole = b.type is String and b.type=="int"
	var total = active.reduce(func(sum,r):return sum+int(r.cap),0) if whole else active.reduce(func(sum,r):return sum+r.cap,0.0)
	if total<=supply:
		for r in active: r.actual = r.cap
		return
	var rest = supply
	var ranks = []
	for r in active:
		if whole:
			var part = split_integer(int(supply),int(r.cap),total)
			r.actual = part[0]
			ranks.append([part[1],(salt+r.key).sha256_text(),r])
		else: r.actual = minf(rest,supply*(r.cap/total))
		rest = maxf(0,rest-r.actual)
	ranks.sort_custom(func(a,c):return a[0]>c[0] if a[0]!=c[0] else a[1]<c[1])
	for row in ranks:
		if rest<1: break
		if row[2].actual<row[2].cap:
			row[2].actual += 1
			rest -= 1

# 试算边界：全额组逐个退出。比例组按最大公约数形成最小可整分份额。
func allocate():
	var pending = groups.keys()
	pending.sort_custom(func(a,b):return (salt+a).sha256_text()<(salt+b).sha256_text())
	while true:
		for b in buckets.values(): distribute(b)
		var rejected = ""
		var limiting = ""
		var ratio = 1.0
		for key in pending:
			var group = groups[key]
			var fraction = 1.0
			var divisor = 0
			for r in group:
				fraction = minf(fraction,float(r.actual)/r.amount)
				if r.integral:
					var n = int(r.amount)
					while n:
						var rem = divisor%n
						divisor = n
						n = rem
			if fraction>=1: continue
			if group[0].mode=="full":
				rejected = key
				break
			if divisor:
				var portions = divisor
				for r in group:
					if r.integral:
						@warning_ignore("integer_division")
						var step = int(r.amount)/divisor
						@warning_ignore("integer_division")
						var available = int(r.actual)/step
						portions = mini(portions,available)
					else: portions = mini(portions,floori(r.actual/r.amount*divisor))
				fraction = float(portions)/divisor
			if fraction<ratio:
				ratio = fraction
				limiting = key
		if rejected:
			for r in groups[rejected]: r.cap = 0
			pending.erase(rejected)
		elif limiting:
			for r in groups[limiting]:
				r.cap = round(r.amount*ratio) if r.integral else r.amount*ratio
				r.actual = r.cap
				r.fixed = true
			pending.erase(limiting)
		else: break
