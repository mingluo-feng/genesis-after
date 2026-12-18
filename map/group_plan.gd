extends RefCounted
## 生成分组只引用地块编号。先统一结算数量，再分配面积，最后展开有固定编号的地区。
const Geo = preload("geography.gd")
const Zones = preload("zone_layout.gd")
const Distribution = preload("distribution_rules.gd")
const Drawing = preload("group_drawing.gd")
const Types = preload("res://simulation/tiles/tile_types.gd")
const SHAPES = {"自然块状":[1.3,42,70],"近圆形":[1.0,10,100],"规则多边":[1.0,0,75],"狭长形":[3.5,12,45],"曲折形":[4.5,86,20],"自定义":[1.5,35,60]}
const AXES = ["自动","横向","纵向"]
const ORDER = ["交错分布","按分组聚集","按面积排列"]
const COUNTS = ["权重分配","固定数量","随机范围"]
const AREAS = ["剩余权重","总面积占比","指定总面积","单块平均面积"]
const LIMITS = {"weight":[1,999],"count":[1,255],"low":[1,255],"high":[1,255],"share":[0.001,100],
	"amount":[0.000001,1e9],"area_weight":[1,999],"vary":[0,100],"minimum":[0,1e9],"maximum":[0,1e9],
	"ratio":[1,10],"rough":[0,100],"compact":[0,100]}


static func blank():
	return {"version":1,"total":200,"area":10000.0,"unit":"平方公里","axis":0,"order":0,"rows":[]}


static func group(tile):
	return {"id":Crypto.new().generate_random_bytes(8).hex_encode(),"tile":tile.id,"name":tile.name,"note":"","enabled":true,
		"mode":0,"weight":1,"count":1,"low":1,"high":10,"area_mode":0,"area_weight":1,"share":10.0,"amount":1.0,
		"vary":0,"minimum":0.0,"maximum":0.0,"shape":"自然块状","ratio":1.3,"rough":42,"compact":70,"direction":0}


static func _number(n,lo,hi):
	return typeof(n) in [TYPE_FLOAT,TYPE_INT] and n>=lo and n<=hi


static func _text(s,limit):
	return s is String and s.length()<=limit and s.strip_edges()!="" and s.strip_escapes()==s


static func problem(plan,types,check_distribution=true):
	if not plan is Dictionary or plan.get("version")!=1 or not plan.get("rows") is Array or plan.rows.size()>240:
		return "生成分组格式无效或超过 240 组"
	if not Types.whole(plan.get("total"),1,255) or not _number(plan.get("area"),0.001,1e9) or not _text(plan.get("unit"),12):
		return "请设置地块总数、世界面积和面积单位"
	if not Types.whole(plan.get("axis"),0,2) or not Types.whole(plan.get("order"),0,2): return "空间或分布设置无效"
	var seen = {}
	var used = {}
	var enabled = 0
	for row in plan.rows:
		if not row is Dictionary or not _text(row.get("id"),32) or seen.has(row.id) or not _text(row.get("name"),24):
			return "请检查分组编号和名称"
		seen[row.id] = true
		if not row.get("note") is String or row.note.length()>120 or not row.get("enabled") is bool: return "分组说明或开关无效"
		if not row.get("tile") is String or not types.has(row.tile): return row.name+"缺少基础地块"
		if not Types.whole(row.get("mode"),0,2) or not Types.whole(row.get("area_mode"),0,3) or not Types.whole(row.get("direction"),0,2) or not SHAPES.has(row.get("shape")):
			return row.name+"的分配方式或形状无效"
		for k in LIMITS:
			var bounds = LIMITS[k]
			if not _number(row.get(k),bounds[0],bounds[1]): return row.name+"的参数超出范围"
		for k in ["weight","count","low","high","area_weight"]:
			if not Types.whole(row[k]): return row.name+"的数量与权重必须为整数"
		if not row.enabled: continue
		used[row.tile] = true
		enabled+=1
		if row.mode==2 and row.low>row.high: return row.name+"的数量下限超过上限"
	if not enabled: return "请从左侧添加并启用至少一个分组"
	if used.size()>Types.MAX_TYPES: return "最多启用 %d 种地块" % Types.MAX_TYPES
	if enabled>plan.total: return "地块总数不足，每个启用的分组至少需要 1 块"
	if plan.has("layout"):
		var issue = Zones.problem(plan.layout,seen)
		if issue: return issue
	var drawing_issue = Drawing.problem(plan,seen)
	if drawing_issue: return drawing_issue
	return Distribution.problem(plan,types) if check_distribution else ""


# 最大余数法。相同余数按输入次序分配，不使用全局随机序列。
static func split(amount,weights):
	var total = 0.0
	for w in weights: total+=w
	var result = []
	var order = []
	var left = amount
	for i in weights.size():
		var exact = amount*weights[i]/total
		var n = floori(exact)
		left-=n
		result.append(n)
		order.append([i,exact-n])
	order.sort_custom(func(a,b):return a[0]<b[0] if a[1]==b[1] else a[1]>b[1])
	for i in left: result[order[i][0]]+=1
	return result


static func resolve(plan,types,key,check_distribution=true):
	var issue = problem(plan,types,check_distribution)
	if issue: return {"error":issue}
	var rows = plan.rows.filter(func(r):return r.enabled)
	var counts = {}
	var areas = {}
	var spare = int(plan.total)
	var free = []
	var ranges = []
	for r in rows:
		var n = 1
		if r.mode==0: free.append(r)
		elif r.mode==1: n = int(r.count)
		else:
			ranges.append(r)
			n = int(r.low)
		counts[r.id] = n
		spare-=n
	if spare<0: return {"error":"数量超出总数 %d 块，请减少固定数量或调高总数" % -spare}
	var capacity = 0
	for r in ranges: capacity+=int(r.high-r.low)
	for r in ranges:
		var room = int(r.high-r.low)
		capacity-=room
		var rng = RandomNumberGenerator.new()
		rng.seed = (key+"/count/"+r.id).hash()
		var lower = 0 if free else maxi(0,spare-capacity)
		if lower>room: return {"error":"随机范围上限不足，请添加权重分组或降低地块总数"}
		var n = rng.randi_range(lower,mini(room,spare))
		counts[r.id]+=n
		spare-=n
	if free:
		var parts = split(spare+free.size(),free.map(func(r):return r.weight))
		for i in parts.size():
			if parts[i]>0: continue
			parts[parts.find(parts.max())]-=1
			parts[i]=1
		for i in free.size(): counts[free[i].id]=parts[i]
	elif spare: return {"error":"还有 %d 块未分配，请调整总数或改用权重分配" % spare}
	free = []
	var remain = float(plan.area)
	var weight = 0.0
	for r in rows:
		if r.area_mode==0:
			free.append(r)
			weight+=r.area_weight
			continue
		var area = plan.area*r.share/100.0 if r.area_mode==1 else r.amount*(counts[r.id] if r.area_mode==3 else 1)
		areas[r.id] = area
		remain-=area
	if remain < -plan.area*1e-8: return {"error":"面积超出 %.3f%%，请减少锁定面积" % (-remain*100/plan.area),"counts":counts,"areas":areas}
	if not free and remain>plan.area*1e-8: return {"error":"还有 %.3f%% 面积未分配" % (remain*100/plan.area),"counts":counts,"areas":areas}
	if free and remain<=0: return {"error":"请为按权重分配的分组预留面积","counts":counts,"areas":areas}
	for r in free: areas[r.id] = remain*r.area_weight/weight
	var pixels = split(Geo.SIZE,rows.map(func(r):return areas[r.id]))
	var limits = {}
	for i in rows.size():
		var r = rows[i]
		var lo = maxi(1,ceili(r.minimum*Geo.SIZE/plan.area-1e-8))
		var hi = floori(r.maximum*Geo.SIZE/plan.area+1e-8) if r.maximum else Geo.SIZE
		if pixels[i]<counts[r.id]*lo or pixels[i]>counts[r.id]*hi:
			return {"error":"「%s」的面积无法满足单块上下限或地图精度，请调整面积或数量" % r.name,"counts":counts,"areas":areas}
		limits[r.id] = [lo,hi]
	return {"rows":rows,"counts":counts,"areas":areas,"pixels":pixels,"limits":limits}


static func instances(plan,types,key):
	var result = resolve(plan,types,key)
	if result.has("error"): return result
	var slots = expand(plan,result,key)
	if slots.is_empty(): return {"error":"分区图与地块配置不符"}
	if plan.has("layout"):
		var allocation = Zones.allocation(plan.layout,result,slots)
		if allocation.issue: return {"error":allocation.issue}
	return _order(plan,types,key,slots)


static func expand(plan,result,key):
	if Drawing.active(plan,key): return Drawing.slots(plan,result)
	var slots = []
	for i in result.rows.size():
		var r = result.rows[i]
		var rng = RandomNumberGenerator.new()
		rng.seed = (key+"/size/"+r.id).hash()
		var n = result.counts[r.id]
		var bounds = result.limits[r.id]
		var left = result.pixels[i]
		for j in n:
			var mean = float(left)/(n-j)
			var aim = roundi(mean*(1+rng.randf_range(-1,1)*r.vary*0.01))
			var amount = clampi(aim,maxi(bounds[0],left-(n-j-1)*bounds[1]),mini(bounds[1],left-(n-j-1)*bounds[0]))
			left-=amount
			slots.append({"row":r,"pixels":amount,"rank":slots.size()})
	return slots


static func _order(plan,types,key,slots):
	if slots[0].has("anchor"): pass
	elif plan.order==0:
		var rng = RandomNumberGenerator.new()
		rng.seed = (key+"/order").hash()
		for i in range(slots.size()-1,0,-1):
			var j = rng.randi_range(0,i)
			var tmp = slots[i]
			slots[i] = slots[j]
			slots[j] = tmp
	elif plan.order==2:
		slots.sort_custom(func(a,b):return a.rank<b.rank if a.pixels==b.pixels else a.pixels>b.pixels)
	var sites = {}
	var counts = {}
	var active = {}
	for i in slots.size():
		var id = slots[i].row.tile
		var name = plan.labels[i] if i<plan.get("labels",[]).size() else "区%03d" % (i+1)
		sites[name] = id
		counts[id] = counts.get(id,0)+1
		active[id] = types[id]
	return {"slots":slots,"counts":counts,"biomes":{"types":active,"sites":sites}}


static func recipe(plan,tiles):
	var types = {}
	var choices = {}
	for row in plan.rows:
		types[row.tile] = tiles[row.tile].duplicate(true)
		choices[row.tile] = {"weight":1,"cluster":0,"formula":"A.随机"}
	return {"version":1,"seed":0,"scope":"全图","choices":choices,"types":types,"groups":plan.duplicate(true)}
